# llamabox_docker

Docker deployment configuration for running Llamabox on the Mac mini.

## Prerequisites

- Docker Desktop with Compose v2
- Git and curl
- The upstream `rajatasusual/llamabox` repository containing:
  - `scripts/*.py`
  - `information_extractor/pipeline.py` (the custom pipeline integration)
- The three GGUF model files listed below

## First-time setup

```bash
cp .env.example .env
# Edit .env and set NEO4J_PASSWORD to a strong unique value.

chmod +x scripts/*.sh
./scripts/prepare.sh
./scripts/download-spanbert-models.sh
```

Place these GGUF files in `models/`:

- `Gemma3-1b.gguf`
- `nomic-embed-text-v1.5.gguf`
- `bge-reranker-v2-m3-Q2_K.gguf`

Then validate and start:

```bash
./scripts/check-models.sh
docker compose config
docker compose build
docker compose up -d
docker compose ps
```

## Local endpoints

- API: `http://127.0.0.1:5001`
- Base inference: `http://127.0.0.1:8080`
- Embeddings: `http://127.0.0.1:8001`
- Reranker: `http://127.0.0.1:8008`
- Neo4j Browser: `http://127.0.0.1:7474`

The API and data services bind to loopback by default. This is a safe local-only default; it will not accept connections addressed to the Mac mini's Tailscale IP. For remote use, change the API host binding to the Mac mini's Tailscale IP (or use a host-level firewall rule that permits the API only on the Tailscale interface). Do not publish unauthenticated services to the public internet.

Inside Compose, services use container DNS and container ports (for example `embed:8000` and `api:5000`). Host ports are only for access from the Mac.

## Common operations

```bash
docker compose logs -f
docker compose ps
docker compose down
docker compose up -d --build
```

`docker compose down` preserves named volumes. Do not add `-v` unless you intend to delete persisted application, Redis, and Neo4j data.

## Important implementation notes

- `prepare.sh` stages the Python scripts and custom pipeline from the selected Llamabox revision. It fails if `information_extractor/pipeline.py` is absent.
- The extractor package is installed from its Git repository. Set `INFORMATION_EXTRACTOR_REF` to a reviewed commit SHA in `.env` before relying on repeatable builds; `master` is a moving reference.
- `Dockerfile.llama` pins a llama.cpp revision through `LLAMA_CPP_REF`. Review and update it deliberately.
- The SpanBERT download script currently follows the upstream `master` branch. For fully reproducible deployments, replace those URLs with immutable commit URLs and record the revision.
- Docker containers run CPU inference in this configuration. This does not enable Apple Metal acceleration.
- The Dockerfiles and Compose file need a successful local build and end-to-end test before treating this deployment as production-ready.
