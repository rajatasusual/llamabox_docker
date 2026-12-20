#!/usr/bin/env bash
set -euo pipefail

URL="${AFM_URL:-http://127.0.0.1:8090}"
INFO="$(curl --fail --silent --show-error "$URL/model/info")"
printf '%s\n' "$INFO"

python3 -c '
import json, sys
data = json.loads(sys.argv[1])
if not data.get("available"):
    raise SystemExit("AFM is not available")
if data.get("variant") != "AFM 3 Core Advanced":
    raise SystemExit("Wrong model variant: " + str(data.get("variant")))
print("AFM 3 Core Advanced is available.")
' "$INFO"
