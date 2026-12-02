import json
from pathlib import Path
p=Path("/trusted/native-verdict.json")
if not p.is_file(): raise RuntimeError("FlowBench trusted business controller required")
v=json.loads(p.read_text())
assert v["task_id"] == 'automationbench/finance-invoice_email_extract'
assert type(v["success"]) is bool
out=Path("/logs/verifier");out.mkdir(parents=True,exist_ok=True)
(out/"reward.txt").write_text(str(float(v["success"])))
(out/"native-verdict.json").write_text(json.dumps(v,indent=2))
