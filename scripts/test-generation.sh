#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "Missing .env." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

: "${LLAMA_API_KEY:?Set LLAMA_API_KEY in .env}"
URL="${GENERATION_URL:-http://127.0.0.1:8090}"

curl --fail --silent --show-error \
  -H "Authorization: Bearer ${LLAMA_API_KEY}" \
  -H "Content-Type: application/json" \
  -d '{"prompt":"Reply with exactly: Llamabox generation integration OK","n_predict":64,"temperature":0.0}' \
  "${URL}/completion"
echo
