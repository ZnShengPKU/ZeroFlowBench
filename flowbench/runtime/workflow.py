"""AST checks only. Passing these checks is NOT a Python sandbox."""
import ast
import re
from pathlib import Path

ALLOWED_IMPORTS = {"hmz", "asyncio", "json", "math", "re", "typing", "dataclasses", "collections", "pydantic"}


def validate_workflow(path):
    source = Path(path).read_text()
    if len(source.encode()) > 256_000:
        raise ValueError("workflow exceeds 256 KB")
    try:
        tree = ast.parse(source)
    except SyntaxError as e:
        raise ValueError(f"invalid Python: {e}") from e
    metadata = []
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "FLOWBENCH" for t in node.targets):
            metadata.append(ast.literal_eval(node.value))
    if len(metadata) != 1 or not isinstance(metadata[0], dict):
        raise ValueError("exactly one literal FLOWBENCH metadata dict required")
    meta = metadata[0]
    if set(meta) != {"schema_version", "entrypoint", "roles"} or meta["schema_version"] != 1:
        raise ValueError("invalid workflow metadata")
    entry = meta["entrypoint"]
    if not isinstance(entry, str) or not re.fullmatch(r"[a-zA-Z_]\w*", entry):
        raise ValueError("entrypoint must be a Python identifier")
    if not isinstance(meta["roles"], dict) or not meta["roles"]:
        raise ValueError("at least one role required")
    for role, backend in meta["roles"].items():
        if not re.fullmatch(r"[a-zA-Z_]\w*", role) or backend not in {"dsh", "claude"}:
            raise ValueError("roles may select only dsh or claude")
    entries = [n for n in tree.body if isinstance(n, ast.AsyncFunctionDef) and n.name == entry]
    if len(entries) != 1:
        raise ValueError("entrypoint must be one top-level async function")
    fn = entries[0]
    if [a.arg for a in fn.args.args] != ["task"] or {a.arg for a in fn.args.kwonlyargs} != {"agents", "envs", "params", "ctx"}:
        raise ValueError("expected native Humanize flow signature")
    if not any(isinstance(d, ast.Call) and isinstance(d.func, ast.Name) and d.func.id == "flow" for d in fn.decorator_list):
        raise ValueError("native @flow decorator required")
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names = [a.name.split(".")[0] for a in node.names]
        elif isinstance(node, ast.ImportFrom):
            if node.level:
                raise ValueError("relative imports are not self-contained")
            names = [(node.module or "").split(".")[0]]
        else:
            continue
        if not set(names) <= ALLOWED_IMPORTS:
            raise ValueError(f"dependency outside frozen allowlist: {names}")
    return meta

