#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/afm-server"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "AFM server must run natively on macOS, not in Linux Docker." >&2
  exit 1
fi

if [[ ! -f "$ROOT/.env" ]]; then
  echo "Missing $ROOT/.env. Copy .env.example and configure AFM_API_KEY." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source "$ROOT/.env"
set +a

: "${AFM_API_KEY:?Set AFM_API_KEY in .env}"
export AFM_HOST="${AFM_HOST:-0.0.0.0}"
export AFM_PORT="${AFM_PORT:-8090}"

swift build -c release
exec swift run -c release
