"""Execute a sealed Humanize flow against a trusted native business episode."""
import argparse
from contextlib import nullcontext
import json
import os
from pathlib import Path
import subprocess
import time
import tempfile
import uuid

from flowbench.adapters.business import AutomationEpisode, BizEpisode
from flowbench.adapters.business_rpc import BusinessService
from flowbench.gateway.executor import Gateway
from flowbench.io import ROOT, read_json, sha256, write_json
from flowbench.runtime.workflow import validate_workflow


def run(task, submission, output, *, image='flowbench:dev', mode='mock', seconds=120, executor=None, customer=None):
    task, submission, output = [Path(p).resolve() for p in (task, submission, output)]
    manifest = read_json(task / 'manifest.json')
    group = manifest['source']['benchmark']
    if group not in {'automationbench', 'bizagentbench', 'saas-bench'}:
        raise ValueError('This runner supports native business tools; SaaS GUI uses its own service adapter')
    executor = executor or {}
    workflow = submission / 'workflow.py'
    receipt = read_json(submission / 'receipt.json')
    if sha256(workflow) != receipt['workflow_sha256']:
        raise ValueError('sealed workflow changed')
    if set(validate_workflow(workflow)['roles'].values()) != {'dsh'}:
        raise ValueError('native DSH is the qualified pilot harness')
    limits = manifest['resources']
    seconds = min(seconds, limits['wall_time_limit_s'])
    output.mkdir(parents=True, exist_ok=False)
    output.chmod(0o755)
    (output / 'trusted').mkdir(mode=0o755)
    sockets = tempfile.TemporaryDirectory(prefix='fb-biz-', dir='/tmp')
    socket_root = Path(sockets.name)
    for folder in ['gateway', 'business']:
        (socket_root / folder).mkdir(mode=0o755)
    if group == 'saas-bench':
        from flowbench.adapters.saas import SaaSEpisode
        episode = SaaSEpisode(task, output / 'saas')
    else:
        episode = (AutomationEpisode(read_json(task / 'tests/task.json')) if group == 'automationbench'
                   else BizEpisode(task.name))
    if group == 'bizagentbench':
        from flowbench.adapters.customer import CustomerSimulator, MockCustomerEndpoint
        customer_config = dict(customer or {}, mode=mode, max_requests=128,
            max_output_tokens=32768, wall_time_limit_s=limits['wall_time_limit_s'])
        episode.user_simulator = CustomerSimulator(episode, customer_config,
            output / 'customer.jsonl', endpoint=MockCustomerEndpoint() if mode == 'mock' else None)
    service = BusinessService(episode, socket_root / 'business/tools.sock', output / 'business.jsonl')
    gateway = Gateway(socket_path=socket_root / 'gateway/inference.sock', ledger=output / 'gateway.jsonl',
                      model=executor.get('model', 'deepseek-flash'), mode=mode, base_url=executor.get('base_url', 'https://api.deepseek.com'), max_requests=limits['max_requests'],
                      max_output_tokens=limits['max_output_tokens'], concurrency=limits['max_model_concurrency'],
                      fixture='business-' + group)
    docker = ['docker'] if os.geteuid() == 0 else ['sudo', '-n', 'docker']

    def call(args, timeout=120, check=True):
        result = subprocess.run(docker + args, capture_output=True, text=True, timeout=timeout)
        if check and result.returncode:
            raise RuntimeError(result.stderr[-4000:])
        return result

    image_id = call(['image', 'inspect', '--format', '{{.Id}}', image]).stdout.strip()
    name = 'flowbench-business-' + uuid.uuid4().hex
    start = time.monotonic()
    result = {'task_id': manifest['task_id'], 'mode': mode, 'ranking_eligible': False,
              'workflow_sha256': receipt['workflow_sha256'], 'agent_image': image_id,
              'humanize_fakes': False, 'harness': 'humanize-native-dsh', 'status': 'infrastructure_error',
              'success': False, 'cost_usd': 0.0 if mode == 'mock' else None, 'private_world': True, 'fresh_verifier': True}
    try:
        with (episode.serve() if group == 'saas-bench' else nullcontext()), gateway.serve(), service.serve():
            args = ['create', '--name', name, '--network=none', '--user=1000:1000',
                    '--cap-drop=ALL', '--security-opt=no-new-privileges', '--pids-limit=512',
                    '--cpus=2', '--memory=4g', '--tmpfs=/tmp:rw,exec,nosuid,nodev,size=1g,mode=1777',
                    '--tmpfs=/app:rw,exec,nosuid,nodev,size=1g,mode=1777', '--workdir=/app']
            for source, target in [(workflow, '/flow/workflow.py'), (task / 'instruction.md', '/flow/instruction.md'),
                                   (ROOT / 'flowbench', '/opt/flowbench/flowbench'),
                                   (socket_root / 'gateway', '/gateway'), (socket_root / 'business', '/business')]:
                args += ['--mount', f'type=bind,src={source},dst={target},readonly']
            call(args + [image_id, 'sleep', 'infinity'])
            call(['start', name])
            try:
                execution = call(['exec', name, 'python', '-m', 'flowbench.runtime.native_worker',
                                  '--hash', receipt['workflow_sha256'], '--seconds', str(int(seconds)), '--model', executor.get('model', 'deepseek-flash'),
                                  '--output-tokens', str(limits['max_output_tokens'])], timeout=seconds + 30, check=False)
                result['execution_exit_code'] = execution.returncode
                (output / 'execution.log').write_text(execution.stdout + execution.stderr)
            except subprocess.TimeoutExpired:
                result['execution_exit_code'] = 124
            call(['stop', '--time', '1', name])
            verdict = service.freeze_and_verify()
            verdict['task_id'] = manifest['task_id']
            write_json(output / 'trusted/native-verdict.json', verdict)
            write_json(output / 'trusted/final-world.json', episode.snapshot())
        # The generic Harbor test wrapper sees only the controller's native
        # verdict in a new, disconnected container. The agent never mounts it.
        verify = call(['run', '--rm', '--network=none', '--cap-drop=ALL', '--security-opt=no-new-privileges',
                       '--user=0:0', '--mount', f'type=bind,src={task / "tests"},dst=/tests,readonly',
                       '--mount', f'type=bind,src={output / "trusted"},dst=/trusted,readonly',
                       '--tmpfs=/logs:rw,size=16m', image_id, 'sh', '-c',
                       'sh /tests/test.sh && cat /logs/verifier/reward.txt'], check=False)
        (output / 'verifier.log').write_text(verify.stdout + verify.stderr)
        if verify.returncode:
            raise RuntimeError('fresh Harbor verifier failed: ' + verify.stderr[-2000:])
        reward = float(verify.stdout.strip())
        result.update(status='completed', raw_score=verdict['raw_score'], harbor_reward=reward,
                      success=verdict['success'] and result['execution_exit_code'] == 0)
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        result['error'] = str(error)
    finally:
        call(['rm', '-f', name], check=False)
        if group == 'bizagentbench':
            result['customer_turns'] = episode.user_simulator.calls
            result['customer_output_tokens'] = episode.user_simulator.tokens
            episode.user_simulator.close()
        sockets.cleanup()
        result.update(duration_s=time.monotonic() - start, model_requests=gateway.requests, output_tokens=gateway.output_tokens, business_calls=service.calls,
                      budget_compliant=gateway.requests <= limits['max_requests'] and gateway.output_tokens <= limits['max_output_tokens'])
        result['gateway_failures'] = [r['failure_category'] for r in gateway.records if r.get('failure_category')]
        write_json(output / 'result.json', result)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--task', required=True)
    parser.add_argument('--submission', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--seconds', type=int, default=120)
    parser.add_argument('--image', default='flowbench:dev')
    args = parser.parse_args()
    result = run(args.task, args.submission, args.output, seconds=args.seconds, image=args.image)
    print(json.dumps(result, indent=2))
    if result['status'] != 'completed':
        raise SystemExit(1)


if __name__ == '__main__':
    main()
