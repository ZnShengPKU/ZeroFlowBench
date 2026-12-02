"""Build/pull original software environments without invoking a model."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tomllib

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from flowbench.io import write_json, sha256


def prepare(task):
    group, name = task.parent.name, task.name
    output = ROOT / 'results/original-builds' / group / name
    output.mkdir(parents=True, exist_ok=True)
    config = tomllib.loads((task / 'task.toml').read_text())
    result = {'task_id': group + '/' + name, 'status': 'failed', 'images': {}}
    with (output / 'build.log').open('w') as log:
        def run(args):
            if args[0]=='build' and os.environ.get('FLOWBENCH_BUILD_NETWORK'):
                args=[args[0],'--network',os.environ['FLOWBENCH_BUILD_NETWORK'],*args[1:]]
            subprocess.run(['docker', *args], stdout=log, stderr=subprocess.STDOUT, check=True, timeout=7200)
        try:
            for phase, cfg in [('agent', config['environment']), ('verifier', config.get('verifier', {}).get('environment', {}))]:
                image = cfg.get('docker_image')
                requested_reference=image
                content_cache=False
                if group == 'roadmapbench' and phase == 'agent':
                    image = None  # complete original build context is pinned locally
                if image:
                    cached = subprocess.run(['docker','image','inspect',image],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                    if cached.returncode:
                        from scripts.image_cache import find_verified_image
                        verified=find_verified_image(image)
                        if verified:image=verified;content_cache=True
                        else:run(['pull', image])
                elif phase == 'agent':
                    original = task / 'environment/Dockerfile'
                    recipe = original.read_text()
                    # Same official image/version via the reachable public registry.
                    recipe = re.sub(r'(?m)^FROM (?:docker\.1ms\.run/library/)?(ubuntu|rust|golang|python|node)(:[^\s]+)', r'FROM public.ecr.aws/docker/library/\1\2', recipe)
                    recipe = recipe.replace('RUN apt-get update', "RUN if [ -f /etc/apt/sources.list.d/debian.sources ]; then sed -i 's|http://deb.debian.org/debian|https://mirrors.aliyun.com/debian|g' /etc/apt/sources.list.d/debian.sources; fi; apt-get -o Acquire::http::Timeout=30 update")
                    recipe = recipe.replace('https://proxy.golang.org,direct', 'https://goproxy.cn,direct')
                    if name == 'fal-4.0.0-roadmap':
                        recipe += '\nRUN pip download -d /opt/fb-wheels setuptools==75.8.0 wheel==0.45.1 Cython==3.0.12\nENV PIP_NO_INDEX=1 PIP_FIND_LINKS=/opt/fb-wheels\n'
                    if name == 'dsl-2.1.0-roadmap':
                        # The published HF snapshot omits .git; upstream's
                        # best-effort git reset silently leaves the gold patch.
                        # Retain dependency downloads, restore the exact baseline
                        # source and discard compiled gold artifacts.
                        recipe += '\nRUN rm -rf /app && mkdir /app\nCOPY repo/ /app/\nRUN rm -f /app/rust-toolchain\nENV CARGO_NET_OFFLINE=true\n'
                    recipe = recipe.replace('RUN mkdir -p /tmp/gomod-cache', 'ENV GOPROXY=https://goproxy.cn,direct\nRUN mkdir -p /tmp/gomod-cache')
                    if name == 'theme_d12_w1_automation_productivity_greenfield_implementation':
                        recipe = re.sub(r'RUN set -eux;.*?rm /tmp/go.tgz', 'COPY --from=public.ecr.aws/docker/library/golang:1.22.5 /usr/local/go /usr/local/go', recipe, flags=re.S)
                    target = output / 'Dockerfile'
                    target.write_text(recipe)
                    result['source_dockerfile_sha256'] = sha256(original)
                    result['build_dockerfile_sha256'] = sha256(target)
                    image = 'flowbench-original-' + group + ':' + name.lower()
                    run(['build', '-f', str(target), '-t', image, str(task / 'environment')])
                elif (task / 'tests/Dockerfile').exists():
                    original = task / 'tests/Dockerfile'
                    target = output / 'Dockerfile.verifier'
                    target.write_text(re.sub(r'(?m)^FROM .*$', 'FROM ' + result['images']['agent']['id'], original.read_text(), count=1))
                    image = 'flowbench-original-verifier-' + group + ':' + name.lower()
                    run(['build', '-f', str(target), '-t', image, str(task / 'tests')])
                else:
                    result['images'][phase] = result['images']['agent']
                    continue
                identity = subprocess.check_output(['docker', 'image', 'inspect', '--format', '{{.Id}}', image], text=True).strip()
                result['images'][phase] = {'reference': requested_reference or image, 'id': identity,'verified_content_cache':content_cache}
            result['status'] = 'built'
        except Exception as error:
            result['error'] = str(error)
    write_json(output / 'result.json', result)
    print(json.dumps(result), flush=True)
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--group', action='append')
    parser.add_argument('--workers', type=int, default=2)
    parser.add_argument('--task', action='append')
    args = parser.parse_args()
    groups = args.group or ['roadmapbench', 'deepswe', 'evocodebench', 'frontierswe']
    tasks = [p for g in groups for p in sorted((ROOT / 'task_registry/original-plan' / g).iterdir()) if p.is_dir() and (not args.task or p.name in args.task)]
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        results = list(pool.map(prepare, tasks))
    write_json(ROOT / 'results/original-builds/summary.json', results)
