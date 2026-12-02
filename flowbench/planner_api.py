"""Provider clients for the ordinary bounded planner harness; no task execution."""
import asyncio
import json
import os
import urllib.parse
import urllib.request
import urllib.error

from flowbench.gateway.executor import NoRedirect

TOOLS = [
    {"name": "read_file", "description": "Read a public bundle file or your workflow.py draft by relative path.", "parameters": {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"], "additionalProperties": False}},
    {"name": "write_file", "description": "Write the single workflow.py artifact.", "parameters": {"type": "object", "properties": {"path": {"type": "string", "enum": ["workflow.py"]}, "content": {"type": "string"}}, "required": ["path", "content"], "additionalProperties": False}},
    {"name": "check_syntax", "description": "Parse the submitted Python without executing it.", "parameters": {"type": "object", "properties": {}, "additionalProperties": False}},
    {"name": "submit", "description": "Seal the workflow and finish permanently.", "parameters": {"type": "object", "properties": {}, "additionalProperties": False}},
]


def wire_messages(messages, protocol):
    result = []
    for message in messages:
        if message['role'] == 'assistant':
            response = message['content']
            if protocol == 'openai':
                item = {"role": "assistant", "content": response.get('content') or None}
                if response.get('reasoning_content') is not None:
                    item['reasoning_content'] = response['reasoning_content']
                if response.get('tool_calls'):
                    item['tool_calls'] = [{"id": c['id'], "type": "function", "function": {"name": c['name'], "arguments": json.dumps(c['arguments'])}} for c in response['tool_calls']]
            else:
                content = ([{"type": "text", "text": response['content']}] if response.get('content') else [])
                content += [{"type": "tool_use", "id": c['id'], "name": c['name'], "input": c['arguments']} for c in response.get('tool_calls', [])]
                item = {"role": "assistant", "content": content}
        elif message['role'] == 'tool':
            item = {"role": "tool", "tool_call_id": message['tool_call_id'], "content": message['content']} if protocol == 'openai' else {"role": "user", "content": [{"type": "tool_result", "tool_use_id": message['tool_call_id'], "content": message['content']}]}
        else:
            item = {"role": message['role'], "content": message['content']}
        if protocol == 'anthropic' and result and item['role'] == result[-1]['role'] and isinstance(item['content'], list) and isinstance(result[-1]['content'], list):
            result[-1]['content'].extend(item['content'])
        else:
            result.append(item)
    return result


class APIPlanner:
    def __init__(self, *, model, base_url, protocol='openai', key_env='PLANNER_API_KEY', mode='live'):
        if protocol not in {'openai', 'anthropic'} or mode not in {'mock', 'live'}:
            raise ValueError('unsupported planner protocol or mode')
        url = urllib.parse.urlparse(base_url)
        if mode == 'mock' and url.hostname not in {'127.0.0.1', 'localhost', '::1'}:
            raise ValueError('mock planner must use a loopback endpoint')
        if mode == 'live' and os.environ.get('FLOWBENCH_ENABLE_LIVE') != '1':
            raise ValueError('live calls require FLOWBENCH_ENABLE_LIVE=1')
        if mode == 'live' and url.scheme != 'https':
            raise ValueError('live provider endpoint must use HTTPS')
        self.key = os.environ.get(key_env, 'mock' if mode == 'mock' else '')
        if not self.key:
            raise ValueError(f'missing {key_env}')
        self.name, self.mode, self.protocol = model, mode, protocol
        self.base_url = base_url.rstrip('/')
        self.max_output_tokens = None
        self.usage = []

    async def complete(self, messages):
        return await asyncio.to_thread(self._complete, messages)

    def _complete(self, messages):
        if self.max_output_tokens is not None and (type(self.max_output_tokens) is not int or self.max_output_tokens <= 0):
            raise ValueError('planner output budget exhausted before request')
        # v2 imposes only a turn limit. Omit max_tokens for provider defaults in
        # both DeepSeek HTTP protocols; the Anthropic SDK is not used here.
        # Explicit caps remain supported for historical protocol regression tests.
        body = {"model": self.name, "messages": wire_messages(messages, self.protocol)}
        if self.max_output_tokens is not None:
            body["max_tokens"] = self.max_output_tokens
        headers = {'Content-Type': 'application/json'}
        if self.protocol == 'openai':
            body['tools'] = [{"type": "function", "function": t} for t in TOOLS]
            headers['Authorization'] = 'Bearer ' + self.key
            path = '/chat/completions'
        else:
            body['tools'] = [{"name": t['name'], "description": t['description'], "input_schema": t['parameters']} for t in TOOLS]
            headers.update({'x-api-key': self.key, 'anthropic-version': '2023-06-01'})
            path = '/messages'
        request = urllib.request.Request(self.base_url + path, data=json.dumps(body).encode(), headers=headers)
        # No transparent retries: one HTTP request is one counted planner turn.
        handlers = [NoRedirect()]
        if self.mode == 'mock':
            handlers.append(urllib.request.ProxyHandler({}))
        try:
            with urllib.request.build_opener(*handlers).open(request, timeout=1800) as response:
                data = json.load(response)
        except urllib.error.HTTPError as exc:
            detail = exc.read(4096).decode('utf-8', errors='replace').replace(self.key, '[REDACTED]')
            raise RuntimeError(f'provider HTTP {exc.code}: {detail}') from None
        usage = data.get('usage', {})
        self.usage.append(usage)
        if self.protocol == 'openai':
            choice = data['choices'][0]
            msg = choice['message']
            finish_reason = choice.get('finish_reason')
            raw_calls = msg.get('tool_calls', [])
            calls = []
            parse_error = None
            if finish_reason != 'length':
                try:
                    calls = [{"id": c['id'], "name": c['function']['name'], "arguments": json.loads(c['function']['arguments'])} for c in raw_calls]
                    if any(not isinstance(c['arguments'], dict) for c in calls):
                        raise ValueError('tool arguments must be JSON objects')
                except (ValueError, KeyError, TypeError) as exc:
                    calls, parse_error = [], type(exc).__name__ + ': ' + str(exc)
            tokens = usage.get('completion_tokens')
            content, final = msg.get('content'), choice.get('finish_reason') == 'stop'
        else:
            finish_reason = 'length' if data.get('stop_reason') == 'max_tokens' else data.get('stop_reason')
            raw_calls, parse_error = [], None
            calls = [{"id": c['id'], "name": c['name'], "arguments": c['input']} for c in data['content'] if c['type'] == 'tool_use']
            content = '\n'.join(c['text'] for c in data['content'] if c['type'] == 'text')
            tokens, final = usage.get('output_tokens'), data.get('stop_reason') == 'end_turn'
        if type(tokens) is not int or tokens < 0:
            raise ValueError('provider did not return trustworthy output token accounting')
        result = {"content": content, "tool_calls": calls, "final": final and not calls, "output_tokens": tokens, "usage": usage, "reported_model": data.get('model'), "finish_reason": finish_reason}
        if finish_reason == 'length' or parse_error:
            result.update(tool_calls=[], final=False, raw_tool_calls=raw_calls)
        if parse_error:
            result['response_error'] = parse_error
        if self.protocol == 'openai' and 'reasoning_content' in msg:
            result['reasoning_content'] = msg['reasoning_content']
        return result
