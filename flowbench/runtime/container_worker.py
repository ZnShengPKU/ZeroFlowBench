"""Container-only untrusted flow smoke worker. Its output is not trusted metering."""
import argparse
import asyncio
import shutil
from pathlib import Path

from flowbench.gateway.mock import mock_server
from flowbench.io import write_json
from .smoke import native_mock_flow
from .workflow import validate_workflow


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout", type=int, default=60)
    args = parser.parse_args()
    if not Path("/.dockerenv").exists():
        raise SystemExit("container worker must not execute on the host")
    source = Path("/input/workflow.py")
    meta = validate_workflow(source)
    workspace = Path("/output/workspace")
    shutil.copytree("/input/initial", workspace)
    trace = []
    with mock_server(max_requests=30, max_output_tokens=8192) as (endpoint, _):
        asyncio.run(asyncio.wait_for(native_mock_flow(source, Path("/input/task.md").read_text(), meta, endpoint, workspace, trace), args.timeout))
    write_json("/output/trace.json", trace)


if __name__ == "__main__":
    main()

