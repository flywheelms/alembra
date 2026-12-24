#!/usr/bin/env python3
"""Step C3's spike: three things Alembra's Drive store depends on.

Run it once against a dedicated test Google account, never your own Drive,
after Alembra's Google Cloud project has its Web and Desktop OAuth clients
(SDLC/3-Construction/Consultation_TaskList.md, C3; docs/GoogleDrive.md):

1. Files the Desktop client writes with ``drive.file`` can be read by the Web
   client in the same project. If not, C4 switches to the Google Picker.
2. Creating a file with a reserved id (``files.generateIds``) a second time
   is refused, so a repeated upload can never store a record twice.
3. The changes feed lists only Alembra's files.

It needs only Python's standard library. It opens your browser twice: sign in
as the test account both times. Partway through it asks you to add a file of
your own to the test account's Drive, which the changes feed must not show. Add ``http://localhost:8765`` to the Web
client's authorized redirect URIs first. Every file it creates is in a folder
named "Alembra spike", which it moves to the bin at the end.

    ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID=... ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET=... \\
    ALEMBRA_GOOGLE_WEB_CLIENT_ID=... ALEMBRA_GOOGLE_WEB_CLIENT_SECRET=... \\
    python3 tools/drive_spike.py

No token is written anywhere; they live only while it runs.
"""

from __future__ import annotations

import base64
import hashlib
import http.server
import json
import os
import secrets
import sys
import urllib.error
import urllib.parse
import urllib.request
import webbrowser

AUTHORIZE = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN = "https://oauth2.googleapis.com/token"
DRIVE = "https://www.googleapis.com/drive/v3"
UPLOAD = "https://www.googleapis.com/upload/drive/v3/files"
SCOPES = "openid email profile https://www.googleapis.com/auth/drive.file"
WEB_PORT = 8765
TAG = "alembraSpike"


def env(name: str) -> str:
    value = os.environ.get(name, "")
    if not value:
        sys.exit(f"Set {name}.")
    return value


def sign_in(label: str, client_id: str, client_secret: str, port: int) -> str:
    """The installed-app flow: the browser, a loopback redirect and PKCE."""
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_urlsafe(16)
    result: dict[str, str] = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self) -> None:
            query = dict(urllib.parse.parse_qsl(urllib.parse.urlparse(self.path).query))
            if "code" not in query and "error" not in query:
                self.send_response(404)
                self.end_headers()
                return
            result.update(query)
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"Done. Return to the terminal.")

        def log_message(self, *args: object) -> None:
            pass

    server = http.server.HTTPServer(("127.0.0.1", port), Handler)
    redirect = f"http://{'localhost' if port == WEB_PORT else '127.0.0.1'}:{server.server_port}"
    url = (
        AUTHORIZE
        + "?"
        + urllib.parse.urlencode(
            {
                "client_id": client_id,
                "redirect_uri": redirect,
                "response_type": "code",
                "scope": SCOPES,
                "code_challenge": challenge,
                "code_challenge_method": "S256",
                "state": state,
                "prompt": "select_account consent",
            }
        )
    )
    print(f"\n{label}: sign in as the TEST account in your browser.")
    print(f"If it does not open, visit:\n{url}\n")
    webbrowser.open(url)
    while not result:
        server.handle_request()
    server.server_close()
    if result.get("state") != state:
        sys.exit(f"{label}: the redirect's state did not match.")
    if "error" in result:
        sys.exit(f"{label}: Google said {result['error']}.")
    body = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "client_secret": client_secret,
            "code": result["code"],
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirect,
        }
    ).encode()
    tokens = json.loads(urllib.request.urlopen(urllib.request.Request(TOKEN, data=body)).read())
    if "https://www.googleapis.com/auth/drive.file" not in tokens.get("scope", "").split():
        sys.exit(f"{label}: Drive access was not granted. Run again and leave it checked.")
    return tokens["access_token"]


def call(
    token: str,
    method: str,
    url: str,
    body: object | None = None,
    raw: bytes | None = None,
    content_type: str = "application/json",
) -> tuple[int, dict]:
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    request = urllib.request.Request(url, data=data, method=method)
    request.add_header("Authorization", f"Bearer {token}")
    if data is not None:
        request.add_header("Content-Type", content_type)
    try:
        with urllib.request.urlopen(request) as response:
            text = response.read()
            return response.status, (
                json.loads(text)
                if text and response.headers.get_content_type() == "application/json"
                else {"text": text.decode(errors="replace")}
            )
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def create(token: str, metadata: dict, content: str) -> tuple[int, dict]:
    boundary = "alembra" + secrets.token_hex(8)
    raw = (
        f"--{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{json.dumps(metadata)}\r\n"
        f"--{boundary}\r\nContent-Type: application/json\r\n\r\n{content}\r\n--{boundary}--"
    ).encode()
    return call(
        token,
        "POST",
        f"{UPLOAD}?uploadType=multipart&fields=id,name,appProperties",
        raw=raw,
        content_type=f"multipart/related; boundary={boundary}",
    )


def main() -> None:
    desktop = sign_in(
        "Desktop client", env("ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID"), env("ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET"), 0
    )
    results: dict[str, bool] = {}

    _, start = call(desktop, "GET", f"{DRIVE}/changes/startPageToken")
    _, folder = call(
        desktop,
        "POST",
        f"{DRIVE}/files?fields=id",
        {"name": "Alembra spike", "mimeType": "application/vnd.google-apps.folder", "appProperties": {TAG: "root"}},
    )

    # 2. A reserved id can be used once.
    _, ids = call(desktop, "GET", f"{DRIVE}/files/generateIds?count=1&space=drive")
    record_id = ids["ids"][0]
    metadata = {"id": record_id, "name": "record.json", "parents": [folder["id"]], "appProperties": {TAG: "record"}}
    first, _ = create(desktop, metadata, '{"written": "by the Desktop client"}')
    again, answer = create(desktop, metadata, '{"written": "twice"}')
    results["a reserved id is refused the second time"] = first == 200 and again in (400, 409)
    print(f"\nCreate with a reserved id: {first}; again: {again} {answer.get('error', {}).get('message', '')}")

    # 1. The Web client reads what the Desktop client wrote.
    web = sign_in("Web client", env("ALEMBRA_GOOGLE_WEB_CLIENT_ID"), env("ALEMBRA_GOOGLE_WEB_CLIENT_SECRET"), WEB_PORT)
    query = urllib.parse.quote(f"appProperties has {{ key='{TAG}' and value='record' }} and trashed=false")
    _, listed = call(web, "GET", f"{DRIVE}/files?q={query}&fields=files(id,name)")
    status, content = call(web, "GET", f"{DRIVE}/files/{record_id}?alt=media")
    found = any(f["id"] == record_id for f in listed.get("files", []))
    results["the Web client lists and reads the Desktop client's file"] = found and status == 200
    print(f"Web client lists the file: {found}; reads it: {status} {content}")

    # 3. The changes feed holds only Alembra's files, though the user's own
    # file changed too.
    input("\nNow add any file to the TEST account's Drive in the browser (drive.google.com), then press Enter. ")
    _, changes = call(
        desktop,
        "GET",
        f"{DRIVE}/changes?pageToken={start['startPageToken']}&fields=changes(fileId,file(name,appProperties))",
    )
    names = [(c.get("file") or {}).get("name", "?") for c in changes.get("changes", [])]
    ours = all(TAG in ((c.get("file") or {}).get("appProperties") or {}) for c in changes.get("changes", []))
    results["the changes feed lists only Alembra's files"] = ours and bool(names)
    print(f"Changes feed: {names}")

    call(desktop, "PATCH", f"{DRIVE}/files/{folder['id']}", {"trashed": True})
    print("\nThe 'Alembra spike' folder is in the test account's bin.\n")
    for check, ok in results.items():
        print(f"{'PASS' if ok else 'FAIL'}  {check}")
    sys.exit(0 if all(results.values()) else 1)


if __name__ == "__main__":
    main()
