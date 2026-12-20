#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

LLAMABOX_REPO="${LLAMABOX_REPO:-https://github.com/rajatasusual/llamabox.git}"
LLAMABOX_REF="${LLAMABOX_REF:-master}"
EXTRACTOR_REPO="${EXTRACTOR_REPO:-https://github.com/rajatasusual/information_extractor.git}"
EXTRACTOR_REF="${INFORMATION_EXTRACTOR_REF:-master}"

TMP="$(mktemp -d)"
cleanup() {
  rm -rf "$TMP"
}
trap cleanup EXIT INT TERM

echo "Fetching Llamabox source at ${LLAMABOX_REF}..."
git clone --depth 1 --single-branch --branch "$LLAMABOX_REF" \
  "$LLAMABOX_REPO" "$TMP/llamabox"

if [[ ! -d "$TMP/llamabox/scripts" ]]; then
  echo "Upstream Llamabox checkout has no scripts directory." >&2
  exit 1
fi

mkdir -p "$ROOT/scripts"
find "$ROOT/scripts" -maxdepth 1 -type f -name '*.py' -delete
cp "$TMP"/llamabox/scripts/*.py "$ROOT/scripts/"

if [[ ! -f "$ROOT/scripts/helper.py" ]]; then
  echo "Expected scripts/helper.py was not staged." >&2
  exit 1
fi

if ! grep -q 'LLAMA_API_KEY' "$ROOT/scripts/helper.py"; then
  echo "The selected upstream helper.py does not support LLAMA_API_KEY bearer authentication." >&2
  echo "Use an upstream revision containing the AFM/Granite authentication changes." >&2
  exit 1
fi

echo "Fetching information_extractor at ${EXTRACTOR_REF}..."
echo "Git LFS smudge is disabled: large model binaries are downloaded separately."
GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 --single-branch --branch "$EXTRACTOR_REF" \
  "$EXTRACTOR_REPO" "$TMP/information_extractor"

rm -rf "$ROOT/vendor/information_extractor"
mkdir -p "$ROOT/vendor"
cp -R "$TMP/information_extractor" "$ROOT/vendor/information_extractor"

# The extractor repository tracks SpanBERT weights with Git LFS (hundreds of MB).
# The project downloads the runtime weights separately into models/spanbert.
# Remove the LFS pointer from the vendored source tree to avoid treating it as a model.
rm -f "$ROOT/vendor/information_extractor/assets/pretrained_spanbert/pytorch_model.bin"

echo
echo "Preparation complete."
echo "Llamabox scripts staged in ./scripts/"
echo "information_extractor source staged in ./vendor/information_extractor/"
echo "SpanBERT weights must be downloaded separately by scripts/download-models.sh."
echo "Temporary Git checkouts have been removed."
