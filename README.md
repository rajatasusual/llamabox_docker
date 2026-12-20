# Llamabox Docker

A Docker Compose deployment of [Llamabox](https://github.com/rajatasusual/llamabox) for an Apple Silicon Mac, using Apple's native Foundation Models framework for text generation and containers for the supporting RAG services.

The deployment uses a hybrid architecture:

- **Text generation:** AFM 3 Core Advanced through a native macOS Swift/Vapor server.
- **Application and data services:** Docker Compose.
- **Embeddings and reranking:** llama.cpp containers.
- **Information extraction:** `information_extractor`, spaCy and SpanBERT.

The AFM server is intentionally not containerised. Apple's Foundation Models framework is a native Apple-platform framework and is not available inside the Linux containers used by Docker Desktop.

## Architecture

```text
                         Apple Silicon Mac
                       macOS 27 or later*
                                |
                   Apple Foundation Models
                       AFM 3 Core Advanced
                                |
                       Swift / Vapor server
                       127.0.0.1:8090
                                |
                      Docker host gateway
                    host.docker.internal:8090
                                |
                 +--------------+--------------+
                 |                             |
           Llamabox API                  Llamabox Worker
                 |                             |
                 +--------------+--------------+
                                |
                    Redis Stack / Neo4j
                                |
                    +-----------+-----------+
                    |                       |
              Embedding service        Reranking service
                llama.cpp                llama.cpp
```

*The current AFM server implementation explicitly requires macOS 27 or later. Confirm that this OS version and the AFM 3 Core Advanced variant are available on the target machine before deployment.*

### Services

| Service | Runtime | Purpose |
|---|---|---|
| AFM Server | Native macOS | Text generation using AFM 3 Core Advanced |
| API | Docker | Flask API for ingestion and search |
| Worker | Docker | Asynchronous document processing |
| Redis Stack | Docker | Vector search and job queue |
| Neo4j | Docker | Entity and relationship graph |
| Embed | Docker / llama.cpp | Nomic text embeddings |
| Rerank | Docker / llama.cpp | BGE reranking |
| Information Extractor | Docker / Python | Named entity and relationship extraction |

The Docker application reaches AFM using `http://host.docker.internal:8090/completion`. The embedding and reranking services remain on the Docker network.

## Repositories

- [Llamabox](https://github.com/rajatasusual/llamabox): RAG application and pipeline.
- [information_extractor](https://github.com/rajatasusual/information_extractor): Information extraction library.

## Prerequisites

### Hardware and operating system

- Apple Silicon Mac.
- macOS 27 or later, as required by the current AFM server code.
- AFM 3 Core Advanced available through Apple's Foundation Models framework.
- Sufficient unified memory and disk space for the model and supporting services.

### Software

- Xcode Command Line Tools and a compatible Swift toolchain.
- Docker Desktop with Docker Compose v2.
- Git, curl and Python 3.

Foundation Models availability can depend on device, OS, language, region and Apple Intelligence configuration. The AFM server checks availability and the required model variant at startup; a successful Docker build does not prove that AFM is available.

## Project structure

```text
llamabox_docker/
├── .env.example
├── .gitignore
├── compose.yaml
├── README.md
├── afm-server/
│   ├── Package.swift
│   └── Sources/AFMServer/main.swift
├── docker/
│   ├── Dockerfile.app
│   └── Dockerfile.llama
├── scripts/
│   ├── prepare.sh
│   ├── download-models.sh
│   ├── check-models.sh
│   ├── check-afm.sh
│   ├── start-afm.sh
│   ├── test-afm.sh
│   └── dummytest.sh
└── models/
    └── .gitkeep
```

The `models/` directory is populated locally and should not be committed.

## Initial setup

### 1. Configure environment

```bash
cp .env.example .env
```

Edit `.env` and set unique, strong values for `NEO4J_PASSWORD` and `AFM_API_KEY`.

Generate a key, for example:

```bash
openssl rand -hex 32
```

Do not commit `.env`, model weights or local runtime data.

### 2. Prepare application dependencies

```bash
chmod +x scripts/*.sh
./scripts/prepare.sh
```

This stages the Llamabox application scripts and the `information_extractor` source used by the application image.

### 3. Download supporting models

```bash
./scripts/download-models.sh
./scripts/check-models.sh
```

The deployment uses the following model assets:

| Model | Purpose | Runtime |
|---|---|---|
| AFM 3 Core Advanced | Text generation | Native macOS; supplied by Foundation Models |
| Nomic Embed Text v1.5 GGUF | Embeddings | llama.cpp container |
| BGE Reranker v2-m3 GGUF | Reranking | llama.cpp container |
| SpanBERT | Relationship extraction | Python worker |
| `en_core_web_md` | NLP / named entity recognition | Installed in application image |

AFM is not downloaded as a GGUF file. Granite is no longer part of this deployment.

### 4. Start and verify the native AFM server

In terminal 1:

```bash
./scripts/start-afm.sh
```

The script checks that it is running on macOS, loads `.env`, builds the Swift server in release mode and starts it.

In terminal 2:

```bash
./scripts/check-afm.sh
./scripts/test-afm.sh
```

The model check verifies that AFM is available and reports the active variant. The completion test sends a bearer-authenticated request.

Keep the AFM process running while using Llamabox. The server listens on the configured host and port; the default is `0.0.0.0:8090` so Docker Desktop containers can reach it through the host gateway.

### 5. Build and start Docker services

```bash
docker compose config
docker compose build
docker compose up -d
docker compose ps
```

The API and worker depend on healthy Redis, Neo4j, embedding and reranking services. AFM is a host process and is not managed by Compose.

## Local endpoints

| Service | Host endpoint |
|---|---|
| AFM inference | `http://127.0.0.1:8090` |
| Llamabox API | `http://127.0.0.1:5001` |
| Embedding server | `http://127.0.0.1:8001` |
| Reranking server | `http://127.0.0.1:8008` |
| Neo4j Browser | `http://127.0.0.1:7474` |

AFM endpoints:

| Endpoint | Method | Purpose |
|---|---|---|
| `/health` | GET | AFM health and model context size |
| `/model/info` | GET | Model availability and variant |
| `/completion` | POST | Generate a completion; requires bearer authentication |

The Docker application uses `host.docker.internal` to reach the AFM host service. The host-side `AFM_URL` used by the shell test scripts defaults to `http://127.0.0.1:8090`.

## API capabilities

The underlying Llamabox API exposes:

| Endpoint | Method | Purpose |
|---|---|---|
| `/health` | GET | API and queue health |
| `/snippet` | POST | Submit snippets for asynchronous processing |
| `/page` | POST | Submit page data |
| `/job_status/<job_id>` | GET | Retrieve job status |
| `/failed_jobs` | GET | List failed jobs |
| `/rsearch` | POST | Redis vector search |
| `/nsearch` | POST | Neo4j-enriched search |
| `/search` | POST | Contextual search and answer generation |

## Common operations

Start services:

```bash
docker compose up -d
```

Rebuild and restart:

```bash
docker compose up -d --build
```

View status and logs:

```bash
docker compose ps
docker compose logs -f
```

Stop services:

```bash
docker compose down
```

Named Docker volumes preserve application and database data when services are stopped.

**Warning:** `docker compose down -v` deletes named volumes, including Redis, Neo4j and application data.

## Configuration and reproducibility

Important settings include:

| Variable | Purpose |
|---|---|
| `NEO4J_PASSWORD` | Neo4j authentication |
| `AFM_API_KEY` | Bearer key shared by AFM server and Docker application |
| `AFM_HOST` / `AFM_PORT` | Native AFM server bind address |
| `AFM_URL` | Host-local URL used by AFM test scripts |
| `LLAMA_SERVER` | Completion endpoint consumed by upstream Llamabox |
| `INFORMATION_EXTRACTOR_REF` | Reviewed extractor Git revision |

The Compose configuration maps `AFM_API_KEY` into the application container as `LLAMA_API_KEY`, which is the generic inference-client credential used by the upstream integration patch.

For repeatable builds, use reviewed immutable Git commit SHAs rather than moving branch references. Model downloads should also be pinned to upstream revisions and validated using SHA-256 checksums before production use.

## Security

- Host-published Docker services bind to loopback by default.
- Redis is not published on the host network.
- Neo4j authentication is enabled.
- Model directories are mounted read-only.
- AFM `/completion` requires bearer-token authentication.
- Do not expose the AFM server, application API or databases directly to the public internet.
- `AFM_HOST=0.0.0.0` is used so Docker Desktop can reach the host service; restrict access with macOS firewall/network controls as appropriate.

The AFM API key is a shared secret. Keep `.env` private and rotate the key if it is exposed.

## Troubleshooting

### AFM server refuses to start

Run:

```bash
./scripts/check-afm.sh
```

Check that the host OS meets the version requirement, Foundation Models is available, and the reported variant is exactly `AFM 3 Core Advanced`.

### Docker cannot reach AFM

Check that the native AFM server is running and listening on port 8090. From the host, test:

```bash
curl http://127.0.0.1:8090/model/info
```

Then inspect the application container configuration:

```bash
docker compose config
docker compose logs -f api worker
```

Confirm that the completion URL uses `host.docker.internal:8090`, not `localhost:8090` from inside the container.

### AFM returns 401

Ensure the `AFM_API_KEY` in `.env` matches the key loaded by the native AFM process. Restart the AFM server after changing `.env`, and recreate the application containers after changing Compose environment values:

```bash
docker compose up -d --force-recreate api worker
```

### Supporting model services are unhealthy

Check the downloaded files and inspect the relevant service logs:

```bash
./scripts/check-models.sh
docker compose logs -f embed rerank
```

## Current limitations

- Text generation depends on native Apple Foundation Models availability.
- The current Swift implementation requires AFM 3 Core Advanced and macOS 27 or later.
- AFM is outside Docker Compose; its lifecycle must be managed separately.
- Embeddings and reranking continue to use llama.cpp.
- The AFM adapter's stop-string handling is post-generation truncation, not token-level stopping.
- Model download URLs and dependency revisions need immutable pinning and checksums for fully reproducible builds.
- End-to-end behaviour must be validated on the target Mac.

## Upstream projects

- [Llamabox](https://github.com/rajatasusual/llamabox)
- [Information Extractor](https://github.com/rajatasusual/information_extractor)
- [llama.cpp](https://github.com/ggml-org/llama.cpp)
- [Redis Stack](https://redis.io/)
- [Neo4j](https://neo4j.com/)
