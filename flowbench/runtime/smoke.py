"""Trusted built-in fixtures only; user submissions never load here."""
import asyncio
import importlib.metadata
import json
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path

from flowbench.adapters.tasks import prepare_public
from flowbench.gateway.mock import mock_server
from flowbench.harnesses.mock_agent import MockAgent
from flowbench.io import ROOT, read_json, sha256, tree_hash, write_json
from .workflow import validate_workflow

GROUPS = {"B0": None, "B1": None, "B2": "generic", "W-claude": "claude", "W-mixed": "mixed"}


async def native_mock_flow(flow_path, task, metadata, endpoint, workspace, trace):
    # Caller MUST establish trust or container isolation before reaching this loader.
    from hmz.sdk import fakes
    drivers = {}
    for role, backend in metadata["roles"].items():
        agent = MockAgent(backend, endpoint, workspace, trace, role)
        drivers[role] = fakes.FakeAgentDriver(harness=backend, model="deepseek-flash", reply=agent.reply)
    await fakes.run_fake(str(flow_path), task, agents=drivers,
                         local=fakes.FakeEnvDriver(workdir=str(workspace)))
    trace.append({"event": "sessions_closed", "counts": {role: len(driver.sessions) for role, driver in drivers.items()},
                  "all_closed": all(s.closed for driver in drivers.values() for s in driver.sessions)})


def run_trial(output, group, trial_index, fault=None, sealed_workflow=None):
    if group not in GROUPS:
        raise ValueError("unknown smoke group")
    run_id = uuid.uuid4().hex
    run_dir = Path(output) / run_id
    run_dir.mkdir(parents=True, exist_ok=False)
    task_dir = ROOT / "task_registry/dev/smoke-code"
    bundle = prepare_public(task_dir, run_dir / "input", ROOT / "manuals/flowbench-manual.md")
    workspace = run_dir / "workspace"
    shutil.copytree(bundle / "initial", workspace)
    manifest = read_json(task_dir / "manifest.json")
    task = (bundle / "public/instruction.md").read_text()
    resources = manifest["resources"]
    result = {"schema_version": 1, "experiment_id": "mock-smoke-v1", "run_id": run_id,
              "mode": "mock", "group": group, "task_format": "harbor", "task_id": manifest["task_id"], "trial_index": trial_index,
              "harbor_task_sha256": tree_hash(task_dir), "harbor_execution": "fixture-local-projection",
              "source_revision": "v1", "protocol_version": "flowbench-v1-draft", "planner_model": "fixture-no-planner",
              "executor_requested_model": "deepseek-flash", "executor_reported_model": "deepseek-flash",
              "harness_mode": "humanize-fake-driver" if GROUPS[group] else "http-tool-loop-fixture",
              "harness_versions": {"humanize": importlib.metadata.version("hmz")}, "environment_digest": "local-development-only",
              "input_package_hash": tree_hash(bundle), "manual_sha256": sha256(bundle / "manual.md"),
              "initial_state_hash": tree_hash(workspace), "workflow_sha256": None,
              "status": "failed", "failure_category": None, "success": 0, "raw_score": 0.0,
              "plan_cost": 0.0, "execution_cost": 0.0, "metered_tool_cost": 0.0, "total_cost": 0.0,
              "plan_wall_s": 0.0, "validation_wall_s": 0.0, "execution_wall_s": 0.0, "evaluation_wall_s": 0.0,
              "compute_usage": None, "usage_kind": "synthetic", "resources": resources}
    trace = []
    validate_start = time.monotonic()
    name = GROUPS[group]
    path = ROOT / "baselines" / f"{name}.py" if name else None
    if sealed_workflow:
        if not path or sha256(sealed_workflow) != sha256(path):
            raise ValueError("local smoke can execute only exact repository-owned fixture flows; use Docker for submissions")
        path = Path(sealed_workflow)
    metadata = validate_workflow(path) if path else None
    if path:
        shutil.copyfile(path, run_dir / "workflow.py")
        result["workflow_sha256"] = sha256(path)
        path = run_dir / "workflow.py"
    result["validation_wall_s"] = time.monotonic() - validate_start
    with mock_server(ledger=run_dir / "gateway.jsonl", max_requests=resources["max_requests"],
                     max_output_tokens=resources["max_output_tokens"], concurrency=resources["max_model_concurrency"], fault=fault) as (endpoint, state):
        start = time.monotonic()
        try:
            if path:
                work = native_mock_flow(path, task, metadata, endpoint, workspace, trace)
            else:
                work = MockAgent("claude" if group == "B1" else "dsh", endpoint, workspace, trace, "baseline").reply(task)
            asyncio.run(asyncio.wait_for(work, timeout=resources["wall_time_limit_s"]))
        except TimeoutError:
            result["failure_category"] = "budget_exhausted"
        except Exception as e:
            result["failure_category"] = "runtime_error"
            result["error"] = f"{type(e).__name__}: {e}"
        result["execution_wall_s"] = time.monotonic() - start
    records = state.records
    if any(r.get("status") == 403 for r in records):
        result["failure_category"] = "budget_exhausted" if any("budget" in r.get("error", "") for r in records) else "policy_violation"
    # Fresh verifier process; its fixture-specific evaluator never imports submitted code.
    start = time.monotonic()
    try:
        verifier = task_dir / "tests/verify.py"
        verification = subprocess.run([sys.executable, "-I", str(verifier), str(workspace / "calculator.py"), str(run_dir / "reward.txt")], capture_output=True, text=True, timeout=10, check=True)
        verdict = json.loads(verification.stdout)
        write_json(run_dir / "verifier.json", verdict)
        if not result["failure_category"]:
            result.update(success=verdict["success"], raw_score=verdict["raw_score"])
            if not verdict["success"]:
                result["failure_category"] = "verification_failed"
        result["verifier_version"] = verdict["verifier_version"]
        result["verifier_sha256"] = sha256(verifier)
    except (subprocess.SubprocessError, ValueError, OSError) as e:
        result["failure_category"] = "infrastructure_error"
        result["error"] = str(e)
    result["evaluation_wall_s"] = time.monotonic() - start
    result.update(status="succeeded" if result["success"] else "failed",
                  input_tokens=sum(r["input_tokens"] for r in records), output_tokens=sum(r["output_tokens"] for r in records),
                  cached_tokens=0, request_count=len(records), peak_model_concurrency=state.peak,
                  artifact_hash=tree_hash(workspace))
    result["online_wall_s"] = result["plan_wall_s"] + result["validation_wall_s"] + result["execution_wall_s"]
    write_json(run_dir / "trace.json", trace)
    write_json(run_dir / "result.json", result)
    return result


def run_smoke(output, repeats=1, groups=None):
    if repeats <= 0:
        raise ValueError("repeats must be positive")
    records = []
    # Interleave groups, keeping the same initial state for every independent trial.
    for trial in range(repeats):
        for group in groups or GROUPS:
            records.append(run_trial(output, group, trial))
    return records

