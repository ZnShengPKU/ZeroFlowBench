"""Harbor 0.25.0 BaseAgent bridge for offline integration fixtures.

Harbor owns task lifecycle and verification. This adapter only installs the sealed
flow and invokes Humanize inside the task environment. Production drivers are gated.
"""
import shlex
from pathlib import Path

from harbor.agents.base import BaseAgent

from flowbench.io import sha256
from flowbench.runtime.workflow import validate_workflow


class HarborMockFlowAgent(BaseAgent):
    def __init__(self, *, workflow_path, workflow_sha256, workspace="/app", **kwargs):
        super().__init__(**kwargs)
        self.workflow_path = Path(workflow_path)
        self.expected_hash = workflow_sha256
        self.workspace = workspace
        if not workspace.startswith("/"):
            raise ValueError("workspace must be absolute inside the task environment")

    @staticmethod
    def name():
        return "flowbench-mock-flow"

    def version(self):
        return "0.1.0"

    async def setup(self, environment):
        if sha256(self.workflow_path) != self.expected_hash:
            raise ValueError("sealed workflow changed before setup")
        validate_workflow(self.workflow_path)  # Never imports the flow on host.
        result = await environment.exec("python -c 'import hmz, flowbench'", timeout_sec=15)
        if result.return_code:
            raise RuntimeError("task image must have pinned Humanize/FlowBench preinstalled; no runtime downloads")

    async def run(self, instruction, environment, context):
        if sha256(self.workflow_path) != self.expected_hash:
            raise ValueError("sealed workflow changed before execution")
        # Capture the exact bytes once, then upload that snapshot to avoid TOCTOU drift.
        self.logs_dir.mkdir(parents=True, exist_ok=True)
        snapshot = self.logs_dir / "submitted-workflow.py"
        snapshot.write_bytes(self.workflow_path.read_bytes())
        if sha256(snapshot) != self.expected_hash:
            raise ValueError("workflow changed while snapshotting")
        task = self.logs_dir / "task.txt"
        task.write_text(instruction)
        await environment.upload_file(snapshot, "/tmp/flowbench-workflow.py")
        await environment.upload_file(task, "/tmp/flowbench-instruction.txt")
        command = shlex.join(["python", "-m", "flowbench.runtime.harbor_worker", "--workflow", "/tmp/flowbench-workflow.py",
                              "--expected-hash", self.expected_hash, "--instruction", "/tmp/flowbench-instruction.txt", "--workspace", self.workspace])
        result = await environment.exec(command, cwd=self.workspace, timeout_sec=60)
        (self.logs_dir / "execution.log").write_text((result.stdout or "") + (result.stderr or ""))
        context.metadata = {"mode": "mock", "workflow_sha256": self.expected_hash, "executor_model": "deepseek-flash",
                            "harness": "humanize-fake-driver", "task_format": "harbor", "return_code": result.return_code}
        context.cost_usd = 0.0
        if result.return_code:
            raise RuntimeError("Humanize fixture failed inside Harbor environment; see execution.log")

