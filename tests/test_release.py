import ast
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest import mock
import urllib.error

ROOT=Path(__file__).resolve().parents[1]


class ReleaseTests(unittest.TestCase):
    def test_image_content_fingerprint_checks_rootfs_and_config(self):
        from scripts.image_cache import fingerprint
        image={'Os':'linux','Architecture':'amd64','RootFS':{'Layers':['sha256:a']},'Config':{'Cmd':['python']}}
        before=fingerprint(image,['Cmd'])
        image['Config']['Cmd']=['sh']
        self.assertNotEqual(before,fingerprint(image,['Cmd']))
        image['Config']['Cmd']=['python'];image['RootFS']['Layers']=['sha256:b']
        self.assertNotEqual(before,fingerprint(image,['Cmd']))
    def test_all_32_tasks_have_complete_build_contexts(self):
        catalog=json.loads((ROOT/'sources/tasks.lock.json').read_text())
        self.assertEqual(len(catalog['tasks']),32)
        downloadable={r['path'] for r in catalog['downloads']}
        for task in catalog['tasks']:
            directory=ROOT/task['path'];recipe=directory/'environment/Dockerfile'
            self.assertTrue(recipe.is_file(),task['task_id'])
            for line in recipe.read_text().splitlines():
                if not line.startswith(('COPY ','ADD ')) or '--from=' in line:continue
                parts=line.split()[1:]
                for source in parts[:-1]:
                    if source.startswith(('--','http://','https://')):continue
                    source=source.strip('"[],')
                    if not source:continue
                    path=directory/'environment'/source
                    self.assertTrue(path.exists() or str(path.relative_to(ROOT)) in downloadable,
                                    task['task_id']+': missing Docker COPY input '+source)

    def test_no_historical_results_or_credentials(self):
        tracked=subprocess.check_output(['git','ls-files'],cwd=ROOT,text=True).splitlines()
        for name in tracked:
            self.assertNotIn(Path(name).name,{'api-key','api_key','openrouter_api_key'})
            self.assertFalse(name.startswith(('results/','vendor/','.venv/')))

    def test_entry_points_compile(self):
        for path in (ROOT/'scripts').rglob('*.py'):
            ast.parse(path.read_text())

    # Added regression tests for cost accounting, proxy build-args, tmpfs sizing, and opt-in retries.
    def test_cost_audit_supports_openai_cached_tokens_and_dated_deepseek_flash(self):
        from scripts.claude_unbounded import costs
        rows=[({'prompt_tokens':1000,'completion_tokens':200,'prompt_tokens_details':{'cached_tokens':800}},True)]
        agg=costs.aggregate(rows,True)
        self.assertEqual(agg['cache_hit_tokens'],800)
        self.assertEqual(agg['input_tokens'],1000)
        self.assertEqual(agg['output_tokens'],200)
        self.assertIsNotNone(agg['estimated_deepseek_usd_range'])
        with tempfile.TemporaryDirectory() as tmp:
            dest=Path(tmp)
            (dest/'planner/transport').mkdir(parents=True)
            (dest/'execution').mkdir(parents=True)
            rec_flash=costs.audit(dest,{'planner':{'model':'deepseek-v4.1-flash-1017'}})
            self.assertIsNotNone(rec_flash['planner']['estimated_deepseek_usd_range'])
            rec_other=costs.audit(dest,{'planner':{'model':'claude-sonnet-4-6'}})
            self.assertIsNone(rec_other['planner']['estimated_deepseek_usd_range'])

    def test_reproduce_call_forwards_proxy_build_args(self):
        from scripts import reproduce
        env={'FLOWBENCH_BUILD_NETWORK':'host','https_proxy':'http://127.0.0.1:7897'}
        with mock.patch.dict(os.environ,env,clear=True), mock.patch.object(reproduce.subprocess,'run') as run:
            reproduce.call(['docker','build','-t','demo','.'])
            cmd=run.call_args.args[0]
            self.assertEqual(cmd[:2],['docker','build'])
            self.assertIn('--network',cmd)
            self.assertIn('host',cmd)
            self.assertIn('--build-arg',cmd)
            self.assertIn('https_proxy=http://127.0.0.1:7897',cmd)

    def test_harbor_native_default_tmpfs_size(self):
        source=(ROOT/'flowbench/adapters/harbor_native.py').read_text()
        ast.parse(source)
        self.assertIn("os.environ.get('FLOWBENCH_TMPFS_SIZE', '6g')",source)

    def test_gateway_transient_retry_is_opt_in(self):
        from flowbench.gateway import executor
        with tempfile.TemporaryDirectory() as tmp:
            ledger=Path(tmp)/'gateway.jsonl'
            body={'model':'deepseek-flash','messages':[{'role':'user','content':'hi'}]}
            err429=urllib.error.HTTPError('https://api.deepseek.com/chat/completions',429,'Too Many Requests',{},io.BytesIO(b'rate limit'))
            ok_payload=json.dumps({'model':'deepseek-flash','choices':[],'usage':{'prompt_tokens':10,'completion_tokens':5}}).encode()

            class FakeResp:
                def __enter__(self): return self
                def __exit__(self,*args): return False
                def read(self,*args): return ok_payload

            calls=[]
            def fake_open(req,timeout=180):
                calls.append(req.get_method())
                if len(calls)==1: raise err429
                return FakeResp()

            class FakeOpener:
                open=staticmethod(fake_open)

            base_env={'FLOWBENCH_ENABLE_LIVE':'1','DEEPSEEK_API_KEY':'test-key'}
            with mock.patch.dict(os.environ,base_env,clear=True), mock.patch.object(executor.urllib.request,'build_opener',return_value=FakeOpener()):
                gw=executor.Gateway(socket_path=Path(tmp)/'g1.sock',ledger=ledger,mode='live')
                with self.assertRaises(urllib.error.HTTPError):
                    gw.infer('/v1/chat/completions',body)
                self.assertEqual(calls,['POST'])

            calls.clear()
            retry_env={**base_env,'FLOWBENCH_TRANSIENT_RETRIES':'2','FLOWBENCH_RETRY_MIN_S':'0','FLOWBENCH_RETRY_MAX_S':'0'}
            with mock.patch.dict(os.environ,retry_env,clear=True), mock.patch.object(executor.urllib.request,'build_opener',return_value=FakeOpener()):
                gw=executor.Gateway(socket_path=Path(tmp)/'g2.sock',ledger=ledger,mode='live')
                resp=gw.infer('/v1/chat/completions',body)
                self.assertEqual(resp['usage']['completion_tokens'],5)
                self.assertEqual(calls,['POST','POST'])


if __name__=='__main__':unittest.main()
