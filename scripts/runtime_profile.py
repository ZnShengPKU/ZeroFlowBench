"""Versioned unlimited runtime, leaving source task packages unchanged."""
from pathlib import Path
import shutil
ROOT=Path(__file__).resolve().parents[1]


def _build_no_rounds(out):
    runtime = out / 'runtime'
    shutil.copytree(ROOT / 'flowbench', runtime / 'flowbench', ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
    def replace(file, old, new):
        p = runtime / 'flowbench' / file
        source = p.read_text()
        if old not in source: raise ValueError('patch anchor missing: ' + file)
        p.write_text(source.replace(old, new))
    replace('io.py', 'ROOT = Path(__file__).resolve().parents[1]', 'ROOT = Path(' + repr(str(ROOT)) + ')')
    for p in (runtime / 'flowbench').rglob('*.py'):
        s = p.read_text()
        if 'ROOT = Path(__file__).resolve().parents[2]' in s:
            p.write_text(s.replace('ROOT = Path(__file__).resolve().parents[2]', 'ROOT = Path(' + repr(str(ROOT)) + ')'))
    replace('gateway/executor.py', 'if self.requests >= self.max_requests or remaining <= 0:', 'if (self.max_requests is not None and self.requests >= self.max_requests) or remaining <= 0:')
    replace('runtime/business_trial.py', "limits = manifest['resources']", "limits = dict(manifest['resources'], max_requests=None)")
    replace('runtime/business_trial.py', "max_requests=128,", "max_requests=None, max_calls_per_message=None,")
    replace('runtime/business_trial.py', "budget_compliant=gateway.requests <= limits['max_requests'] and", "budget_compliant=(limits['max_requests'] is None or gateway.requests <= limits['max_requests']) and")
    replace('runtime/software_trial.py', "limits = dict(manifest['resources'])", "limits = dict(manifest['resources'], max_requests=None)")
    replace('adapters/harbor_native.py', "remaining_requests = self.limits['max_requests'] - self.requests_used", "remaining_requests = None if self.limits['max_requests'] is None else self.limits['max_requests'] - self.requests_used")
    replace('adapters/harbor_native.py', 'min(remaining_requests, remaining_tokens, remaining_seconds)', 'min(remaining_tokens, remaining_seconds)')
    replace('runtime/business_trial.py', "ROOT / 'flowbench'", "Path(" + repr(str(runtime / 'flowbench')) + ")")
    replace('adapters/harbor_native.py', 'ROOT / "flowbench"', "Path(" + repr(str(runtime / 'flowbench')) + ")")
    replace('adapters/customer.py', 'import json', 'import json\nimport itertools')
    replace('adapters/customer.py', "range(self.config.get('max_calls_per_message', 8))", "(itertools.count() if self.config.get('max_calls_per_message') is None else range(self.config['max_calls_per_message']))")
    replace('adapters/customer.py', "self.calls >= self.config.get('max_requests', 128)", "(self.config.get('max_requests') is not None and self.calls >= self.config['max_requests'])")
    replace('runtime/native_worker.py', "sys.argv.append(Path(args.instruction).read_text())", "sys.argv.append(Path(args.instruction).read_text().replace('You have a budget of ~50 tool-using turns — favor parallel tool calls and avoid duplicate searches. ', ''))")
    return runtime

def build_runtime(out):
    no_rounds_runtime = _build_no_rounds
    runtime = no_rounds_runtime(out)
    def replace(file, old, new):
        p = runtime / 'flowbench' / file
        source = p.read_text()
        if old not in source: raise ValueError('patch anchor missing: ' + file)
        p.write_text(source.replace(old, new))
    replace('gateway/executor.py', 'remaining = self.max_output_tokens - self.output_tokens - self.reserved_tokens', 'remaining = None if self.max_output_tokens is None else self.max_output_tokens - self.output_tokens - self.reserved_tokens')
    replace('gateway/executor.py', 'or remaining <= 0:', 'or (remaining is not None and remaining <= 0):')
    replace('gateway/executor.py', "reserved = min(body.get('max_tokens', body.get('max_completion_tokens', 8192)), 8192, remaining)", "reserved = 0 if remaining is None else min(body.get('max_tokens', body.get('max_completion_tokens', 8192)), 8192, remaining)")
    replace('gateway/executor.py', 'outbound.update(stream=False, max_tokens=reserved)', "outbound.update(stream=False)\n            if remaining is None:\n                outbound.pop('max_tokens', None)\n            else:\n                outbound['max_tokens'] = reserved")
    replace('gateway/executor.py', 'if reserved and not usage_accounted:', 'if not usage_accounted:')
    for file in ['runtime/business_trial.py','runtime/software_trial.py']:
        replace(file, "dict(manifest['resources'], max_requests=None)", "dict(manifest['resources'], max_requests=None, max_output_tokens=None, wall_time_limit_s=None)")
    replace('runtime/business_trial.py', "seconds = min(seconds, limits['wall_time_limit_s'])", 'seconds = None')
    replace('runtime/business_trial.py', 'max_output_tokens=32768,', 'max_output_tokens=None,')
    replace('runtime/business_trial.py', "'--hash', receipt['workflow_sha256'], '--seconds', str(int(seconds)), '--model', executor.get('model', 'deepseek-flash'),\n                                  '--output-tokens', str(limits['max_output_tokens'])], timeout=seconds + 30, check=False)", "'--hash', receipt['workflow_sha256'], '--model', executor.get('model', 'deepseek-flash')], timeout=None, check=False)")
    replace('runtime/business_trial.py', "gateway.output_tokens <= limits['max_output_tokens']", "(limits['max_output_tokens'] is None or gateway.output_tokens <= limits['max_output_tokens'])")
    replace('runtime/software_trial.py', "config['agent']['timeout_sec'] = seconds", "config['agent'].pop('timeout_sec', None)\n    for step in config.get('steps', []):\n        step.setdefault('agent', {}).pop('timeout_sec', None)\n    seconds = None")
    replace('runtime/native_worker.py', "'-p', f'budget.duration={args.seconds},budget.output_tokens={args.output_tokens}'", "'-p', 'budget.cost=Infinity'")
    replace('adapters/harbor_native.py', "remaining_tokens = self.limits['max_output_tokens'] - self.tokens_used", "remaining_tokens = None")
    replace('adapters/harbor_native.py', "remaining_seconds = int(self.limits['wall_time_limit_s'] - self.seconds_used)", "remaining_seconds = None")
    replace('adapters/harbor_native.py', "if min(remaining_tokens, remaining_seconds) <= 0:", 'if False:')
    replace('adapters/harbor_native.py', "'--seconds', str(remaining_seconds), '--output-tokens', str(remaining_tokens), '--model', self.executor_model", "'--model', self.executor_model")
    replace('adapters/customer.py', "self.tokens >= self.config.get('max_output_tokens', 32768)", "(self.config.get('max_output_tokens') is not None and self.tokens >= self.config['max_output_tokens'])")
    replace('adapters/customer.py', "if time.monotonic() - self.started > self.config.get('wall_time_limit_s', 5400):", "if self.config.get('wall_time_limit_s') is not None and time.monotonic() - self.started > self.config['wall_time_limit_s']:")
    replace('adapters/customer.py', "self.endpoint.config['max_tokens'] = min(2048, self.config.get('max_output_tokens', 32768) - self.tokens)", "self.endpoint.config.pop('max_tokens', None)")
    replace('adapters/customer.py', 'self.endpoint = endpoint', '''self.endpoint = endpoint
        if hasattr(endpoint, 'client'):
            original_post = endpoint.client.post
            def unlimited_post(*args, **kwargs):
                payload = kwargs.get('json')
                if isinstance(payload, dict):
                    payload.pop('max_tokens', None)
                    payload.pop('max_completion_tokens', None)
                return original_post(*args, **kwargs)
            endpoint.client.post = unlimited_post''')
    return runtime
