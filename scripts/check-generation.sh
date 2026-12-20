#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

BACKEND="${GENERATION_BACKEND:-afm}"
BASE_URL="${GENERATION_URL:-http://127.0.0.1:8090}"

case "$BACKEND" in
  afm)
    INFO="$(curl --fail --silent --show-error "$BASE_URL/model/info")"
    printf '%s\n' "$INFO"
    python3 -c '
import json, sys
d = json.loads(sys.argv[1])
if not d.get("available"):
    raise SystemExit("AFM model is not available")
if d.get("variant") != "AFM 3 Core Advanced":
    raise SystemExit("Unexpected AFM variant: " + str(d.get("variant")))
print("AFM 3 Core Advanced is available.")
' "$INFO"
    ;;
  granite)
    curl --fail --silent --show-error "$BASE_URL/health"
    echo
    ;;
  *)
    echo "Unsupported GENERATION_BACKEND: $BACKEND" >&2
    exit 1
    ;;
esac
