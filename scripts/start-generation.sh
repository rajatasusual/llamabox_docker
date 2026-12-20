#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [[ ! -f .env ]]; then
  echo "Missing .env. Copy .env.example to .env and configure it first." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

BACKEND="${GENERATION_BACKEND:-afm}"
HOST="${GENERATION_HOST:-0.0.0.0}"
PORT="${GENERATION_PORT:-8090}"

case "$BACKEND" in
  afm)
    if [[ "$(uname -s)" != "Darwin" ]]; then
      echo "AFM must run natively on macOS." >&2
      exit 1
    fi
    : "${AFM_API_KEY:?Set AFM_API_KEY in .env}"
    export AFM_HOST="${AFM_HOST:-$HOST}"
    export AFM_PORT="${AFM_PORT:-$PORT}"
    cd "$ROOT/afm-server"
    swift build -c release
    exec swift run -c release
    ;;

  granite)
    if [[ "$(uname -s)" != "Darwin" || "$(uname -m)" != "arm64" ]]; then
      echo "This Granite configuration expects Apple Silicon macOS and a Metal-enabled build." >&2
      exit 1
    fi
    : "${LLAMA_API_KEY:?Set LLAMA_API_KEY in .env}"
    MODEL="${GRANITE_MODEL_PATH:-./models/granite-4.2-3b-Q6_K.gguf}"
    MODEL="${MODEL/#.\//$ROOT/}"
    BIN="${LLAMA_SERVER_BIN:-$ROOT/.build/llama.cpp/bin/llama-server}"
    BIN="${BIN/#.\//$ROOT/}"

    [[ -s "$MODEL" ]] || {
      echo "Granite model not found: $MODEL. Run scripts/download-models.sh." >&2
      exit 1
    }
    [[ -x "$BIN" ]] || {
      echo "llama-server not found: $BIN. Run scripts/build-granite-runtime.sh." >&2
      exit 1
    }

    exec "$BIN" \
      --model "$MODEL" \
      --host "$HOST" \
      --port "$PORT" \
      --ctx-size "${GRANITE_CONTEXT_SIZE:-8192}" \
      --n-gpu-layers "${GRANITE_GPU_LAYERS:-99}" \
      --threads "${GRANITE_THREADS:-4}" \
      --api-key "$LLAMA_API_KEY"
    ;;

  *)
    echo "Unsupported GENERATION_BACKEND='$BACKEND'. Choose afm or granite." >&2
    exit 1
    ;;
esac
