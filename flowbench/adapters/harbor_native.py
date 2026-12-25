"""Native Humanize agent hosted by Harbor, including its multi-step lifecycle."""
import json
import os
import shlex
from pathlib import Path
import tempfile
import time

from harbor.agents.base import BaseAgent
from flowbench.adapters.harbor_offline import OfflineDockerEnvironment
from flowbench.gateway.executor import Gateway
from flowbench.io import ROOT, sha256
from flowbench.runtime.workflow import validate_workflow


class NativeDockerEnvironment(OfflineDockerEnvironment):
    def __init__(self, *args, flowbench_runtime, gateway_dir, **kwargs):
        self.flowbench_runtime = Path(flowbench_runtime).resolve()
        self.gateway_dir = Path(gateway_dir).resolve()
        if not (self.flowbench_runtime / 'bin/python3.12').exists():
            raise ValueError('pinned portable runtime is missing')
        super().__init__(*args, **kwargs)
        self.native_overlay = self.gateway_dir / 'native-compose.json'
        # Raise default /tmp tmpfs from 2g to 6g (overridable via FLOWBENCH_TMPFS_SIZE)
        # to prevent ENOSPC on large Frontier-SWE workloads (e.g., crash-proof-flash-filesystem)
        # and long-running session logs.
        tmpfs_size = os.environ.get('FLOWBENCH_TMPFS_SIZE', '6g')
        overlay = {'services': {'main': {'volumes': [
            f'{self.flowbench_runtime}:/opt/fb-python:ro',
            f'{ROOT / "flowbench"}:/opt/flowbench/flowbench:ro',
            f'{self.gateway_dir}:/gateway:ro'],
            'tmpfs': [f'/tmp:rw,exec,nosuid,nodev,size={tmpfs_size},mode=1777'],
            'environment': {'PYTHONPATH': '/opt/flowbench', 'PYTHONDONTWRITEBYTECODE': '1'}}}}
        self.native_overlay.write_text(json.dumps(overlay))

    @property
    def _docker_compose_paths(self):
        return [*super()._docker_compose_paths, self.native_overlay]


class HarborNativeFlowAgent(BaseAgent):
    def __init__(self, *, workflow_path, workflow_sha256, gateway_dir, audit_dir, limits, mode='mock', executor_model='deepseek-flash', executor_base_url='https://api.deepseek.com', **kwargs):
        super().__init__(**kwargs)
        self.workflow = Path(workflow_path).resolve()
        self.digest = workflow_sha256
        self.gateway_dir = Path(gateway_dir)
        self.audit_dir = Path(audit_dir)
        self.audit_dir.mkdir(parents=True, exist_ok=True)
        self.limits, self.mode, self.executor_model = limits, mode, executor_model
        self.executor_base_url = executor_base_url
        self.stage = 0
        self.requests_used = 0
        self.tokens_used = 0
        self.seconds_used = 0.0

    @staticmethod
    def name(): return 'flowbench-native-humanize'

    def version(self): return '0.2.0'

    async def setup(self, environment):
        if sha256(self.workflow) != self.digest:
            raise ValueError('sealed workflow changed')
        if set(validate_workflow(self.workflow)['roles'].values()) != {'dsh'}:
            raise ValueError('this profile permits only native DSH')
        checked = await environment.exec('/opt/fb-python/bin/python3.12 -c "import hmz, deepseek_harness, flowbench"', timeout_sec=30)
        if checked.return_code:
            raise RuntimeError('native runtime is unavailable: ' + (checked.stderr or ''))

    async def run(self, instruction, environment, context):
        self.stage += 1
        self.logs_dir.mkdir(parents=True, exist_ok=True)
        snapshot = self.logs_dir / f'workflow-{self.stage}.py'
        snapshot.write_bytes(self.workflow.read_bytes())
        if sha256(snapshot) != self.digest:
            raise ValueError('sealed flow changed between stages')
        prompt = self.logs_dir / f'instruction-{self.stage}.md'
        prompt.write_text(instruction)
        # Docker cp does not reliably target tmpfs mounts. This trusted readonly
        # mount also prevents the agent from editing its sealed flow or prompt.
        (self.gateway_dir / 'workflow.py').write_bytes(snapshot.read_bytes())
        (self.gateway_dir / 'instruction.md').write_text(instruction)
        remote_flow = '/gateway/workflow.py'
        remote_prompt = '/gateway/instruction.md'
        remaining_requests = self.limits['max_requests'] - self.requests_used
        remaining_tokens = self.limits['max_output_tokens'] - self.tokens_used
        remaining_seconds = int(self.limits['wall_time_limit_s'] - self.seconds_used)
        if min(remaining_requests, remaining_tokens, remaining_seconds) <= 0:
            raise RuntimeError('shared multi-stage executor budget exhausted')
        gateway = Gateway(socket_path=self.gateway_dir / 'inference.sock',
            ledger=self.audit_dir / f'gateway-{self.stage}.jsonl', model=self.executor_model, mode=self.mode, base_url=self.executor_base_url,
            max_requests=remaining_requests, max_output_tokens=remaining_tokens,
            concurrency=self.limits['max_model_concurrency'], fixture='software-readonly')
        started = time.monotonic()
        try:
            with gateway.serve():
                command = shlex.join(['/opt/fb-python/bin/python3.12', '-m', 'flowbench.runtime.native_worker',
                    '--workflow', remote_flow, '--instruction', remote_prompt, '--hash', self.digest,
                    '--seconds', str(remaining_seconds), '--output-tokens', str(remaining_tokens), '--model', self.executor_model])
                execution = await environment.exec(command, cwd='/app', timeout_sec=remaining_seconds)
        finally:
            # Harbor may continue to later stages after a failed/cancelled call.
            # Failed stages consume the same shared budget as successful ones.
            self.seconds_used += time.monotonic() - started
            self.requests_used += gateway.requests
            self.tokens_used += gateway.output_tokens
        (self.logs_dir / f'native-{self.stage}.log').write_text((execution.stdout or '') + (execution.stderr or ''))
        context.metadata = {'mode': self.mode, 'workflow_sha256': self.digest, 'stage': self.stage,
                            'humanize_fakes': False, 'executor_requests': self.requests_used,
                            'executor_output_tokens': self.tokens_used, 'return_code': execution.return_code}
        context.cost_usd = 0.0 if self.mode == 'mock' else None
        if execution.return_code:
            raise RuntimeError('native Humanize execution failed; see native stage log')
