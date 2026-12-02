import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_json(path):
    return json.loads(Path(path).read_text())


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    temporary.replace(path)


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def tree_hash(path):
    h = hashlib.sha256()
    for file in sorted(Path(path).rglob("*")):
        if file.is_symlink():
            raise ValueError("symlinks are not allowed in task assets")
        if file.is_file():
            h.update(str(file.relative_to(path)).encode() + b"\0")
            h.update(bytes.fromhex(sha256(file)))
    return h.hexdigest()


def package_hash(path):
    """Content pin excluding interpreter caches, without following symlinks."""
    h = hashlib.sha256()
    for file in sorted(Path(path).rglob('*')):
        if '__pycache__' in file.parts or file.suffix == '.pyc': continue
        if file.is_symlink():
            payload = ('symlink:' + str(file.readlink())).encode()
        elif file.is_file():
            payload = file.read_bytes()
        else: continue
        h.update(str(file.relative_to(path)).encode() + b'\0')
        h.update(hashlib.sha256(payload).digest())
    return h.hexdigest()


def contained(root, relative):
    root = Path(root).resolve()
    target = (root / relative).resolve()
    if target == root or root not in target.parents:
        raise ValueError("path must remain inside its asset root")
    return target

