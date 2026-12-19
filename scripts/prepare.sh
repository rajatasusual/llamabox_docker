#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$ROOT/vendor"
RUNTIME_SCRIPTS="$ROOT/scripts"

mkdir -p "$VENDOR" "$RUNTIME_SCRIPTS"

LLAMABOX_REF="${LLAMABOX_REF:-master}"
INFORMATION_EXTRACTOR_REF="${INFORMATION_EXTRACTOR_REF:-master}"

clone_or_update() {
  local repo_dir="$1"
  local repo_url="$2"
  local ref="$3"

  if [[ ! -d "$repo_dir/.git" ]]; then
    GIT_LFS_SKIP_SMUDGE=1 git clone "$repo_url" "$repo_dir"
  fi

  git -C "$repo_dir" fetch --depth 1 origin "$ref"
  git -C "$repo_dir" checkout --detach FETCH_HEAD
}

clone_or_update \
  "$VENDOR/llamabox" \
  "https://github.com/rajatasusual/llamabox.git" \
  "$LLAMABOX_REF"

clone_or_update \
  "$VENDOR/information_extractor" \
  "https://github.com/rajatasusual/information_extractor.git" \
  "$INFORMATION_EXTRACTOR_REF"

# Seed the local runtime scripts only when absent. Existing local changes to
# helper.py/http-server.py/worker.py are preserved and remain git-ignored.
shopt -s nullglob
for source in "$VENDOR/llamabox"/scripts/*.py; do
  target="$RUNTIME_SCRIPTS/$(basename "$source")"
  if [[ ! -e "$target" ]]; then
    cp "$source" "$target"
    echo "Seeded $target"
  fi
done
shopt -u nullglob

test -f "$VENDOR/information_extractor/information_extractor/pipeline.py"
test -f "$VENDOR/information_extractor/information_extractor/iecode/spanbert.py"
test -f "$VENDOR/information_extractor/information_extractor/iecode/rel_extractor.py"
test -f "$RUNTIME_SCRIPTS/http-server.py"
test -f "$RUNTIME_SCRIPTS/helper.py"
test -f "$RUNTIME_SCRIPTS/worker.py"

printf '%s\n' "$(git -C "$VENDOR/llamabox" rev-parse HEAD)" > "$ROOT/.llamabox-commit"
printf '%s\n' "$(git -C "$VENDOR/information_extractor" rev-parse HEAD)" > "$ROOT/.information-extractor-commit"

echo "Deployment source prepared."
echo "Llamabox commit: $(cat "$ROOT/.llamabox-commit")"
echo "information_extractor commit: $(cat "$ROOT/.information-extractor-commit")"
