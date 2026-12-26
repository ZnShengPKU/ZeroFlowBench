"""Portable entry point: source acquisition, Docker builds, and Harbor trials.

No local experiment history or host-specific image ID is required. All model
traffic is disabled unless --live is explicitly selected.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
BUSINESS={'automationbench','bizagentbench','saas-bench'}


def read(p):return json.loads(Path(p).read_text())
def write(p,d):
    p=Path(p);p.parent.mkdir(parents=True,exist_ok=True);p.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n')
def call(cmd,**kwargs):
    cmd=[str(x) for x in cmd]
    if cmd[:2]==['docker','build']:
        extra=[]
        if os.environ.get('FLOWBENCH_BUILD_NETWORK'):
            extra+=['--network',os.environ['FLOWBENCH_BUILD_NETWORK']]
        # Forward host proxy settings as Docker build-args when present so builds succeed behind proxies.
        for key in ('http_proxy','https_proxy','HTTP_PROXY','HTTPS_PROXY','no_proxy','NO_PROXY'):
            if os.environ.get(key):
                extra+=['--build-arg',f'{key}={os.environ[key]}']
        if extra:
            cmd[2:2]=extra
    return subprocess.run(cmd,check=True,**kwargs)
def capture(cmd):return subprocess.check_output([str(x) for x in cmd],text=True).strip()
def digest(p):
    with Path(p).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def catalog():return read(ROOT/'sources/tasks.lock.json')['tasks']
def selected(ids):
    rows=catalog()
    if ids:
        missing=set(ids)-{x['task_id'] for x in rows}
        if missing:raise ValueError('unknown task IDs: '+str(sorted(missing)))
        rows=[x for x in rows if x['task_id'] in ids]
    return rows


def prepare():
    for repo in read(ROOT/'sources/repos.lock.json'):
        dest=ROOT/'vendor'/repo['name']
        marker=dest/'.flowbench-source.json'
        if marker.exists() and read(marker)['archive_sha256']==repo['archive_sha256']:continue
        if dest.exists():raise ValueError('unrecognized source directory; preserve/move it before preparing: '+str(dest))
        dest.parent.mkdir(parents=True,exist_ok=True)
        archive=dest.parent/(repo['name']+'.tar.gz')
        if not archive.exists() or digest(archive)!=repo['archive_sha256']:
            with urllib.request.urlopen(repo['archive_url'],timeout=120) as response,archive.open('wb') as f:shutil.copyfileobj(response,f)
        if digest(archive)!=repo['archive_sha256']:raise ValueError('source archive SHA256 mismatch: '+repo['name'])
        with tempfile.TemporaryDirectory(dir=dest.parent) as tmp:
            with tarfile.open(archive) as tar:tar.extractall(tmp,filter='data')
            roots=list(Path(tmp).iterdir())
            if len(roots)!=1 or not roots[0].is_dir():raise ValueError('invalid source archive layout')
            shutil.move(str(roots[0]),dest)
        write(marker,repo)
    for row in read(ROOT/'sources/tasks.lock.json')['downloads']:
        dest=ROOT/row['path']
        if dest.exists() and digest(dest)==row['sha256']:continue
        temp=dest.with_suffix('.partial');temp.parent.mkdir(parents=True,exist_ok=True)
        with urllib.request.urlopen(row['url'],timeout=120) as r,temp.open('wb') as f:shutil.copyfileobj(r,f)
        if digest(temp)!=row['sha256']:raise ValueError('download SHA256 mismatch: '+row['path'])
        temp.replace(dest)


def portable_python():
    dest=ROOT/'deployment/python-runtime/cpython-3.12.12-linux-x86_64-gnu'
    if (dest/'bin/python3.12').exists():return
    uv=ROOT/'.venv/bin/uv'
    call([uv,'python','install','3.12.12'])
    executable=Path(capture([uv,'python','find','--managed-python','3.12.12']))
    base=executable.resolve().parent.parent
    shutil.copytree(base,dest,symlinks=True)
    # Native tasks mount this standalone runtime, including the pinned packages.
    site=ROOT/'.venv/lib/python3.12/site-packages'
    shutil.copytree(site,dest/'lib/python3.12/site-packages',dirs_exist_ok=True,symlinks=True)


def initialize_images():
    call(['docker','build','--platform','linux/amd64','-t','flowbench:dev','-f',ROOT/'deployment/Dockerfile',ROOT])
    image=capture(['docker','image','inspect','--format','{{.Id}}','flowbench:dev'])
    write(ROOT/'experiments/prekey-lock.json',{'runner_image':image,
        'executor':{'model':'deepseek-flash','base_url':'https://api.deepseek.com'}})
    portable_python()


def build(rows):
    if platform.system()!='Linux' or platform.machine() not in {'x86_64','amd64'}:
        raise ValueError('native build/run requires x86-64 Linux; macOS is for source checks')
    initialize_images()
    groups={row['task_id'].split('/')[0] for row in rows}
    if 'toolathlon' in groups:call(['docker','build','-t','flowbench:toolathlon','-f',ROOT/'deployment/Dockerfile.toolathlon',ROOT])
    if 'saas-bench' in groups:
        call(['docker','build','-t','flowbench:browser','-f',ROOT/'deployment/Dockerfile.browser',ROOT])
        (ROOT/'vendor/asset-metadata').mkdir(parents=True,exist_ok=True)
        shutil.copyfile(ROOT/'sources/saas-selected-images.lock.json',ROOT/'vendor/asset-metadata/saas-selected-images.lock.json')
        service_images={v for row in rows if row['task_id'].startswith('saas-bench/')
                        for v in read(ROOT/row['path']/'manifest.json')['environment'].get('service_images',{}).values()}
        if not service_images or any(subprocess.run(['docker','image','inspect',ref],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode for ref in service_images):
            call([sys.executable,ROOT/'scripts/fetch_saas_images.py','--load'])
    for group,version in [('putnam','v4.33.1'),('research-math','v4.34.1')]:
        if group in groups:
            cached=subprocess.run(['docker','image','inspect','flowbench-lean:'+version],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            if cached.returncode:
                (ROOT/'vendor/asset-metadata').mkdir(parents=True,exist_ok=True)
                shutil.copyfile(ROOT/'sources'/('lean-'+version+'-release.json'),ROOT/'vendor/asset-metadata'/('lean-'+version+'-release.json'))
                call([sys.executable,ROOT/'scripts/prepare_lean.py',version])
    from scripts.prepare_original import prepare as build_task
    failed=[]
    for row in rows:
        if row['task_id'].split('/')[0] in BUSINESS:continue
        result=build_task(ROOT/row['path'])
        if result['status']!='built':failed.append(row['task_id'])
    write(ROOT/'results/build-summary.json',{'selected':len(rows),'failed':failed})
    if failed:raise RuntimeError('task build failed: '+str(failed))


def verify_worker(dest,task,runtime,live):
    sys.path.insert(0,str(runtime))
    from flowbench.io import read_json,write_json
    from flowbench.runtime.evaluate import normalized_execution
    from scripts.claude_unbounded.rubric import grade
    from scripts.claude_unbounded.costs import audit
    config=read_json(dest/'config.json');planner=read_json(dest/'planner/planner.json')
    rubric=read_json(dest.parent/'rubric.locked.json');manifest=read_json(task/'manifest.json')
    mode='live' if live else 'mock'
    if manifest['source']['benchmark'] in BUSINESS:
        from scripts.run_harbor_business import run
        try:run(task,dest/'planner/submission',dest/'execution',runtime,mode=mode,executor=config['executor'],customer=config['customer'])
        except RuntimeError:pass  # Native trial records determine model vs infrastructure failure.
        results=list((dest/'execution/jobs/harbor-business').glob('*/result.json'))
        if len(results)!=1:raise RuntimeError('no Harbor trial result')
        trial=read_json(results[0]);meta=(trial.get('agent_result') or {}).get('metadata') or {}
        verdict=dest/'execution/trusted/native-verdict.json'
        v=read_json(verdict) if verdict.exists() else {}
        raw={'status':'completed' if verdict.exists() else 'infrastructure_error',
             'execution_exit_code':meta.get('return_code',1),'raw_score':v.get('raw_score'),
             'success':v.get('success',False) and meta.get('return_code')==0,
             'budget_compliant':True,'trials':[trial]}
        raw['gateway_failures']=[r.get('failure_category') for p in (dest/'execution/audit').glob('gateway*.jsonl')
            for line in p.read_text().splitlines() if (r:=json.loads(line)).get('failure_category')]
    else:
        from flowbench.runtime.software_trial import run
        raw=run(task,dest/'planner/submission',dest/'execution',mode=mode,seconds=None,executor=config['executor'])
    raw['workflow_sha256']=planner['workflow_sha256'];raw['humanize_fakes']=False
    execution=normalized_execution(raw,manifest,mode)
    write_json(dest/'pipeline-result.json',{'planner':planner,'execution':execution,'rubric':grade(planner,execution,rubric),'ranking_eligible':False})
    audit(dest,config)


def run_suite(args,rows):
    if args.live and args.mock:raise ValueError('choose --live or --mock, not both')
    if args.live and not os.environ.get(args.key_env):raise ValueError('export '+args.key_env+' before --live')
    if args.live and not os.environ.get('DEEPSEEK_API_KEY'):raise ValueError('export DEEPSEEK_API_KEY for the fixed executor')
    if args.live and args.model.lower().startswith(('gpt','openai/gpt')):raise ValueError('GPT planners require a Codex adapter; this release supports Claude Code planners only')
    if args.live and args.key_env=='OPENROUTER_API_KEY' and not args.model.endswith(':free'):
        raise ValueError('this configuration permits only free OpenRouter routes')
    out=args.output.resolve();out.mkdir(parents=True,exist_ok=True)
    from scripts.runtime_profile import build_runtime
    from flowbench.io import package_hash
    runtime=out/'runtime'
    if not runtime.exists():runtime=build_runtime(out)
    rubric={'rubric_id':'flowbench-harbor-unlimited-v1','planner':{'max_turns':None,'max_output_tokens':None,'wall_time_limit_s':None}}
    write(out/'rubric.locked.json',rubric)
    config={'mode':'live' if args.live else 'mock','planner':{'model':args.model,'base_url':args.base_url,'key_env':args.key_env},
        'executor':{'model':'deepseek-flash','base_url':'https://api.deepseek.com'},
        'customer':{'model':'deepseek-flash','base_url':'https://api.deepseek.com/v1','api_key_env':'DEEPSEEK_API_KEY','temperature':0,'timeout_seconds':120,'trust_env':False}}
    if (out/'run.locked.json').exists() and read(out/'run.locked.json')['config']!=config:
        raise ValueError('existing output belongs to a different model/configuration; use a new output directory')
    write(out/'run.locked.json',{'tasks':[r['task_id'] for r in rows],'config':config,'runtime_sha256':package_hash(runtime),
        'generation_harness':'Claude Code','execution_harness':'Humanize/DSH','runner':'Harbor','limits':{'calls':None,'tokens':None,'time':None,'cost':None},'mock':not args.live})
    for row in rows:
        dest=out/row['task_id'].replace('/','__');dest.mkdir(exist_ok=True)
        write(dest/'config.json',config)
        if (dest/'planner/planner.json').exists():continue
        if args.stage=='verify' and args.live:raise ValueError('generate the sealed flow before --stage verify')
        from flowbench.adapters.tasks import prepare_public
        from flowbench.runtime.submission import seal
        task=ROOT/row['path']
        if args.live or args.native_planner:
            from scripts.claude_unbounded import planner
            candidate=args.claude_bin or os.environ.get('FLOWBENCH_CLAUDE_BIN')
            if not candidate:raise ValueError('set FLOWBENCH_CLAUDE_BIN to the official native Claude Code binary')
            planner.CLAUDE=Path(candidate).resolve()
            bundle=prepare_public(task,dest/'input',ROOT/'manuals/flowbench-manual.md')
            planner.synthesize(config,bundle,dest/'planner',rubric,mock=not args.live)
        else:
            receipt=seal(ROOT/'baselines/default_dsh.py',dest/'planner/submission')
            write(dest/'planner/planner.json',dict(planner_model='mock-fixture',mode='mock',status='submitted',task_id=row['task_id'],
                turns_used=1,output_tokens=0,wall_s=0,receipt=receipt,workflow_sha256=receipt['workflow_sha256']))
    if args.stage=='generate':return
    os.environ['FLOWBENCH_ENABLE_LIVE']='1' if args.live else '0'
    def execute(row):
        dest=out/row['task_id'].replace('/','__')
        if (dest/'pipeline-result.json').exists():return
        planner=read(dest/'planner/planner.json')
        if planner['status']!='submitted':
            from scripts.claude_unbounded.rubric import grade
            write(dest/'pipeline-result.json',{'planner':planner,'execution':None,'rubric':grade(planner,None,rubric),'ranking_eligible':False});return
        if (dest/'execution').exists():raise RuntimeError('partial execution exists; preserve it and use a new output directory')
        env=dict(os.environ,PYTHONPATH=str(runtime)+':'+str(ROOT))
        cmd=[sys.executable,__file__,'_verify',str(dest),str(ROOT/row['path']),str(runtime)]
        if args.live:cmd.append('--live')
        with (dest/'worker.log').open('w') as log:call(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures=[pool.submit(execute,row) for row in rows]
        for f in as_completed(futures):f.result()
    results=[read(p) for p in out.glob('*/pipeline-result.json')]
    write(out/'summary.json',{'completed':len(results),'passed':sum(r['rubric']['score']==1 for r in results),
        'infrastructure_errors':sum(r['rubric'].get('failure_category')=='infrastructure_error' for r in results),'mock':not args.live,'ranking_eligible':False})
    print(json.dumps(read(out/'summary.json')))
    if read(out/'summary.json')['infrastructure_errors']:raise SystemExit(2)


def main():
    parser=argparse.ArgumentParser();sub=parser.add_subparsers(dest='command',required=True)
    sub.add_parser('prepare');sub.add_parser('doctor');b=sub.add_parser('build');b.add_argument('--task',action='append')
    b.add_argument('--build-network',choices=['default','host','none'],default='default',help='build-time network only; task execution remains isolated')
    r=sub.add_parser('run');r.add_argument('--task',action='append');r.add_argument('--output',type=Path,required=True)
    r.add_argument('--live',action='store_true');r.add_argument('--mock',action='store_true');r.add_argument('--workers',type=int,default=2)
    r.add_argument('--native-planner',action='store_true',help='exercise actual Claude Code with the mock model transport')
    r.add_argument('--stage',choices=['all','generate','verify'],default='all');r.add_argument('--model',default='deepseek-flash')
    r.add_argument('--base-url',default='https://api.deepseek.com/anthropic');r.add_argument('--key-env',default='DEEPSEEK_API_KEY');r.add_argument('--claude-bin')
    w=sub.add_parser('_verify');w.add_argument('dest',type=Path);w.add_argument('task',type=Path);w.add_argument('runtime',type=Path);w.add_argument('--live',action='store_true')
    args=parser.parse_args()
    if args.command=='prepare':prepare()
    elif args.command=='build':
        os.environ['FLOWBENCH_BUILD_NETWORK']=args.build_network
        build(selected(args.task))
    elif args.command=='run':run_suite(args,selected(args.task))
    elif args.command=='_verify':verify_worker(args.dest,args.task,args.runtime,args.live)
    else:
        missing=[r['task_id'] for r in catalog() if not (ROOT/r['path']/'environment/Dockerfile').exists()]
        print(json.dumps({'tasks':len(catalog()),'missing_dockerfiles':missing,'python':platform.python_version(),'platform':platform.platform(),'docker':shutil.which('docker')}))
        if missing:raise SystemExit(1)


if __name__=='__main__':main()
