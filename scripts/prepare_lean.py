"""Prepare exact Lean releases and Mathlib commits, then build offline images."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from flowbench.io import write_json, sha256

PINS = {'v4.33.1': '0df444a360eaa60ab8c11dca51a86af692955474',
        'v4.34.1': 'd13f23b723b8a846827a245b89c10fc7d3f11612'}


def prepare(version):
    root = ROOT / 'deployment/lean' / version
    root.mkdir(parents=True, exist_ok=True)
    metadata = ROOT / 'vendor/asset-metadata' / ('lean-' + version + '-release.json')
    release = json.loads(metadata.read_text()) if metadata.exists() else json.load(urllib.request.urlopen('https://api.github.com/repos/leanprover/lean4/releases/tags/' + version, timeout=60))
    asset = next(a for a in release['assets'] if a['name'] == f'lean-{version[1:]}-linux.tar.zst')
    expected = asset.get('digest', '').removeprefix('sha256:')
    if len(expected) != 64: raise ValueError('official release asset lacks SHA256')
    archive = root / asset['name']
    if not archive.exists() or archive.stat().st_size != asset['size'] or sha256(archive) != expected:
        temporary = archive.with_suffix('.partial')
        url = os.environ.get('FLOWBENCH_DOWNLOAD_MIRROR', '') + asset['browser_download_url']
        with urllib.request.urlopen(url, timeout=120) as response, temporary.open('wb') as output:
            while block := response.read(1024 * 1024): output.write(block)
        if sha256(temporary) != expected: raise ValueError('Lean release digest mismatch')
        temporary.replace(archive)
    toolchain = root / f'lean-{version[1:]}-linux'
    if not toolchain.exists():
        import zstandard
        with archive.open('rb') as source, zstandard.ZstdDecompressor().stream_reader(source) as decoded:
            with tarfile.open(fileobj=decoded, mode='r|') as tar: tar.extractall(root, filter='data')
    project = root / 'project'
    def call(args, **kwargs): subprocess.run(args, check=True, **kwargs)
    if not project.exists():
        call(['git', 'init', str(project)])
        call(['git', '-C', str(project), 'remote', 'add', 'origin', 'https://github.com/leanprover-community/mathlib4.git'])
    call(['git', '-C', str(project), 'fetch', '--depth=1', 'origin', PINS[version]])
    call(['git', '-C', str(project), 'checkout', '--detach', PINS[version]])
    env = dict(os.environ, PATH=str(toolchain / 'bin') + ':' + os.environ['PATH'])
    call([str(toolchain / 'bin/lake'), 'exe', 'cache', 'get'], cwd=project, env=env)
    (project / 'FlowBenchKernelControl.lean').write_text('import Mathlib\ntheorem flowbench_control : (1 : ℕ) + 1 = 2 := by norm_num\n#print axioms flowbench_control\n')
    call([str(toolchain / 'bin/lake'), 'env', 'lean', 'FlowBenchKernelControl.lean'], cwd=project, env=env)
    (root / 'Dockerfile').write_text('FROM flowbench:dev\nUSER root\nCOPY ' + toolchain.name + '/ /opt/lean/\nCOPY project/ /opt/lean-project/\nENV PATH=/opt/lean/bin:$PATH\nWORKDIR /app\n')
    call(['docker', 'build', '-t', 'flowbench-lean:' + version, str(root)])
    identity = subprocess.check_output(['docker', 'image', 'inspect', '--format', '{{.Id}}', 'flowbench-lean:' + version], text=True).strip()
    write_json(root / 'lock.json', {'version': version, 'toolchain_sha256': expected, 'mathlib_revision': PINS[version],
                                  'image': identity, 'kernel_positive_control': True})


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('version', choices=list(PINS))
    prepare(parser.parse_args().version)
