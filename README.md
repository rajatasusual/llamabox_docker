# Llamabox Docker — AFM and Granite generation

Docker Compose deployment of [Llamabox](https://github.com/rajatasusual/llamabox), with a selectable native generation backend for Apple Silicon:

- **AFM** — Apple Foundation Models through the local Swift/Vapor adapter.
- **Granite** — IBM Granite 4.2 3B Q6_K through a native macOS `llama.cpp` server built with Metal.

Redis, Neo4j, embedding, reranking, API and worker services remain in Docker. The generation runtime runs on the macOS host so both options can use the same host endpoint and the Granite option can use Apple Metal.

## Architecture

| Component | Runtime | Purpose |
|---|---|---|
| API | Docker | Flask HTTP API |
| Worker | Docker | Redis Queue document processing |
| Redis Stack | Docker | Vector search and job queue |
| Neo4j | Docker | Entities and relationships |
| Embed | Docker / llama.cpp | Nomic embeddings |
| Rerank | Docker / llama.cpp | BGE reranking |
| Generation | Native macOS | AFM or Granite, selected in `.env` |

**Apple Metal note:** Docker Desktop runs Linux containers in a Linux VM. The `embed` and `rerank` containers use the Linux CPU build of llama.cpp. Granite generation is built and run natively on macOS with Metal enabled. AFM also runs natively on macOS.

## Requirements

- Apple Silicon Mac for the native AFM or Metal Granite configurations.
- macOS and Xcode Command Line Tools.
- Swift toolchain compatible with the `afm-server/Package.swift` deployment target.
- Docker Desktop with Docker Compose v2.
- Git, CMake, Ninja, a C/C++ toolchain and `curl`.
- Adequate disk space for the application, model files and Docker images.

Install the Apple build tools if required:

```bash
xcode-select --install
```

Install CMake and Ninja if they are not already available:

```bash
brew install cmake ninja
```

AFM availability is determined by the installed macOS/Foundation Models environment. The AFM adapter's `/model/info` endpoint is the authoritative runtime check.

## Select the generation backend

Copy the sample configuration:

```bash
cp .env.example .env
```

Set `GENERATION_BACKEND` in `.env`:

```dotenv
GENERATION_BACKEND=afm
```

or:

```dotenv
GENERATION_BACKEND=granite
```

Set strong values for `NEO4J_PASSWORD` and `LLAMA_API_KEY`. For AFM, set `AFM_API_KEY` to the same secret as `LLAMA_API_KEY`, because the native AFM adapter and the application authenticate using those respective variables.

Both backends listen on port `8090` by default. The Docker application calls:

```text
http://host.docker.internal:8090/completion
```

Do not start both generation backends on the same port simultaneously.

## Initial preparation

Make scripts executable:

```bash
chmod +x scripts/*.sh
```

Stage the upstream application scripts and information extractor:

```bash
./scripts/prepare.sh
```

The preparation script uses temporary Git checkouts and copies the required source files into the working tree. It does not maintain a nested upstream Git checkout, avoiding the dirty-submodule checkout issue. The selected upstream `helper.py` must support `LLAMA_API_KEY` bearer authentication.

Download the shared embedding/reranking and extraction assets, plus Granite only if Granite is selected:

```bash
./scripts/download-models.sh
```

The Granite model is downloaded from the specified IBM Granite GGUF repository:

`granite-4.2-3b-Q6_K.gguf`

AFM selection skips the Granite download.

## Build and start the generation backend

### Option A — AFM

Set:

```dotenv
GENERATION_BACKEND=afm
```

Start the native server in a terminal and leave it running:

```bash
./scripts/start-generation.sh
```

In a second terminal:

```bash
./scripts/check-generation.sh
./scripts/test-generation.sh
```

The AFM adapter must report `AFM 3 Core Advanced` as the available variant.

### Option B — Granite 4.2 3B Q6_K

Set:

```dotenv
GENERATION_BACKEND=granite
```

Build the native Metal-enabled llama.cpp server:

```bash
./scripts/build-granite-runtime.sh
```

Download the Granite GGUF and shared RAG models if not already present:

```bash
./scripts/download-models.sh
```

Start the native Granite server:

```bash
./scripts/start-generation.sh
```

In a second terminal:

```bash
./scripts/check-generation.sh
./scripts/test-generation.sh
```

The initial Granite context size is 8192 tokens. Adjust `GRANITE_CONTEXT_SIZE`, `GRANITE_GPU_LAYERS` and `GRANITE_THREADS` in `.env` after measuring memory use and latency on the target Mac.

## Build and start Docker services

Once the generation endpoint is running and its test succeeds:

```bash
docker compose config --quiet
docker compose build --no-cache
docker compose up -d
docker compose ps
```

The generation endpoint is external to Compose, so Compose does not start or select AFM/Granite itself. `GENERATION_BACKEND` and `LLAMA_SERVER` are passed to the application, while the native generation runtime is started separately.

## Local endpoints

| Service | Endpoint |
|---|---|
| Application API | `http://127.0.0.1:5001` |
| Neo4j Browser | `http://127.0.0.1:7474` |
| Embedding server | `http://127.0.0.1:8001` |
| Reranking server | `http://127.0.0.1:8008` |
| Native generation health/info | `http://127.0.0.1:8090` |

## Common operations

```bash
docker compose ps
docker compose logs -f api worker
docker compose logs -f redis neo4j embed rerank
docker compose restart api worker
docker compose down
```

`docker compose down` preserves named volumes. Do not use `docker compose down -v` unless you intend to delete Redis, Neo4j and application data.

## Security

- Keep `.env` out of Git.
- Use strong, unique secrets.
- Host-published Docker services bind to loopback.
- The native generation server binds to `0.0.0.0` so Docker Desktop containers can reach it through `host.docker.internal`; protect it with the configured API key and host firewall.
- Do not expose port `8090` directly to an untrusted network.
- Model directories are mounted read-only into the embedding/reranking containers.

## Reproducibility

Set `LLAMA_CPP_REF` and `LLAMA_CPP_DOCKER_REF` to reviewed immutable llama.cpp commit SHAs for repeatable builds. The sample uses `b5046` as a starting reference to align with the existing project configuration. Pin upstream Llamabox and information_extractor refs before production use.

Model downloads currently use upstream `main`/`master` URLs. For reproducible releases, pin Hugging Face/Git revisions and validate SHA-256 checksums.

## Project structure

```text
.
├── afm-server/
├── docker/
│   ├── Dockerfile.app
│   └── Dockerfile.llama
├── scripts/
│   ├── prepare.sh
│   ├── download-models.sh
│   ├── build-granite-runtime.sh
│   ├── start-generation.sh
│   ├── check-generation.sh
│   └── test-generation.sh
├── models/
├── vendor/
│   └── information_extractor/
├── compose.yaml
├── .env.example
├── README.md
└── BUILD_AND_TEST.md
```

## Upstream projects

- [Llamabox](https://github.com/rajatasusual/llamabox)
- [Information Extractor](https://github.com/rajatasusual/information_extractor)
- [llama.cpp](https://github.com/ggml-org/llama.cpp)
- [IBM Granite 4.2 3B GGUF](https://huggingface.co/ibm-granite/granite-4.2-3b-GGUF)
- [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels)
