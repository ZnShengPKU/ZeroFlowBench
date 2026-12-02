"""Launch business tasks through real `harbor run`, with mock-only qualification.

Runtime, task copy and job config are archived for review. No API key is loaded
by this qualification entry point and no existing experiment is modified.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import toml

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from flowbench.io import read_json,write_json,package_hash,sha256
from scripts.runtime_profile import build_runtime


def run(task,submission,output,runtime,*,mode='mock',executor=None,customer=None):
    if mode not in {'mock','live'}:raise ValueError('invalid mode')
    executor=executor or {'model':'deepseek-flash','base_url':'https://api.deepseek.com'}
    if mode=='live':
        from urllib.parse import urlsplit
        if os.environ.get('FLOWBENCH_ENABLE_LIVE')!='1' or not os.environ.get('DEEPSEEK_API_KEY'):
            raise ValueError('live mode requires explicit enablement and configured DeepSeek credentials')
        if urlsplit(executor['base_url']).hostname!='api.deepseek.com':raise ValueError('fixed DeepSeek executor required')
        if customer and urlsplit(customer['base_url']).hostname!='api.deepseek.com':raise ValueError('fixed DeepSeek customer required')
    task=Path(task).resolve();submission=Path(submission).resolve();output=Path(output).resolve()
    output.mkdir(parents=True,exist_ok=False)
    receipt=read_json(submission/'receipt.json')
    if receipt['workflow_sha256']!=sha256(submission/'workflow.py'):raise ValueError('sealed artifact changed')
    image=read_json(ROOT/'experiments/prekey-lock.json')['runner_image']
    staged=output/'task';shutil.copytree(task,staged)
    # Harbor executes test.sh directly; the legacy wrapper used `sh test.sh`.
    # Change only the staged copy's executable bit, preserving original bytes.
    (staged/'tests/test.sh').chmod(0o755)
    config=toml.loads((staged/'task.toml').read_text())
    config['agent'].pop('timeout_sec',None);config['agent']['network_mode']='no-network'
    config['environment'].update(docker_image=image,network_mode='no-network')
    # An explicit verifier image makes Harbor resolve the environment directory
    # to tests/. The provider supplies these original tests as a readonly mount.
    config['verifier'].update(environment_mode='separate',network_mode='no-network',environment={'docker_image':image,'network_mode':'no-network'})
    (staged/'task.toml').write_text(toml.dumps(config))
    trusted=output/'trusted';trusted.mkdir(mode=0o755)
    with tempfile.TemporaryDirectory(prefix='fb-harbor-biz-',dir='/tmp') as tmp:
        root=Path(tmp);root.chmod(0o755)
        for folder in ['gateway','business']:(root/folder).mkdir(mode=0o755)
        envargs=dict(service_root=str(root),trusted_dir=str(trusted),runtime_dir=str(runtime))
        job={'job_name':'harbor-business','jobs_dir':str(output/'jobs'),'n_concurrent_trials':1,'retry':{'max_retries':0},
             'environment':{'import_path':'scripts.harbor_business:BusinessDockerEnvironment','delete':True,'kwargs':envargs},
             'agents':[{'import_path':'scripts.harbor_business:BusinessFlowAgent','kwargs':dict(
                 task_path=str(task),service_root=str(root),trusted_dir=str(trusted),
                 workflow_path=str(submission/'workflow.py'),workflow_sha256=receipt['workflow_sha256'],
                 gateway_dir=str(root/'gateway'),audit_dir=str(output/'audit'),limits={},mode=mode,customer=customer,
                 executor_model=executor['model'],executor_base_url=executor['base_url'])}],
             'tasks':[{'path':str(staged)}]}
        write_json(output/'job.json',job)
        env=dict(os.environ,PYTHONPATH=str(runtime)+':'+str(ROOT),PYTHONDONTWRITEBYTECODE='1')
        for name in ['OPENROUTER_API_KEY','ANTHROPIC_API_KEY']:env.pop(name,None)
        if mode=='mock':env.pop('DEEPSEEK_API_KEY',None)
        with (output/'harbor.log').open('w') as log:
            done=subprocess.run([str(ROOT/'.venv/bin/harbor'),'run','-c',str(output/'job.json')],env=env,stdout=log,stderr=subprocess.STDOUT)
    trials=[read_json(f) for f in (output/'jobs/harbor-business').glob('*/result.json')]
    if len(trials)!=1:raise RuntimeError('expected one Harbor trial; see harbor.log')
    trial=trials[0];meta=(trial.get('agent_result') or {}).get('metadata') or {}
    reward=(trial.get('verifier_result') or {}).get('rewards')
    checks={'harbor_cli_exit_zero':done.returncode==0,'native_exit_zero':meta.get('return_code')==0,
            'no_harbor_exception':not trial.get('exception_info'),'verifier_ran':reward is not None,
            'private_verdict_written':(trusted/'native-verdict.json').exists()}
    write_json(output/'qualification.json',dict(checks=checks,task_id=read_json(task/'manifest.json')['task_id'],
        mode=mode,model_performance_score=mode=='live',mock_model_calls_only=mode=='mock',rewards=reward,runtime_sha256=package_hash(runtime)))
    if not all(checks.values()):raise RuntimeError('business Harbor qualification failed: '+str(checks))
    return checks


def main():
    parser=argparse.ArgumentParser();parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--task',type=Path,required=True)
    parser.add_argument('--submission',type=Path,required=True)
    args=parser.parse_args()
    if os.geteuid()!=0:raise ValueError('use sudo for the existing Docker task lifecycle')
    out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
    runtime=build_runtime(out)
    for script in ['harbor_business.py','run_harbor_business.py']:shutil.copyfile(ROOT/'scripts'/script,out/script)
    result=run(args.task,args.submission,out/'trial',runtime)
    write_json(out/'qualification-summary.json',result)


if __name__=='__main__':main()
