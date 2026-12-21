FROM python:3.11-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# Runtime dependencies for the API, queue worker and graph store.
RUN python -m pip install --no-cache-dir \
    Flask==3.1.0 \
    redis==5.2.1 \
    rq==2.1.0 \
    requests==2.32.3 \
    neo4j==5.28.1 \
    numpy==1.26.4 \
    psutil==7.0.0 \
    retry==0.9.2 \
    && python -m pip check

COPY scripts/*.py /app/
COPY ui /app/ui

RUN useradd --create-home --uid 10001 appuser \
    && mkdir -p /app/data \
    && chown -R appuser:appuser /app

USER appuser

EXPOSE 5000
