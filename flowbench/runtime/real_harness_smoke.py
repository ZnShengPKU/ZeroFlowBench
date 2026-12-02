"""Run the installed Humanize + actual DSH binary against a loopback-only mock.

This diagnostic intentionally accepts DSH's native client tool schemas, recording
them for policy freezing. It has no upstream and must never be used as a live proxy.
"""
import json
import os
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from flowbench.gateway.mock import sse_events


def main():
    if not Path('/.dockerenv').exists():
        raise SystemExit('This diagnostic requires Docker isolation')
    output = Path('/out')
    output.mkdir(exist_ok=True)
    ledger = []

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_): pass

        def do_POST(self):
            data = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
            ledger.append({'path': self.path, 'request': data})
            (output / 'native-requests.json').write_text(json.dumps(ledger, indent=2))
            response = {'id': 'chatcmpl-mock', 'object': 'chat.completion', 'created': int(time.time()), 'model': data['model'], 'choices': [{'index': 0, 'message': {'role': 'assistant', 'content': 'Mock harness connection confirmed.'}, 'finish_reason': 'stop'}], 'usage': {'prompt_tokens': 16, 'completion_tokens': 8, 'total_tokens': 24, 'prompt_cache_hit_tokens': 0, 'prompt_cache_miss_tokens': 16}}
            self.send_response(200)
            self.send_header('Content-Type', 'text/event-stream' if data.get('stream') else 'application/json')
            self.end_headers()
            if data.get('stream'):
                for _, event in sse_events(response, False, True):
                    self.wfile.write(('data: ' + (event if isinstance(event, str) else json.dumps(event)) + '\n\n').encode())
            else:
                self.wfile.write(json.dumps(response).encode())

    server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        env = {**os.environ, 'DEEPSEEK_API_KEY': 'mock-no-upstream', 'DEEPSEEK_BASE_URL': f'http://127.0.0.1:{server.server_port}/v1', 'HOME': '/tmp/hmz-home', 'HMZ_HOME': '/tmp/hmz-home/.hmz', 'DSH_HOME': '/tmp/dsh-home'}
        Path(env['HOME']).mkdir(exist_ok=True)
        command = ['hmz', 'exec', '-f', '/flow/workflow.py', '-a', 'worker=dsh/deepseek-flash', '-p', 'budget.duration=90,budget.output_tokens=4096', '--json', 'Confirm this task using your ordinary agent harness. Do not use the internet.']
        result = subprocess.run(command, env=env, cwd='/app', capture_output=True, text=True, timeout=110)
        (output / 'native-hmz.log').write_text(result.stdout + result.stderr)
        report = {'mode': 'mock', 'real_harness': 'dsh', 'humanize_fakes': False, 'upstream_enabled': False, 'cost_usd': 0, 'requests': len(ledger), 'returncode': result.returncode, 'success': result.returncode == 0 and len(ledger) > 0}
        (output / 'native-result.json').write_text(json.dumps(report, indent=2))
        print(json.dumps(report), flush=True)
        if not report['success']:
            print((result.stdout + result.stderr)[-8000:])
            from deepseek_harness import DeepSeekHarness
            try:
                with DeepSeekHarness(model='deepseek-flash', cwd='/app', dsh_home='/out/dsh-debug', api_key='mock-no-upstream', base_url=env['DEEPSEEK_BASE_URL'], env={'HOME': env['HOME'], 'DSH_PERMISSION_MODE': 'danger-full-access'}) as harness:
                    harness.run('Confirm mock connection')
            except Exception as error:
                (output / 'sdk-error.log').write_text(str(error))
            raise SystemExit(1)
    finally:
        server.shutdown()
        server.server_close()


if __name__ == '__main__':
    main()
