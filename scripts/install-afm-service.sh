#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"
SERVICE_LABEL="com.rajatasusual.afm-server"
PLIST_DIR="$HOME/Library/LaunchAgents"
PLIST="$PLIST_DIR/$SERVICE_LABEL.plist"
LOG_DIR="$HOME/Library/Logs/Llamabox"
UID_NOW="$(id -u)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "AFM service installation requires macOS." >&2; exit 1
fi
if [[ "$(uname -m)" != "arm64" ]]; then
  echo "This AFM deployment expects Apple Silicon (arm64)." >&2; exit 1
fi
if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing $ENV_FILE. Copy .env.example to .env and configure it." >&2; exit 1
fi
command -v swift >/dev/null || { echo "Swift toolchain not found." >&2; exit 1; }

# Read only the variables needed by the AFM process. .env must contain simple
# KEY=value entries; quote-free values are recommended for these settings.
set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

: "${AFM_API_KEY:?Set AFM_API_KEY in .env}"
AFM_HOST="${AFM_HOST:-${GENERATION_HOST:-0.0.0.0}}"
AFM_PORT="${AFM_PORT:-${GENERATION_PORT:-8090}}"

case "$AFM_PORT" in
  ''|*[!0-9]*) echo "AFM_PORT must be a numeric TCP port." >&2; exit 1 ;;
esac
if (( AFM_PORT < 1 || AFM_PORT > 65535 )); then
  echo "AFM_PORT must be between 1 and 65535." >&2; exit 1
fi

echo "Building AFM server (release)..."
(
  cd "$ROOT/afm-server"
  swift build -c release
)
BIN="$ROOT/afm-server/.build/release/AFMServer"
[[ -x "$BIN" ]] || { echo "Build did not produce $BIN" >&2; exit 1; }

mkdir -p "$PLIST_DIR" "$LOG_DIR"
chmod 700 "$LOG_DIR"

# Generate a launchd property list safely (proper XML escaping) and embed the
# required environment values. This avoids dependence on an interactive shell.
python3 - "$PLIST" "$BIN" "$ROOT" "$LOG_DIR" "$SERVICE_LABEL" "$AFM_HOST" "$AFM_PORT" "$AFM_API_KEY" <<'PY'
import plistlib, sys
plist_path, binary, repo, log_dir, label, host, port, key = sys.argv[1:]
data = {
    "Label": label,
    "ProgramArguments": [binary],
    "WorkingDirectory": repo + "/afm-server",
    "RunAtLoad": True,
    "KeepAlive": True,
    "ProcessType": "Background",
    "EnvironmentVariables": {
        "AFM_HOST": host,
        "AFM_PORT": port,
        "AFM_API_KEY": key,
    },
    "StandardOutPath": log_dir + "/afm-server.log",
    "StandardErrorPath": log_dir + "/afm-server-error.log",
}
with open(plist_path, "wb") as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_XML, sort_keys=True)
PY
chmod 600 "$PLIST"

# Reload idempotently in the current user's GUI/login domain.
launchctl bootout "gui/$UID_NOW/$SERVICE_LABEL" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$UID_NOW" "$PLIST"
launchctl kickstart -k "gui/$UID_NOW/$SERVICE_LABEL"

echo "Waiting for AFM health endpoint..."
for _ in $(seq 1 60); do
  if curl --silent --fail "http://127.0.0.1:$AFM_PORT/health" >/dev/null; then
    echo "AFM service is responding."
    curl --silent --show-error --fail "http://127.0.0.1:$AFM_PORT/model/info"
    echo
    echo "Installed: $PLIST"
    echo "Logs: $LOG_DIR"
    exit 0
  fi
  sleep 2
done

echo "AFM did not become healthy. Recent logs:" >&2
tail -80 "$LOG_DIR/afm-server-error.log" 2>/dev/null || true
exit 1
