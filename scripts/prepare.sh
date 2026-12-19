#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

UPSTREAM_REPO="${LLAMABOX_REPO:-https://github.com/rajatasusual/llamabox.git}"
UPSTREAM_REF="${LLAMABOX_REF:-master}"

git clone --depth 1 --branch "$UPSTREAM_REF" "$UPSTREAM_REPO" "$TMP_DIR/llamabox"

mkdir -p "$ROOT/scripts"
find "$ROOT/scripts" -maxdepth 1 -type f -delete
cp "$TMP_DIR/llamabox"/scripts/*.py "$ROOT/scripts/"

# The custom pipeline must be committed in the upstream llamabox repository.
if [[ -f "$TMP_DIR/llamabox/information_extractor/pipeline.py" ]]; then
  mkdir -p "$ROOT/integration/information_extractor"
  cp "$TMP_DIR/llamabox/information_extractor/"*.py "$ROOT/integration/information_extractor/"
else
  echo "ERROR: information_extractor/pipeline.py was not found in the selected llamabox revision." >&2
  echo "Commit the pipeline integration to llamabox, then rerun prepare.sh." >&2
  exit 1
fi

printf '%s\\n' "$UPSTREAM_REF" > "$ROOT/.llamabox-upstream-ref"
echo "Application scripts and pipeline integration staged."
