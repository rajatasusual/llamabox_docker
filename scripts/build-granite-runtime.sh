#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "Repository root: $ROOT"

# Require Apple Silicon macOS.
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

# Load environment configuration.
if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

REF="${LLAMA_CPP_REF:-b9850}"
JOBS="${BUILD_JOBS:-$(sysctl -n hw.ncpu)}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

SOURCE="$TMP/llama.cpp"
BUILD="$SOURCE/build"
RUNTIME="$ROOT/.build/llama.cpp"

echo
echo "Building llama.cpp"
echo "Reference: $REF"
echo "Build jobs: $JOBS"
echo

# Clone the requested llama.cpp reference.
git clone --quiet https://github.com/ggml-org/llama.cpp.git "$SOURCE"
git -C "$SOURCE" checkout --quiet "$REF"
git -C "$SOURCE" submodule update --init --recursive

# Configure the Metal-enabled build.
cmake -S "$SOURCE" -B "$BUILD" \
  -DCMAKE_BUILD_TYPE=Release \
  -DGGML_METAL=ON \
  -DLLAMA_BUILD_SERVER=ON \
  -DLLAMA_BUILD_TESTS=OFF \
  -DLLAMA_BUILD_EXAMPLES=ON

# Compile llama-server.
cmake --build "$BUILD" --config Release \
  --target llama-server -j "$JOBS"

SERVER="$BUILD/bin/llama-server"

if [[ ! -x "$SERVER" ]]; then
  echo "ERROR: llama-server was not produced by the build." >&2
  exit 1
fi

# Prepare the runtime directory.
rm -rf "$RUNTIME"
mkdir -p "$RUNTIME/bin" "$RUNTIME/lib"

# Copy the server executable.
cp -p "$SERVER" "$RUNTIME/bin/llama-server"

# Collect shared libraries, dereferencing symlinks.
find "$BUILD" \
  -name '*.dylib' \
  -exec cp -pL {} "$RUNTIME/lib/" \;

# Verify the required server implementation library.
if [[ ! -f "$RUNTIME/lib/libllama-server-impl.dylib" ]]; then
  echo "ERROR: libllama-server-impl.dylib was not packaged." >&2
  echo "Matching libraries in the build directory:"
  find "$BUILD" -name '*llama-server-impl*' -ls
  exit 1
fi

# Add the runtime library search path to the executable.
if ! otool -l "$RUNTIME/bin/llama-server" |
  grep -Fq '@executable_path/../lib'; then
  install_name_tool \
    -add_rpath "@executable_path/../lib" \
    "$RUNTIME/bin/llama-server"
fi

# Add the runtime library search path to packaged shared libraries.
for lib in "$RUNTIME"/lib/*.dylib; do
  [[ -f "$lib" ]] || continue

  if ! otool -l "$lib" | grep -Fq '@loader_path'; then
    install_name_tool \
      -add_rpath "@loader_path" \
      "$lib"
  fi
done

# Display packaged runtime contents.
echo
echo "=========================================="
echo "Granite runtime packaged"
echo "=========================================="

echo
echo "Executable:"
ls -lh "$RUNTIME/bin/llama-server"

echo
echo "Shared libraries:"
ls -lh "$RUNTIME/lib/"

echo
echo "Executable runtime paths:"
otool -l "$RUNTIME/bin/llama-server" |
  grep -A3 LC_RPATH

echo
echo "Executable dependencies:"
otool -L "$RUNTIME/bin/llama-server"

echo
echo "Testing packaged executable:"
"$RUNTIME/bin/llama-server" --version

echo
echo "Granite llama.cpp Metal runtime built successfully."
echo "Executable: $RUNTIME/bin/llama-server"
echo "Libraries:  $RUNTIME/lib/"