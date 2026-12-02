"""Trusted SaaS lifecycle, GUI-only public tools, and original private grader."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import selectors
import subprocess
import sys
import uuid

from flowbench.io import ROOT, read_json, sha256, write_json

BROWSER_TOOLS = {
    'browser_apps': {}, 'browser_open': {'app': 'string', 'path': 'string'},
    'browser_snapshot': {}, 'browser_screenshot': {},
    'browser_click': {'selector': 'string'},
    'browser_fill': {'selector': 'string', 'value': 'string'},
    'browser_press': {'selector': 'string', 'key': 'string'},
    'browser_select': {'selector': 'string', 'value': 'string'},
}


class SaaSEpisode:
    def __init__(self, task, output, browser_image='flowbench:browser'):
        self.task, self.output = Path(task), Path(output)
        self.output.mkdir(parents=True, exist_ok=True)
        self.browser_image = browser_image
        self.token = 'flowbench-saas-' + uuid.uuid4().hex[:12]
        self.network = self.token
        self.apps = {}
        self.containers = []
        self.process = None
        self.env = dict(os.environ)
        self.docker = ['docker'] if os.geteuid() == 0 else ['sudo', '-n', 'docker']

    def docker_call(self, args):
        return subprocess.check_output(self.docker + args, text=True, stderr=subprocess.STDOUT).strip()

    def tools(self):
        return [{'type': 'function', 'function': {'name': name,
                 'description': 'GUI-only browser operation. CSS or Playwright text/role selectors. No scripts or API requests.',
                 'parameters': {'type': 'object', 'properties': {k: {'type': v} for k, v in params.items()},
                                'required': list(params), 'additionalProperties': False}}}
                for name, params in BROWSER_TOOLS.items()]

    def call(self, name, arguments):
        if name not in BROWSER_TOOLS or set(arguments) != set(BROWSER_TOOLS[name]):
            raise ValueError('unknown GUI operation or arguments')
        if not all(isinstance(v, str) for v in arguments.values()):
            raise ValueError('GUI arguments must be strings')
        if self.process is None:
            raise RuntimeError('browser is not running')
        self.process.stdin.write(json.dumps({'name': name, 'arguments': arguments}) + '\n')
        self.process.stdin.flush()
        with selectors.DefaultSelector() as poll:
            poll.register(self.process.stdout, selectors.EVENT_READ)
            if not poll.select(timeout=60):
                self.process.kill()
                raise RuntimeError('browser operation timed out')
        line = self.process.stdout.readline()
        if not line:
            raise RuntimeError('browser worker exited')
        result = json.loads(line)
        if 'error' in result:
            raise RuntimeError(result['error'])
        return result['result']

    def verify(self):
        # Agent cannot see or alter this file or any of the database helpers.
        verifier = self.task / 'tests/upstream_verify.py'
        done = subprocess.run([sys.executable, str(verifier)], env=self.env,
                              capture_output=True, text=True, timeout=300)
        text = done.stdout + done.stderr
        (self.output / 'native-verifier.log').write_text(text)
        found = re.search(r'SCORE:\s*([0-9.]+)\s+PASS:\s*(True|False)', text)
        if not found or done.returncode not in {0, 1} or 'Traceback (most recent call last)' in text:
            raise RuntimeError('SaaS original verifier infrastructure failure')
        return {'raw_score': float(found[1]), 'success': found[2] == 'True',
                'verifier_sha256': sha256(verifier), 'native_exit_code': done.returncode}

    def snapshot(self):
        return {'private_service_state': 'not exported to agent', 'applications': self.apps}

    @contextmanager
    def serve(self):
        if os.geteuid() != 0:
            raise RuntimeError('SaaS controller requires sudo for the original Docker-based verifier')
        import yaml
        sys.path.insert(0, str(ROOT / 'vendor/SaaS-Bench'))
        from saas_bench.slot import _wait_ready
        registry = yaml.safe_load((ROOT / 'vendor/SaaS-Bench/saas_bench/apps.yaml').read_text())['apps']
        environment = read_json(self.task / 'manifest.json')['environment']
        frozen = environment['service_images']
        self.browser_image = environment.get('browser_image', self.browser_image)
        self.docker_call(['network', 'create', '--internal', self.network])
        try:
            for app in ['hrms', 'bigcapital', 'twenty']:
                config = registry[app]
                name = self.token + '-' + app
                self.containers.append(name)
                command = config['start'].replace('docker run -d', 'docker run -d --network ' + self.network)
                command = re.sub(r'-p\s+\{port\}:\d+', '', command)
                command = command.replace('mw-' + app + ':latest', frozen[app])
                command = command.format(container=name, port=config['container_port'], hostname=name)
                subprocess.run(['sh', '-c', command], check=True, stdout=subprocess.DEVNULL, timeout=60)
                self.apps[app] = f'http://{name}:{config["container_port"]}'
                self.env[app.upper() + '_PORT'] = str(config['container_port'])
                self.env['SERVER_HOSTNAME'] = '127.0.0.1'
                for suffix in ['CONTAINER', 'DB_CONTAINER']:
                    self.env[app.upper() + '_' + suffix] = name
            for app in self.apps:
                config = registry[app]
                address = self.docker_call(['inspect', '--format', '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}', self.env[app.upper() + '_CONTAINER']])
                _wait_ready(config['container_port'], config, config['startup_wait'], hostname=address)
            name = self.token + '-browser'
            self.containers.append(name)
            image_id = self.docker_call(['image', 'inspect', '--format', '{{.Id}}', self.browser_image])
            write_json(self.output / 'environment.json', {'service_images': frozen, 'browser_image': image_id,
                                                        'network': 'internal', 'public_ports': []})
            self.browser_log = (self.output / 'browser.log').open('w')
            self.process = subprocess.Popen(self.docker + ['run', '--rm', '-i', '--name', name,
                '--network', self.network, '--user=1000:1000', '--cap-drop=ALL', '--security-opt=no-new-privileges',
                '--memory=2g', '--cpus=2', '--pids-limit=512', '--tmpfs=/tmp:rw,exec,nosuid,nodev,size=1g,mode=1777',
                '--mount', f'type=bind,src={ROOT / "flowbench"},dst=/opt/flowbench/flowbench,readonly',
                image_id, 'python', '-m', 'flowbench.adapters.browser_worker', '--apps', json.dumps(self.apps)],
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=self.browser_log, text=True, bufsize=1)
            self.call('browser_apps', {})
            yield self
        finally:
            if self.process:
                self.process.stdin.close()
                try: self.process.wait(timeout=10)
                except subprocess.TimeoutExpired: self.process.kill()
                self.browser_log.close()
            for name in reversed(self.containers):
                subprocess.run(self.docker + ['rm', '-f', name], capture_output=True)
            subprocess.run(self.docker + ['network', 'rm', self.network], capture_output=True)
