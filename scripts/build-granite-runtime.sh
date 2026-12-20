#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This script builds the Metal-enabled Granite runtime on macOS." >&2
  echo "For Linux/CPU inference, build a separate non-Metal llama.cpp runtime." >&2
  exit 1
fi

ARCH="$(uname -m)"
if [[ "$ARCH" != "arm64" ]]; then
  echo "This Metal build is intended for Apple Silicon (arm64); detected: $ARCH" >&2
  exit 1
fi

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

REF="${LLAMA_CPP_REF:-b5046}"
JOBS="${BUILD_JOBS:-$(sysctl -n hw.ncpu)}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Cloning llama.cpp at ${REF}..."
git clone --quiet https://github.com/ggml-org/llama.cpp.git "$TMP/llama.cpp"
git -C "$TMP/llama.cpp" checkout --quiet "$REF"
git -C "$TMP/llama.cpp" submodule update --init --recursive

cmake -S "$TMP/llama.cpp" -B "$TMP/llama.cpp/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DGGML_METAL=ON \
  -DLLAMA_BUILD_SERVER=ON \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_EXAMPLES=ON

cmake --build "$TMP/llama.cpp/build" --config Release \
  --target llama-server -j "$JOBS"

mkdir -p "$ROOT/.build/llama.cpp"
rm -rf "$ROOT/.build/llama.cpp/bin"
cp -R "$TMP/llama.cpp/build/bin" "$ROOT/.build/llama.cpp/bin"

echo
echo "Granite llama.cpp Metal runtime built:"
echo "$ROOT/.build/llama.cpp/bin/llama-server"
