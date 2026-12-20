#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a
# shellcheck disable=SC1091
source "$ROOT/.env"
set +a

curl --fail --silent --show-error \
  -H "Authorization: Bearer ${AFM_API_KEY:?Set AFM_API_KEY in .env}" \
  -H "Content-Type: application/json" \
  -d '{"prompt":"Reply with exactly: AFM integration OK","n_predict":64,"temperature":0.0}' \
  "${AFM_URL:-http://127.0.0.1:8090}/completion"
echo
