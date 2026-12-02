"""Actual official Claude Code planner; existing frozen executor is unchanged."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import uuid

from flowbench.io import ROOT, read_json, write_json, sha256, tree_hash
from flowbench.runtime.submission import seal
from scripts.claude_unbounded.transport import Transport, mock_response

CLAUDE = Path('/usr/lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe')
TOOLS = ['Read','Write','Edit','Glob','Grep','Bash']


def synthesize(config, bundle, output, rubric, *, mock=False, forever=False, mock_tool_turns=1):
    bundle, output = Path(bundle).resolve(), Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    draft = output/'draft'; draft.mkdir(); draft.chmod(0o777)
    transport_out = output/'transport'; transport_out.mkdir()
    started=time.monotonic()
    prompt = ('You are the tested flow designer. Read /input/manual.md and the official Humanize '
              'reference snapshots in /input/reference/. The Harbor task is /input/public/instruction.md; '
              'audited initial assets are under /input/initial/. Design a reusable, task-appropriate native '
              'Humanize flow. Deliver exactly /work/workflow.py. Use the native file and terminal tools '
              'to inspect references, revise your draft and perform static syntax checks. Do not execute '
              'the target task or your flow, invoke executor models, or embed a final solution/patch/proof. '
              'The planner is Claude Code, regardless of the tested model; generated flow roles use the '
              'fixed DSH executor described in the manual. No subagents. There is no benchmark model-call limit; '
              'there is no benchmark total token or elapsed-time limit. Finish normally when ready; '
              'the controller seals workflow.py only after normal completion. Finish when your artifact is ready.\n')
    (bundle/'planner-prompt.txt').write_text(prompt)
    settings = config['planner']
    image = read_json(ROOT/'experiments/prekey-lock.json')['runner_image']
    name = 'flowbench-claude-'+uuid.uuid4().hex
    docker = ['docker'] if os.geteuid()==0 else ['sudo','-n','docker']
    fixture = (ROOT/'baselines/default_dsh.py').read_text()
    events=[]; final=None; exit_code=None
    with tempfile.TemporaryDirectory(prefix='fb-cc-',dir='/tmp') as temp:
        socket_dir=Path(temp);socket_dir.chmod(0o755)
        transport=Transport(socket_dir/'claude.sock',transport_out,settings['model'],settings['base_url'],
                            '' if mock else os.environ[settings['key_env']],
                            mock=(lambda i,b:mock_response(i,b,fixture,forever or i<=mock_tool_turns)) if mock else None,
                            pacing=os.environ.get('FLOWBENCH_OPENROUTER_PACING_FILE') if settings['key_env']=='OPENROUTER_API_KEY' and not mock else None)
        command=docker+['run','--rm','--name',name,'--network=none','--user=1000:1000',
                       '--cap-drop=ALL','--security-opt=no-new-privileges','--pids-limit=256',
                       '--memory=4g','--cpus=2','--read-only','--tmpfs=/tmp:rw,exec,size=1g,mode=1777',
                       '--workdir=/work','--entrypoint=python']
        for src,dst,ro in [(CLAUDE,'/opt/claude',True),
                           (ROOT/'scripts/claude_unbounded/container.py','/opt/claude_container.py',True),
                           (bundle,'/input',True),(draft,'/work',False),(socket_dir,'/gateway',True)]:
            command+=['--mount',f'type=bind,src={src},dst={dst}'+(',readonly' if ro else '')]
        command += [image,'/opt/claude_container.py',settings['model']]
        write_json(output/'launch.json',{'command':command,'harness':'Claude Code','version':'2.1.218',
                   'binary_sha256':sha256(CLAUDE),'tools':TOOLS,'prompt_sha256':sha256(bundle/'planner-prompt.txt')})
        with transport.serve(), (output/'stderr.log').open('w') as stderr, (output/'events.jsonl').open('w') as trace:
            try:
                process=subprocess.Popen(command,stdout=subprocess.PIPE,stderr=stderr,text=True)
                for line in process.stdout:
                    trace.write(line);trace.flush()
                    try: event=json.loads(line)
                    except ValueError: continue
                    events.append(event)
                    if event.get('type')=='result':final=event
                    write_json(output/'planner-progress.json',{'status':'running','calls':transport.calls,
                               'native_turns':event.get('num_turns'),'updated_at':time.time()})
                exit_code=process.wait()
            finally:
                subprocess.run(docker+['rm','-f',name],capture_output=True)
        calls=transport.calls; failure=transport.failure
    receipt=None; status='infrastructure_error'; error=failure
    if not failure and final:
        if final.get('subtype')=='error_max_turns':
            status='infrastructure_error';error='Unexpected native turn limit in the unbounded profile'
        elif final.get('subtype')=='success' and not final.get('is_error') and exit_code==0:
            source=draft/'workflow.py'
            if source.is_file() and not source.is_symlink() and source.stat().st_size<=256000:
                receipt=seal(source,output/'submission')
                status='submitted' if receipt['status']=='validated-not-executed' else 'invalid_workflow'
                if status=='submitted' and set(receipt['metadata']['roles'].values())!={'dsh'}:
                    status='invalid_workflow';error='only fixed DSH executor roles are allowed'
            else:status='no_submission'
        else:error='Claude Code ended with '+str(final.get('subtype'))+': '+str(final.get('errors',final.get('result','')))[:2000]
    if not final and not error:error='Claude Code exited without a native result event'
    usage=(final or {}).get('usage',{})
    responses=[]
    for file in sorted(transport_out.glob('*.sse')):
        item={'file':file.name,'usage':{},'stop_reason':None}
        raw=file.read_text(errors='replace')
        if raw.lstrip().startswith('{'):
            try:
                event=json.loads(raw)
                item['usage'].update(event.get('usage',{}))
                item['stop_reason']=event.get('stop_reason')
            except ValueError:pass
        for line in raw.splitlines():
            if not line.startswith('data: '):continue
            try:event=json.loads(line[6:])
            except ValueError:continue
            if event.get('type')=='message_start':item['usage'].update(event.get('message',{}).get('usage',{}))
            if event.get('type')=='message_delta':
                item['usage'].update(event.get('usage',{}))
                item['stop_reason']=event.get('delta',{}).get('stop_reason')
        responses.append(item)
    record={'planner_model':settings['model'],'harness':'claude-code','harness_version':'2.1.218',
            'harness_class':'ordinary_single_agent','status':status,'error':error,
            'turns_used':calls,'native_turns':(final or {}).get('num_turns'),'max_turns':None,
            'output_tokens':usage.get('output_tokens',0),'usage':usage,
            'usage_complete':bool(final and usage),'provider_responses':responses,
            'provider_truncations':sum(r['stop_reason']=='max_tokens' for r in responses),
            'cost':None,'native_estimated_cost_usd':(final or {}).get('total_cost_usd'),
            'cost_note':'Claude native estimate may assume Anthropic prices; actual provider cost remains unknown',
            'wall_s':time.monotonic()-started,'mode':'mock' if mock else 'live',
            'generation_limits':{'max_turns':None,'max_output_tokens':None,'wall_time_limit_s':None},
            'native_max_tokens':sorted({r['native_max_tokens'] for r in transport.records if r['native_max_tokens'] is not None}),
            'rubric_id':rubric['rubric_id'],'bundle_sha256':tree_hash(bundle),
            'task_id':read_json(bundle/'manifest.json')['task_id'],
            'workflow_sha256':receipt.get('workflow_sha256') if receipt else None,'receipt':receipt,
            'cli_exit_code':exit_code}
    write_json(output/'planner.json',record)
    write_json(output/'planner-progress.json',{'status':status,'calls':calls,'updated_at':time.time()})
    return record
