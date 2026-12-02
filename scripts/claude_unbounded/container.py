"""Container entrypoint: byte transport plus exec of the official Claude CLI."""
import os
import socket
import socketserver
import subprocess
import sys
import threading


class Bridge(socketserver.BaseRequestHandler):
    def handle(self):
        upstream = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        upstream.connect('/gateway/claude.sock')
        def copy(a, b):
            try:
                while chunk := a.recv(65536): b.sendall(chunk)
                b.shutdown(socket.SHUT_WR)
            except OSError: pass
        thread = threading.Thread(target=copy,args=(self.request,upstream),daemon=True)
        thread.start(); copy(upstream,self.request); upstream.close()


if __name__ == '__main__':
    server = socketserver.ThreadingTCPServer(('127.0.0.1', 8765), Bridge)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever,daemon=True).start()
    os.makedirs('/tmp/home',exist_ok=True)
    # Only the dummy transport credential is visible in the isolated container.
    os.environ.update(HOME='/tmp/home',CLAUDE_CONFIG_DIR='/tmp/home/.claude',
        ANTHROPIC_BASE_URL='http://127.0.0.1:8765',ANTHROPIC_API_KEY='',
        ANTHROPIC_AUTH_TOKEN='flowbench-transport-placeholder',
        CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC='1',DISABLE_AUTOUPDATER='1',
        DISABLE_TELEMETRY='1',DISABLE_ERROR_REPORTING='1',
        CLAUDE_CODE_DISABLE_AUTO_MEMORY='1')
    model = sys.argv[1]
    for key in ['ANTHROPIC_MODEL','ANTHROPIC_DEFAULT_OPUS_MODEL','ANTHROPIC_DEFAULT_SONNET_MODEL',
                'ANTHROPIC_DEFAULT_HAIKU_MODEL','ANTHROPIC_DEFAULT_FABLE_MODEL','CLAUDE_CODE_SUBAGENT_MODEL']:
        os.environ[key]=model
    command = ['/opt/claude','-p','--model',model,
        '--output-format','stream-json','--verbose','--include-partial-messages',
        '--dangerously-skip-permissions','--tools','Read,Write,Edit,Glob,Grep,Bash',
        '--disable-slash-commands','--strict-mcp-config','--mcp-config','{"mcpServers":{}}',
        '--setting-sources','','--no-session-persistence','--no-chrome']
    with open('/input/planner-prompt.txt') as prompt:
        result = subprocess.run(command,stdin=prompt)
    sys.exit(result.returncode)
