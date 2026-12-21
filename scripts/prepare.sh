#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

required=(
  "scripts/helper.py"
  "scripts/http-server.py"
  "scripts/worker.py"
)

for file in "${required[@]}"; do
  if [[ ! -s "$file" ]]; then
    echo "Required application source is missing: $file" >&2
    exit 1
  fi
done

if ! grep -q 'LLAMA_API_KEY' scripts/helper.py; then
  echo "scripts/helper.py must support bearer authentication for AFM/Granite." >&2
  exit 1
fi

echo "Local application sources are ready; no upstream checkout is required."
