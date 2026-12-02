# FlowBench planner contract — native DSH profile v1

Target: Humanize 0.2.2 and DeepSeek Harness SDK 0.1.5rc1. Official flow authoring and
API reference snapshots are available in the public bundle's `reference/` directory.
This file defines the benchmark-specific restrictions.

Submit exactly one `workflow.py`, with a literal metadata assignment:

```python
FLOWBENCH = {"schema_version": 1, "entrypoint": "solve", "roles": {"worker": "dsh"}}
```

Declare roles with `AgentCollection`, environments with `EnvCollection`, and an async
`@flow(agents=..., envs=..., params=FlowParams)` entry point with signature
`async def solve(task, *, agents, envs, params, ctx)`.
Import the public API from `hmz.flows`. Each agent exposes `spawn()` and
`run(prompt, session=session, env=envs["workspace"])`. Reusing a session retains
conversation state. Distinct sessions can be scheduled with `asyncio.gather`.
Backend bindings in this profile must all be `dsh`; the platform owns the model,
credentials, endpoint and budgets. Do not embed final patches, proofs, model IDs,
secrets or remote dependencies. Domain knowledge, algorithm suggestions, review
steps, bounded loops and recovery decisions may be embedded in prompts.

Every downstream execution task uses Harbor format. The planner runs in an ordinary
single-agent harness with at most 20 model calls. There is no benchmark-imposed
generation token or elapsed-time cap. Token usage and elapsed time are recorded
for analysis only. Provider response/context limits still apply. It may read its
workflow.py draft, revise it and check syntax before completing or submitting.
The planner receives only the Harbor public task projection, initial assets and this manual; it must
not run the task or see hidden tests. One sealed submission per independent trial, after bounded multi-turn generation.
Invalid submissions are failures, not opportunities for an automatic repair pass.
AST validation is a contract check, not a security boundary. All external Python
submissions require a container. Development smoke runs execute repository-owned
flows only and use fake agent drivers. They do not measure model competence.

Current import allowlist: hmz, asyncio, json, math, re, typing, dataclasses,
collections, pydantic.

For progressive Harbor tasks, the same sealed flow entry point is invoked once
per revealed stage. The workspace persists; each invocation starts fresh flow
sessions. No planner reentry or access to future instructions is permitted.
The execution request/token/time budget is shared across stages. The original
Harbor step aggregation remains in force. Each executor inference response is
capped at 8192 output tokens, or the smaller remaining trial allowance. Failed
or cancelled stages still consume their budget. If provider usage is lost, its
reserved output allowance remains consumed and the infrastructure error is
recorded; unknown usage or cost is not reported as zero.

Business tools are reached through the executor's terminal using
`python -m flowbench.adapters.business_rpc list`, followed by
`python -m flowbench.adapters.business_rpc TOOL_NAME 'JSON_ARGUMENTS'`.
SaaS tasks expose browser operations through this same interface. They support
page snapshots, opening one of the seeded apps, clicking, filling, selecting,
key presses and screenshots. They do not expose shell/SQL inside services.
BizAgentBench customer messages use `message_customer`; customer approval is
produced only by the separately fixed user role, never by the submitted flow.

Upstream entry points, checked 2026-10-29:
- https://docs.humanfia.ai/humanize/weaver/writing-a-flow
- https://docs.humanfia.ai/humanize/weaver/testing-flows
- https://docs.humanfia.ai/humanize/reference/agents

The official pages and SHA256 manifest were archived on 2026-10-30. The installed
runtime and this profile prevail if an archived page describes a newer API.
