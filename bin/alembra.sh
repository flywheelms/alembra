#!/usr/bin/env bash
# Start the Alembra client from source and return to the console.
#
#   alembra.sh          Start the Ubuntu desktop version (default)
#   alembra.sh -web     Start the web version in Chrome
#   alembra.sh -stop    Stop the app, the local web server and the Local Model
#                       Gateway this script started
#   alembra.sh <other>  Show help
#
# Works from any directory, including through a symlink on your PATH.

set -euo pipefail

usage() {
  cat <<'EOF'
Usage: alembra.sh [-web | -build-web | -stop]

Build the Alembra client (Flutter) from source, start it, and return to the
console. Build errors are shown; the running app logs to a file.

The desktop version bundles the Local Model Gateway that gateway/dist holds.
When the Gateway's source is newer than that copy, or there is none, it is
packaged again first (gateway/packaging/build.py), so the app never bundles
a Local Model Gateway older than itself.

  (no argument)   Start the Ubuntu desktop version
  -web            Start the web version in Chrome (served from localhost).
                  Refreshing the tab always loads the latest app: the server
                  rebuilds it first when its source has changed. Unless a
                  Local Model Gateway already answers on port 4001 (the
                  desktop app's, or an installed one), it starts the one
                  gateway/dist holds, packaged again first if stale, as the
                  desktop app would.
  -build-web      Build the web version only (the web server uses this)
  -stop           Stop the app, the local web server and the Local Model
                  Gateway that -web started
  -h, --help      Show this help

Environment:
  ALEMBRA_WEB_PORT    Port for the web version (default 8484)
  ALEMBRA_LMG_PORT    Port for the Local Model Gateway -web starts (default
                      4001, the app's default Local Model Gateway URL)
  CHROME_EXECUTABLE   Browser to open (default: google-chrome or chromium)
  ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID, ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET,
  ALEMBRA_GOOGLE_WEB_CLIENT_ID
                      Alembra's Google OAuth clients. With them the app asks
                      you to sign in with Google; without them it opens with
                      no account. The web client must allow the web port.

For hot reload while developing, run "flutter run" in the app/ directory instead.

Requires Flutter on your PATH. The desktop version also needs:
  sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev
and, to package the Local Model Gateway, its environment:
  cd gateway && python3 -m venv .venv && .venv/bin/pip install -e '.[dev,package]'
EOF
}

# Resolve the repository root from this script's real location.
script_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
app_dir="$(cd "$script_dir/../app" && pwd)"
gateway_dir="$(cd "$script_dir/../gateway" && pwd)"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/alembra"
web_port="${ALEMBRA_WEB_PORT:-8484}"
gateway_port="${ALEMBRA_LMG_PORT:-4001}"

if [[ $# -gt 1 ]]; then
  echo "alembra.sh: expected at most one argument" >&2
  echo >&2
  usage >&2
  exit 2
fi

case "${1:-}" in
  "") mode="desktop" ;;
  -web) mode="web" ;;
  -build-web) mode="build-web" ;;
  -stop) mode="stop" ;;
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

mkdir -p "$state_dir"

# Runs a command in its own session, detached from this terminal, logging to $1.
# Prints the new process id.
start_detached() {
  local log="$1"
  shift
  setsid nohup "$@" >"$log" 2>&1 </dev/null &
  echo $!
}

# True if the process id stored in pid file $1 is still running.
running() {
  [[ -f "$1" ]] && kill -0 "$(cat "$1")" 2>/dev/null
}

stop_pid_file() {
  local pid_file="$1" name="$2"
  if running "$pid_file"; then
    kill "$(cat "$pid_file")" && echo "Stopped $name (PID $(cat "$pid_file"))."
  fi
  rm -f "$pid_file"
}

if [[ "$mode" == "stop" ]]; then
  stop_pid_file "$state_dir/desktop.pid" "the desktop app"
  stop_pid_file "$state_dir/web.pid" "the web server"
  stop_pid_file "$state_dir/gateway.pid" "the Local Model Gateway"
  exit 0
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "alembra.sh: flutter not found on PATH. Install Flutter 3.44.8 (stable): https://docs.flutter.dev/get-started" >&2
  exit 1
fi

# Packages the Local Model Gateway again when its source (the package, the
# packaging scripts or pyproject.toml) is newer than gateway/dist's copy, or
# there is none. The desktop build bundles that copy as it is.
package_gateway_if_stale() {
  local packaged="$gateway_dir/dist/alembra-local-model-gateway/alembra-local-model-gateway"
  local why=""
  if [[ ! -x "$packaged" ]]; then
    why="none is packaged yet"
  elif [[ -n "$(find "$gateway_dir/alembra_gateway" "$gateway_dir/packaging" "$gateway_dir/pyproject.toml" \
    -newer "$packaged" -type f -not -path '*/__pycache__/*' -not -name '_build.py' -print -quit)" ]]; then
    why="its source has changed since it was packaged"
  fi
  [[ -z "$why" ]] && return 0

  local python="$gateway_dir/.venv/bin/python"
  if [[ ! -x "$python" ]] || ! "$python" -c 'import PyInstaller' 2>/dev/null; then
    echo "alembra.sh: the Local Model Gateway needs packaging ($why), but gateway/.venv has no PyInstaller." >&2
    echo "  Set it up with: cd $gateway_dir && python3 -m venv .venv && .venv/bin/pip install -e '.[dev,package]'" >&2
    echo "  Building without packaging it: the app bundles what gateway/dist holds, if anything." >&2
    return 0
  fi
  echo "Packaging the Local Model Gateway ($why)…"
  local log="$state_dir/package-local-model-gateway.log"
  if ! (cd "$gateway_dir" && "$python" packaging/build.py) >"$log" 2>&1; then
    echo "alembra.sh: packaging the Local Model Gateway failed. Log: $log" >&2
    tail -n 20 "$log" >&2
    exit 1
  fi
  tail -n 1 "$log"
}

# True if a Local Model Gateway answers on $gateway_port.
gateway_answers() {
  curl -fsS -m 2 "http://127.0.0.1:$gateway_port/api/v1/device" 2>/dev/null | grep -q '"deviceId"'
}

# The web app cannot start programs, so -web starts the Local Model Gateway
# gateway/dist holds, as the desktop app starts its bundled copy. One this
# script started before is started afresh, so it is never older than its
# source; one started otherwise (the desktop app's, or an installed user
# service) is left alone and used.
start_gateway_for_web() {
  local pid_file="$state_dir/gateway.pid"
  if running "$pid_file"; then
    stop_pid_file "$pid_file" "the Local Model Gateway, to start it afresh"
    for _ in 1 2 3 4 5 6 7 8 9 10; do gateway_answers || break; sleep 0.5; done
  fi
  if gateway_answers; then
    echo "A Local Model Gateway already answers on port $gateway_port; the web app uses it."
    return 0
  fi
  package_gateway_if_stale
  local packaged="$gateway_dir/dist/alembra-local-model-gateway/alembra-local-model-gateway"
  if [[ ! -x "$packaged" ]]; then
    echo "alembra.sh: no Local Model Gateway is packaged, so On Device models are unavailable in the web app." >&2
    return 0
  fi
  local log="$state_dir/local-model-gateway.log"
  local pid
  pid="$(start_detached "$log" "$packaged" --port "$gateway_port")"
  echo "$pid" >"$pid_file"
  for _ in $(seq 1 60); do
    if gateway_answers; then
      echo "Local Model Gateway started on http://127.0.0.1:$gateway_port (PID $pid). Log: $log"
      return 0
    fi
    if ! kill -0 "$pid" 2>/dev/null; then break; fi
    sleep 0.5
  done
  echo "alembra.sh: the Local Model Gateway did not start (is port $gateway_port in use? Set ALEMBRA_LMG_PORT). Log: $log" >&2
  tail -n 5 "$log" >&2
  stop_pid_file "$pid_file" "the Local Model Gateway"
}

cd "$app_dir"

# Google sign-in, when Alembra's OAuth clients are in the environment.
google=()
for name in ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET ALEMBRA_GOOGLE_WEB_CLIENT_ID; do
  if [[ -n "${!name:-}" ]]; then google+=("--dart-define=$name=${!name}"); fi
done

if [[ "$mode" == "desktop" ]]; then
  package_gateway_if_stale
  echo "Building the Alembra desktop app…"
  flutter build linux --debug "${google[@]}"
  bundle="$(find "$app_dir/build/linux" -path '*/debug/bundle/alembra' -type f | head -n 1)"
  if [[ -z "$bundle" ]]; then
    echo "alembra.sh: build finished but the app binary was not found under build/linux" >&2
    exit 1
  fi
  log="$state_dir/desktop.log"
  pid="$(start_detached "$log" "$bundle")"
  echo "$pid" >"$state_dir/desktop.pid"
  sleep 1
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "alembra.sh: the app exited right away. Log: $log" >&2
    tail -n 20 "$log" >&2
    exit 1
  fi
  echo "Alembra desktop started (PID $pid). Log: $log"
  exit 0
fi

# Builds the web app. Flutter can reuse a cached web build whose plugin list is
# out of date, which once left Google sign-in unregistered, so its web build
# folders (the ones with a web plugin list) are removed first and each build
# starts from the source; the desktop build's cache is kept.
build_web() {
  if [[ -d "$app_dir/.dart_tool/flutter_build" ]]; then
    find "$app_dir/.dart_tool/flutter_build" -mindepth 2 -maxdepth 2 -name web_plugin_registrant.dart -print0 |
      while IFS= read -r -d '' registrant; do rm -rf "$(dirname "$registrant")"; done
  fi
  echo "Building the Alembra web app…"
  flutter build web --wasm "${google[@]}"
}

# Used by the web server (bin/serve-web.py) when the source has changed.
if [[ "$mode" == "build-web" ]]; then
  build_web
  exit 0
fi

# Web: build, serve on localhost, and open it in Chrome. The server rebuilds
# the app when its source changes and stops the browser caching it, so
# refreshing the tab always loads the latest app. It is started afresh each
# time, so it never runs an older copy of serve-web.py.
build_web
start_gateway_for_web
url="http://localhost:$web_port/"
pid_file="$state_dir/web.pid"
if running "$pid_file"; then
  stop_pid_file "$pid_file" "the running web server, to start it afresh"
  sleep 1
fi
log="$state_dir/web.log"
pid="$(start_detached "$log" python3 "$script_dir/serve-web.py" "$web_port" "$app_dir" "$script_dir/alembra.sh" -build-web)"
echo "$pid" >"$pid_file"
sleep 1
if ! kill -0 "$pid" 2>/dev/null; then
  rm -f "$pid_file"
  echo "alembra.sh: the web server did not start (is port $web_port in use? Set ALEMBRA_WEB_PORT). Log: $log" >&2
  tail -n 5 "$log" >&2
  exit 1
fi
echo "Serving the web app on $url (PID $pid). Refreshing the tab loads the latest app, rebuilding it first when the source has changed. Log: $log"

browser="${CHROME_EXECUTABLE:-}"
if [[ -z "$browser" ]]; then
  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then
      browser="$candidate"
      break
    fi
  done
fi
if [[ -n "$browser" ]]; then
  start_detached /dev/null "$browser" --new-window "$url" >/dev/null
elif command -v xdg-open >/dev/null 2>&1; then
  start_detached /dev/null xdg-open "$url" >/dev/null
else
  echo "Open $url in Chrome."
fi
echo "Alembra web started. Stop the web server and the Local Model Gateway with: alembra.sh -stop"
