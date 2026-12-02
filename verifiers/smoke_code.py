"""Independent, non-executing verifier for the narrowly defined smoke fixture.

Accept only a single return-expression function and interpret its tiny AST.
Never import/exec agent code on the host. Real code tests require a container.
"""
import ast
import json
import sys
from pathlib import Path


def verify(path):
    try:
        source = Path(path).read_text()
        if len(source) > 16384:
            raise ValueError("oversized artifact")
        tree = ast.parse(source)
        if len(tree.body) != 1 or not isinstance(tree.body[0], ast.FunctionDef):
            raise ValueError("expected a single function")
        fn = tree.body[0]
        if fn.name != "add" or [a.arg for a in fn.args.args] != ["a", "b"] or fn.decorator_list or len(fn.body) != 1 or not isinstance(fn.body[0], ast.Return):
            raise ValueError("wrong target function")
        if fn.args.defaults or fn.args.kwonlyargs or fn.args.posonlyargs or fn.args.vararg or fn.args.kwarg:
            raise ValueError("changed signature")
        def evaluate(node, values):
            if isinstance(node, ast.Name) and node.id in values:
                return values[node.id]
            if isinstance(node, ast.Constant) and type(node.value) is int:
                return node.value
            if isinstance(node, ast.BinOp) and isinstance(node.op, (ast.Add, ast.Sub)):
                a, b = evaluate(node.left, values), evaluate(node.right, values)
                return a+b if isinstance(node.op, ast.Add) else a-b
            raise ValueError("unsupported expression")
        cases = [(0, 0), (2, 3), (-7, 2), (10, -20), (123, 456), (-99, -101)]
        passed = sum(evaluate(fn.body[0].value, {"a": a, "b": b}) == a+b for a, b in cases)
        return {"success": int(passed == len(cases)), "raw_score": passed/len(cases), "verifier_version": "smoke-ast-v1"}
    except (ValueError, SyntaxError, OSError, RecursionError) as error:
        return {"success": 0, "raw_score": 0.0, "verifier_version": "smoke-ast-v1", "error": str(error)}


if __name__ == "__main__":
    print(json.dumps(verify(sys.argv[1])))
