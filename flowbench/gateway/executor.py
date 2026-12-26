"""Inference-only Unix-socket gateway for containers with --network none.

Provider credentials stay in the trusted host process. A loopback relay inside the
container speaks to this one socket; there is no TCP host port or general proxy.
"""
import contextlib
import hashlib
import http.client
import json
import os
import random
import socket
import socketserver
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from .mock import sse_events
from .policy import PolicyError

CLIENT_TOOLS = {'bash', 'create_goal', 'edit', 'exit_plan_mode', 'get_goal', 'glob', 'grep', 'interrupt_agent', 'job_kill', 'job_list', 'job_output', 'list_agents', 'ralph', 'read', 'read_image', 'send_message', 'skill', 'subagent', 'subagent_fork', 'todo_write', 'update_goal', 'workflow', 'write', 'Bash', 'Read', 'Write', 'Edit', 'MultiEdit', 'Glob', 'Grep', 'Task', 'TodoWrite', 'TaskOutput', 'TaskStop', 'ReadNotebook', 'NotebookEdit'}


def validate(path, body, model):
    if path not in {'/v1/chat/completions', '/v1/messages'}:
        raise PolicyError('unsupported inference endpoint')
    allowed = {'model', 'messages', 'stream', 'stream_options', 'thinking', 'reasoning_effort', 'tools', 'tool_choice', 'max_tokens', 'max_completion_tokens', 'dsh_plugin_packages', 'temperature', 'top_p', 'stop', 'system', 'metadata', 'top_k', 'stop_sequences'}
    if not isinstance(body, dict) or set(body) - allowed or body.get('model') != model:
        raise PolicyError('unapproved model or request fields')
    if not isinstance(body.get('messages'), list) or not body['messages']:
        raise PolicyError('messages required')
    if 'stream' in body and type(body['stream']) is not bool:
        raise PolicyError('invalid stream value')
    for tool in body.get('tools', []):
        if path.endswith('/messages'):
            if set(tool) - {'name', 'description', 'input_schema', 'cache_control'}:
                raise PolicyError('hosted tools forbidden')
            name = tool.get('name')
        else:
            if set(tool) != {'type', 'function'} or tool['type'] != 'function':
                raise PolicyError('only local function tools permitted')
            name = tool['function'].get('name')
        if name not in CLIENT_TOOLS:
            raise PolicyError('unapproved local tool: ' + str(name))
    for key in ['max_tokens', 'max_completion_tokens']:
        # The native harness may advertise a larger model limit. The gateway
        # reserves and clamps it to the remaining trial budget before forwarding.
        if key in body and (type(body[key]) is not int or body[key] <= 0):
            raise PolicyError('invalid output limit')


def mock_response(body, path, fixture=False):
    anthropic = path.endswith('/messages')
    done = any(m.get('role') == 'tool' for m in body['messages'])
    names = {x.get('function', {}).get('name') for x in body.get('tools', [])}
    write = fixture is True and not done and 'write' in names
    business = isinstance(fixture, str) and (fixture.startswith('business-') or fixture == 'software-readonly') and not done and 'bash' in names
    message = {'role': 'assistant', 'content': 'Offline mock completed; this is not a model performance result.'}
    if write:
        message = {'role': 'assistant', 'content': None, 'tool_calls': [{'id': 'call_fixture', 'type': 'function', 'function': {'name': 'write', 'arguments': json.dumps({'file_path': '/app/calculator.py', 'content': 'def add(a, b):\n    return a + b\n'})}}]}
    if business:
        command = ('python -m flowbench.adapters.business_rpc search_tools \'{"query":"gmail","top_k":1}\''
                   if fixture == 'business-automationbench' else
                   'python -m flowbench.adapters.business_rpc message_customer \'{"message":"Please clarify your request."}\'')
        if fixture == 'business-saas-bench':
            command = 'python -m flowbench.adapters.business_rpc browser_open \'{"app":"hrms","path":"/login"}\''
        if fixture == 'software-readonly':
            command = 'pwd'
        message = {'role': 'assistant', 'content': None, 'tool_calls': [{'id': 'call_business_fixture', 'type': 'function',
                   'function': {'name': 'bash', 'arguments': json.dumps({'command': command, 'description': 'Exercise original benchmark tool through isolated RPC'})}}]}
    if anthropic:
        return {'id': 'msg_mock', 'type': 'message', 'role': 'assistant', 'model': body['model'], 'content': [{'type': 'text', 'text': message['content']}], 'stop_reason': 'end_turn', 'stop_sequence': None, 'usage': {'input_tokens': 16, 'output_tokens': 16}}
    tokens = min(32, body.get('max_tokens', 32))
    return {'id': 'chatcmpl_mock', 'object': 'chat.completion', 'created': int(time.time()), 'model': body['model'], 'choices': [{'index': 0, 'message': message, 'finish_reason': 'tool_calls' if write or business else 'stop'}], 'usage': {'prompt_tokens': 16, 'completion_tokens': tokens, 'total_tokens': 16 + tokens, 'prompt_cache_hit_tokens': 0, 'prompt_cache_miss_tokens': 16}}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_args, **_kwargs):
        raise PolicyError('provider redirects are disabled')


# Opt-in retry policy for transient upstream rate limits / 5xx / socket drops.
# Defaults to 0 retries to preserve the strict "no automatic paid retry" behavior.
TRANSIENT_HTTP_CODES = frozenset({429, 500, 502, 503, 504})
TRANSIENT_ERRORS = (
    http.client.IncompleteRead,
    http.client.RemoteDisconnected,
    urllib.error.URLError,
    TimeoutError,
    ConnectionResetError,
    BrokenPipeError,
)


def _retry_config():
    retries = max(0, int(os.environ.get('FLOWBENCH_TRANSIENT_RETRIES', '0')))
    min_s = max(0.0, float(os.environ.get('FLOWBENCH_RETRY_MIN_S', '5.0')))
    max_s = max(min_s, float(os.environ.get('FLOWBENCH_RETRY_MAX_S', '10.0')))
    return retries, min_s, max_s


class Gateway:
    def __init__(self, *, socket_path, ledger, model='deepseek-flash', mode='mock', base_url='https://api.deepseek.com', max_requests=512, max_output_tokens=131072, concurrency=4, fixture=False):
        if mode not in {'mock', 'live'}: raise ValueError('invalid mode')
        if mode == 'live' and os.environ.get('FLOWBENCH_ENABLE_LIVE') != '1': raise ValueError('live calls require FLOWBENCH_ENABLE_LIVE=1')
        if mode == 'live' and not base_url.startswith('https://'): raise ValueError('HTTPS provider required')
        self.key = os.environ.get('DEEPSEEK_API_KEY') if mode == 'live' else None
        if mode == 'live' and not self.key: raise ValueError('missing DEEPSEEK_API_KEY')
        self.path, self.ledger = Path(socket_path), Path(ledger)
        self.model, self.mode, self.base_url = model, mode, base_url.rstrip('/')
        self.max_requests, self.max_output_tokens, self.fixture = max_requests, max_output_tokens, fixture
        self.requests, self.output_tokens, self.reserved_tokens = 0, 0, 0
        self.lock = threading.Lock()
        self.slots = threading.BoundedSemaphore(concurrency)
        self.records = []

    def infer(self, path, body):
        try:
            validate(path, body, self.model)
        except PolicyError as error:
            row = {'mode': self.mode, 'path': path, 'status': 'rejected',
                   'failure_category': 'policy_violation',
                   'error': str(error), 'request_fields': sorted(body) if isinstance(body, dict) else [],
                   'requested_max_tokens': body.get('max_tokens') if isinstance(body, dict) else None,
                   'cost_usd': 0.0, 'started': time.time()}
            with self.lock:
                self.records.append(row)
                with self.ledger.open('a') as stream:
                    stream.write(json.dumps(row) + '\n')
            raise
        if not self.slots.acquire(blocking=False): raise PolicyError('concurrency exhausted')
        reserved = 0
        usage_accounted = False
        row = {'mode': self.mode, 'requested_model': body['model'], 'path': path, 'cost_usd': 0.0 if self.mode == 'mock' else None, 'started': time.time(), 'request_sha256': hashlib.sha256(json.dumps(body, sort_keys=True).encode()).hexdigest()}
        try:
            with self.lock:
                remaining = self.max_output_tokens - self.output_tokens - self.reserved_tokens
                if self.requests >= self.max_requests or remaining <= 0: raise PolicyError('trial budget exhausted')
                reserved = min(body.get('max_tokens', body.get('max_completion_tokens', 8192)), 8192, remaining)
                self.requests += 1
                self.reserved_tokens += reserved
            outbound = {k: v for k, v in body.items() if k not in {'stream_options', 'dsh_plugin_packages', 'max_completion_tokens'}}
            outbound.update(stream=False, max_tokens=reserved)
            if self.mode == 'mock':
                response = mock_response(outbound, path, self.fixture)
            else:
                headers = {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + self.key}
                upstream_path = '/chat/completions' if path.endswith('/chat/completions') else '/anthropic/v1/messages'
                if path.endswith('/messages'): headers.update({'x-api-key': self.key, 'anthropic-version': '2023-06-01'})
                payload_bytes = json.dumps(outbound).encode()
                opener = urllib.request.build_opener(NoRedirect)
                max_retries, retry_min_s, retry_max_s = _retry_config()
                # Construct a fresh POST Request on each attempt; retries are disabled by default (max_retries=0).
                for attempt in range(max_retries + 1):
                    try:
                        req = urllib.request.Request(self.base_url + upstream_path, data=payload_bytes, headers=dict(headers), method='POST')
                        with opener.open(req, timeout=180) as result:
                            response = json.loads(result.read(16 * 1024 * 1024))
                        break
                    except urllib.error.HTTPError as exc:
                        if exc.code in TRANSIENT_HTTP_CODES and attempt < max_retries:
                            exc.read()
                            time.sleep(random.uniform(retry_min_s, retry_max_s))
                            continue
                        raise
                    except TRANSIENT_ERRORS:
                        if attempt < max_retries:
                            time.sleep(random.uniform(retry_min_s, retry_max_s))
                            continue
                        raise
            usage = response.get('usage', {})
            tokens = usage.get('completion_tokens', usage.get('output_tokens'))
            if type(tokens) is not int or tokens < 0: raise PolicyError('missing provider usage')
            with self.lock:
                self.output_tokens += tokens
                usage_accounted = True
            row.update(status=200, usage=usage, reported_model=response.get('model'), admitted_max_tokens=reserved)
            return response
        except Exception as error:
            # No request retry and no zero-cost assumption for a failed live request.
            if reserved and not usage_accounted:
                # A lost response may still have generated billable tokens.
                # Preserve its reservation as budget consumption; actual usage
                # remains unknown in the ledger, never fabricated as zero.
                with self.lock: self.output_tokens += reserved
                row.update(usage_unknown=True, budget_output_tokens_charged=reserved)
            category = 'budget_exhausted' if isinstance(error, PolicyError) and str(error) == 'trial budget exhausted' else 'infrastructure_error'
            row.update(status='error', error_type=type(error).__name__, failure_category=category)
            raise
        finally:
            with self.lock:
                self.reserved_tokens -= reserved
                row['wall_s'] = time.time() - row['started']
                self.records.append(row)
                self.ledger.parent.mkdir(parents=True, exist_ok=True)
                with self.ledger.open('a') as file: file.write(json.dumps(row) + '\n')
            self.slots.release()

    @contextlib.contextmanager
    def serve(self):
        gateway = self

        class Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
            # Finish admitted requests before a stage reports its counters.
            # Otherwise a cancelled worker can leave paid requests unmetered
            # when the next stage constructs a new remaining-budget gateway.
            daemon_threads = False

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *_): pass
            def do_POST(self):
                try:
                    self.connection.settimeout(190)
                    length = int(self.headers.get('Content-Length', '0'))
                    if not 0 < length <= 4_000_000: raise PolicyError('request too large')
                    body = json.loads(self.rfile.read(length))
                    response = gateway.infer(self.path, body)
                    content = json.dumps(response).encode()
                    self.send_response(200)
                    self.send_header('Content-Type', 'application/json')
                except Exception as error:
                    content = json.dumps({'error': {'type': type(error).__name__, 'message': 'inference gateway rejected or failed request'}}).encode()
                    self.send_response(400 if isinstance(error, (PolicyError, ValueError)) else 502)
                self.send_header('Content-Length', str(len(content)))
                self.end_headers()
                self.wfile.write(content)

        self.path.parent.mkdir(parents=True, exist_ok=True)
        server = Server(str(self.path), Handler)
        self.path.chmod(0o666)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try: yield self
        finally:
            server.shutdown()
            server.server_close()
            self.path.unlink(missing_ok=True)


class UnixConnection(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__('localhost', timeout=190)
        self.socket_path = str(path)

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self.socket_path)


@contextlib.contextmanager
def relay(socket_path):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_): pass
        def do_POST(self):
            length = int(self.headers.get('Content-Length', '0'))
            if not 0 < length <= 4_000_000:
                self.send_error(413)
                return
            body = self.rfile.read(length)
            parsed = json.loads(body)
            connection = UnixConnection(socket_path)
            try:
                connection.request('POST', self.path, body=body, headers={'Content-Type': 'application/json'})
                response = connection.getresponse()
                result = response.read(16 * 1024 * 1024)
                self.send_response(response.status)
                stream = parsed.get('stream') and response.status == 200
                self.send_header('Content-Type', 'text/event-stream' if stream else 'application/json')
                self.end_headers()
                if stream:
                    for name, event in sse_events(json.loads(result), self.path.endswith('/messages'), True):
                        payload = (('event: ' + name + '\n') if name else '') + 'data: ' + (event if isinstance(event, str) else json.dumps(event)) + '\n\n'
                        self.wfile.write(payload.encode())
                else: self.wfile.write(result)
            finally: connection.close()
    server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try: yield f'http://127.0.0.1:{server.server_port}/v1'
    finally:
        server.shutdown()
        server.server_close()
