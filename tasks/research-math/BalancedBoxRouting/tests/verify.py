"""Conservative proof-term adapter. Run only in a fresh offline verifier container.

The source statements are platform-owned. Candidate declarations, imports, compiled
objects and dependencies are never copied from the agent environment. This adapter
is deliberately narrower than arbitrary Lean source submission and is reported as
such. Qualification includes kernel compilation and negative axiom controls.
"""
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

FORBIDDEN = re.compile(r'\b(?:sorry|sorryAx|axiom|unsafe|native_decide|run_tac|run_elab|elab|macro|syntax|initialize|implemented_by|extern|import|theorem|lemma|def|abbrev|opaque|instance|attribute|set_option|namespace|section|end|command|declaration|evalExpr)\b|[#`]|/\*|--|/-')


def assemble(source, proofs):
    slots = list(re.finditer(r'(?:by\s+)?\bsorry\b', source))
    if not isinstance(proofs, list) or len(proofs) != len(slots):
        raise ValueError("one proof term required per frozen placeholder")
    for proof in proofs:
        if not isinstance(proof, str) or not proof.strip() or len(proof.encode()) > 1_000_000 or FORBIDDEN.search(proof):
            raise ValueError("invalid proof term; declarations, metaprogramming and axioms unavailable")
    targets = list(re.finditer(r'^theorem\s+(\w+)', source, re.M))
    if len(targets) != len(slots):
        raise ValueError("unsupported task: non-theorem placeholder")
    result = source
    for slot, target, proof in reversed(list(zip(slots, targets, proofs))):
        result = result[:slot.start()] + '(' + proof + ')\n#print axioms ' + target.group(1) + '\n' + result[slot.end():]
    return result


def validate_axioms(stdout, targets, allowed):
    found = re.findall(r"'([^']+)' (?:depends on axioms: \[([^\]]*)\]|does not depend on any axioms)", stdout, re.S)
    if len(found) != len(targets):
        raise ValueError("missing or duplicate kernel axiom report")
    for (name, axioms), expected in zip(found, targets):
        if name.split('.')[-1] != expected:
            raise ValueError("wrong target audited")
        actual = {x.strip() for x in axioms.split(',') if x.strip()}
        if not actual <= set(allowed):
            raise ValueError("unapproved transitive axioms: " + repr(actual - set(allowed)))


def main():
    Path('/logs/verifier').mkdir(parents=True, exist_ok=True)
    report = {"success": False, "reason": None}
    try:
        proofs_path = Path('/app/proofs.json')
        if proofs_path.stat().st_size > 1_000_000:
            raise ValueError("submission too large")
        proofs = json.loads(proofs_path.read_text())
        config = json.loads(Path('/tests/targets.json').read_text())
        assembled = assemble(Path('/tests/Problem.lean').read_text(), proofs)
        with tempfile.TemporaryDirectory(prefix='lean-verifier-') as temp:
            candidate = Path(temp) / 'Check.lean'
            candidate.write_text(assembled)
            # No cwd, environment or import path comes from the submission.
            environment = {k: v for k, v in os.environ.items() if k in {'PATH', 'HOME', 'ELAN_HOME'}}
            libraries = [Path('/opt/lean-project/.lake/build/lib/lean'), *sorted(Path('/opt/lean-project/.lake/packages').glob('*/.lake/build/lib/lean'))]
            environment['LEAN_PATH'] = ':'.join(map(str, libraries))
            # Invoke the pinned kernel directly. Lake's Git-origin probing may
            # try to clone dependencies even though all oleans are present.
            result = subprocess.run(['lean', str(candidate)], cwd='/opt/lean-project', env=environment, text=True, capture_output=True, timeout=540)
        Path('/logs/verifier/lean.log').write_text(result.stdout + result.stderr)
        if result.returncode or re.search(r'\berror:', result.stdout + result.stderr):
            raise ValueError("Lean kernel check failed")
        validate_axioms(result.stdout, config['names'], config['allowed_axioms'])
        report['success'] = True
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        report['reason'] = str(error)
    Path('/logs/verifier').mkdir(parents=True, exist_ok=True)
    Path('/logs/verifier/reward.txt').write_text('1\n' if report['success'] else '0\n')
    Path('/logs/verifier/lean-result.json').write_text(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
