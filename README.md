# ZeroFlowBench

> 📌 **Course project for Machine Learning, Peking University, 2026Fall**（北京大学 2026 秋季学期《机器学习》课程大作业）

[English](README.md) | [简体中文](README.zh-CN.md) | 📄 [Download paper (PDF)](https://raw.githubusercontent.com/ZnShengPKU/ZeroFlowBench/main/docs/FlowBench_paper.pdf)

Evaluate whether a model can design a **Humanize flow** that solves a fixed
Harbor task. This repository includes the runner, 32 selected task packages,
Dockerfiles and their build inputs, source revision locks, and setup commands.
It does not include API keys, prior runs, container images, complete upstream
benchmark repositories, or the full upstream documentation collections.

> Note: the repository is named ZeroFlowBench, while the Python package name, `FLOWBENCH_*` environment variables, Docker image tags (e.g. `flowbench:dev`, `flowbench-lean:*`), and in-task paths `/opt/flowbench` still use the internal codename `flowbench`.

## Protocol

1. An ordinary **Claude Code** session reads only the public task and Humanize
   reference material, and produces `workflow.py`.
2. The file is validated and sealed. Hidden tests and reference solutions are
   unavailable to the planner.
3. **Every task executes through `harbor run`**. The sealed flow uses the fixed
   Humanize/DeepSeek Harness executor. Business tasks use Harbor agent and
   environment plugins, public tool RPC, and a separate verifier environment.
4. Report task success and provider usage/cost, including failed attempts.

There is no benchmark-imposed model-call, cumulative token, elapsed execution
time, or dollar budget. Provider limits, container resource isolation, and
grader/tool-operation timeouts still apply. Flow-authored control logic is
preserved. GPT planners require a Codex adapter and are explicitly rejected by
this release rather than silently run under the wrong harness.

## Requirements

- x86-64 Linux, Python **3.12**, Docker with Compose v2, Git.
- Docker access for the invoking user. If using sudo, run the commands from a
  root shell with the API variables you intend to provide; no docker-group
  modification is required.
- Node/npm and official Claude Code **2.1.218** for real flow generation.
- Enough storage for the selected benchmarks: the three SaaS seed archives
  alone total about 11 GB; complete preparation, image layers and Lean caches
  require substantially more. You can build and run selected tasks first.
- Internet access during installation/builds. Task agent containers have no
  general internet access; inference and business tools use dedicated sockets.

## Install and make a first run without API keys

```bash
git clone https://github.com/ZnShengPKU/ZeroFlowBench.git
cd ZeroFlowBench
make setup
.venv/bin/python scripts/reproduce.py doctor
.venv/bin/python scripts/reproduce.py prepare
.venv/bin/python scripts/reproduce.py build \
  --task automationbench/finance-invoice_email_extract
.venv/bin/python scripts/reproduce.py run --mock \
  --task automationbench/finance-invoice_email_extract --output results/smoke
```

The mock uses a fixed flow and synthetic model responses to test the **real
Harbor/Humanize execution path**. A mock reward of zero is expected for many
tasks and is not a model performance score. Infrastructure errors must be
investigated, not counted as model failures.

After installing Claude Code, add `--native-planner --claude-bin /path/to/claude.exe`
to exercise the real Claude Code file-tool loop against a local mock model as
well. This also makes no paid model calls.

## Build all 32 tasks

```bash
.venv/bin/python scripts/reproduce.py build
```

If Docker's build bridge cannot reach package mirrors but the Linux host can,
use `build --build-network host`. This changes only dependency installation
during image construction; task execution still uses isolated networks.

Docker build contexts live under `tasks/<benchmark>/<task>/environment/`.
Small source/build inputs and task-specific graders are checked in. The Go
toolchain is copied from its versioned official Docker image. The upstream business
engines are downloaded as SHA256-checked archives of the exact revisions in `sources/repos.lock.json`.
Lean toolchains and Mathlib are fetched at the versions in
`scripts/prepare_lean.py`. SaaS images are fetched from the revision and hashes
in `sources/saas-selected-images.lock.json`. Some upstream task Dockerfiles
depend on public registry images; the repository cannot serve those external
registries during an outage.

If a pinned Frontier image has been imported with `docker load`, its original
registry tag can be absent. The builder can recognize it using the root
filesystem and execution-configuration fingerprints in
`sources/image-content.lock.json`; it never treats a similarly named image as
equivalent. If neither verified cache nor registry access is available, the
build reports that task as failed instead of substituting another image.

Build output and local image identities are generated under `results/` and
`experiments/`; neither is versioned. No hard-coded image ID from the original
test machine is required for the runner image.

## Run the benchmark with a model

Install the official Claude Code version, then locate its native binary:

```bash
npm install -g @anthropic-ai/claude-code@2.1.218
export FLOWBENCH_CLAUDE_BIN="$(npm root -g)/@anthropic-ai/claude-code/bin/claude.exe"
export DEEPSEEK_API_KEY='your-key'

.venv/bin/python scripts/reproduce.py run --live \
  --model deepseek-flash --output results/deepseek-001 --workers 2
```

All flows are generated first, then verified. `--stage generate` stops after
sealing; `--stage verify` verifies previously sealed flows in the same output
directory. Completed results are skipped; partial execution directories are
never silently overwritten. To intentionally repeat a trial, use a new output
directory and retain the old evidence.

For an OpenRouter **free** model, set `OPENROUTER_API_KEY`, its exact `:free`
model ID, `--key-env OPENROUTER_API_KEY`, and
`--base-url https://openrouter.ai/api`. Availability changes; a retired or
rate-limited free endpoint is an infrastructure error. There is no automatic
fallback to a paid model. The fixed downstream executor still uses the
separate `DEEPSEEK_API_KEY` and can incur cost.

Per-trial outputs include the planner trace, sealed flow and receipt, Harbor
job and trial records, grader results, and provider usage ledgers. Actual cost
is unknown unless supplied by the provider. Any estimates use the dated rate
snapshot in the code and must not be presented as current invoices.

## Task distribution

GitHub Actions runs source checks on pushes and pull requests. The separate
**Build and Harbor mock smoke** workflow can be dispatched manually for a task;
it needs no model API key and uploads the resulting build/test evidence.

| Benchmark | Tasks |
|---|---:|
| AutomationBench | 4 |
| SaaS-Bench | 2 |
| BizAgentBench | 3 |
| DeepSWE | 4 |
| Frontier-SWE | 3 |
| EvoCodeBench | 3 |
| RoadmapBench | 4 |
| Putnam | 3 |
| Research Math | 3 |
| Toolathlon | 3 |

Selected public task instructions are included because the planner needs them.
Full upstream repos and documentation are fetched or linked rather than
republished. See [THIRD_PARTY.md](THIRD_PARTY.md) for provenance. This source
distribution is not a claim that all 32 tasks have passed a fresh build on every
platform: the supported target is x86-64 Linux, and external assets remain
required.
