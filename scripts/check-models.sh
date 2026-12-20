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

required=(
  "models/nomic-embed-text-v1.5.gguf"
  "models/bge-reranker-v2-m3-Q2_K.gguf"
  "models/spanbert/pytorch_model.bin"
  "models/spanbert/config.json"
)

if [[ "$BACKEND" == "granite" ]]; then
  required+=("models/${GRANITE_MODEL_FILE:-granite-4.2-3b-Q6_K.gguf}")
elif [[ "$BACKEND" != "afm" ]]; then
  echo "Unsupported GENERATION_BACKEND: $BACKEND" >&2
  exit 1
fi

failed=0
for file in "${required[@]}"; do
  if [[ -s "$file" ]]; then
    printf 'OK      %s\n' "$file"
  else
    printf 'MISSING %s\n' "$file"
    failed=1
  fi
done

if [[ "$failed" -ne 0 ]]; then
  echo "One or more required model files are missing." >&2
  exit 1
fi

echo "Model file checks passed for backend: $BACKEND"
