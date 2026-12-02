"""A repository-owned smoke flow; no final task answer is embedded here."""
from hmz.flows import Agent, AgentCollection, EnvCollection, FlowContext, FlowParams, LocalEnv, flow

FLOWBENCH = {"schema_version": 1, "entrypoint": "generic", "roles": {"worker": "dsh"}}


class Agents(AgentCollection):
    worker: Agent


class Envs(EnvCollection):
    workspace: LocalEnv


@flow(agents=Agents, envs=Envs, params=FlowParams)
async def generic(task: str, *, agents: Agents, envs: Envs, params: FlowParams, ctx: FlowContext):
    """Implement, then review using the same session."""
    worker = agents["worker"]
    session = await worker.spawn()
    await worker.run(task, session=session, env=envs["workspace"])
    await worker.run("Review the implementation against the task and repair remaining issues.", session=session, env=envs["workspace"])

