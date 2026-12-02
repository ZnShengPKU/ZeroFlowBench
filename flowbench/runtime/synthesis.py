import asyncio
from pathlib import Path

from flowbench.adapters.tasks import prepare_public
from flowbench.io import ROOT, read_json, write_json
from flowbench.planner import ScriptedPlanner, smoke_planner_replies, synthesize
from flowbench.rubric import grade
from .smoke import run_trial


def synthesis_smoke(output):
    output = Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    rubric = read_json(ROOT / "protocol/rubric.json")
    bundle = prepare_public(ROOT / "task_registry/dev/smoke-code", output / "input", ROOT / "manuals/flowbench-manual.md")
    planner = asyncio.run(synthesize(ScriptedPlanner(smoke_planner_replies()), bundle, output / "planner", rubric))
    execution = None
    if planner["status"] == "submitted":
        execution = run_trial(output / "execution", "W-mixed", 0,
                              sealed_workflow=output / "planner/submission/workflow.py")
        execution["planner_model"] = planner["planner_model"]
        execution["group"] = planner["planner_model"]
        execution["plan_wall_s"] = planner["wall_s"]
        execution["online_wall_s"] += planner["wall_s"]
        write_json(output / "execution" / execution["run_id"] / "result.json", execution)
    result = grade(planner, execution, rubric)
    write_json(output / "rubric-result.json", result)
    return {"planner_status": planner["status"], "planner_turns": planner["turns_used"],
            "rubric": result, "output": str(output)}


def native_business_smoke(task, output, protocol='openai'):
    """Full mock planner -> sealed native flow -> real DSH -> original verifier."""
    from flowbench.gateway.mock import mock_server
    from flowbench.gateway.policy import MODEL
    from flowbench.planner_api import APIPlanner
    from flowbench.runtime.business_trial import run
    output = Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    bundle = prepare_public(task, output / 'input', ROOT / 'manuals/flowbench-manual.md')
    with mock_server(ledger=output / 'planner-api.jsonl') as (endpoint, _):
        model = APIPlanner(model=MODEL, base_url=endpoint + '/v1', protocol=protocol, mode='mock')
        planner = asyncio.run(synthesize(model, bundle, output / 'planner'))
    execution = None
    if planner['status'] == 'submitted':
        try:
            execution = run(task, output / 'planner/submission', output / 'execution')
        except Exception as error:
            execution = {'status': 'infrastructure_error', 'error': type(error).__name__ + ': ' + str(error)}
    passed = (planner['status'] == 'submitted' and execution is not None
              and execution['status'] == 'completed' and execution['execution_exit_code'] == 0
              and execution['model_requests'] == 2 and execution['business_calls'] == 1
              and execution['harbor_reward'] == 0
              and execution['workflow_sha256'] == planner['workflow_sha256'])
    result = {'mode': 'mock', 'protocol': protocol, 'integration_passed': passed,
              'ranking_eligible': False, 'cost_usd': 0.0, 'planner': planner, 'execution': execution,
              'note': 'Read-only mock action must fail the task; integration success is not task-solving success.'}
    write_json(output / 'pipeline-result.json', result)
    return result


def native_software_smoke(task, output, protocol='openai', seconds=120):
    from flowbench.gateway.mock import mock_server
    from flowbench.gateway.policy import MODEL
    from flowbench.planner_api import APIPlanner
    from flowbench.runtime.software_trial import run
    output = Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    bundle = prepare_public(task, output / 'input', ROOT / 'manuals/flowbench-manual.md')
    with mock_server(ledger=output / 'planner-api.jsonl') as (endpoint, _):
        model = APIPlanner(model=MODEL, base_url=endpoint + '/v1', protocol=protocol, mode='mock')
        planner = asyncio.run(synthesize(model, bundle, output / 'planner'))
    execution = run(task, output / 'planner/submission', output / 'execution', seconds=seconds) if planner['status'] == 'submitted' else None
    result = {'planner': planner, 'execution': execution, 'integration_passed': bool(execution and execution['integration_passed']),
              'mode': 'mock', 'ranking_eligible': False, 'cost_usd': 0.0}
    write_json(output / 'pipeline-result.json', result)
    return result
