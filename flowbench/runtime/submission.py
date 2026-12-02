"""One-shot receipt and Docker-only execution of submitted Python."""
import shutil
import subprocess
import uuid
from pathlib import Path

from flowbench.io import sha256, write_json
from .workflow import validate_workflow


def seal(source, destination):
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=False)
    submitted = destination / "workflow.py"
    shutil.copyfile(source, submitted)
    receipt = {"workflow_sha256": sha256(submitted), "status": "invalid_workflow", "schema_version": 1}
    try:
        receipt["metadata"] = validate_workflow(submitted)
        receipt["status"] = "validated-not-executed"
    except (ValueError, SyntaxError, TypeError) as e:
        receipt["error"] = str(e)
    write_json(destination / "receipt.json", receipt)
    # A failed submission occupies the trial's directory too. No free repair in place.
    return receipt


def docker_command(image, input_dir, output_dir, name, seconds=60):
    if not image or image.startswith("-"):
        raise ValueError("invalid image")
    return ["docker", "run", "--name", name, "--rm", "--network=none", "--read-only",
            "--cap-drop=ALL", "--security-opt=no-new-privileges", "--pids-limit=128",
            "--memory=1g", "--cpus=1", "--user=65534:65534", "--tmpfs=/tmp:rw,nosuid,nodev,size=128m",
            "--mount", f"type=bind,src={Path(input_dir).resolve()},dst=/input,readonly",
            "--mount", f"type=bind,src={Path(output_dir).resolve()},dst=/output",
            "--env=HOME=/tmp", "--env=PYTHONDONTWRITEBYTECODE=1", image,
            "python", "-m", "flowbench.runtime.container_worker", "--timeout", str(seconds)]


def run_container(image, input_dir, output_dir, seconds=60):
    if not shutil.which("docker"):
        raise RuntimeError("Docker required: untrusted workflow cannot run on host")
    output = Path(output_dir)
    output.mkdir(parents=True, exist_ok=False)
    # Dedicated output only; do not relax the permissions of an existing directory.
    output.chmod(0o777)
    name = "flowbench-" + uuid.uuid4().hex
    command = docker_command(image, input_dir, output, name, seconds)
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=seconds+15, check=False)
    finally:
        subprocess.run(["docker", "rm", "-f", name], capture_output=True, timeout=15, check=False)

