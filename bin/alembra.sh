#!/usr/bin/env bash
# Run the Alembra client from source.
#
#   alembra.sh          Run the Ubuntu desktop version (default)
#   alembra.sh -web     Run the web version in Chrome
#   alembra.sh <other>  Show help
#
# Works from any directory, including through a symlink on your PATH.

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: alembra.sh [-web]

Run the Alembra client (Flutter) from source.

  (no argument)   Run the Ubuntu desktop version
  -web            Run the web version in Chrome
  -h, --help      Show this help

While the app runs, press r to hot reload, R to restart, or q to quit.

Requires Flutter on your PATH. The desktop version also needs:
  sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev
EOF
}

# Resolve the repository root from this script's real location.
script_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
app_dir="$(cd "$script_dir/../app" && pwd)"

case "${1:-}" in
  "")
    device="linux"
    ;;
  -web)
    device="chrome"
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "alembra.sh: unknown argument: $1" >&2
    echo >&2
    usage >&2
    exit 2
    ;;
esac

if [[ $# -gt 1 ]]; then
  echo "alembra.sh: expected at most one argument" >&2
  echo >&2
  usage >&2
  exit 2
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "alembra.sh: flutter not found on PATH. Install Flutter 3.44.8 (stable): https://docs.flutter.dev/get-started" >&2
  exit 1
fi

cd "$app_dir"
exec flutter run -d "$device"
