"""Fixed native BizAgentBench customer, independent of the tested planner.

Private facts and customer portal tools stay in this controller-side participant.
The upstream HTTPUser and ReasoningEndpoint retain their history/receipt rules.
"""
import json
import os
from pathlib import Path
import time
import sys
from urllib.parse import urlsplit
from flowbench.io import ROOT


class CustomerInfrastructureError(RuntimeError):
    pass


class MockCustomerEndpoint:
    """Deterministic transport fixture: never supplies consent or a task answer."""
    config = {'model': 'mock-customer'}
    def complete(self, messages, tools):
        from tau2.data_model.message import UserMessage
        return UserMessage(role='user', content='Offline customer fixture. No approval has been granted.', usage={'completion_tokens': 16})
    def close(self):
        pass


class CustomerSimulator:
    def __init__(self, episode, config, ledger, *, endpoint=None):
        sys.path.insert(0, str(ROOT / 'vendor/BizAgentBench/third_party/tau2-bench/src'))
        from payment.runtime.interaction.domain import get_environment
        from payment.runtime.interaction.tau.llm import HTTPUser
        from payment.runtime.interaction.transport.endpoint_base import ReasoningEndpoint
        from payment.runtime.interaction.user_policy import USER_POLICY
        from payment.runtime.core.factory import specifications
        self.config = dict(config)
        self.calls = 0
        self.tokens = 0
        self.started = time.monotonic()
        self.tools = {name: spec for name, spec in specifications(
            episode.contract['engine_profile'], product_scope=episode.contract['product_scope']).items()
                      if spec['actor'] == 'user'}
        if endpoint is None:
            url = urlsplit(config['base_url'])
            if config['mode'] == 'mock':
                if url.hostname not in {'127.0.0.1', 'localhost', '::1'}:
                    raise ValueError('mock customer requires loopback')
            elif config['mode'] != 'live' or os.environ.get('FLOWBENCH_ENABLE_LIVE') != '1':
                raise ValueError('live customer is disabled')
            elif url.scheme != 'https' or not os.environ.get(config['api_key_env']):
                raise ValueError('live customer requires HTTPS and its configured API key')
            endpoint = ReasoningEndpoint(config, 'user', Path(ledger))
        self.endpoint = endpoint
        environment = get_environment(contract_snapshot=episode.contract)

        class NativeCustomer(HTTPUser):
            @property
            def global_simulation_guidelines(self):
                return USER_POLICY

        self.participant = NativeCustomer(episode.contract['instructions'], environment.get_user_tools(), endpoint)
        self.state = self.participant.get_init_state()

    def __call__(self, message, episode):
        from tau2.data_model.message import AssistantMessage, ToolMessage
        current = AssistantMessage(role='assistant', content=message)
        writes = 0
        try:
            for _ in range(self.config.get('max_calls_per_message', 8)):
                if self.calls >= self.config.get('max_requests', 128) or self.tokens >= self.config.get('max_output_tokens', 32768):
                    raise CustomerInfrastructureError('fixed customer budget exhausted')
                if time.monotonic() - self.started > self.config.get('wall_time_limit_s', 5400):
                    raise CustomerInfrastructureError('fixed customer deadline exhausted')
                self.calls += 1
                self.endpoint.config['max_tokens'] = min(2048, self.config.get('max_output_tokens', 32768) - self.tokens)
                previous_api_calls = len(getattr(self.endpoint, 'calls', []))
                response, self.state = self.participant.generate_next_message(current, self.state)
                usage = response.usage or {}
                if not isinstance(usage, dict):
                    usage = usage.model_dump()
                count = usage.get('completion_tokens', usage.get('output_tokens'))
                if count is None and len(getattr(self.endpoint, 'calls', [])) > previous_api_calls:
                    raise CustomerInfrastructureError('missing provider customer usage')
                # Queued public text is delivered without an additional API call.
                if count is not None:
                    if type(count) is not int or count < 0:
                        raise CustomerInfrastructureError('invalid customer usage')
                    self.tokens += count
                calls = response.tool_calls or []
                if not calls:
                    return response.content or ''
                if len(calls) != 1 or calls[0].name not in self.tools:
                    raise CustomerInfrastructureError('customer violated its one-portal-action boundary')
                call = calls[0]
                if not self.tools[call.name]['read']:
                    writes += 1
                    if writes > 1:
                        raise CustomerInfrastructureError('customer requested multiple writes for one support message')
                receipt = episode.engine.call('user', call.name, **call.arguments)
                current = ToolMessage(id=call.id, name=call.name, role='tool', requestor='user', content=json.dumps(receipt))
            raise CustomerInfrastructureError('customer did not yield within its per-message budget')
        except CustomerInfrastructureError:
            raise
        except Exception as error:
            raise CustomerInfrastructureError(type(error).__name__ + ': ' + str(error)) from error

    def close(self):
        self.endpoint.close()
