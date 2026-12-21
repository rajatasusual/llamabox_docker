# Local Graph RAG Docker — AFM and Granite

Docker Compose deployment of a locally maintained retrieval and graph application, with a selectable native generation backend for Apple Silicon:

- **AFM** — Apple Foundation Models through the local Swift/Vapor adapter.
- **Granite** — IBM Granite 4.2 3B Q6_K through a native macOS `llama.cpp` server built with Metal.

Redis, Neo4j, embedding, reranking, API and worker services run in Docker. The selected AFM or Granite backend handles both answer generation and entity/relationship extraction. AFM is managed as a per-user `launchd` LaunchAgent, so it starts at user login and is restarted by macOS if its process exits. Granite remains manually managed through the existing generation script unless you add a separate service manager for it.

## Architecture

| Component | Runtime | Purpose |
|---|---|---|
| API | Docker | Flask HTTP API |
| Worker | Docker | Chunk, embed, extract, and graph document facts |
| Redis Stack | Docker | Vector and lexical retrieval plus job queue |
| Neo4j | Docker | Entities and document-scoped assertions |
| Embed | Docker / llama.cpp | Nomic embeddings |
| Rerank | Docker / llama.cpp | BGE reranking |
| AFM generation | Native macOS / launchd | Apple Foundation Models |
| Granite generation | Native macOS process | llama.cpp with Metal |

Long snippets are split into overlapping chunks before embedding. The worker records each document's pipeline stage, validates extraction evidence against the source text, and keeps graph assertions tied to their source document. Retrieval fuses vector, lexical and entity-index candidates, reranks the combined set, and includes source labels in the answer context.

**Apple Metal note:** Docker Desktop runs Linux containers in a Linux VM. The `embed` and `rerank` containers use the Linux CPU build of llama.cpp. Granite generation is built and run natively on macOS with Metal enabled. AFM also runs natively on macOS because it uses Apple's Foundation Models framework.

## Requirements

- Apple Silicon Mac for native AFM or Metal Granite configurations.
- macOS version and Foundation Models availability compatible with the AFM adapter. The current `afm-server/Package.swift` declares a macOS 27.0 deployment target and Swift tools 6.2; confirm the target environment supports these requirements.
- Xcode Command Line Tools and a compatible Swift toolchain.
- Docker Desktop with Docker Compose v2.
- Git, CMake, Ninja, a C/C++ toolchain and `curl` for the Granite build.
- Python 3 for generating the LaunchAgent plist.
- Adequate disk space for application, model files and Docker images.

Install Apple build tools if required:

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

Use a shell-safe secret value if your local scripts source `.env` (for example, a long hexadecimal or alphanumeric value). Both backends listen on port `8090` by default. The Docker application calls:

```text
http://host.docker.internal:8090/completion
```

Do not start both generation backends on the same port simultaneously.

## Initial preparation

Make scripts executable:

```bash
chmod +x scripts/*.sh
```

Check the application sources maintained in this repository:

```bash
./scripts/prepare.sh
```

The application source is included in this repository. Preparation checks that the API, worker and helper files are present and that bearer authentication is configured. It does not clone another application repository.

Download the shared embedding and reranking assets, plus Granite only if Granite is selected:

```bash
./scripts/download-models.sh
```

The Granite model is downloaded from the specified IBM Granite GGUF repository:

`granite-4.2-3b-Q6_K.gguf`

AFM selection skips the Granite download.

## Build and start the generation backend

### Option A — AFM (recommended: launchd-managed)

Set:

```dotenv
GENERATION_BACKEND=afm
```

Install the AFM service from the repository root:

```bash
./scripts/install-afm-service.sh
```

The installer:

1. Verifies that it is running on Apple Silicon macOS.
2. Builds `afm-server` in release mode.
3. Generates `~/Library/LaunchAgents/com.rajatasusual.afm-server.plist` with absolute paths and the AFM environment.
4. Registers and starts the per-user LaunchAgent.
5. Waits for `/health` and prints `/model/info`.

No terminal needs to remain open. The LaunchAgent starts when the macOS user logs in. `KeepAlive` asks launchd to restart the process if it exits.

Check the service:

```bash
./scripts/status-afm-service.sh
```

Restart it:

```bash
./scripts/restart-afm-service.sh
```

View logs:

```bash
tail -f ~/Library/Logs/Llamabox/afm-server.log
tail -f ~/Library/Logs/Llamabox/afm-server-error.log
```

Uninstall the LaunchAgent:

```bash
./scripts/uninstall-afm-service.sh
```

Uninstalling removes the LaunchAgent registration and plist. It does not delete the repository, models, logs or Docker volumes.

**Configuration changes:** If `AFM_HOST`, `AFM_PORT` or `AFM_API_KEY` changes in `.env`, rerun `./scripts/install-afm-service.sh`. The installer regenerates the plist and restarts the service. A simple restart does not reload the plist's environment.

The AFM adapter must report `available: true` and `AFM 3 Core Advanced` from `/model/info`.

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

Start the native Granite server in a terminal:

```bash
./scripts/start-generation.sh
```

In a second terminal:

```bash
./scripts/check-generation.sh
./scripts/test-generation.sh
```

The initial Granite context size is 8192 tokens. Adjust `GRANITE_CONTEXT_SIZE`, `GRANITE_GPU_LAYERS` and `GRANITE_THREADS` in `.env` after measuring memory use and latency on the target Mac.

Granite is not installed as a launchd service by this AFM service bundle; its lifecycle remains as described above.

## Build and start Docker services

Once the selected generation endpoint is healthy and its test succeeds:

```bash
docker compose config --quiet
docker compose build --no-cache
docker compose up -d
docker compose ps
```

The generation endpoint is external to Compose, so Compose does not start or select AFM/Granite itself. `GENERATION_BACKEND` and `LLAMA_SERVER` are passed to the application, while the native generation runtime is managed separately.

For AFM, install and verify the LaunchAgent before starting the application stack. Docker Compose does not currently have a health-gated dependency on the host AFM service.

## Local endpoints

| Service | Endpoint |
|---|---|
| Application API and web UI | `http://127.0.0.1:5001` |
| Neo4j Browser | `http://127.0.0.1:7474` |
| Embedding server | `http://127.0.0.1:8001` |
| Reranking server | `http://127.0.0.1:8008` |
| Native generation health/info | `http://127.0.0.1:8090` |

Set `RAG_CHUNK_SIZE_CHARS` and `RAG_CHUNK_OVERLAP_CHARS` to tune ingestion chunks. `RETRIEVAL_CANDIDATE_K` controls how many hybrid candidates are collected before reranking, and `RERANK_TOP_K` controls the final answer context size.

## Web UI

Open `http://127.0.0.1:5001` after the API container starts. The lightweight local UI lets you:

- Add a page by pasting its text and optional source URL.
- Save a short snippet with a title and optional source URL.
- Browse and filter indexed pages and snippets, then inspect their processing status, extracted entities and relations.
- Ask a question against the library and open the matching source documents.

Page and snippet submissions both enter the existing background indexing pipeline. A page URL is kept as source metadata; paste the page text you want indexed into the form.

## Common operations

Docker:

```bash
docker compose ps
docker compose logs -f api worker
docker compose logs -f redis neo4j embed rerank
docker compose restart api worker
docker compose down
```

AFM LaunchAgent:

```bash
./scripts/status-afm-service.sh
./scripts/restart-afm-service.sh
tail -f ~/Library/Logs/Llamabox/afm-server-error.log
```

`docker compose down` preserves named volumes. Do not use `docker compose down -v` unless you intend to delete Redis, Neo4j and application data.

## Security and operational notes

- Keep `.env` out of Git.
- Use strong, unique secrets. The AFM installer embeds `AFM_API_KEY` in the generated plist; the plist is created with mode `600` under the user's `~/Library/LaunchAgents`.
- The LaunchAgent runs in the logged-in user's GUI domain. It starts at user login, not at machine boot before login. This is intentional for the initial user-scoped Foundation Models deployment.
- The AFM server binds to `0.0.0.0` so Docker Desktop containers can reach it through `host.docker.internal`. Protect it with a strong bearer key and macOS firewall. Do not expose port `8090` directly to an untrusted network.
- The current AFM `/health` and `/model/info` routes are unauthenticated; `/completion` requires bearer authentication. Do not expose health endpoints to untrusted networks.
- `launchd` `KeepAlive` restarts a process that exits; it does not guarantee model availability or prevent repeated crash loops. Inspect logs if the service repeatedly restarts.
- Host-published Docker services bind to loopback.
- Model directories are mounted read-only into the embedding/reranking containers.

## Reproducibility

Set `LLAMA_CPP_REF` and `LLAMA_CPP_DOCKER_REF` to reviewed immutable llama.cpp commit SHAs for repeatable builds. Entity and relationship extraction uses the same selected AFM or Granite endpoint as answer generation.

Model downloads currently use upstream `main`/`master` URLs. For reproducible releases, pin Hugging Face/Git revisions and validate SHA-256 checksums.

## Project structure

```text
.
├── afm-server/
├── launchd/
│   └── com.rajatasusual.afm-server.plist.template
├── docker/
│   ├── Dockerfile.app
│   └── Dockerfile.llama
├── scripts/
│   ├── helper.py
│   ├── http-server.py
│   ├── worker.py
│   ├── prepare.sh
│   ├── download-models.sh
│   ├── build-granite-runtime.sh
│   ├── start-generation.sh
│   ├── check-generation.sh
│   ├── test-generation.sh
│   ├── install-afm-service.sh
│   ├── status-afm-service.sh
│   ├── restart-afm-service.sh
│   └── uninstall-afm-service.sh
├── models/
├── docker-compose.yml
├── .env.example
├── README.md
└── BUILD_AND_TEST.md
```

## Runtime projects

- [llama.cpp](https://github.com/ggml-org/llama.cpp)
- [IBM Granite 4.2 3B GGUF](https://huggingface.co/ibm-granite/granite-4.2-3b-GGUF)
- [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels)
