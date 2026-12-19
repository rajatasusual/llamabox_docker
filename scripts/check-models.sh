#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
required=(
  "$ROOT/models/granite-4.2-3b-Q6_K.gguf"
  "$ROOT/models/nomic-embed-text-v1.5.gguf"
  "$ROOT/models/bge-reranker-v2-m3-Q2_K.gguf"
  "$ROOT/models/spanbert/pytorch_model.bin"
  "$ROOT/models/spanbert/config.json"
)

missing=0
for file in "${required[@]}"; do
  if [[ ! -s "$file" ]]; then
    echo "Missing or empty: ${file#"$ROOT"/}"
    missing=1
  fi
done

if (( missing )); then
  echo "Run ./scripts/download-models.sh to download all required model files."
  exit 1
fi

echo "All required model files are present."
