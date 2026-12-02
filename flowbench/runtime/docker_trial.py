"""Harbor-task execution with a stopped agent and a fresh, trusted verifier image."""
import json
import os
import shutil
import subprocess
import time
import tempfile
import uuid
from pathlib import Path

from flowbench.gateway.executor import Gateway
from flowbench.io import ROOT, read_json, sha256, write_json
from flowbench.runtime.workflow import validate_workflow

EXPORTS = {
    'cancel-async-tasks': ['/app/run.py'],
    'llm-inference-batching-scheduler': ['/app/task_file/output_data'],
    'schemelike-metacircular-eval': ['/app/eval.scm'],
    'db-wal-recovery': ['/app/recovered.json'],
    'cobol-modernization': ['/app/program.py'],
    'write-compressor': ['/app/data.comp'],
    'query-optimize': ['/app/sol.sql'],
    'fix-code-vulnerability': ['/app/bottle.py'],
    'modernize-scientific-stack': ['/app/analyze_climate_modern.py', '/app/requirements.txt', '/app/pyproject.toml'],
    'financial-document-processor': ['/app/documents', '/app/invoices', '/app/other'],
    'multi-source-data-merger': ['/app/merged_users.parquet', '/app/conflicts.json'],
}


def exports_for(task):
    group = task.parent.name
    if group == 'dabstep': return ['/app/answer.txt']
    if group == 'spreadsheetbench': return ['/app/output']
    if group == 'codepde': return ['/app/solver.py']
    if group in {'putnam', 'research-math'}: return ['/app/proofs.json']
    if task.name == 'smoke-code': return ['/app/calculator.py']
    if task.name in EXPORTS: return EXPORTS[task.name]
    raise ValueError('fresh-verifier artifact export not yet qualified for ' + task.name)


def run_trial(task, submission, output, *, mode='mock', model='deepseek-flash', seconds=None, fixture=False, build_record=None):
    task, submission, output = Path(task).resolve(), Path(submission).resolve(), Path(output).resolve()
    manifest = read_json(task / 'manifest.json')
    workflow = submission / 'workflow.py'
    receipt = read_json(submission / 'receipt.json')
    if sha256(workflow) != receipt['workflow_sha256']: raise ValueError('sealed workflow changed')
    metadata = validate_workflow(workflow)
    if set(metadata['roles'].values()) != {'dsh'}: raise ValueError('DSH-only pilot; unsupported backend must not silently fall back')
    exports = exports_for(task)
    build = read_json(build_record or ROOT / 'results/builds' / task.parent.name / task.name / 'result.json')
    if build['status'] != 'built': raise ValueError('task image not built')
    if mode == 'live' and not all(manifest['qualification'][key] for key in ['harbor_schema', 'assets_complete', 'image_built', 'negative_control', 'oracle']):
        raise ValueError('live pilot requires successful task qualification')
    limits = manifest['resources']
    seconds = min(seconds or limits['wall_time_limit_s'], limits['wall_time_limit_s'])
    output.mkdir(parents=True, exist_ok=False)
    (output / 'artifacts').mkdir()
    # Only this gateway socket directory is mounted. Ledger and results stay on host.
    socket_temp = tempfile.TemporaryDirectory(prefix='fb-gw-', dir='/tmp')
    socket_dir = Path(socket_temp.name)
    socket_dir.chmod(0o755)
    gateway = Gateway(socket_path=socket_dir / 'inference.sock', ledger=output / 'gateway.jsonl', model=model, mode=mode, max_requests=limits['max_requests'], max_output_tokens=limits['max_output_tokens'], concurrency=limits['max_model_concurrency'], fixture=fixture)
    docker = ['docker'] if os.geteuid() == 0 else ['sudo', '-n', 'docker']
    agent_name, verifier_name = ['flowbench-' + uuid.uuid4().hex for _ in range(2)]
    started = time.monotonic()

    def call(args, *, timeout=120, check=True):
        result = subprocess.run(docker + args, capture_output=True, text=True, timeout=timeout)
        if check and result.returncode: raise RuntimeError(result.stderr[-4000:])
        return result

    def create(name, image, mounts=()):
        args = ['create', '--name', name, '--network=none', '--cap-drop=ALL', '--security-opt=no-new-privileges', '--pids-limit=512', '--cpus=' + str(limits['cpu_limit']), '--memory=' + str(int(limits['memory_limit_gb'] * 1024)) + 'm', '--tmpfs=/tmp:rw,exec,nosuid,nodev,size=1g', '--workdir=/app']
        for source, target, readonly in mounts:
            args += ['--mount', f'type=bind,src={source},dst={target}' + (',readonly' if readonly else '')]
        args += [image, 'sh', '-c', 'sleep infinity']
        call(args)
        call(['start', name])

    result = {'task_id': manifest['task_id'], 'mode': mode, 'workflow_sha256': receipt['workflow_sha256'], 'executor_model': model, 'harness': 'humanize-native-dsh', 'humanize_fakes': False, 'network': 'none+inference-only-unix-socket', 'fresh_verifier': True, 'agent_image': build['agent_image'], 'verifier_image': build['verifier_image'], 'success': False, 'raw_score': None, 'status': 'infrastructure_error'}
    try:
        with gateway.serve():
            create(agent_name, build['agent_image'], [(workflow, '/flow/workflow.py', True), (task / 'instruction.md', '/flow/instruction.md', True), (ROOT / 'flowbench', '/opt/flowbench/flowbench', True), (socket_dir, '/gateway', True)])
            invocation = ['exec', '-e', 'PYTHONPATH=/opt/flowbench', '-e', 'LD_LIBRARY_PATH=/opt/flowbench-python/lib', agent_name, '/opt/flowbench-python/bin/python', '-m', 'flowbench.runtime.native_worker', '--hash', receipt['workflow_sha256'], '--model', model, '--seconds', str(int(seconds)), '--output-tokens', str(limits['max_output_tokens'])]
            try:
                execution = call(invocation, timeout=seconds + 30, check=False)
                (output / 'execution.log').write_text(execution.stdout + execution.stderr)
                result['execution_exit_code'] = execution.returncode
            except subprocess.TimeoutExpired:
                result['execution_exit_code'] = 124
            # No agent or background process survives into the verification phase.
            call(['stop', '--time', '1', agent_name])
        copied = []
        for index, path in enumerate(exports):
            target = output / 'artifacts' / str(index)
            cp = call(['cp', agent_name + ':' + path, str(target)], check=False)
            if cp.returncode == 0:
                entries = [target, *target.rglob('*')] if target.is_dir() else [target]
                if any(p.is_symlink() or not (p.is_file() or p.is_dir()) for p in entries):
                    raise ValueError('artifact contains symlinks or special files')
                if sum(p.stat().st_size for p in entries if p.is_file()) > 256 * 1024 * 1024:
                    raise ValueError('artifact export exceeds 256 MB')
                copied.append((target, path))
        create(verifier_name, build['verifier_image'])
        call(['exec', verifier_name, 'mkdir', '-p', '/logs/verifier'])
        # Clear only explicitly declared output paths, preserving all trusted inputs.
        for path in exports: call(['exec', verifier_name, 'rm', '-rf', '--', path])
        for source, target in copied:
            call(['exec', verifier_name, 'mkdir', '-p', str(Path(target).parent)])
            call(['cp', str(source), verifier_name + ':' + target])
        call(['cp', str(task / 'tests'), verifier_name + ':/tests'])
        verification = call(['exec', verifier_name, 'bash', '/tests/test.sh'], timeout=1800, check=False)
        (output / 'verifier.log').write_text(verification.stdout + verification.stderr)
        call(['cp', verifier_name + ':/logs/verifier', str(output / 'verifier')])
        reward_file = output / 'verifier/reward.txt'
        if reward_file.exists(): score = float(reward_file.read_text().strip())
        else:
            value = read_json(output / 'verifier/reward.json')
            score = float(value['reward'])
        if not 0 <= score <= 1: raise ValueError('invalid reward')
        result.update(raw_score=score, success=score == 1 and result['execution_exit_code'] == 0, status='completed')
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        result['error'] = str(error)
    finally:
        for name in [agent_name, verifier_name]: call(['rm', '-f', name], check=False)
        socket_temp.cleanup()
        result.update(wall_s=time.monotonic() - started, requests=gateway.requests, output_tokens=gateway.output_tokens, cost_usd=0.0 if mode == 'mock' else None, ranking_eligible=False)
        write_json(output / 'result.json', result)
    return result
