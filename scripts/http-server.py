from flask import Flask, request, jsonify
from redis import Redis

from rq import Queue, Retry
from rq.job import Job
from rq.exceptions import NoSuchJobError
from rq.registry import FailedJobRegistry, StartedJobRegistry, FinishedJobRegistry

import json
import os
import psutil
import uuid
from datetime import datetime

from worker import embed_snippet 
from helper import decode_redis_data, redis_search, neo4j_search, context_search


app = Flask(__name__, static_folder="ui", static_url_path="/ui")
data_folder = './data'

redis_conn = Redis(
    host=os.getenv("REDIS_HOST", "localhost"),
    port=int(os.getenv("REDIS_PORT", "6379")),
    decode_responses=False
)
queue = Queue('snippet_queue', connection=redis_conn)  # Create Redis-backed queue

if not os.path.exists(data_folder):
    os.makedirs(data_folder)

def _submission_item(data, source_type):
    if not isinstance(data, dict):
        return None, "Each submission must be an object."
    content = data.get("snippet") or data.get("content") or data.get("text") or ""
    if not isinstance(content, str) or not content.strip():
        return None, "Add some text before submitting."
    title = data.get("title") or ("Untitled page" if source_type == "page" else "Untitled snippet")
    return {
        "title": str(title).strip(),
        "url": str(data.get("url") or "").strip(),
        "date": str(data.get("date") or datetime.now().date().isoformat()),
        "snippet": content.strip(),
        "source_type": source_type
    }, None


def _enqueue_submission(data, source_type):
    submissions = data if isinstance(data, list) else [data]
    if not submissions:
        return None, "Add at least one item before submitting."
    items = []
    for submission in submissions:
        item, error = _submission_item(submission, source_type)
        if error:
            return None, error
        items.append(item)

    timestamp = datetime.now().strftime('%Y%m%d%H%M%S%f')
    filename = os.path.join(
        data_folder, f'{source_type}_{timestamp}_{uuid.uuid4().hex[:8]}.json'
    )
    with open(filename, 'w') as f:
        json.dump(data, f, ensure_ascii=False)
    job = queue.enqueue(
        embed_snippet,
        items,
        timestamp,
        retry=Retry(max=3, interval=[10, 30, 60])
    )
    return job.id, None


@app.route('/', methods=['GET'])
def home():
    return app.send_static_file("index.html")


@app.route('/snippet', methods=['POST'])
def snippet():
    job_id, error = _enqueue_submission(request.get_json(silent=True), "snippet")
    if error:
        return jsonify({"error": error}), 400
    return jsonify({
        "message": "Snippet queued for processing",
        "job_id": job_id
    }), 202

@app.route('/page', methods=['POST'])
def page():
    job_id, error = _enqueue_submission(request.get_json(silent=True), "page")
    if error:
        return jsonify({"error": error}), 400
    return jsonify({
        "message": "Page queued for processing",
        "job_id": job_id
    }), 202


def _json_field(value, fallback):
    if not value:
        return fallback
    try:
        return json.loads(value)
    except (TypeError, ValueError):
        return fallback


def _public_document(doc_id, raw):
    data = decode_redis_data(raw)
    return {
        "id": doc_id,
        "title": data.get("title", ""),
        "url": data.get("url", ""),
        "date": data.get("date", ""),
        "content": data.get("snippet", ""),
        "source_type": data.get("source_type", "snippet"),
        "pipeline_stage": data.get("pipeline_stage", "unknown"),
        "pipeline_error": data.get("pipeline_error", ""),
        "pipeline_updated_at": data.get("pipeline_updated_at", ""),
        "parent_id": data.get("parent_id", ""),
        "chunk_index": data.get("chunk_index", ""),
        "named_entities": _json_field(data.get("named_entities"), {}),
        "relations": _json_field(data.get("relations"), {})
    }


@app.route('/documents', methods=['GET'])
def documents():
    try:
        limit = min(max(int(request.args.get("limit", 100)), 1), 500)
    except ValueError:
        return jsonify({"error": "Limit must be a number."}), 400
    records = []
    for key in redis_conn.scan_iter(match="doc:*"):
        raw = redis_conn.hgetall(key)
        if not raw:
            continue
        doc_id = key.decode("utf-8") if isinstance(key, bytes) else str(key)
        doc_id = doc_id.removeprefix("doc:")
        document = _public_document(doc_id, raw)
        if document["content"]:
            records.append(document)
    records.sort(
        key=lambda item: item.get("pipeline_updated_at") or item.get("date") or "",
        reverse=True
    )
    return jsonify({"documents": records[:limit], "count": len(records)}), 200


@app.route('/documents/<doc_id>', methods=['GET'])
def document_detail(doc_id):
    raw = redis_conn.hgetall(f"doc:{doc_id}")
    if not raw or not decode_redis_data(raw).get("snippet"):
        return jsonify({"error": "Document not found."}), 404
    return jsonify({"document": _public_document(doc_id, raw)}), 200

@app.route('/health', methods=['GET'])
def health():
    try:
        # Check Redis connection
        redis_status = redis_conn.ping()

        # Get queue stats
        job_count = len(queue.jobs)  # Jobs in queue
        started_registry = StartedJobRegistry(queue.name, connection=redis_conn)
        active_jobs = len(started_registry.get_job_ids())

        failed_registry = FailedJobRegistry(queue.name, connection=redis_conn)
        failed_jobs = len(failed_registry.get_job_ids())

        finished_registry = FinishedJobRegistry(queue.name, connection=redis_conn)
        completed_jobs = len(finished_registry.get_job_ids())

        # Get system resource usage
        memory_usage = psutil.virtual_memory().percent
        cpu_usage = psutil.cpu_percent(interval=1)

        return jsonify({
            "status": "ok" if redis_status else "unhealthy",
            "queue": {
                "pending_jobs": job_count,
                "active_jobs": active_jobs,
                "failed_jobs": failed_jobs,
                "completed_jobs": completed_jobs
            },
            "system": {
                "cpu_usage": f"{cpu_usage}%",
                "memory_usage": f"{memory_usage}%"
            }
        }), 200

    except Exception as e:
        return jsonify({"status": "error", "message": str(e)}), 500

@app.route('/job_status/<job_id>', methods=['GET'])
def job_status(job_id):
    try:
        job = Job.fetch(job_id, connection=redis_conn)
        result = job.result
        document_ids = result if isinstance(result, list) else ([result] if isinstance(result, str) else [])
        documents = []
        for doc_id in document_ids:
            data = decode_redis_data(redis_conn.hgetall(f"doc:{doc_id}"))
            documents.append({
                "doc_id": doc_id,
                "stage": data.get("pipeline_stage", "unknown"),
                "error": data.get("pipeline_error") or None,
                "updated_at": data.get("pipeline_updated_at")
            })
        return jsonify({
            "job_id": job_id,
            "status": str(job.get_status(refresh=True)),
            "enqueued_at": job.enqueued_at.isoformat() if job.enqueued_at else None,
            "started_at": job.started_at.isoformat() if job.started_at else None,
            "ended_at": job.ended_at.isoformat() if job.ended_at else None,
            "document_ids": document_ids,
            "documents": documents,
            "error": job.exc_info if job.is_failed else None
        }), 200
    except NoSuchJobError:
        return jsonify({"status": "error", "message": "Job not found"}), 404
    except Exception as e:
        print(f"Error fetching job status: {e}")
        return jsonify({"status": "error", "message": str(e)}), 500

@app.route('/failed_jobs', methods=['GET'])
def failed_jobs():
    failed_registry = FailedJobRegistry(queue.name, connection=redis_conn)
    failed_job_ids = failed_registry.get_job_ids()

    return jsonify({
        "failed_jobs": failed_job_ids,
        "count": len(failed_job_ids)
    }), 200


# Endpoint to search for similar documents using Redis
@app.route('/rsearch', methods=['POST'])
def rsearch():
    data = request.json
    query_text = data.get("query")

    if not query_text:
        return jsonify({"error": "Query text is required"}), 400

    try:
        # Compute the embedding for the query
        documents = redis_search(redis_conn, query_text)
        if not documents:
            return jsonify({"message": "No similar documents found"}), 200
        return jsonify({"documents": documents}), 200
    except Exception as e:
        print(f"Error during search: {e}")
        return jsonify({"error": "Search failed"}), 500

@app.route('/nsearch', methods=['POST'])
def nsearch():
    data = request.json
    query_text = data.get("query")

    if not query_text:
        return jsonify({"error": "Query text is required"}), 400

    try:
        # Compute the embedding for the query
        documents = neo4j_search(query_text)
        if not documents:
            return jsonify({"message": "No similar documents found"}), 200
        return jsonify({"documents": documents}), 200
    except Exception as e:
        print(f"Error during search: {e}")
        return jsonify({"error": "Search failed"}), 500

@app.route('/search', methods=['POST'])
def search():
    data = request.json
    query_text = data.get("query")

    if not query_text:
        return jsonify({"error": "Query text is required"}), 400

    try:
        # Compute the embedding for the query
        result = context_search(query_text)
        if not result["completion"]:
            return jsonify({"message": "No results found"}), 200
        return jsonify({"result": result}), 200
    except Exception as e:
        print(f"Error during search: {e}")
        return jsonify({"error": "Search failed"}), 500

@app.before_request
def log_request():
    with open("api_requests.log", "a") as log_file:
        log_file.write(f"{datetime.now()} - {request.method} {request.path}\n")
        
if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
