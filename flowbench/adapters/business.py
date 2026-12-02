"""Trusted adapters over the upstream business engines, without model calls.

Run in the controller, never import this module in the agent container. Task
contracts, mutable worlds, user facts and grading functions stay controller-side.
"""
from copy import deepcopy
import json
from pathlib import Path
import sys
from typing import get_args, get_origin, Literal

ROOT = Path(__file__).resolve().parents[2]


class AutomationEpisode:
    def __init__(self, frozen_task):
        sys.path.insert(0, str(ROOT / 'vendor/AutomationBench'))
        from automationbench.schema.world import WorldState
        from automationbench.runner import compute_allowed_services, strip_none_values
        self.task = deepcopy(frozen_task)
        info = self.task['info']
        if isinstance(info, str):
            info = json.loads(info)
        info = strip_none_values(info)
        self.state = {'info': info, 'initial_state': deepcopy(info['initial_state'])}
        self.world = WorldState(**info['initial_state'])
        self.world.meta.allowed_services = compute_allowed_services(
            info['initial_state'], info['assertions'], info['zapier_tools'])
        self.state['world'] = self.world
        self.trace = []

    def tools(self):
        from automationbench.tools.zapier.meta import search_tools, execute_tool
        from automationbench.tool_wrapper import _create_tool_wrapper
        from agents.function_schema import function_schema
        return [{'type': 'function', 'function': {
            'name': fn.__name__, 'description': fn.__doc__,
            'parameters': function_schema(_create_tool_wrapper(fn, ['world'])).params_json_schema,
        }} for fn in [search_tools, execute_tool]]

    def call(self, name, arguments):
        from automationbench.tools.zapier.meta import search_tools, execute_tool
        if name == 'search_tools':
            result = search_tools(**arguments)
        elif name == 'execute_tool':
            # No caller-supplied world or actor can override trusted injection.
            if set(arguments) != {'tool_name', 'arguments'}:
                raise ValueError('execute_tool expects tool_name and JSON arguments')
            result = execute_tool(self.world, **arguments)
        else:
            raise ValueError('tool is not in the public AutomationBench surface')
        self.trace.append({'seq': len(self.trace), 'name': name,
                           'arguments': deepcopy(arguments), 'result': deepcopy(result)})
        return result

    def verify(self):
        from automationbench.rubric import partial_credit, task_completed_correctly
        score = partial_credit(self.state)
        return {'raw_score': score, 'success': bool(task_completed_correctly(self.state)),
                'checks': deepcopy(self.state['_assertion_results'])}

    def snapshot(self):
        return self.world.model_dump(mode='json')


class BizEpisode:
    def __init__(self, case_id, *, user_simulator=None):
        sys.path.insert(0, str(ROOT / 'vendor/BizAgentBench'))
        from payment.runtime.tasks.contracts import read_contract
        from payment.runtime.core.factory import make_engine
        self.contract = read_contract(case_id)
        self.engine = make_engine(deepcopy(self.contract['initial_world']), self.contract['engine_profile'])
        self.user_simulator = user_simulator
        self.dialogue = []

    def tools(self):
        from payment.runtime.core.factory import specifications
        result = []
        for name, spec in specifications(self.contract['engine_profile'], product_scope=self.contract['product_scope']).items():
            if spec['actor'] != 'assistant':
                continue
            properties, required = {}, []
            for row in spec['params']:
                key, kind = row[:2]
                schema = {'type': {str: 'string', int: 'integer', bool: 'boolean', dict: 'object', list: 'array'}.get(kind, 'string')}
                if get_origin(kind) is Literal:
                    schema['enum'] = list(get_args(kind))
                if kind is list:
                    schema['items'] = {}
                properties[key] = schema
                if len(row) == 2:
                    required.append(key)
                else:
                    schema['default'] = row[2]
            result.append({'type': 'function', 'function': {'name': name,
                           'description': spec.get('description', name),
                           'parameters': {'type': 'object', 'properties': properties,
                                          'required': required, 'additionalProperties': False}}})
        # Sending customer-facing text advances the native user role. The model
        # cannot impersonate that role or invoke its tools through call().
        result.append({'type': 'function', 'function': {'name': 'message_customer',
                       'description': 'Send one message to the customer and receive their next response.',
                       'parameters': {'type': 'object', 'properties': {'message': {'type': 'string'}},
                                      'required': ['message'], 'additionalProperties': False}}})
        return result

    def call(self, name, arguments):
        if name == 'message_customer':
            if set(arguments) != {'message'} or not isinstance(arguments['message'], str):
                raise ValueError('message_customer expects one string')
            if self.user_simulator is None:
                raise RuntimeError('User simulator is not configured; never auto-approve requests')
            answer = self.user_simulator(arguments['message'], self)
            self.dialogue.append({'support': arguments['message'], 'customer': answer})
            return answer
        return self.engine.call('assistant', name, **arguments)

    def verify(self):
        from payment.runtime.evaluation.runner import verify
        verdict = verify(self.engine.w, self.contract)
        return {'raw_score': float(verdict['strict_success']),
                'success': bool(verdict['strict_success']), 'native': verdict}

    def snapshot(self):
        return deepcopy(self.engine.w)
