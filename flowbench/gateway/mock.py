"""Deterministic OpenAI/Anthropic HTTP fixture, including tool use and SSE.

This is deliberately not a language model. Scripted answers are development
fixtures; its usage numbers are estimates and every recorded cost is zero.
"""
import contextlib
import hashlib
import json
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from .policy import MODEL, PolicyError, validate_request

PATCH = {"path": "calculator.py", "content": "def add(a, b):\n    return a + b\n"}


class MockState:
    def __init__(self, ledger=None, max_requests=1000, max_output_tokens=100000, concurrency=4, fault=None, response_token_limit=8192):
        self.ledger = Path(ledger) if ledger else None
        self.max_requests = max_requests
        self.max_output_tokens = max_output_tokens
        self.response_token_limit = response_token_limit
        self.semaphore = threading.BoundedSemaphore(concurrency)
        self.lock = threading.Lock()
        self.records = []
        self.admitted = 0
        self.output_tokens = 0
        self.active = 0
        self.peak = 0
        self.fault = fault

    def record(self, record):
        with self.lock:
            self.records.append(record)
            if self.ledger:
                self.ledger.parent.mkdir(parents=True, exist_ok=True)
                with self.ledger.open("a") as f:
                    f.write(json.dumps(record, ensure_ascii=False) + "\n")


def answer(body, anthropic):
    last = body["messages"][-1]
    finished = last.get("role") == "tool" or any(
        isinstance(x, dict) and x.get("type") == "tool_result"
        for x in (last.get("content") if isinstance(last.get("content"), list) else []))
    names = [t.get("name") if anthropic else t.get("function", {}).get("name") for t in body.get("tools", [])]
    patch = PATCH
    if 'submit' in names:
        patch = {'path': 'workflow.py', 'content': (Path(__file__).resolve().parents[2] / 'baselines/default_dsh.py').read_text()}
    tool = "write_file" in names and not finished
    choice = body.get("tool_choice")
    if choice == "none" or (isinstance(choice, dict) and choice.get("type") == "none"):
        tool = False
    ident = "msg_" + uuid.uuid4().hex
    text = "Mock fixture completed; verify the submitted artifact independently."
    inp = max(1, len(json.dumps(body["messages"])) // 4)
    out = max(1, len(json.dumps(patch) if tool else text) // 4)
    limit = body.get("max_completion_tokens", body.get("max_tokens", 8192))
    truncated = out > limit
    if truncated:
        tool, text, out = False, text[:limit * 4], limit
    if anthropic:
        content = [{"type": "tool_use", "id": "tool_" + uuid.uuid4().hex, "name": "write_file", "input": patch}] if tool else [{"type": "text", "text": text}]
        result = {"id": ident, "type": "message", "role": "assistant", "model": MODEL,
                  "content": content, "stop_reason": "max_tokens" if truncated else ("tool_use" if tool else "end_turn"), "stop_sequence": None,
                  "usage": {"input_tokens": inp, "output_tokens": out}}
    else:
        message = {"role": "assistant", "content": None if tool else text}
        if tool:
            message["tool_calls"] = [{"id": "call_" + uuid.uuid4().hex, "type": "function", "function": {"name": "write_file", "arguments": json.dumps(patch)}}]
        result = {"id": ident, "object": "chat.completion", "created": int(time.time()), "model": MODEL,
                  "choices": [{"index": 0, "message": message, "finish_reason": "length" if truncated else ("tool_calls" if tool else "stop")}],
                  "usage": {"prompt_tokens": inp, "completion_tokens": out, "total_tokens": inp + out}}
    return result, inp, out


def sse_events(result, anthropic, include_usage=False):
    if anthropic:
        initial = {**result, "content": [], "stop_reason": None, "usage": {"input_tokens": result["usage"]["input_tokens"], "output_tokens": 0}}
        yield "message_start", {"type": "message_start", "message": initial}
        for i, block in enumerate(result["content"]):
            tool = block["type"] == "tool_use"
            start = {**block, "input": {}} if tool else {"type": "text", "text": ""}
            yield "content_block_start", {"type": "content_block_start", "index": i, "content_block": start}
            delta = {"type": "input_json_delta", "partial_json": json.dumps(block["input"])} if tool else {"type": "text_delta", "text": block["text"]}
            yield "content_block_delta", {"type": "content_block_delta", "index": i, "delta": delta}
            yield "content_block_stop", {"type": "content_block_stop", "index": i}
        yield "message_delta", {"type": "message_delta", "delta": {"stop_reason": result["stop_reason"], "stop_sequence": None}, "usage": {"output_tokens": result["usage"]["output_tokens"]}}
        yield "message_stop", {"type": "message_stop"}
    else:
        base = {k: result[k] for k in ("id", "created", "model")}
        base["object"] = "chat.completion.chunk"
        msg = result["choices"][0]["message"]
        delta = dict(msg)
        if "tool_calls" in delta:
            delta["tool_calls"] = [{"index": i, **t} for i, t in enumerate(delta["tool_calls"])]
        yield None, {**base, "choices": [{"index": 0, "delta": delta, "finish_reason": None}]}
        yield None, {**base, "choices": [{"index": 0, "delta": {}, "finish_reason": result["choices"][0]["finish_reason"]}]}
        if include_usage:
            yield None, {**base, "choices": [], "usage": result["usage"]}
        yield None, "[DONE]"


def handler(state):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def send_json(self, status, data):
            content = json.dumps(data).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(content)))
            self.end_headers()
            self.wfile.write(content)

        def do_GET(self):
            if self.path == "/health":
                self.send_json(200, {"status": "ok", "mode": "mock", "upstream_enabled": False})
            elif self.path == "/v1/models":
                self.send_json(200, {"object": "list", "data": [{"id": MODEL, "object": "model", "created": 0, "owned_by": "flowbench-mock"}]})
            else:
                self.send_json(404, {"error": {"message": "unsupported endpoint"}})

        def do_POST(self):
            started = time.monotonic()
            record = {"request_id": uuid.uuid4().hex, "mode": "mock", "path": self.path,
                      "input_tokens": 0, "output_tokens": 0, "cached_tokens": 0, "cost_usd": 0.0,
                      "usage_kind": "synthetic", "executor_reported_model": None}
            acquired = False
            try:
                self.connection.settimeout(10)
                length = int(self.headers.get("Content-Length", "0"))
                if not 0 < length <= 1_000_000:
                    raise PolicyError("invalid request length")
                raw = self.rfile.read(length)
                body = json.loads(raw)
                record["request_sha256"] = hashlib.sha256(raw).hexdigest()
                record["executor_requested_model"] = body.get("model") if isinstance(body, dict) else None
                validate_request(self.path, body, response_token_limit=state.response_token_limit)
                acquired = state.semaphore.acquire(blocking=False)
                if not acquired:
                    self.send_json(429, {"error": {"type": "concurrency_limit", "message": "concurrency exceeded"}})
                    record["status"] = 429
                    return
                with state.lock:
                    state.active += 1
                    state.peak = max(state.peak, state.active)
                    if state.admitted >= state.max_requests:
                        raise PolicyError("request budget exhausted")
                    state.admitted += 1
                if state.fault == "rate_limit":
                    record["status"] = 429
                    self.send_json(429, {"error": {"type": "rate_limit_error", "message": "injected failure"}})
                    return
                anthropic = "/messages" in self.path
                result, inp, out = answer(body, anthropic)
                if self.path.endswith("count_tokens"):
                    result, out = {"input_tokens": inp}, 0
                with state.lock:
                    if state.output_tokens + out > state.max_output_tokens:
                        raise PolicyError("output token budget exhausted")
                    state.output_tokens += out
                record.update(input_tokens=inp, output_tokens=out, executor_reported_model=MODEL, status=200)
                if body.get("stream") and not self.path.endswith("count_tokens"):
                    self.send_response(200)
                    self.send_header("Content-Type", "text/event-stream")
                    self.send_header("Cache-Control", "no-cache")
                    self.end_headers()
                    for event, data in sse_events(result, anthropic, body.get("stream_options", {}).get("include_usage", False)):
                        payload = data if isinstance(data, str) else json.dumps(data)
                        self.wfile.write(((f"event: {event}\n" if event else "") + f"data: {payload}\n\n").encode())
                        self.wfile.flush()
                else:
                    self.send_json(200, result)
            except (ValueError, TypeError) as e:
                record.update(status=403 if isinstance(e, PolicyError) else 400, error=str(e))
                self.send_json(record["status"], {"type": "error", "error": {"type": "invalid_request_error", "message": str(e)}})
            except (BrokenPipeError, ConnectionResetError, TimeoutError):
                record.update(status=499, error="client disconnected")
            finally:
                if acquired:
                    with state.lock:
                        state.active -= 1
                    state.semaphore.release()
                record["wall_s"] = time.monotonic() - started
                # Headers and prompt bodies are intentionally not written to the ledger.
                state.record(record)
    return Handler


@contextlib.contextmanager
def mock_server(host="127.0.0.1", port=0, **kwargs):
    state = MockState(**kwargs)
    server = ThreadingHTTPServer((host, port), handler(state))
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield f"http://{host}:{server.server_port}", state
    finally:
        server.shutdown()
        server.server_close()
        thread.join()

