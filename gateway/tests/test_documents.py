from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.documents import MAX_PDF_BYTES, DocumentError, pdf_text
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama


def pdf(*pages: str) -> bytes:
    """A small PDF with one line of text on each page."""
    objects = [b"<</Type/Catalog/Pages 2 0 R>>"]
    kids = " ".join(f"{3 + 2 * i} 0 R" for i in range(len(pages)))
    objects.append(f"<</Type/Pages/Kids[{kids}]/Count {len(pages)}>>".encode())
    font = 3 + 2 * len(pages)
    for i, text in enumerate(pages):
        content = f"BT /F1 12 Tf 20 100 Td ({text}) Tj ET".encode()
        objects.append(
            f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 200]/Contents {4 + 2 * i} 0 R"
            f"/Resources<</Font<</F1 {font} 0 R>>>>>>".encode()
        )
        objects.append(b"<</Length %d>>stream\n%s\nendstream" % (len(content), content))
    objects.append(b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>")
    out = bytearray(b"%PDF-1.4\n")
    offsets = []
    for n, body in enumerate(objects, start=1):
        offsets.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (n, body)
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    out += b"".join(b"%010d 00000 n \n" % o for o in offsets)
    out += b"trailer\n<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, xref)
    return bytes(out)


def test_reads_each_pages_text():
    result = pdf_text(pdf("Hello PDF", "Second page"))
    assert result["pages"] == 2
    assert result["text"] == "Hello PDF\n\nSecond page"


def test_something_else_is_not_a_pdf():
    try:
        pdf_text(b"plain text, not a PDF")
    except DocumentError as e:
        assert "could not be read as a PDF" in str(e)
    else:
        raise AssertionError("expected a DocumentError")


def client(tmp_path) -> TestClient:
    app = create_app(Settings(device=True, port=4001), home=tmp_path, ollama=FakeOllama().client())
    return TestClient(app, base_url="http://127.0.0.1:4001")


def test_the_route_returns_the_text(tmp_path):
    with client(tmp_path) as c:
        r = c.post("/api/v1/device/documents/text", content=pdf("Hello PDF"))
    assert r.status_code == 200
    assert r.json() == {"text": "Hello PDF", "pages": 1}


def test_the_route_refuses_what_it_cannot_read(tmp_path):
    with client(tmp_path) as c:
        assert c.post("/api/v1/device/documents/text", content=b"nope").status_code == 422
        too_big = c.post("/api/v1/device/documents/text", content=b"x" * (MAX_PDF_BYTES + 1))
        assert too_big.status_code == 413


def test_the_route_works_under_offline_lock(tmp_path):
    with client(tmp_path) as c:
        assert c.put("/api/v1/device/offline-lock", json={"on": True}).status_code == 204
        assert c.post("/api/v1/device/documents/text", content=pdf("Local only")).json()["text"] == "Local only"
