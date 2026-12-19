#!/usr/bin/env bash
set -euo pipefail

DEST="${SPANBERT_MODEL_DIR:-models/spanbert}"
mkdir -p "$DEST"

curl -fL --retry 5 --retry-delay 2 \
  "https://media.githubusercontent.com/media/rajatasusual/information_extractor/master/assets/pretrained_spanbert/pytorch_model.bin" \
  -o "$DEST/pytorch_model.bin"

curl -fL --retry 5 --retry-delay 2 \
  "https://raw.githubusercontent.com/rajatasusual/information_extractor/master/assets/pretrained_spanbert/config.json" \
  -o "$DEST/config.json"

test -s "$DEST/pytorch_model.bin"
test -s "$DEST/config.json"
echo "SpanBERT model files downloaded to $DEST."
