FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# Runtime dependencies. PyTorch is CPU-only in this Docker deployment.
RUN pip install --no-cache-dir \
    --extra-index-url https://download.pytorch.org/whl/cpu \
    Flask==3.1.0 \
    redis==5.2.1 \
    rq==2.1.0 \
    requests==2.32.3 \
    neo4j==5.28.1 \
    numpy==1.26.4 \
    psutil==7.0.0 \
    retry==0.9.2 \
    scipy==1.15.2 \
    torch==2.6.0+cpu \
    spacy==3.5.4 \
    coreferee==1.4.1 \
    "en-core-web-md @ https://github.com/rajatasusual/spacy_coref_rel/raw/master/assets/en_core_web_md-3.5.0-py3-none-any.whl#sha256=b492fd2dfeee931dd60232fd1a122bb5c3542ebcd5d614f11844647050aa539e" \
    "coreferee-model-en @ https://github.com/rajatasusual/spacy_coref_rel/raw/master/assets/coreferee_model_en.zip#sha256=aec5662b4af38fbf4b8c67e4aada8b828c51d4a224b5e08f7b2b176c02d8780f"

# Install the extractor library. Pin this to a reviewed commit before production use.
ARG INFORMATION_EXTRACTOR_REF=master
RUN pip install --no-cache-dir --no-deps \
    "git+https://github.com/rajatasusual/information_extractor.git@${INFORMATION_EXTRACTOR_REF}"

COPY scripts/ /app/
COPY integration/information_extractor/ /tmp/pipeline-integration/

# Overlay the deployment-specific pipeline module onto the installed extractor
# package so `from information_extractor.pipeline import extract_information` works.
RUN python - <<'PY'
from pathlib import Path
import importlib.util
import shutil

spec = importlib.util.find_spec("information_extractor")
if spec is None or spec.origin is None:
    raise RuntimeError("information_extractor package is not installed")
package_dir = Path(spec.origin).parent
pipeline = Path("/tmp/pipeline-integration/pipeline.py")
if not pipeline.is_file():
    raise RuntimeError("integration/information_extractor/pipeline.py is missing")
shutil.copy2(pipeline, package_dir / "pipeline.py")
PY

# Apply service-discovery and credential substitutions to upstream scripts.
RUN python - <<'PY'
from pathlib import Path

for name in ("helper.py", "worker.py", "http-server.py"):
    p = Path("/app") / name
    if not p.exists():
        continue
    s = p.read_text()

    replacements = {
        'Redis(host="localhost", port=6379':
            'Redis(host=os.getenv("REDIS_HOST", "redis"), port=6379',
        "Redis(host='localhost', port=6379":
            'Redis(host=os.getenv("REDIS_HOST", "redis"), port=6379',
        '"http://localhost:8000/embedding"':
            'os.getenv("EMBEDDING_SERVER", "http://embed:8000/embedding")',
        '"http://localhost:8008/rerank"':
            'os.getenv("RERANK_SERVER", "http://rerank:8008/rerank")',
        '"http://localhost:8080/completion"':
            'os.getenv("LLAMA_SERVER", "http://llama:8080/completion")',
        '"bolt://localhost:7687"':
            'os.getenv("NEO4J_URI", "bolt://neo4j:7687")',
        'NEO4J_PASSWORD = "password"':
            'NEO4J_PASSWORD = os.getenv("NEO4J_PASSWORD", "")',
        'os.getenv("NEO4J_PASSWORD", "password")':
            'os.getenv("NEO4J_PASSWORD", "")',
    }
    for old, new in replacements.items():
        s = s.replace(old, new)

    if "import os" not in s:
        s = "import os\\n" + s
    p.write_text(s)
PY

RUN useradd --create-home --uid 10001 appuser \
    && mkdir -p /app/data \
    && chown -R appuser:appuser /app

USER appuser
EXPOSE 5000
