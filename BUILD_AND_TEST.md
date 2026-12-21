# Clean Build and Test Guide

This guide rebuilds the Docker services and validates either native generation backend: AFM or Granite 4.2 3B Q6_K. For AFM, it uses a macOS per-user `launchd` LaunchAgent rather than requiring a terminal to remain open.

It deliberately preserves Docker named volumes. A clean image rebuild does not require deleting Redis or Neo4j data.

## 1. Check the working tree

Run from the repository root:

```bash
git status --short
git diff --check
```

Commit or stash local changes before switching branches or pulling upstream changes. Do not run `git reset --hard` to resolve a checkout error unless you have deliberately decided to discard local work.

## 2. Configure the environment

```bash
cp .env.example .env
```

Edit `.env` and set:

- `GENERATION_BACKEND=afm` or `GENERATION_BACKEND=granite`
- `LLAMA_API_KEY` to a long random secret
- `AFM_API_KEY` to the same secret when using AFM
- `NEO4J_PASSWORD` to a strong password

The application sends `Authorization: Bearer <LLAMA_API_KEY>` to the generation endpoint. The AFM server checks the matching `AFM_API_KEY`.

Use shell-safe values for secrets if the repository scripts source `.env` as a shell file; long hexadecimal or alphanumeric values avoid quoting/escaping ambiguity. Keep `.env` out of version control.

## 3. Prepare application sources

```bash
chmod +x scripts/*.sh
./scripts/prepare.sh
```

Application code is included in the repository. The preparation script verifies the local API, worker and helper files; it does not fetch another application repository.

Confirm that the local helper contains bearer authentication support:

```bash
grep -n "LLAMA_API_KEY\|Authorization" scripts/helper.py
```

If this check fails, update the local helper so it sends bearer authentication to the selected AFM/Granite completion endpoint.

## 4. Download model assets

```bash
./scripts/download-models.sh
```

If `scripts/check-models.sh` is present in your checkout, run it:

```bash
./scripts/check-models.sh
```

Otherwise, validate the required files directly:

```bash
test -s models/nomic-embed-text-v1.5.gguf
test -s models/bge-reranker-v2-m3-Q2_K.gguf
```

Granite is downloaded only when `GENERATION_BACKEND=granite`:

```bash
test -s models/granite-4.2-3b-Q6_K.gguf
```

## 5. Build and start the selected native generation runtime

### AFM — install as a launchd service

Set `GENERATION_BACKEND=afm` in `.env`.

Check the host requirements:

```bash
uname -s
uname -m
swift --version
python3 --version
```

Expected platform values are `Darwin` and `arm64`. The current `afm-server/Package.swift` declares Swift tools 6.2 and macOS 27.0; the installed toolchain and OS must satisfy the package's declared requirements.

Install/build/start the AFM LaunchAgent:

```bash
./scripts/install-afm-service.sh
```

The installer builds the Swift release executable, generates the plist using the current repository path and `.env` values, loads the service in `gui/$(id -u)`, and waits for the health endpoint. It creates:

- LaunchAgent: `~/Library/LaunchAgents/com.rajatasusual.afm-server.plist`
- Standard output: `~/Library/Logs/Llamabox/afm-server.log`
- Standard error: `~/Library/Logs/Llamabox/afm-server-error.log`

Verify service and model:

```bash
./scripts/status-afm-service.sh
curl --fail --silent --show-error http://127.0.0.1:8090/health
curl --fail --silent --show-error http://127.0.0.1:8090/model/info
```

Expected checks:

- launchd reports the service as loaded/running.
- `/health` responds successfully.
- `/model/info` reports `available: true`.
- The variant is exactly `AFM 3 Core Advanced`.

Test generation using the repository test script:

```bash
./scripts/check-generation.sh
./scripts/test-generation.sh
```

The AFM LaunchAgent is per-user: it starts at user login and is not guaranteed to run before login. `KeepAlive` restarts the process if it exits, but does not guarantee that the model remains available under all system conditions.

#### AFM service operations

```bash
./scripts/status-afm-service.sh
./scripts/restart-afm-service.sh
tail -f ~/Library/Logs/Llamabox/afm-server.log
tail -f ~/Library/Logs/Llamabox/afm-server-error.log
```

If `AFM_HOST`, `AFM_PORT` or `AFM_API_KEY` changes in `.env`, rerun the installer to regenerate the LaunchAgent plist and restart the service:

```bash
./scripts/install-afm-service.sh
```

To unregister the service:

```bash
./scripts/uninstall-afm-service.sh
```

This removes the LaunchAgent plist and unloads the service. It does not delete logs, source files, models or Docker volumes.

### Granite — native Metal runtime

Set `GENERATION_BACKEND=granite` in `.env`.

Build the Metal-enabled native runtime:

```bash
./scripts/build-granite-runtime.sh
```

Download Granite if not already present:

```bash
./scripts/download-models.sh
test -s models/granite-4.2-3b-Q6_K.gguf
```

Terminal 1:

```bash
./scripts/start-generation.sh
```

Terminal 2:

```bash
./scripts/check-generation.sh
./scripts/test-generation.sh
```

Expected checks:

- `llama-server` starts without model-load errors.
- `/health` responds successfully.
- The completion request returns a non-empty JSON response.

The Granite server is native macOS specifically to use Apple Metal. The Docker Linux llama.cpp image is used for embedding/reranking and is not the Metal generation runtime. This AFM LaunchAgent bundle does not manage Granite.

## 6. Validate Compose configuration

For AFM, ensure the LaunchAgent is healthy before starting the app:

```bash
./scripts/status-afm-service.sh
```

Then validate Compose:

```bash
docker compose config --quiet
```

If this fails, check `.env` for missing `NEO4J_PASSWORD` or `LLAMA_API_KEY`, and check YAML indentation.

## 7. Clean rebuild Docker images

This removes containers but preserves named volumes:

```bash
docker compose down
docker compose build --no-cache
docker compose up -d
```

Check startup:

```bash
docker compose ps
```

Wait until Redis, Neo4j, embed and rerank report healthy. Check API and worker logs:

```bash
docker compose logs --tail=200 api worker
```

If the application image fails to build, confirm that `scripts/helper.py`, `scripts/http-server.py` and `scripts/worker.py` are present.

## 8. Test supporting services

Redis:

```bash
docker compose exec redis redis-cli ping
```

Expected:

```text
PONG
```

Neo4j:

```bash
curl --fail --silent --show-error http://127.0.0.1:7474/
```

Embedding:

```bash
curl --fail --silent --show-error http://127.0.0.1:8001/health
```

Reranking:

```bash
curl --fail --silent --show-error http://127.0.0.1:8008/health
```

API:

```bash
curl --fail --silent --show-error http://127.0.0.1:5001/health
```

A successful HTTP response confirms the local API is responding.

## 9. Test Docker-to-native generation connectivity

Run this from the API container. It verifies DNS/routing, endpoint availability and bearer authentication from inside Docker:

```bash
docker compose exec -T api python - <<'PY'
import os
import requests

url = os.environ["LLAMA_SERVER"]
key = os.environ["LLAMA_API_KEY"]

response = requests.post(
    url,
    headers={"Authorization": f"Bearer {key}"},
    json={
        "prompt": "Reply with exactly: Docker to native generation OK",
        "n_predict": 64,
        "temperature": 0.0,
    },
    timeout=(10, 180),
)
response.raise_for_status()
print(response.json())
PY
```

If this returns HTTP 401, verify that `LLAMA_API_KEY` matches `AFM_API_KEY` (AFM) or the configured Granite key. If it times out, verify that the native generation service is running on port 8090 and that Docker can resolve `host.docker.internal`.

## 10. Run a RAG ingestion and search test

Submit a small test snippet:

```bash
curl --fail --show-error \
  -X POST http://127.0.0.1:5001/snippet \
  -H "Content-Type: application/json" \
  -d '[
    {
      "title": "Backend Integration Test",
      "url": "https://example.com/llamabox-backend-test",
      "date": "2026-12-20",
      "snippet": "This test document records that the service supports selectable native generation backends, including Apple Foundation Models and IBM Granite 4.2 3B through llama.cpp."
    }
  ]'
```

Use the returned job identifier with the `/job_status/<job_id>` endpoint, if provided by the API response:

```bash
curl --fail --show-error \
  "http://127.0.0.1:5001/job_status/<JOB_ID>"
```

The job response includes document IDs and per-document pipeline stages. A stage of `complete` means the document has been written to Neo4j; a `failed` stage includes the last error.

Then test contextual search:

```bash
curl --fail --show-error \
  -X POST http://127.0.0.1:5001/search \
  -H "Content-Type: application/json" \
  -d '{"query":"Which generation backends does this service support?"}'
```

The response should be grounded in the submitted snippet. If ingestion or search fails, inspect:

```bash
docker compose logs --tail=300 api worker embed rerank redis neo4j
```

## 11. Switch backends

### AFM to Granite

Unregister the AFM LaunchAgent:

```bash
./scripts/uninstall-afm-service.sh
```

Set `GENERATION_BACKEND=granite` in `.env`, build/download as required, then start Granite:

```bash
./scripts/build-granite-runtime.sh
./scripts/download-models.sh
./scripts/start-generation.sh
```

### Granite to AFM

Stop the Granite process with `Ctrl+C`, set `GENERATION_BACKEND=afm`, and install/start the LaunchAgent:

```bash
./scripts/install-afm-service.sh
```

The application image does not need rebuilding solely because the backend changes: both runtimes use the same `/completion` contract and host endpoint. Recreate API and worker if their environment variables changed:

```bash
docker compose up -d --force-recreate api worker
```

## 12. Stop services

Stop Docker services:

```bash
docker compose down
```

For AFM, stop and unregister its LaunchAgent:

```bash
./scripts/uninstall-afm-service.sh
```

This preserves Redis, Neo4j and application volumes.

**Destructive reset — use only when you intentionally want to erase all persisted data:**

```bash
docker compose down -v
```

## Acceptance checklist

- [ ] `.env` configured and excluded from Git.
- [ ] Local API, worker and helper source files are present.
- [ ] `helper.py` sends bearer authentication using `LLAMA_API_KEY`.
- [ ] Shared embedding and reranking assets exist.
- [ ] Selected native generation runtime builds and starts.
- [ ] For AFM: LaunchAgent plist exists under `~/Library/LaunchAgents`.
- [ ] For AFM: launchd service is loaded and `/health` responds.
- [ ] For AFM: `/model/info` reports `available: true` and `AFM 3 Core Advanced`.
- [ ] Selected backend health check passes.
- [ ] Local generation test passes.
- [ ] `docker compose config --quiet` passes.
- [ ] Docker images build without cache.
- [ ] Redis, Neo4j, embed, rerank, API and worker are healthy/running.
- [ ] Docker-to-native generation request succeeds.
- [ ] Snippet ingestion completes.
- [ ] Contextual search returns an answer grounded in the test snippet.
