#!/usr/bin/env bash
set -euo pipefail

API="http://127.0.0.1:5001"

echo "Submitting API snippet..."

RESPONSE=$(curl -fsS -X POST "$API/snippet" \
  -H "Content-Type: application/json" \
  -d '[{
    "title":"Application Programming Interface",
    "url":"https://en.wikipedia.org/wiki/API",
    "date":"2026-12-20",
    "snippet":"An API is a connection between computers or computer programs. It provides services to other software components through defined interfaces. APIs hide internal implementation details, expose consistent functionality and enable interoperability. Web APIs allow communication between computers over the internet."
  }]')

echo "$RESPONSE" | python3 -m json.tool

JOB_ID=$(echo "$RESPONSE" | python3 -c \
  'import json,sys; print(json.load(sys.stdin)["job_id"])')

echo "Waiting for processing: $JOB_ID"

for i in $(seq 1 60); do
    STATUS=$(curl -fsS "$API/job_status/$JOB_ID")

    if echo "$STATUS" | grep -q '"ended_at"'; then
        break
    fi

    sleep 2
done

echo "Searching knowledge base through AFM..."

curl -fsS -X POST "$API/search" \
  -H "Content-Type: application/json" \
  -d '{
    "query":"Explain what an API is, its purpose and how it enables interoperability."
  }' | python3 -m json.tool
