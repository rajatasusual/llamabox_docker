#!/usr/bin/env bash
set -euo pipefail
LABEL="com.rajatasusual.afm-server"
PORT="${AFM_PORT:-8090}"
if [[ -f "$(cd "$(dirname "$0")/.." && pwd)/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$(cd "$(dirname "$0")/.." && pwd)/.env"
  set +a
  PORT="${AFM_PORT:-${GENERATION_PORT:-8090}}"
fi
echo "launchd status:"
launchctl print "gui/$(id -u)/$LABEL" 2>&1 | head -35 || true
echo
echo "AFM health:"
curl --silent --show-error --fail "http://127.0.0.1:$PORT/health"
echo
echo "Model info:"
curl --silent --show-error --fail "http://127.0.0.1:$PORT/model/info"
echo
