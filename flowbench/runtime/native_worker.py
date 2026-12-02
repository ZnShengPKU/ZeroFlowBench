"""Actual Humanize/DSH execution, called only inside an isolated task container."""
import argparse
import dataclasses
import os
import runpy
import sys
from pathlib import Path

from flowbench.gateway.executor import relay
from flowbench.io import sha256
from flowbench.runtime.workflow import validate_workflow


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--workflow', default='/flow/workflow.py')
    parser.add_argument('--instruction', default='/flow/instruction.md')
    parser.add_argument('--hash', required=True)
    parser.add_argument('--model', default='deepseek-flash')
    parser.add_argument('--seconds', type=int, default=3600)
    parser.add_argument('--output-tokens', type=int, default=131072)
    args = parser.parse_args()
    if not Path('/.dockerenv').exists(): raise SystemExit('container required')
    if sha256(args.workflow) != args.hash: raise SystemExit('submission hash mismatch')
    meta = validate_workflow(args.workflow)
    if set(meta['roles'].values()) != {'dsh'}:
        raise SystemExit('pilot runtime is qualified for DSH only; Claude qualification is pending')
    # A pinned platform policy over the native driver. The tool set is otherwise
    # DSH's default SDK profile, including its native context management.
    from hmz.runtime.flowing import harnesses
    original = harnesses.settled

    def offline(*pos, **kw):
        return dataclasses.replace(original(*pos, **kw), web_search=False)

    harnesses.settled = offline
    with relay('/gateway/inference.sock') as endpoint:
        os.environ.update(DEEPSEEK_API_KEY='flowbench-local-gateway', DEEPSEEK_BASE_URL=endpoint, HOME='/tmp/flowbench-home', HMZ_HOME='/tmp/flowbench-home/.hmz', DSH_HOME='/tmp/flowbench-dsh')
        Path(os.environ['HOME']).mkdir(exist_ok=True)
        sys.argv = ['hmz', 'exec', '-f', args.workflow + ':' + meta['entrypoint'], '-p', f'budget.duration={args.seconds},budget.output_tokens={args.output_tokens}', '--json']
        for role in meta['roles']: sys.argv += ['-a', role + '=dsh/' + args.model]
        sys.argv.append(Path(args.instruction).read_text())
        runpy.run_module('hmz', run_name='__main__')


if __name__ == '__main__': main()
