"""One public entry point for keyless qualification and later real model runs."""
import asyncio
import importlib.metadata
from contextlib import nullcontext
import os
from pathlib import Path
import platform

from flowbench.adapters.tasks import prepare_public
from flowbench.gateway.mock import mock_server
from flowbench.gateway.policy import MODEL
from flowbench.io import ROOT, read_json, sha256, write_json, package_hash
from flowbench.planner import synthesize
from flowbench.planner_api import APIPlanner
from flowbench.rubric import grade

BUSINESS = {'automationbench', 'bizagentbench', 'saas-bench'}


def preflight(config, task):
    mode = config.get('mode', 'mock')
    if mode not in {'mock', 'live'}:
        raise ValueError('mode must be mock or live')
    task = Path(task).resolve()
    manifest = read_json(task / 'manifest.json')
    group = manifest['source']['benchmark']
    if platform.system() != 'Linux' or platform.machine() not in {'x86_64', 'amd64'}:
        raise ValueError('native task execution requires the prepared x86-64 Linux host')
    if group not in BUSINESS:
        built = read_json(ROOT / 'results/original-builds' / task.parent.name / task.name / 'result.json')
        if built.get('status') != 'built':
            raise ValueError('task images have not been built')
    if mode == 'live':
        if os.geteuid() != 0:
            raise ValueError('run the trusted controller with sudo preserving only the configured API key environment variables')
        if os.environ.get('FLOWBENCH_ENABLE_LIVE') != '1':
            raise ValueError('live inference requires FLOWBENCH_ENABLE_LIVE=1')
        frozen = read_json(ROOT / 'experiments/prekey-lock.json')
        if frozen['runtime_sha256'] != package_hash(ROOT / 'flowbench') or frozen['requirements_sha256'] != sha256(ROOT / 'requirements.lock'):
            raise ValueError('qualified runtime or dependency lock changed')
        if frozen['rubric_sha256'] != sha256(ROOT / 'protocol/rubric.json') or frozen['manual_sha256'] != sha256(ROOT / 'manuals/flowbench-manual.md'):
            raise ValueError('protocol changed after qualification')
        if frozen['manual_archive_sha256'] != package_hash(ROOT / 'manuals/upstream'):
            raise ValueError('archived public reference changed after qualification')
        if any(package_hash(ROOT / path) != digest for path, digest in frozen['upstream_runtime_sha256'].items()):
            raise ValueError('upstream business runtime changed after qualification')
        if any(importlib.metadata.version(name) != version for name, version in frozen['versions'].items()):
            raise ValueError('controller dependency version differs from qualification')
        pin = next((t for t in frozen['tasks'] if t['task_id'] == manifest['task_id']), None)
        if not pin or not pin['ready'] or pin['manifest_sha256'] != sha256(task / 'manifest.json'):
            raise ValueError('task has not passed the frozen pre-key readiness gate')
        if pin['package_sha256'] != package_hash(task):
            raise ValueError('task assets changed after qualification')
        if group not in BUSINESS and pin['images'] != built['images']:
            raise ValueError('task image identity changed after qualification')
        if config['planner']['model'].startswith('SET_'):
            raise ValueError('set the tested planner model ID before live execution')
        required = [config['planner'].get('key_env', 'PLANNER_API_KEY'), 'DEEPSEEK_API_KEY']
        if group == 'bizagentbench': required.append(config['customer']['api_key_env'])
        if any(not os.environ.get(key) for key in required):
            raise ValueError('missing configured API key environment variable')
        if config['executor'] != frozen['executor']:
            raise ValueError('fixed executor model differs from the frozen protocol')
        if group == 'bizagentbench' and config['customer'] != frozen['customer']:
            raise ValueError('fixed customer configuration differs from the frozen protocol')
    return manifest


def normalized_execution(execution, manifest, mode):
    common = dict(execution, task_id=manifest['task_id'], task_format='harbor', mode=mode)
    failures = execution.get('gateway_failures', [])
    if failures:
        category = 'infrastructure_error' if 'infrastructure_error' in failures else failures[0]
        common.update(failure_category=category, success=False, raw_score=0 if category != 'infrastructure_error' else None)
        return common
    if manifest['source']['benchmark'] in BUSINESS:
        common['failure_category'] = ('infrastructure_error' if execution['status'] != 'completed' else
            'budget_exhausted' if not execution.get('budget_compliant', True) else
            'budget_exhausted' if execution['execution_exit_code'] == 124 else
            'runtime_error' if execution['execution_exit_code'] != 0 else None)
        return common
    trials = execution.get('trials', [])
    trial = trials[0] if len(trials) == 1 else {}
    error = trial.get('exception_info')
    step_errors = [s.get('exception_info') for s in trial.get('step_results', []) or []]
    rewards = (trial.get('verifier_result') or {}).get('rewards') or {}
    reward = rewards.get('reward')
    errors = [e for e in [error, *step_errors] if e]
    if errors and all(e.get('exception_type') == 'AgentTimeoutError' or
        e.get('exception_message', '').startswith(('native Humanize execution failed', 'shared multi-stage executor budget exhausted')) for e in errors):
        common.update(failure_category='budget_exhausted' if any(e.get('exception_type') == 'AgentTimeoutError' or 'budget exhausted' in e.get('exception_message','') for e in errors) else 'runtime_error', success=False, raw_score=reward if reward is not None else 0)
        return common
    expected_steps = manifest.get('protocol', {}).get('steps', 1)
    incomplete = expected_steps > 1 and len(trial.get('step_results') or []) != expected_steps
    if error or any(step_errors) or reward is None or rewards.get('valid') == 0 or incomplete:
        # Retain complete native exception records; never turn a broken grader
        # into a zero model score. Runtime adjudication remains visible to audit.
        common.update(failure_category='infrastructure_error', success=False, raw_score=None)
    else:
        common.update(failure_category=None, success=reward == 1, raw_score=reward)
    return common


def run(config_path, task, output, *, seconds=None):
    config = read_json(config_path)
    manifest = preflight(config, task)
    mode = config.get('mode', 'mock')
    if mode == 'live' and seconds is not None:
        raise ValueError('live runs use the frozen per-task execution budget')
    output = Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    # Configuration contains environment variable NAMES, never their values.
    write_json(output / 'config.json', config)
    bundle = prepare_public(task, output / 'input', ROOT / 'manuals/flowbench-manual.md')
    endpoint_context = mock_server(ledger=output / 'planner-api.jsonl', response_token_limit=read_json(ROOT / 'protocol/rubric.json')['planner']['max_output_tokens']) if mode == 'mock' else nullcontext((None, None))
    with endpoint_context as (endpoint, _):
        settings = dict(config['planner'])
        if mode == 'mock': settings.update(model=MODEL, base_url=endpoint + '/v1')
        model = APIPlanner(**settings, mode=mode)
        planner = asyncio.run(synthesize(model, bundle, output / 'planner'))
    if planner['status'] == 'submitted':
        from flowbench.runtime.workflow import validate_workflow
        roles = validate_workflow(output / 'planner/submission/workflow.py')['roles']
        if set(roles.values()) != {'dsh'}:
            planner.update(status='invalid_workflow', error='the frozen profile permits native DSH roles only')
            write_json(output / 'planner/planner.json', planner)
    execution = None
    if planner['status'] == 'submitted':
        try:
            common = dict(mode=mode, seconds=seconds or manifest['resources']['wall_time_limit_s'], executor=config['executor'])
            if manifest['source']['benchmark'] in BUSINESS:
                from flowbench.runtime.business_trial import run as execute
                common['customer'] = config.get('customer')
                if mode == 'live': common['image'] = read_json(ROOT / 'experiments/prekey-lock.json')['runner_image']
            else:
                from flowbench.runtime.software_trial import run as execute
            raw = execute(task, output / 'planner/submission', output / 'execution', **common)
            execution = normalized_execution(raw, manifest, mode)
        except Exception as error:
            execution = {'mode': mode, 'task_id': manifest['task_id'], 'task_format': 'harbor',
                         'failure_category': 'infrastructure_error', 'error': type(error).__name__ + ': ' + str(error)}
    verdict = grade(planner, execution, read_json(ROOT / 'protocol/rubric.json'))
    result = {'mode': mode, 'task_id': manifest['task_id'], 'planner': planner, 'execution': execution,
              'rubric': verdict, 'ranking_eligible': False, 'audit_status': 'mock-excluded' if mode == 'mock' else 'trace-review-required',
              'cost_usd': 0.0 if mode == 'mock' else None}
    write_json(output / 'pipeline-result.json', result)
    return result
