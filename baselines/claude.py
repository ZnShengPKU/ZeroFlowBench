from hmz.flows import Agent, AgentCollection, EnvCollection, FlowContext, FlowParams, LocalEnv, flow

FLOWBENCH = {"schema_version": 1, "entrypoint": "claude", "roles": {"worker": "claude"}}


class Agents(AgentCollection):
    worker: Agent


class Envs(EnvCollection):
    workspace: LocalEnv


@flow(agents=Agents, envs=Envs, params=FlowParams)
async def claude(task: str, *, agents: Agents, envs: Envs, params: FlowParams, ctx: FlowContext):
    """Single role on the Claude backend binding."""
    worker = agents["worker"]
    session = await worker.spawn()
    await worker.run(task, session=session, env=envs["workspace"])

