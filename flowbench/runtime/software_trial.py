"""Run a sealed native flow through Harbor's original software task lifecycle."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import toml
from flowbench.io import ROOT, read_json, write_json


def run(task, submission, output, *, seconds=120, mode='mock', executor=None):
    task, submission, output = [Path(p).resolve() for p in (task, submission, output)]
    executor = executor or {}
    manifest = read_json(task / 'manifest.json')
    build = read_json(ROOT / 'results/original-builds' / task.parent.name / task.name / 'result.json')
    if build['status'] != 'built': raise ValueError('original task images are not built')
    receipt = read_json(submission / 'receipt.json')
    output.mkdir(parents=True, exist_ok=False)
    staged = output / 'task'
    shutil.copytree(task, staged, symlinks=True)
    config = toml.loads((staged / 'task.toml').read_text())
    config['environment'].update(docker_image=build['images']['agent']['id'], network_mode='no-network')
    config['environment'].pop('allowed_hosts', None)
    for phase in ['agent', 'verifier', 'solution']:
        config.setdefault(phase, {})['network_mode'] = 'no-network'
        config[phase].pop('allowed_hosts', None)
    config['agent']['timeout_sec'] = seconds
    for step in config.get('steps', []):
        # Harbor 0.25's step default (600s) otherwise shadows the explicit
        # task-level verifier timeout. Materialize the original inheritance.
        step.setdefault('verifier', {}).setdefault('timeout_sec', config['verifier']['timeout_sec'])
    if config['verifier'].get('environment_mode') == 'separate':
        config['verifier'].setdefault('environment', {}).update(docker_image=build['images']['verifier']['id'], network_mode='no-network')
    elif config.get('steps'):
        # Harbor snapshots these artifacts between phases. Future instructions
        # and tests stay controller-side; the agent workspace persists unchanged.
        config['verifier']['environment_mode'] = 'separate'
        config['verifier']['environment'] = {'network_mode': 'no-network'}
        config['artifacts'] = ['/app/', '/usr/local/bin/']
    elif manifest['protocol']['submission_kind'] == 'lean':
        config['verifier']['environment_mode'] = 'separate'
        config['verifier']['environment'] = {'network_mode': 'no-network'}
        config['artifacts'] = ['/app/proofs.json']
    else:
        config['verifier']['environment_mode'] = 'separate'
        config['verifier']['environment'] = {'network_mode': 'no-network'}
        config['artifacts'] = ['/app/']
    # For originally shared graders Harbor inherits the resolved agent image
    # and uploads tests. An explicit verifier image means bundled tests, so
    # reserve that setting for the upstream separate-verifier image above.
    (staged / 'task.toml').write_text(toml.dumps(config))
    limits = dict(manifest['resources'])
    limits['wall_time_limit_s'] = seconds
    portable = ROOT / 'deployment/python-runtime/cpython-3.12.12-linux-x86_64-gnu'
    with tempfile.TemporaryDirectory(prefix='fb-native-', dir='/tmp') as temp:
        Path(temp).chmod(0o755)
        kwargs = {'workflow_path': str(submission / 'workflow.py'), 'workflow_sha256': receipt['workflow_sha256'],
                  'gateway_dir': temp, 'audit_dir': str(output / 'trusted'), 'limits': limits, 'mode': mode,
                  'executor_model': executor.get('model', 'deepseek-flash'),
                  'executor_base_url': executor.get('base_url', 'https://api.deepseek.com')}
        job = {'job_name': 'native-flow', 'jobs_dir': str(output / 'jobs'), 'n_concurrent_trials': 1,
               'retry': {'max_retries': 0},
               'environment': {'import_path': 'flowbench.adapters.harbor_native:NativeDockerEnvironment', 'delete': True,
                               'kwargs': {'gateway_dir': temp, 'flowbench_runtime': str(portable)}},
               'agents': [{'import_path': 'flowbench.adapters.harbor_native:HarborNativeFlowAgent', 'kwargs': kwargs}],
               'tasks': [{'path': str(staged)}]}
        write_json(output / 'job.json', job)
        cmd = [str(ROOT / '.venv/bin/harbor'), 'run', '-c', str(output / 'job.json')]
        if os.geteuid() != 0: cmd = ['sudo', '-n', *cmd]
        with (output / 'harbor.log').open('w') as log:
            done = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT)
    trials = [read_json(p) for p in (output / 'jobs/native-flow').glob('*/result.json')]
    result = {'mode': mode, 'task_id': manifest['task_id'], 'ranking_eligible': False,
              'workflow_sha256': receipt['workflow_sha256'], 'humanize_fakes': False,
              'cost_usd': 0.0 if mode == 'mock' else None, 'harbor_exit_code': done.returncode, 'trials': trials,
              'integration_passed': len(trials) == 1 and not trials[0].get('exception_info') and
                  not any(s.get('exception_info') for s in (trials[0].get('step_results') or []))}
    result['gateway_failures'] = [r['failure_category'] for p in (output / 'trusted').glob('gateway-*.jsonl')
        for line in p.read_text().splitlines() if (r := json.loads(line)).get('failure_category')]
    write_json(output / 'result.json', result)
    return result
