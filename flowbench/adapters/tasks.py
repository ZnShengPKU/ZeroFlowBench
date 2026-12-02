"""Task visibility boundary and a read-only Harbor directory inventory."""
import shutil
import tomllib
from pathlib import Path

from flowbench.io import contained, read_json, sha256, tree_hash, write_json
from flowbench.schema import validate_manifest


def prepare_public(task_dir, destination, manual):
    task_dir, destination = Path(task_dir), Path(destination)
    manifest = validate_manifest(read_json(task_dir / "manifest.json"))
    if destination.exists():
        raise ValueError("destination already exists; task packages are immutable")
    inventory = inspect_harbor(task_dir)
    if inventory["missing"]:
        raise ValueError(f"not a complete Harbor task: {inventory['missing']}")
    task = contained(task_dir, manifest['protocol']['public_task'])
    # Explicit projection from Harbor assets. Never expose raw task.toml, verifier,
    # solution or the full environment build context to the planner.
    mappings = manifest.get("planner_public_files", {})
    assets = []
    for src, dest in mappings.items():
        if Path(src).parts[0] not in {"environment", "public"}:
            raise ValueError("planner files must come from audited environment/public assets")
        source = contained(task_dir, src)
        if source.is_symlink() or not source.is_file():
            raise ValueError("public asset must be a regular file")
        # Resolve and check source before copying to prevent symlink escape.
        contained(task_dir / Path(src).parts[0], str(Path(src).relative_to(Path(src).parts[0])))
        assets.append((source, dest))
    destination.mkdir(parents=True)
    (destination / "public").mkdir()
    (destination / "initial").mkdir()
    shutil.copyfile(task, destination / "public/instruction.md")
    for source, dest in assets:
        target = contained(destination / "initial", dest)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
    shutil.copyfile(manual, destination / "manual.md")
    archive = Path(manual).parent / 'upstream'
    if (archive / 'snapshot.json').exists():
        reference = destination / 'reference'
        reference.mkdir()
        for file in sorted(archive.glob('*.txt')):
            shutil.copyfile(file, reference / file.name)
        shutil.copyfile(archive / 'snapshot.json', reference / 'snapshot.json')
    visible = {k: v for k, v in manifest.items() if k not in {"planner_public_files", "verification", "harbor_source"}}
    write_json(destination / "manifest.json", visible)
    # No directory-wide copy of the source: tests/, solution/, verifier config stay out.
    write_json(destination / "provenance.json", {"initial_state_hash": tree_hash(destination / "initial"), "manual_sha256": sha256(manual), "public_hash": tree_hash(destination / "public")})
    return destination


def inspect_harbor(task_dir):
    """Inspect already-downloaded assets; never copy solution or run test.sh."""
    root = Path(task_dir)
    config = tomllib.loads((root / "task.toml").read_text())
    steps = config.get('steps', [])
    expected = ([f'steps/{step["name"]}/{name}' for step in steps for name in ['instruction.md', 'tests/test.sh']]
                if steps else ["instruction.md", "tests/test.sh"])
    missing = [x for x in expected if not (root / x).is_file()]
    if not (root / "environment/Dockerfile").is_file() and not config.get("environment", {}).get("docker_image"):
        missing.append("environment/Dockerfile or environment.docker_image")
    return {"path": str(root.resolve()), "task_toml_sha256": sha256(root / "task.toml"),
            "metadata": config.get("metadata", {}), "environment": config.get("environment", {}),
            "missing": missing,
            "has_reference_solution": (root / "solution").exists() or any((root / 'steps' / step['name'] / 'solution').exists() for step in steps),
            "step_count": len(steps) or 1,
            "readiness": "candidate", "requires_review": ["license", "pinned revision", "offline dependencies", "verifier isolation", "long-horizon structure"]}


class ProgressiveEvents:
    """Trusted runner-side cursor. Do not include future events in planner bundle."""
    def __init__(self, events):
        self._events = list(events)
        self._cursor = 0

    def reveal(self, completed_round):
        if completed_round != self._cursor - 1:
            raise ValueError("must complete current round before revealing the next")
        if self._cursor >= len(self._events):
            return None
        event = self._events[self._cursor]
        self._cursor += 1
        return event

