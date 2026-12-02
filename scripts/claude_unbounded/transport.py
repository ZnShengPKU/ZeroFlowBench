"""Credential-isolating HTTP transport for the unmodified official Claude CLI.

It never synthesizes prompts, tools, assistant messages, or max_tokens. Native
request/response bodies are preserved. Only authentication is replaced outside
the untrusted container. No benchmark token/time ceiling is imposed.
"""
from contextlib import contextmanager
import fcntl
import http.server
import json
import os
from pathlib import Path
import socketserver
import threading
import time
import urllib.request
import urllib.error


class Transport:
    def __init__(self, socket_path, output, model, base_url, key, *, mock=None, pacing=None):
        self.socket_path, self.output = Path(socket_path), Path(output)
        self.model, self.base_url, self.key = model, base_url.rstrip('/'), key
        self.mock, self.pacing = mock, pacing
        self.calls = 0
        self.failure = None
        self.lock = threading.Lock()
        self.records = []

    def pace(self):
        if not self.pacing:
            return
        with open(self.pacing, 'a+') as handle:
            fcntl.flock(handle, fcntl.LOCK_EX)
            handle.seek(0)
            last = float(handle.read() or 0)
            time.sleep(max(0, last + 3.2 - time.time()))
            handle.seek(0); handle.truncate(); handle.write(str(time.time())); handle.flush()

    @contextmanager
    def serve(self):
        owner = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def error(self, code, message):
                data = json.dumps({'type': 'error', 'error': {'type': 'invalid_request_error', 'message': message}}).encode()
                self.send_response(code); self.send_header('Content-Type', 'application/json')
                self.send_header('Content-Length', str(len(data))); self.end_headers(); self.wfile.write(data)

            def do_POST(self):
                if self.path.split('?')[0] != '/v1/messages':
                    self.error(403, 'Only native Messages inference is available'); return
                data = self.rfile.read(int(self.headers.get('Content-Length', 0)))
                try:
                    body = json.loads(data)
                except ValueError:
                    self.error(400, 'Invalid JSON'); return
                if body.get('model') != owner.model:
                    self.error(403, 'Model differs from the locked trial'); return
                with owner.lock:
                    if owner.failure:
                        self.error(403, 'Trial transport stopped after an upstream failure; no automatic paid retry'); return
                    owner.calls += 1
                    index = owner.calls
                # No auth headers in evidence. Native body is retained byte-for-byte.
                (owner.output / f'request-{index:02d}.json').write_bytes(data)
                rec = {'index': index, 'started_at': time.time(), 'model': body['model'],
                       'native_max_tokens': body.get('max_tokens'), 'stream': body.get('stream'),
                       'user_agent': self.headers.get('User-Agent'),
                       'anthropic_beta': self.headers.get('anthropic-beta'), 'status': 'in_flight'}
                owner.records.append(rec)
                owner.flush()
                try:
                    owner.pace()
                    if owner.mock:
                        payload = owner.mock(index, body)
                        self.send_response(200); self.send_header('Content-Type', 'text/event-stream')
                        self.end_headers(); self.wfile.write(payload)
                        (owner.output / f'response-{index:02d}.sse').write_bytes(payload)
                        rec.update(status='completed', http_status=200)
                    else:
                        headers = {k:v for k,v in self.headers.items() if k.lower() not in
                                   {'host','authorization','x-api-key','content-length','connection','accept-encoding'}}
                        headers.update(Authorization='Bearer '+owner.key, **{'x-api-key':owner.key,'Accept-Encoding':'identity'})
                        request = urllib.request.Request(owner.base_url + self.path, data=data, headers=headers)
                        with urllib.request.urlopen(request, timeout=600) as response:
                            self.send_response(response.status)
                            self.send_header('Content-Type', response.headers.get('Content-Type', 'text/event-stream'))
                            self.end_headers()
                            with (owner.output / f'response-{index:02d}.sse').open('wb') as evidence:
                                while chunk := response.read1(65536):
                                    evidence.write(chunk); evidence.flush()
                                    self.wfile.write(chunk); self.wfile.flush()
                            rec.update(status='completed', http_status=response.status)
                except urllib.error.HTTPError as exc:
                    payload = exc.read()
                    # Error bodies can include request context; redact credentials defensively.
                    payload = payload.replace(owner.key.encode(), b'[REDACTED]') if owner.key else payload
                    (owner.output / f'response-{index:02d}.error').write_bytes(payload)
                    owner.failure = f'upstream HTTP {exc.code}'
                    rec.update(status='infrastructure_error', http_status=exc.code)
                    self.error(exc.code, owner.failure + ': ' + payload.decode(errors='replace')[:2000])
                except Exception as exc:
                    owner.failure = type(exc).__name__ + ': transport interrupted'
                    rec.update(status='infrastructure_error', error=owner.failure)
                    try: self.error(502, owner.failure)
                    except OSError: pass
                finally:
                    rec['finished_at'] = time.time(); owner.flush()

        class Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
            daemon_threads = True
        server = Server(str(self.socket_path), Handler)
        os.chmod(self.socket_path, 0o666)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try: yield self
        finally:
            server.shutdown(); server.server_close(); thread.join()

    def flush(self):
        with (self.output / 'transport.json').open('w') as file:
            json.dump({'calls': self.calls, 'failure': self.failure, 'requests': self.records}, file, indent=2)


def mock_response(index, body, source, forever=False):
    if index == 1 or forever:
        block = {'type':'tool_use','id':f'tool_{index}','name':'Write',
                 'input':{'file_path':'/work/workflow.py','content':source}}
        reason = 'tool_use'
    else:
        block = {'type':'text','text':'The Humanize flow is complete in workflow.py.'}
        reason = 'end_turn'
    msg = {'id':f'msg_{index}','type':'message','role':'assistant','model':body['model'],
           'content':[], 'stop_reason':None,'stop_sequence':None,'usage':{'input_tokens':100,'output_tokens':1}}
    start = dict(block)
    if block['type']=='tool_use': start['input']={}
    else: start['text']=''
    delta = ({'type':'input_json_delta','partial_json':json.dumps(block['input'])}
             if block['type']=='tool_use' else {'type':'text_delta','text':block['text']})
    events = [('message_start',{'type':'message_start','message':msg}),
              ('content_block_start',{'type':'content_block_start','index':0,'content_block':start}),
              ('content_block_delta',{'type':'content_block_delta','index':0,'delta':delta}),
              ('content_block_stop',{'type':'content_block_stop','index':0}),
              ('message_delta',{'type':'message_delta','delta':{'stop_reason':reason,'stop_sequence':None},'usage':{'output_tokens':100}}),
              ('message_stop',{'type':'message_stop'})]
    return ''.join(f'event: {name}\ndata: {json.dumps(event)}\n\n' for name,event in events).encode()
