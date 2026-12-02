"""An ordinary bounded single-agent file-tool loop and an offline scripted model.

No workflow orchestrates the planner. This development harness has only file tools
and AST checks; production CLI harness adapters must provide equivalent accounting.
"""
import ast
import asyncio
import time
from pathlib import Path

from .io import ROOT, contained, read_json, sha256, tree_hash, write_json
from .runtime.submission import seal


class ScriptedPlanner:
    """Test double, explicitly not a benchmarked model."""
    name = "mock-planner-script"
    mode = "mock"

    def __init__(self, replies):
        self.replies = iter(replies)

    async def complete(self, messages):
        return next(self.replies, {"content": "No further response", "tool_calls": []})


async def synthesize(model, bundle, output, rubric=None):
    rubric = rubric or read_json(ROOT / "protocol/rubric.json")
    budget = rubric["planner"]
    for key in ("max_turns", "max_output_tokens", "wall_time_limit_s"):
        value = budget.get(key)
        if key != "max_turns" and value is None:
            continue
        if type(value) is not int or value <= 0:
            raise ValueError(f"invalid planner {key}")
    token_limit, wall_limit = budget.get('max_output_tokens'), budget.get('wall_time_limit_s')
    bundle, output = Path(bundle), Path(output)
    output.mkdir(parents=True, exist_ok=False)
    draft = output / "draft"
    draft.mkdir()
    inventory = '\n'.join(str(p.relative_to(bundle)) for p in sorted(bundle.rglob('*')) if p.is_file())
    messages = [{"role": "user", "content": (bundle / "public/instruction.md").read_text() + "\n\n" + (bundle / "manual.md").read_text() + '\n\nAvailable public files:\n' + inventory +
                 "\nDeliver exactly workflow.py using write_file. Public bundle files and your workflow.py draft may be inspected with read_file. Static syntax checks are allowed. Finish normally or call submit when ready. Task execution, network, executor calls and hidden tests are unavailable."}]
    trace = []
    started = time.monotonic()
    tokens = 0
    receipt = None
    status = "planner_budget_exhausted"
    error = None
    turns = 0
    for turn in range(1, budget["max_turns"] + 1):
        remaining = wall_limit - (time.monotonic() - started) if wall_limit is not None else None
        if (remaining is not None and remaining <= 0) or (token_limit is not None and tokens >= token_limit):
            break
        turns = turn  # Reserve before inference, including failed requests.
        write_json(output / 'planner-progress.json', {'status': 'request_in_flight', 'turn': turn,
                   'completed_output_tokens': tokens, 'wall_s': time.monotonic()-started, 'updated_at': time.time()})
        try:
            if hasattr(model, 'max_output_tokens'):
                model.max_output_tokens = token_limit - tokens if token_limit is not None else None
            response = await asyncio.wait_for(model.complete(messages), timeout=remaining)
        except TimeoutError as exc:
            if remaining is None:
                status, error = 'infrastructure_error', 'provider transport timeout: ' + str(exc)
            break
        except StopIteration:
            break
        except Exception as exc:
            status, error = "infrastructure_error", str(exc)
            break
        trace.append({"turn": turn, "response": response})
        messages.append({"role": "assistant", "content": response})
        # Real adapters must supply provider usage, including compaction/retry calls.
        tokens += response.get("output_tokens", max(1, len(str(response)) // 4))
        if token_limit is not None and tokens > token_limit:
            break
        # A length-limited response may contain only reasoning or incomplete
        # tool JSON. Retain its usage/trace, but never execute or replay it.
        if response.get('finish_reason') == 'length':
            status = 'planner_budget_exhausted' if token_limit is not None else 'provider_output_truncated'
            error = 'provider returned finish_reason=length; partial tools were not executed or replayed'
            break
        if response.get('response_error'):
            status, error = 'invalid_planner_response', response['response_error']
            break
        calls = response.get("tool_calls", [])
        if len(calls) > 16:
            status, error = "planner_policy_violation", "too many tool calls in one turn"
            break
        submitted = False
        for index, call in enumerate(calls):
            call.setdefault('id', f'call_{turn}_{index}')
            name, arguments = call.get("name"), call.get("arguments", {})
            try:
                if name == "read_file":
                    target = (draft / 'workflow.py') if arguments['path'] == 'workflow.py' else contained(bundle, arguments['path'])
                    if target.stat().st_size > 256000:
                        raise ValueError("file too large")
                    answer = target.read_text()
                elif name == "write_file":
                    if arguments["path"] != "workflow.py" or len(arguments["content"].encode()) > 256000:
                        raise ValueError("only workflow.py may be submitted, up to 256KB")
                    (draft / "workflow.py").write_text(arguments["content"])
                    answer = "written"
                elif name == "check_syntax":
                    ast.parse((draft / "workflow.py").read_text())
                    answer = "syntax valid; no execution performed"
                elif name == "submit":
                    submitted = True
                    break
                else:
                    status, error = "planner_policy_violation", f"unavailable tool: {name}"
                    break
                messages.append({"role": "tool", "name": name, "tool_call_id": call['id'], "content": answer})
                trace.append({"turn": turn, "tool": name, "result": answer})
            except (ValueError, KeyError, OSError, SyntaxError) as exc:
                messages.append({"role": "tool", "name": name, "tool_call_id": call['id'], "content": str(exc)})
                trace.append({"turn": turn, "tool": name, "error": str(exc)})
        if status == "planner_policy_violation":
            break
        if submitted or response.get("final") is True:
            if not (draft / "workflow.py").is_file():
                status = "no_submission"
            else:
                receipt = seal(draft / "workflow.py", output / "submission")
                status = "submitted" if receipt["status"] == "validated-not-executed" else "invalid_workflow"
            break
        write_json(output / "planner-trace.json", trace)
    record = {"planner_model": model.name, "harness": "flowbench-basic-file-agent-v2", "harness_class": "ordinary_single_agent",
              "status": status, "error": error, "turns_used": turns, "max_turns": budget["max_turns"],
              "output_tokens": tokens, "wall_s": time.monotonic()-started, "cost": 0.0 if model.mode == 'mock' else None, "mode": model.mode,
              "generation_limits": {"max_turns": budget["max_turns"], "max_output_tokens": token_limit, "wall_time_limit_s": wall_limit},
              "usage": getattr(model, 'usage', []),
              "rubric_id": rubric["rubric_id"], "bundle_sha256": tree_hash(bundle),
              "task_id": read_json(bundle / "manifest.json")["task_id"],
              "workflow_sha256": receipt.get("workflow_sha256") if receipt else None,
              "receipt": receipt}
    write_json(output / "planner.json", record)
    write_json(output / "planner-trace.json", trace)
    write_json(output / 'planner-progress.json', {'status': status, 'turn': turns,
               'completed_output_tokens': tokens, 'wall_s': record['wall_s'], 'updated_at': time.time()})
    return record


def smoke_planner_replies():
    source = (ROOT / "baselines/mixed.py").read_text()
    return [{"tool_calls": [{"name": "write_file", "arguments": {"path": "workflow.py", "content": source}}]},
            {"tool_calls": [{"name": "check_syntax", "arguments": {}}]},
            {"tool_calls": [{"name": "submit", "arguments": {}}], "final": True}]
