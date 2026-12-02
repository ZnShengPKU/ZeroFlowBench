"""Download only selected, revision-pinned upstream seed images; verify before load."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(8 * 1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--load', action='store_true', help='Load verified archives with sudo -n docker')
    parser.add_argument('--endpoint', choices=['https://huggingface.co', 'https://hf-mirror.com'], default='https://huggingface.co', help='Transfer endpoint only; official revision and SHA256 remain mandatory')
    args = parser.parse_args()
    lock = json.loads((ROOT / 'vendor/asset-metadata/saas-selected-images.lock.json').read_text())
    target = ROOT / 'vendor/SaaS-Bench/docker/images'
    target.mkdir(parents=True, exist_ok=True)
    for row in lock['files']:
        archive = target / row['path']
        partial = archive.with_suffix('.tar.partial')
        if not archive.exists():
            url = f"{args.endpoint}/datasets/{lock['repository']}/resolve/{lock['revision']}/{row['path']}"
            subprocess.run(['curl', '--fail', '--location', '--retry', '4', '--connect-timeout', '30',
                            '--continue-at', '-', '--output', str(partial), url], check=True)
            if partial.stat().st_size != row['size'] or digest(partial) != row['sha256']:
                raise ValueError(f'Image integrity mismatch: {partial}')
            partial.rename(archive)
        elif archive.stat().st_size != row['size'] or digest(archive) != row['sha256']:
            raise ValueError(f'Existing image integrity mismatch: {archive}')
        print(json.dumps({'image': row['path'], 'sha256': row['sha256'], 'verified': True}), flush=True)
        if args.load:
            docker=['docker'] if os.geteuid()==0 else ['sudo','-n','docker']
            subprocess.run(docker+['load','-i',str(archive)],check=True)


if __name__ == '__main__':
    main()
