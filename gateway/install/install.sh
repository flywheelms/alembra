#!/bin/sh
# Installs or updates the Alembra Local Model Gateway for this user, and runs
# it as a user service that starts when you log in. No root needed.
#
#   curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh
#   curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh -s -- --uninstall
#
# Options:
#   --uninstall    stop the service and remove the Local Model Gateway
#                  (its settings, such as this computer's id, are kept)
#   --no-service   install only; start it yourself
#
# Environment:
#   ALEMBRA_LMG_PORT          port to listen on (default 4001, the app's default URL)
#   ALEMBRA_LMG_DOWNLOAD_URL  the archive to install (default: the latest release)
#
# It listens on 127.0.0.1 only: nothing else on your network can reach it.

set -eu

REPO="flywheelms/alembra"
NAME="alembra-local-model-gateway"
SERVICE="$NAME.service"
PORT="${ALEMBRA_LMG_PORT:-4001}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DEST="$DATA_HOME/alembra/local-model-gateway"
UNIT_DIR="$CONFIG_HOME/systemd/user"
PAGE="https://alembra.org/local-model-gateway/"

say() { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

has_user_systemd() {
  command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1
}

uninstall() {
  if has_user_systemd; then
    systemctl --user disable --now "$SERVICE" >/dev/null 2>&1 || true
    rm -f "$UNIT_DIR/$SERVICE"
    systemctl --user daemon-reload || true
  fi
  rm -rf "$DEST"
  say "The Local Model Gateway is removed."
}

service="yes"
for arg in "$@"; do
  case "$arg" in
    --uninstall) uninstall; exit 0 ;;
    --no-service) service="no" ;;
    *) fail "unknown option: $arg" ;;
  esac
done

case "$(uname -s)" in
  Linux) ;;
  *) fail "this installer is for Linux; macOS and Windows are not available yet. See $PAGE" ;;
esac
case "$(uname -m)" in
  x86_64 | amd64) target="linux-x64" ;;
  *) fail "$(uname -m) is not supported yet; the Local Model Gateway is built for x86_64. See $PAGE" ;;
esac
command -v curl >/dev/null 2>&1 || fail "curl is needed"
command -v tar >/dev/null 2>&1 || fail "tar is needed"

archive="$NAME-$target.tar.gz"
url="${ALEMBRA_LMG_DOWNLOAD_URL:-https://github.com/$REPO/releases/latest/download/$archive}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT INT TERM

say "Downloading the Local Model Gateway..."
curl -fsSL "$url" -o "$tmp/$archive" || fail "could not download $url"
curl -fsSL "$url.sha256" -o "$tmp/$archive.sha256" || fail "could not download the checksum $url.sha256"

expected="$(cut -d ' ' -f 1 "$tmp/$archive.sha256")"
if command -v sha256sum >/dev/null 2>&1; then
  actual="$(sha256sum "$tmp/$archive" | cut -d ' ' -f 1)"
else
  actual="$(shasum -a 256 "$tmp/$archive" | cut -d ' ' -f 1)"
fi
[ -n "$expected" ] && [ "$expected" = "$actual" ] || fail "the download does not match its checksum; nothing was changed"

mkdir -p "$tmp/unpacked"
tar -xzf "$tmp/$archive" -C "$tmp/unpacked"
program="$tmp/unpacked/$NAME/$NAME"
[ -x "$program" ] || fail "the archive has no $NAME program"
version="$("$program" --version)" || fail "the downloaded program does not run on this computer"

# Replace the old copy only now, with the service stopped.
if has_user_systemd; then
  systemctl --user stop "$SERVICE" >/dev/null 2>&1 || true
fi
mkdir -p "$(dirname "$DEST")"
rm -rf "$DEST.old"
[ -d "$DEST" ] && mv "$DEST" "$DEST.old"
mv "$tmp/unpacked/$NAME" "$DEST"
rm -rf "$DEST.old"
say "Installed version $version in $DEST"

if [ "$service" = "no" ]; then
  say "Start it with: $DEST/$NAME --port $PORT"
  exit 0
fi
if ! has_user_systemd; then
  say "No systemd user session here, so it does not start by itself."
  say "Start it with: $DEST/$NAME --port $PORT"
  exit 0
fi

mkdir -p "$UNIT_DIR"
cat > "$UNIT_DIR/$SERVICE" <<EOF
[Unit]
Description=Alembra Local Model Gateway
Documentation=$PAGE
After=network.target

[Service]
ExecStart="$DEST/$NAME" --port $PORT
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable "$SERVICE" >/dev/null 2>&1
systemctl --user restart "$SERVICE"

i=0
while [ "$i" -lt 30 ]; do
  if curl -fsS "http://127.0.0.1:$PORT/api/v1/device" >/dev/null 2>&1; then
    say "The Local Model Gateway is running at http://127.0.0.1:$PORT and starts when you log in."
    say "In Alembra, open the Local Device Doctor and choose Re-check."
    exit 0
  fi
  i=$((i + 1))
  sleep 1
done
say "It is installed but did not answer at http://127.0.0.1:$PORT. See: journalctl --user -u $SERVICE"
exit 1
