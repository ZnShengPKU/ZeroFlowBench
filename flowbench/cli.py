import argparse
import importlib.metadata
import json
import platform
import shutil
import sys
import time
from pathlib import Path

from .adapters.tasks import inspect_harbor, prepare_public
from .analysis.metrics import summarize
from .gateway.mock import mock_server
from .io import ROOT, read_json, write_json
from .runtime.submission import run_container, seal
from .runtime.workflow import validate_workflow
from .schema import formal_blockers, validate_manifest


def main():
    parser = argparse.ArgumentParser(prog="flowbench")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("doctor")
    evaluate = commands.add_parser('evaluate')
    evaluate.add_argument('--config', type=Path, default=ROOT / 'experiments/run-mock.json')
    evaluate.add_argument('--task', type=Path, required=True)
    evaluate.add_argument('--output', type=Path, required=True)
    evaluate.add_argument('--seconds', type=int, help='shorter mock qualification only')
    software = commands.add_parser('software-smoke')
    software.add_argument('--task', type=Path, required=True)
    software.add_argument('--output', type=Path, required=True)
    software.add_argument('--protocol', choices=['openai', 'anthropic'], default='openai')
    software.add_argument('--seconds', type=int, default=120)
    native = commands.add_parser('business-smoke')
    native.add_argument('--task', type=Path, required=True)
    native.add_argument('--output', type=Path, required=True)
    native.add_argument('--protocol', choices=['openai', 'anthropic'], default='openai')
    synthesis = commands.add_parser("synthesize-smoke")
    synthesis.add_argument("--output", type=Path, default=ROOT / "results/synthesis-demo")
    gateway = commands.add_parser("mock-server")
    gateway.add_argument("--port", type=int, default=8765)
    gateway.add_argument("--ledger", type=Path, default=ROOT / "results/mock-gateway.jsonl")
    smoke = commands.add_parser("smoke")
    smoke.add_argument("--output", type=Path, default=ROOT / "results/smoke")
    smoke.add_argument("--repeats", type=int, default=1)
    report = commands.add_parser("report")
    report.add_argument("directory", type=Path)
    report.add_argument("--allow-mock", action="store_true")
    for command in ("validate-workflow", "validate-task", "inspect-harbor"):
        sub = commands.add_parser(command)
        sub.add_argument("path", type=Path)
        if command == "validate-task":
            sub.add_argument("--formal", action="store_true")
    for command in ("prepare", "submit", "container-smoke"):
        sub = commands.add_parser(command)
        sub.add_argument("source", type=Path)
        sub.add_argument("destination", type=Path)
        if command == "container-smoke":
            sub.add_argument("--image", default="flowbench:dev")
    check = commands.add_parser("check-formal")
    check.add_argument("config", type=Path, nargs="?", default=ROOT / "experiments/development.json")
    args = parser.parse_args()
    try:
        if args.command == 'evaluate':
            from .runtime.evaluate import run
            result = run(args.config, args.task, args.output, seconds=args.seconds)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return int(result['rubric']['failure_category'] == 'infrastructure_error')
        elif args.command == "doctor":
            result = {"python": platform.python_version(), "platform": platform.platform(), "architecture": platform.machine(),
                      "docker": shutil.which("docker"), "live_api_enabled": False}
            for package in ("hmz", "deepseek-harness-sdk", "harbor"):
                try:
                    result[package] = importlib.metadata.version(package)
                except importlib.metadata.PackageNotFoundError:
                    result[package] = None
        elif args.command == 'software-smoke':
            from .runtime.synthesis import native_software_smoke
            result = native_software_smoke(args.task, args.output, args.protocol, args.seconds)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return int(not result['integration_passed'])
        elif args.command == 'business-smoke':
            from .runtime.synthesis import native_business_smoke
            result = native_business_smoke(args.task, args.output, args.protocol)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return int(not result['integration_passed'])
        elif args.command == "synthesize-smoke":
            from .runtime.synthesis import synthesis_smoke
            result = synthesis_smoke(args.output)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return int(result["rubric"]["score"] != 1)
        elif args.command == "mock-server":
            with mock_server(port=args.port, ledger=args.ledger) as (endpoint, _):
                print(json.dumps({"endpoint": endpoint, "mode": "mock", "upstream_enabled": False}), flush=True)
                try:
                    while True:
                        time.sleep(1)
                except KeyboardInterrupt:
                    pass
            return 0
        elif args.command == "smoke":
            from .runtime.smoke import run_smoke
            rows = run_smoke(args.output.resolve(), args.repeats)
            result = summarize(rows, allow_mock=True)
            write_json(args.output / "summary.json", result)
            print(json.dumps(result, indent=2, ensure_ascii=False))
            return int(any(not r["success"] for r in rows))
        elif args.command == "report":
            rows = [read_json(p) for p in args.directory.rglob("result.json")]
            result = summarize(rows, allow_mock=args.allow_mock)
        elif args.command == "validate-workflow":
            result = validate_workflow(args.path)
        elif args.command == "validate-task":
            result = validate_manifest(read_json(args.path), args.formal)
        elif args.command == "inspect-harbor":
            result = inspect_harbor(args.path)
        elif args.command == "prepare":
            result = {"bundle": str(prepare_public(args.source, args.destination, ROOT / "manuals/flowbench-manual.md"))}
        elif args.command == "submit":
            result = seal(args.source, args.destination)
            print(json.dumps(result, indent=2))
            return int(result["status"] == "invalid_workflow")
        elif args.command == "container-smoke":
            run = run_container(args.image, args.source, args.destination)
            print(run.stdout)
            print(run.stderr, file=sys.stderr)
            return run.returncode
        elif args.command == "check-formal":
            config = read_json(args.config)
            manifests = [read_json(args.config.parent / p) for p in config.get("formal_tasks", [])]
            blockers = formal_blockers(config, manifests)
            print(json.dumps({"ready": not blockers, "blockers": blockers}, indent=2))
            return int(bool(blockers))
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 0
    except (ValueError, RuntimeError, OSError) as error:
        print(f"flowbench: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
