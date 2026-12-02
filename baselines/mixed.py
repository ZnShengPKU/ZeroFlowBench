from hmz.flows import Agent, AgentCollection, EnvCollection, FlowContext, FlowParams, LocalEnv, flow

FLOWBENCH = {"schema_version": 1, "entrypoint": "mixed", "roles": {"builder": "dsh", "reviewer": "claude"}}


class Agents(AgentCollection):
    builder: Agent
    reviewer: Agent


class Envs(EnvCollection):
    workspace: LocalEnv


@flow(agents=Agents, envs=Envs, params=FlowParams)
async def mixed(task: str, *, agents: Agents, envs: Envs, params: FlowParams, ctx: FlowContext):
    """Build with one backend and review with another."""
    builder, reviewer = agents["builder"], agents["reviewer"]
    session = await builder.spawn()
    result = await builder.run(task, session=session, env=envs["workspace"])
    review = await reviewer.spawn()
    await reviewer.run(f"Check the task and implementation. Task: {task}\nBuilder report: {result}", session=review, env=envs["workspace"])

