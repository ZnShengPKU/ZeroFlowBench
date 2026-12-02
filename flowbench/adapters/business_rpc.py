"""Small Unix-socket public tool surface. No reset, grade, snapshot or user-actor RPC."""
import argparse
from contextlib import contextmanager
import json
from pathlib import Path
import socket
import socketserver
import threading

MAX_MESSAGE = 2 * 1024 * 1024


class BusinessService:
    def __init__(self, episode, socket_path, ledger, max_calls=1024):
        self.episode, self.socket_path, self.ledger = episode, Path(socket_path), Path(ledger)
        self.max_calls, self.calls = max_calls, 0
        self.lock = threading.Lock()
        self.frozen = False
        self.infrastructure_error = None

    def dispatch(self, request):
        with self.lock:
            if self.frozen:
                raise RuntimeError('episode is frozen')
            if request.get('method') == 'tools/list':
                return self.episode.tools()
            if request.get('method') != 'tools/call' or set(request) != {'method', 'name', 'arguments'}:
                raise ValueError('unknown operation')
            if self.calls >= self.max_calls:
                raise RuntimeError('business tool budget exhausted')
            self.calls += 1
            row = {'seq': self.calls, 'name': request['name'], 'arguments': request['arguments']}
            try:
                result = self.episode.call(request['name'], request['arguments'])
                row['result'] = result
                return result
            except Exception as error:
                row['error'] = type(error).__name__ + ': ' + str(error)
                from flowbench.adapters.customer import CustomerInfrastructureError
                if isinstance(error, CustomerInfrastructureError):
                    self.infrastructure_error = str(error)
                raise
            finally:
                with self.ledger.open('a') as stream:
                    stream.write(json.dumps(row, ensure_ascii=False) + '\n')

    def freeze_and_verify(self):
        with self.lock:
            self.frozen = True
            if self.infrastructure_error:
                raise RuntimeError('fixed customer infrastructure failure: ' + self.infrastructure_error)
            return self.episode.verify()

    @contextmanager
    def serve(self):
        service = self

        class Handler(socketserver.StreamRequestHandler):
            def handle(self):
                self.connection.settimeout(30)
                raw = self.rfile.readline(MAX_MESSAGE + 1)
                try:
                    if len(raw) > MAX_MESSAGE:
                        raise ValueError('request too large')
                    result = {'result': service.dispatch(json.loads(raw))}
                except Exception as error:
                    result = {'error': type(error).__name__ + ': ' + str(error)}
                self.wfile.write((json.dumps(result) + '\n').encode())

        self.socket_path.parent.mkdir(parents=True, exist_ok=True)
        self.ledger.parent.mkdir(parents=True, exist_ok=True)
        # Refuse to replace a socket from another episode.
        server = socketserver.ThreadingUnixStreamServer(str(self.socket_path), Handler)
        server.daemon_threads = True
        self.socket_path.chmod(0o666)  # only this episode's container mounts its parent
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield self
        finally:
            server.shutdown()
            server.server_close()
            thread.join()
            self.socket_path.unlink(missing_ok=True)


def request(socket_path, payload):
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(120)
        connection.connect(str(socket_path))
        connection.sendall((json.dumps(payload) + '\n').encode())
        response = json.loads(connection.makefile('rb').readline(8 * MAX_MESSAGE))
    if 'error' in response:
        raise RuntimeError(response['error'])
    return response['result']


def main():
    parser = argparse.ArgumentParser(description='Call benchmark business tools, without access to hidden state')
    parser.add_argument('--socket', default='/business/tools.sock')
    parser.add_argument('name', help='list or a tool name from the tool list')
    parser.add_argument('arguments', nargs='?', default='{}')
    args = parser.parse_args()
    payload = {'method': 'tools/list'} if args.name == 'list' else {
        'method': 'tools/call', 'name': args.name, 'arguments': json.loads(args.arguments)}
    print(json.dumps(request(args.socket, payload), ensure_ascii=False))


if __name__ == '__main__':
    main()
