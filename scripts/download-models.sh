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
MODELS_DIR="${MODELS_DIR:-$ROOT/models}"
SPANBERT_DIR="${SPANBERT_MODEL_DIR:-$MODELS_DIR/spanbert}"
GRANITE_MODEL_FILE="${GRANITE_MODEL_FILE:-granite-4.2-3b-Q6_K.gguf}"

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

# Generation model is downloaded only when Granite is selected.
if [[ "$BACKEND" == "granite" ]]; then
  download \
    "https://huggingface.co/ibm-granite/granite-4.2-3b-GGUF/resolve/main/${GRANITE_MODEL_FILE}" \
    "$MODELS_DIR/$GRANITE_MODEL_FILE"
elif [[ "$BACKEND" == "afm" ]]; then
  echo "AFM selected: skipping Granite model download."
else
  echo "Unsupported GENERATION_BACKEND: $BACKEND (expected afm or granite)" >&2
  exit 1
fi

# These models are shared by both generation backends.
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
echo "Required model files are present for backend: $BACKEND"
