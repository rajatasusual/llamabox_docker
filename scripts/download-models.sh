#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODELS_DIR="${MODELS_DIR:-$ROOT/models}"
SPANBERT_DIR="${SPANBERT_MODEL_DIR:-$MODELS_DIR/spanbert}"

mkdir -p "$MODELS_DIR" "$SPANBERT_DIR"

download() {
  local url="$1"
  local destination="$2"

  if [[ -s "$destination" ]]; then
    echo "Already present, skipping: $destination"
    return 0
  fi

  echo "Downloading $(basename "$destination")"
  curl --fail --location --show-error --retry 5 --retry-delay 3 \
    "$url" --output "$destination"

  if [[ ! -s "$destination" ]]; then
    echo "Download failed or produced an empty file: $destination" >&2
    rm -f "$destination"
    return 1
  fi
}

# These URLs currently use moving upstream refs. Pin model revisions and add
# SHA-256 verification before treating this as a reproducible release process.
download \
  "https://huggingface.co/ibm-granite/granite-4.2-3b-GGUF/resolve/main/granite-4.2-3b-Q6_K.gguf" \
  "$MODELS_DIR/granite-4.2-3b-Q6_K.gguf"

download \
  "https://huggingface.co/nomic-ai/nomic-embed-text-v1.5-GGUF/resolve/main/nomic-embed-text-v1.5.Q4_K_S.gguf" \
  "$MODELS_DIR/nomic-embed-text-v1.5.gguf"

download \
  "https://huggingface.co/gpustack/bge-reranker-v2-m3-GGUF/resolve/main/bge-reranker-v2-m3-Q2_K.gguf" \
  "$MODELS_DIR/bge-reranker-v2-m3-Q2_K.gguf"

download \
  "https://media.githubusercontent.com/media/rajatasusual/information_extractor/master/assets/pretrained_spanbert/pytorch_model.bin" \
  "$SPANBERT_DIR/pytorch_model.bin"

download \
  "https://raw.githubusercontent.com/rajatasusual/information_extractor/master/assets/pretrained_spanbert/config.json" \
  "$SPANBERT_DIR/config.json"

echo
echo "All required model files downloaded or already present."
echo "GGUF models: $MODELS_DIR"
echo "SpanBERT files: $SPANBERT_DIR"
