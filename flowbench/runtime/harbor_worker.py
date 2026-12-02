import argparse
import asyncio
import json
from pathlib import Path

from flowbench.gateway.mock import mock_server
from flowbench.io import sha256
from .smoke import native_mock_flow
from .workflow import validate_workflow


def main():
    parser = argparse.ArgumentParser()
    for flag in ("workflow", "instruction", "workspace", "expected-hash"):
        parser.add_argument("--" + flag, required=True)
    args = parser.parse_args()
    if not Path("/.dockerenv").exists():
        raise SystemExit("Harbor mock worker requires Docker isolation")
    if sha256(args.workflow) != args.expected_hash:
        raise SystemExit("workflow hash mismatch")
    metadata = validate_workflow(args.workflow)
    trace = []
    with mock_server(max_requests=30) as (endpoint, state):
        asyncio.run(asyncio.wait_for(native_mock_flow(Path(args.workflow), Path(args.instruction).read_text(), metadata,
                                                       endpoint, Path(args.workspace), trace), timeout=45))
    print(json.dumps({"mode": "mock", "requests": len(state.records), "trace": trace}))


if __name__ == "__main__":
    main()
