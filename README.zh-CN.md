# ZeroFlowBench

> 📌 **北京大学 2026 秋季学期《机器学习》课程大作业**（Machine Learning, Peking University, 2026Fall）

[English](README.md) | [简体中文](README.zh-CN.md) | 📄 [下载论文（PDF）](https://raw.githubusercontent.com/ZnShengPKU/ZeroFlowBench/main/docs/FlowBench_paper.pdf)

评估模型能否设计一个 **Humanize flow** 来解决某个固定的 Harbor 任务。本仓库包含运行器（runner）、精选的 32 个任务包、Dockerfile 及其构建输入、源码版本锁定以及安装命令。不包含 API 密钥、历史运行结果、容器镜像、完整的上游基准仓库或完整的上游文档集合。

> 说明：仓库名为 ZeroFlowBench，但代码包名、`FLOWBENCH_*` 环境变量、Docker 镜像标签（如 `flowbench:dev`、`flowbench-lean:*`）及任务内路径 `/opt/flowbench` 仍沿用 `flowbench` 这一内部代号。

## 协议

1. 一次普通的 **Claude Code** 会话仅读取公开的任务和 Humanize 参考资料，并产出
   `workflow.py`。
2. 该文件会被校验并封存。规划器（planner）无法获取隐藏测试和参考答案。
3. **每个任务都通过 `harbor run` 执行**。封存后的 flow 使用固定的
   Humanize/DeepSeek Harness 执行器。业务任务使用 Harbor 的 agent 与环境插件、
   公开的工具 RPC，以及独立的 verifier 环境。
4. 报告任务成功率以及供应商用量/成本，包括失败的尝试。

基准不设模型调用次数、累计 token、执行时长或美元预算上限。供应商自身的限制、
容器资源隔离以及评分器/工具操作的超时依然生效。Flow 中编写的控制逻辑会被保留。
GPT 规划器需要 Codex 适配器，本版本会显式拒绝，而不是在错误的 harness 下静默运行。

## 环境要求

- x86-64 Linux、Python **3.12**、带 Compose v2 的 Docker、Git。
- 调用用户需具备 Docker 访问权限。如使用 sudo，请在你打算提供 API 变量的 root
  shell 中运行这些命令；无需修改 docker 组。
- 生成真实 flow 需要 Node/npm 以及官方 Claude Code **2.1.218**。
- 为所选基准准备足够的存储空间：仅三个 SaaS 种子归档就约 11 GB；完整的准备
  过程、镜像层和 Lean 缓存需要更多空间。可以先只构建并运行部分任务。
- 安装/构建期间需要联网。任务 agent 容器没有通用互联网访问；推理和业务工具
  使用专用 socket。

## 无需 API 密钥的安装与首次运行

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

mock 使用固定的 flow 和合成的模型响应来测试**真实的 Harbor/Humanize 执行路径**。
许多任务的 mock reward 为 0 是预期现象，并非模型性能得分。基础设施错误必须排查，
不能计为模型失败。

安装 Claude Code 后，还可以添加 `--native-planner --claude-bin /path/to/claude.exe`，
配合本地 mock 模型跑通真实的 Claude Code 文件工具循环。这同样不会产生付费的模型调用。

## 构建全部 32 个任务

```bash
.venv/bin/python scripts/reproduce.py build
```

如果 Docker 的构建桥接网络无法访问软件包镜像，而 Linux 宿主机可以，请使用
`build --build-network host`。这只会改变镜像构建期间的依赖安装，任务执行仍然
使用隔离网络。

Docker 构建上下文位于 `tasks/<benchmark>/<task>/environment/`。小型源码/构建输入
以及任务专用的评分器已纳入版本库。Go 工具链从对应版本的官方 Docker 镜像复制。
上游业务引擎以经过 SHA256 校验的归档形式下载，版本精确锁定在
`sources/repos.lock.json` 中。Lean 工具链和 Mathlib 按 `scripts/prepare_lean.py`
中的版本获取。SaaS 镜像按 `sources/saas-selected-images.lock.json` 中的版本和哈希
获取。部分上游任务的 Dockerfile 依赖公共镜像仓库；当外部仓库不可用时，本仓库
无法代为提供这些镜像。

如果某个锁定的 Frontier 镜像已通过 `docker load` 导入，其原始 registry tag 可能
不存在。构建器可以通过 `sources/image-content.lock.json` 中的根文件系统与执行配置
指纹来识别它；它绝不会将名称相似的镜像视为等价。如果既没有经过校验的缓存，也
无法访问 registry，构建会将对应任务报告为失败，而不是替换成其他镜像。

构建产物和本地镜像标识生成在 `results/` 和 `experiments/` 下，两者都不纳入版本管理。
runner 镜像不依赖原始测试机器上硬编码的任何镜像 ID。

## 使用模型运行基准

安装官方 Claude Code 版本，然后定位其原生二进制文件：

```bash
npm install -g @anthropic-ai/claude-code@2.1.218
export FLOWBENCH_CLAUDE_BIN="$(npm root -g)/@anthropic-ai/claude-code/bin/claude.exe"
export DEEPSEEK_API_KEY='your-key'

.venv/bin/python scripts/reproduce.py run --live \
  --model deepseek-flash --output results/deepseek-001 --workers 2
```

所有 flow 先生成，再进行验证。`--stage generate` 在封存后停止；`--stage verify`
则在同一输出目录中验证之前已封存的 flow。已完成的会跳过；部分完成的执行目录
不会被静默覆盖。如需有意重复一次试验，请使用新的输出目录并保留原有证据。

对于 OpenRouter 的**免费**模型，请设置 `OPENROUTER_API_KEY`、其精确的 `:free`
模型 ID、`--key-env OPENROUTER_API_KEY`，以及
`--base-url https://openrouter.ai/api`。可用性会变化；已下线或限流的免费端点属于
基础设施错误。不会自动回退到付费模型。固定的下游执行器仍然使用独立的
`DEEPSEEK_API_KEY`，可能产生费用。

每次试验的输出包括规划器 trace、封存后的 flow 与回执、Harbor job 与 trial 记录、
评分器结果以及供应商用量台账。除非供应商提供，实际成本是未知的。任何估算都
基于代码中带日期的费率快照，不得当作当期账单呈现。

## 任务分布

GitHub Actions 会在 push 和 pull request 时运行源码检查。单独的
**Build and Harbor mock smoke** 工作流可以针对某个任务手动触发；它不需要模型 API
密钥，并会上传构建/测试证据。

| 基准 | 任务数 |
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

仓库中包含部分公开的任务说明，因为规划器需要它们。完整的上游仓库和文档通过
获取或链接提供，而非重新发布。来源信息见 [THIRD_PARTY.md](THIRD_PARTY.md)。
本源码分发并不意味着全部 32 个任务都已在所有平台上通过一次全新构建：受支持的
目标平台是 x86-64 Linux，且仍然需要外部资源。
