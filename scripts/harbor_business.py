"""Harbor-native lifecycle for the existing trusted business task services.

Used with the archived unlimited runtime, never the frozen legacy runtime.
The agent receives public RPC sockets only; a separate Harbor verifier receives
the frozen verdict. No private state or grading RPC is exposed to the agent.
"""
from contextlib import ExitStack
import json
import math
from pathlib import Path
import shlex

from flowbench.adapters.harbor_native import HarborNativeFlowAgent
from flowbench.adapters.harbor_offline import OfflineDockerEnvironment
from flowbench.adapters.business import AutomationEpisode, BizEpisode
from flowbench.adapters.business_rpc import BusinessService
from flowbench.gateway.executor import Gateway
from flowbench.io import ROOT, read_json, write_json, sha256


class BusinessDockerEnvironment(OfflineDockerEnvironment):
    def __init__(self, *args, service_root, trusted_dir, runtime_dir, **kwargs):
        super().__init__(*args, **kwargs)
        root=Path(service_root)
        self.overlay=root/('verifier-compose.json' if self._trusted_verifier_identity else 'agent-compose.json')
        if self._trusted_verifier_identity:
            volumes=[f'{trusted_dir}:/trusted:ro',f'{kwargs["environment_dir"]}:/tests:ro']
            settings={'volumes':volumes}
        else:
            volumes=[f'{runtime_dir}/flowbench:/opt/flowbench/flowbench:ro',
                     f'{root}/gateway:/gateway:ro', f'{root}/business:/business:ro']
            settings={'volumes':volumes,'user':'1000:1000',
                      'tmpfs':['/tmp:rw,exec,nosuid,nodev,size=1g,mode=1777','/app:rw,exec,nosuid,nodev,size=1g,mode=1777'],
                      'environment':{'PYTHONPATH':'/opt/flowbench','PYTHONDONTWRITEBYTECODE':'1'}}
        self.overlay.write_text(json.dumps({'services':{'main':settings}}))

    @property
    def _docker_compose_paths(self):
        return [*super()._docker_compose_paths,self.overlay]


class BusinessFlowAgent(HarborNativeFlowAgent):
    def __init__(self, *, task_path, service_root, trusted_dir, customer=None, **kwargs):
        super().__init__(**kwargs)
        self.task_path=Path(task_path);self.service_root=Path(service_root)
        self.trusted_dir=Path(trusted_dir);self.customer=customer

    async def setup(self, environment):
        if sha256(self.workflow)!=self.digest:raise ValueError('sealed workflow changed')
        from flowbench.runtime.workflow import validate_workflow
        if set(validate_workflow(self.workflow)['roles'].values())!={'dsh'}:raise ValueError('DSH roles required')
        checked=await environment.exec('python -c "import hmz, deepseek_harness, flowbench"',timeout_sec=30)
        if checked.return_code:raise RuntimeError('native runtime unavailable')

    async def run(self, instruction, environment, context):
        manifest=read_json(self.task_path/'manifest.json');group=manifest['source']['benchmark']
        audit=self.audit_dir;audit.mkdir(parents=True,exist_ok=True)
        if group=='saas-bench':
            from flowbench.adapters.saas import SaaSEpisode
            episode=SaaSEpisode(self.task_path,audit/'saas')
        elif group=='automationbench':episode=AutomationEpisode(read_json(self.task_path/'tests/task.json'))
        elif group=='bizagentbench':episode=BizEpisode(self.task_path.name)
        else:raise ValueError('unsupported business benchmark')
        if group=='bizagentbench':
            from flowbench.adapters.customer import CustomerSimulator,MockCustomerEndpoint
            config=dict(self.customer or {},mode=self.mode,max_requests=None,max_calls_per_message=None,max_output_tokens=None,wall_time_limit_s=None)
            episode.user_simulator=CustomerSimulator(episode,config,audit/'customer.jsonl',endpoint=MockCustomerEndpoint() if self.mode=='mock' else None)
        service=BusinessService(episode,self.service_root/'business/tools.sock',audit/'business.jsonl',max_calls=math.inf)
        gateway=Gateway(socket_path=self.gateway_dir/'inference.sock',ledger=audit/'gateway.jsonl',
                        model=self.executor_model,base_url=self.executor_base_url,mode=self.mode,
                        max_requests=None,max_output_tokens=None,concurrency=4,fixture='business-'+group)
        (self.gateway_dir/'workflow.py').write_bytes(self.workflow.read_bytes())
        (self.gateway_dir/'instruction.md').write_text(instruction.replace('You have a budget of ~50 tool-using turns — favor parallel tool calls and avoid duplicate searches. ',''))
        self.logs_dir.mkdir(parents=True,exist_ok=True)
        try:
            with ExitStack() as stack:
                if group=='saas-bench':stack.enter_context(episode.serve())
                stack.enter_context(service.serve());stack.enter_context(gateway.serve())
                command=shlex.join(['python','-m','flowbench.runtime.native_worker','--workflow','/gateway/workflow.py',
                    '--instruction','/gateway/instruction.md','--hash',self.digest,'--model',self.executor_model])
                execution=await environment.exec(command,cwd='/app',timeout_sec=None)
                (self.logs_dir/'native-business.log').write_text((execution.stdout or '')+(execution.stderr or ''))
                verdict=service.freeze_and_verify();verdict['task_id']=manifest['task_id']
                write_json(self.trusted_dir/'native-verdict.json',verdict)
                write_json(audit/'final-world.json',episode.snapshot())
                context.metadata={'workflow_sha256':self.digest,'return_code':execution.return_code,
                                  'executor_requests':gateway.requests,'executor_output_tokens':gateway.output_tokens,
                                  'business_calls':service.calls,'humanize_fakes':False,'mode':self.mode}
                context.cost_usd=0.0 if self.mode=='mock' else None
                if execution.return_code:raise RuntimeError('native Humanize execution failed; see native stage log')
        finally:
            if group=='bizagentbench':episode.user_simulator.close()
