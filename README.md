# Llamabox Docker

A Docker-based deployment of [Llamabox](https://github.com/rajatasusual/llamabox) for running a local Retrieval-Augmented Generation (RAG) stack on an Apple Silicon Mac mini.

This repository packages the Llamabox application and its supporting services into a Docker Compose deployment. It also integrates [information_extractor](https://github.com/rajatasusual/information_extractor), which provides named entity recognition, coreference resolution and relationship extraction using spaCy and SpanBERT.

The initial deployment uses CPU-based inference through llama.cpp. Apple Metal acceleration is planned as a subsequent enhancement.

## Architecture

The deployment consists of the following services:

| Service | Purpose |
|---|---|
| API | Flask HTTP API for receiving snippets and executing searches |
| Worker | Redis Queue worker for asynchronous document processing |
| Redis Stack | Vector search and job queue |
| Neo4j | Graph database for entities and relationships |
| Llama | Local Granite 4.2 3B inference |
| Embed | Nomic embedding model |
| Rerank | BGE reranking model |

The application services communicate through Docker's internal network using service names rather than localhost.

## Repositories

- [Llamabox](https://github.com/rajatasusual/llamabox): Original application and RAG pipeline.
- [information_extractor](https://github.com/rajatasusual/information_extractor): Information extraction library used by the worker.

The deployment stages the required application scripts and installs the extractor package within the application image.

## Prerequisites

- Apple Silicon Mac mini or another supported Mac.
- Docker Desktop with Docker Compose v2.
- Git and curl.
- Sufficient available memory and disk space for the application and model files.

## Project structure

```text
llamabox-docker/
├── compose.yaml
├── Dockerfile.app
├── Dockerfile.llama
├── .env.example
├── .gitignore
├── scripts/
│   ├── prepare.sh
│   ├── download-models.sh
│   └── check-models.sh
├── vendor/
│   └── information_extractor/
├── models/
│   ├── granite-4.2-3b-Q6_K.gguf
│   ├── nomic-embed-text-v1.5.gguf
│   ├── bge-reranker-v2-m3-Q2_K.gguf
│   └── spanbert/
└── README.md
```

## Initial setup

### 1. Configure environment

```bash
cp .env.example .env
```

Set a strong, unique Neo4j password in `.env`.

Do not commit `.env` or model files to Git.

### 2. Prepare application dependencies

```bash
chmod +x scripts/*.sh
./scripts/prepare.sh
```

This stages the required Llamabox application scripts and the information_extractor source code.

### 3. Download models

```bash
./scripts/download-models.sh
```

The deployment currently requires:

| Model | Purpose |
|---|---|
| Granite 4.2 3b GGUF | Text generation |
| Nomic Embed Text v1.5 GGUF | Text embeddings |
| BGE Reranker v2-m3 GGUF | Search result reranking |
| SpanBERT | Relationship extraction |
| en_core_web_md | Named entity recognition and NLP |

### 4. Validate and start

```bash
./scripts/check-models.sh

docker compose config
docker compose build
docker compose up -d
docker compose ps
```

## Local endpoints

| Service | Endpoint |
|---|---|
| Application API | http://127.0.0.1:5001 |
| Llama inference | http://127.0.0.1:8080 |
| Embedding server | http://127.0.0.1:8001 |
| Reranking server | http://127.0.0.1:8008 |
| Neo4j Browser | http://127.0.0.1:7474 |

The API and supporting services are bound to loopback by default.

Inside Docker Compose, services use container DNS names and internal ports. For example, the worker accesses the embedding service through `embed:8000`.

## API capabilities

The underlying Llamabox API provides the following capabilities:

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

Start the stack:

```bash
docker compose up -d
```

Rebuild and restart:

```bash
docker compose up -d --build
```

View service status:

```bash
docker compose ps
```

View logs:

```bash
docker compose logs -f
```

Stop services:

```bash
docker compose down
```

Named Docker volumes preserve application and database data when services are stopped.

**Warning:** `docker compose down -v` deletes the named volumes, including Redis, Neo4j and application data.

## Configuration and reproducibility

The deployment uses environment variables for service discovery and application configuration.

Important configuration references:

- `NEO4J_PASSWORD`: Neo4j authentication.
- `INFORMATION_EXTRACTOR_REF`: Reviewed information_extractor Git commit.
- `LLAMA_CPP_REF`: llama.cpp source revision.

For repeatable builds, use reviewed immutable Git commit SHAs rather than moving branch references.

Model downloads should also be pinned to upstream revisions and validated using checksums before being treated as reproducible production inputs.

## Security

- Services bind to localhost by default.
- Redis is not exposed on the host network.
- Neo4j authentication is enabled.
- Model directories are mounted read-only.
- Application and database state are kept in named volumes.
- Do not expose unauthenticated inference or application endpoints directly to the public internet.

For access over Tailscale, configure the application endpoint to bind to the appropriate Tailscale interface or use a host-level firewall policy.

## Current limitations

- Inference runs on CPU.
- Apple Metal GPU acceleration is not yet enabled.
- Container readiness and end-to-end processing should be validated on the target Mac.
- Model downloads and dependency revisions require additional pinning for fully reproducible builds.

## Upstream projects

- [Llamabox](https://github.com/rajatasusual/llamabox)
- [Information Extractor](https://github.com/rajatasusual/information_extractor)
- [llama.cpp](https://github.com/ggml-org/llama.cpp)
- [Redis Stack](https://redis.io/)
- [Neo4j](https://neo4j.com/)
