"""HTTP tool-loop test driver. This does not implement or impersonate DSH."""
import asyncio
import json
import urllib.request
from urllib.parse import urlparse

from flowbench.gateway.policy import MODEL
from flowbench.io import contained

TOOL = {"name": "write_file", "description": "Write a UTF-8 file in the task workspace.",
        "input_schema": {"type": "object", "properties": {"path": {"type": "string"}, "content": {"type": "string"}}, "required": ["path", "content"]}}


def post(base, path, body):
    # Ignore ambient proxy settings and refuse non-loopback destinations in mock mode.
    if urlparse(base).hostname not in {"127.0.0.1", "localhost", "::1"}:
        raise ValueError("mock driver only connects to loopback")
    req = urllib.request.Request(base + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-api-key": "mock-only", "anthropic-version": "2023-06-01"})
    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(req, timeout=10) as response:
        return json.load(response)


class MockAgent:
    def __init__(self, backend, endpoint, workspace, trace, role):
        self.anthropic = backend == "claude"
        self.endpoint, self.workspace, self.trace, self.role = endpoint, workspace, trace, role
        self.histories = {}

    async def reply(self, prompt, *, session=None, **_):
        sid = session.id if session else "baseline"
        messages = self.histories.setdefault(sid, [])
        messages.append({"role": "user", "content": prompt})
        self.trace.append({"event": "prompt", "role": self.role, "session": sid, "text": prompt})
        for _ in range(6):
            tool = TOOL if self.anthropic else {"type": "function", "function": {"name": TOOL["name"], "description": TOOL["description"], "parameters": TOOL["input_schema"]}}
            response = await asyncio.to_thread(post, self.endpoint, "/v1/messages" if self.anthropic else "/v1/chat/completions",
                                              {"model": MODEL, "messages": messages, "tools": [tool], "max_tokens": 1024})
            self.trace.append({"event": "response", "role": self.role, "session": sid, "response": response})
            if self.anthropic:
                messages.append({"role": "assistant", "content": response["content"]})
                calls = [b for b in response["content"] if b["type"] == "tool_use"]
            else:
                message = response["choices"][0]["message"]
                messages.append(message)
                calls = [{"id": c["id"], "name": c["function"]["name"], "input": json.loads(c["function"]["arguments"])} for c in message.get("tool_calls", [])]
            if not calls:
                return " ".join(b.get("text", "") for b in response["content"]) if self.anthropic else message.get("content", "")
            results = []
            for call in calls:
                if call["name"] != "write_file":
                    raise ValueError("unapproved tool")
                args = call["input"]
                target = contained(self.workspace, args["path"])
                # Fixture driver has only one artifact capability; no shell or arbitrary imports.
                if args["path"] != "calculator.py" or len(args["content"]) > 16384:
                    raise ValueError("tool outside fixture capability")
                target.write_text(args["content"])
                self.trace.append({"event": "tool", "role": self.role, "session": sid, "name": call["name"], "arguments": args})
                if self.anthropic:
                    results.append({"type": "tool_result", "tool_use_id": call["id"], "content": "written"})
                else:
                    messages.append({"role": "tool", "tool_call_id": call["id"], "content": "written"})
            if self.anthropic:
                messages.append({"role": "user", "content": results})
        raise RuntimeError("mock tool loop exhausted")

