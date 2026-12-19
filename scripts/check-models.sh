#!/usr/bin/env bash
set -euo pipefail

required=(
  "models/Gemma3-1b.gguf"
  "models/nomic-embed-text-v1.5.gguf"
  "models/bge-reranker-v2-m3-Q2_K.gguf"
  "models/spanbert/pytorch_model.bin"
  "models/spanbert/config.json"
)

missing=0
for file in "${required[@]}"; do
  if [[ ! -s "$file" ]]; then
    echo "Missing or empty: $file"
    missing=1
  fi
done

if (( missing )); then
  echo "Add the three GGUF files to models/ and run scripts/download-spanbert-models.sh."
  exit 1
fi

echo "All required model files are present."
