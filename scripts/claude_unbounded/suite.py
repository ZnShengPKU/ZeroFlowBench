"""Fresh four-model experiment: uncapped official Claude Code generation."""
import argparse
from concurrent.futures import ProcessPoolExecutor,wait,FIRST_COMPLETED
import json
import multiprocessing
import os
from pathlib import Path
import shutil
import sys
import time
import urllib.request

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT))
from flowbench.io import read_json,write_json,sha256,package_hash
from flowbench.adapters.tasks import prepare_public
from flowbench.runtime import evaluate
from scripts.claude_unbounded.planner import synthesize,CLAUDE
from scripts.claude_unbounded.rubric import grade
from scripts.claude_unbounded.costs import audit,RATES
from scripts.run_claude_suite import account


def summary(out,models):
    groups={}
    for label in models:
        row={'generated_attempts':0,'submitted':0,'verified':0,'passed':0,'infrastructure_errors':0,
             'known_provider_cost_usd':0.,'unknown_cost_requests':0,'cost_audits':0}
        for p in (Path(out)/label).glob('trial-000/*/*/planner/planner.json'):
            d=read_json(p);row['generated_attempts']+=1;row['submitted']+=d['status']=='submitted'
            row['infrastructure_errors']+=d['status']=='infrastructure_error'
            dest=p.parents[1];r=dest/'pipeline-result.json'
            if r.exists():
                result=read_json(r)
                if result.get('execution'):
                    row['verified']+=1;row['passed']+=result['rubric']['score']==1
            cost=dest/'cost-audit.json'
            if cost.exists():
                c=read_json(cost);row['cost_audits']+=1
                row['known_provider_cost_usd']+=c['known_provider_cost_usd']
                row['unknown_cost_requests']+=c['unknown_cost_requests']
        row['actual_total_cost_usd']=row['known_provider_cost_usd'] if row['cost_audits']==32 and not row['unknown_cost_requests'] else None
        row['actual_cost_per_success']=row['actual_total_cost_usd']/row['passed'] if row['actual_total_cost_usd'] is not None and row['passed'] else None
        groups[label]=row
    write_json(Path(out)/'summary.json',{'expected_trials':128,'by_model':groups,'updated_at':time.time(),
        'includes_failed_trial_costs':True,'unknown_is_not_zero':True,'costs_for_completed_attempts_only':True,'ranking_eligible':False})


def generate(config,task,dest,rubric,manual,mock=False):
    evaluate.preflight(config,task)
    dest=Path(dest);dest.mkdir(parents=True,exist_ok=False)
    write_json(dest/'config.json',config)
    bundle=prepare_public(task,dest/'input',manual)
    planner=synthesize(config,bundle,dest/'planner',rubric,mock=mock,mock_tool_turns=25 if mock else 1)
    write_json(dest/'generation-result.json',{'planner':planner,'phase':'awaiting_verification' if planner['status']=='submitted' else 'finished','score':None})
    if planner['status']!='submitted':
        write_json(dest/'pipeline-result.json',{'planner':planner,'execution':None,'rubric':grade(planner,None,rubric),'ranking_eligible':False})
    audit(dest,config)
    return planner


def verify(config,task,dest,rubric,mock=False):
    # Reuse qualified execution code, replacing only the old generation gate.
    from scripts import run_claude_staged as stages
    stages.grade=grade
    result=stages.verify(config,task,dest,rubric,mock)
    audit(dest,config)
    return result


def model_queue(label,config,tasks,out,rubric,manual,keys):
    lines=Path(keys).read_text().splitlines()
    os.environ.update(DEEPSEEK_API_KEY=lines[0].strip(),OPENROUTER_API_KEY=lines[1].strip(),FLOWBENCH_ENABLE_LIVE='1',
        FLOWBENCH_OPENROUTER_PACING_FILE=str(Path(out)/'request-pacing.lock'))
    del lines
    out=Path(out);state={'pid':os.getpid(),'status':'running','completed':0,'submitted':0,'active':None,'model':config['planner']['model']}
    consecutive_errors=0
    for task in tasks:
        if config['planner']['key_env']=='OPENROUTER_API_KEY':
            if not config['planner']['model'].endswith(':free'):raise ValueError('paid OpenRouter route forbidden')
            while True:
                q=account();write_json(out/label/'account-latest.json',q)
                if (q.get('free_model_daily_requests') or {}).get('remaining',0)>=50:break
                state.update(status='waiting_free_daily_quota',active=None,updated_at=time.time())
                write_json(out/label/'generation-status.json',state);time.sleep(900)
        state.update(status='running',active=task['task_id'],updated_at=time.time())
        write_json(out/label/'generation-status.json',state)
        dest=out/label/'trial-000'/task['task_id']
        p=generate(config,ROOT/task['path'],dest,rubric,manual)
        state['completed']+=1;state['submitted']+=p['status']=='submitted'
        consecutive_errors=consecutive_errors+1 if p['status']=='infrastructure_error' else 0
        print(label,task['task_id'],p['status'],'calls',p['turns_used'],flush=True)
        state.update(updated_at=time.time(),last_status=p['status'])
        write_json(out/label/'generation-status.json',state)
        if consecutive_errors>=3 or any(code in (p.get('error') or '') for code in ['HTTP 401','HTTP 402','HTTP 403']):
            state.update(status='needs-attention',error=p.get('error'),active=None)
            write_json(out/label/'generation-status.json',state);return state
    state.update(status='completed',active=None,finished_at=time.time())
    write_json(out/label/'generation-status.json',state);return state


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--parent',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--credentials',type=Path)
    parser.add_argument('--mock',action='store_true')
    args=parser.parse_args()
    parent=args.parent.resolve();lock=read_json(parent/'suite.locked.json')
    for name,digest in lock['scripts_sha256'].items():
        if sha256(ROOT/'scripts'/name)!=digest:raise ValueError('parent qualified source changed')
    if sha256(CLAUDE)!=lock['claude_binary_sha256'] or package_hash(ROOT/'flowbench')!=lock['executor_runtime_sha256']:
        raise ValueError('frozen CLI or executor changed')
    rubric=read_json(parent/'rubric.locked.json')
    rubric['rubric_id']='flowbench-claude-code-v4-unbounded-generation-cost'
    rubric['planner'].update(max_turns=None,max_output_tokens=None,wall_time_limit_s=None,
        on_turn_exhaustion='not applicable; no generation turn limit',usage_policy='all model calls and tokens are cost observations, never generation gates')
    rubric['grading']['secondary']=['generation_cost','execution_cost','customer_cost','total_cost','cost_per_success','provider_usage','online_wall_s']
    out=args.output.resolve();out.mkdir(parents=True,exist_ok=False)
    shutil.copytree(ROOT/'manuals',out/'manuals.locked')
    manual=out/'manuals.locked/flowbench-manual.md'
    manual.write_text(manual.read_text().replace('single-agent harness with at most 20 model calls.','single-agent harness with no model-call limit.').replace('after bounded multi-turn generation.','after generation completes.'))
    write_json(out/'rubric.locked.json',rubric)
    shutil.copytree(ROOT/'scripts/claude_unbounded',out/'adapter.locked',ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
    shutil.copytree(ROOT/'flowbench',out/'runtime.locked',ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
    write_json(out/'pricing.locked.json',RATES)
    write_json(out/'suite.locked.json',{'version':rubric['rubric_id'],'expected_trials':128,'tasks':lock['tasks'],'models':lock['models'],
        'parent_sha256':sha256(parent/'suite.locked.json'),'adapter_sha256':package_hash(out/'adapter.locked'),
        'executor_runtime_sha256':lock['executor_runtime_sha256'],'claude_binary_sha256':sha256(CLAUDE),
        'generation_limits':{'calls':None,'total_tokens':None,'total_time':None,'total_dollars':None},
        'executor_limits':'unchanged original per-task limits; user removed generation turn limit',
        'free_only_openrouter':True,'old_results_reused':False,'fresh_all_32_tasks_per_model':True,
        'execution_after_generation':True,'provider_limits_still_apply':True,
        'quota_policy':'free daily exhaustion is infrastructure, never a model zero; no paid fallback',
        'free_admission_headroom':50,'headroom_is_not_a_generation_limit':True})
    config=lock['models']['deepseek-flash']
    if args.mock:
        config=dict(config,mode='mock');task=lock['tasks'][0]
        p=generate(config,ROOT/task['path'],out/'mock',rubric,manual,True)
        result=verify(config,ROOT/task['path'],out/'mock',rubric,True)
        checks={'official_cli_more_than_20_calls':p['turns_used']==26,'submitted_after_25_tool_rounds':p['status']=='submitted',
            'no_cli_turn_flag':'--max-turns' not in (ROOT/'scripts/claude_unbounded/container.py').read_text(),
            'no_prompt_20_call_cap':'at most 20' not in manual.read_text().lower(),
            'unbounded_rubric_passes':all(result['rubric']['gates'].values()),
            'native_executor_exit_zero':result['execution']['execution_exit_code']==0}
        write_json(out/'qualification.json',checks);print(json.dumps(checks),flush=True)
        if not all(checks.values()):raise RuntimeError('unbounded qualification failed')
        return
    policy=read_json(ROOT/'experiments/openrouter-policy.json')
    if policy['allow_paid_routes']:raise ValueError('expected free-only user policy')
    with urllib.request.urlopen('https://openrouter.ai/api/v1/models',timeout=30) as response:catalog={m['id']:m for m in json.load(response)['data']}
    for c in lock['models'].values():
        if c['planner']['key_env']=='OPENROUTER_API_KEY':
            m=catalog[c['planner']['model']]
            if not m['id'].endswith(':free') or any(float(m['pricing'][k])!=0 for k in ['prompt','completion']):raise ValueError('nonfree model forbidden')
    write_json(out/'openrouter-catalog.locked.json',{k:v for k,v in catalog.items() if k in [c['planner']['model'] for c in lock['models'].values()]})
    state={'pid':os.getpid(),'status':'running','phase':'generation','started_at':time.time(),'expected_trials':128,'generation_workers':4,'verification_workers':3}
    write_json(out/'controller-status.json',state)
    with ProcessPoolExecutor(max_workers=4,mp_context=multiprocessing.get_context('spawn')) as pool:
        jobs={pool.submit(model_queue,l,c,lock['tasks'],out,rubric,manual,args.credentials):l for l,c in lock['models'].items()}
        while jobs:
            done,_=wait(jobs,timeout=30,return_when=FIRST_COMPLETED)
            for f in done:
                label=jobs.pop(f)
                try:f.result()
                except Exception as exc:write_json(out/label/'generation-status.json',{'status':'needs-attention','error':type(exc).__name__+': '+str(exc)})
            state.update(updated_at=time.time(),generating_models=list(jobs.values()));write_json(out/'controller-status.json',state);summary(out,lock['models'])
    lines=args.credentials.read_text().splitlines()
    os.environ.update(DEEPSEEK_API_KEY=lines[0].strip(),OPENROUTER_API_KEY=lines[1].strip(),FLOWBENCH_ENABLE_LIVE='1');del lines
    state.update(phase='verification',active=[]);write_json(out/'controller-status.json',state)
    with ProcessPoolExecutor(max_workers=3,mp_context=multiprocessing.get_context('spawn')) as pool:
        jobs={}
        for label,c in lock['models'].items():
            for task in lock['tasks']:
                dest=out/label/'trial-000'/task['task_id'];p=dest/'planner/planner.json'
                if p.exists() and read_json(p)['status']=='submitted':jobs[pool.submit(verify,c,ROOT/task['path'],dest,rubric)]=(label,task['task_id'])
        while jobs:
            done,_=wait(jobs,timeout=30,return_when=FIRST_COMPLETED)
            for f in done:
                label,task=jobs.pop(f)
                try:f.result()
                except Exception as exc:write_json(out/label/'verification-attention.json',{'task':task,'error':str(exc)})
            state.update(updated_at=time.time(),verification_pending=len(jobs));write_json(out/'controller-status.json',state);summary(out,lock['models'])
    complete=all(read_json(out/l/'generation-status.json')['status']=='completed' for l in lock['models'])
    state.update(phase='finished',status='completed' if complete else 'needs-attention',finished_at=time.time());write_json(out/'controller-status.json',state)
    summary(out,lock['models'])


if __name__=='__main__':main()
