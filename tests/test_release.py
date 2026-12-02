import ast
import json
from pathlib import Path
import re
import subprocess
import unittest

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


if __name__=='__main__':unittest.main()
