"""One ordinary native DSH session, without workflow-specific decomposition."""
from hmz.flows import Agent, AgentCollection, EnvCollection, FlowParams, LocalEnv, flow

FLOWBENCH = {"schema_version": 1, "entrypoint": "default_dsh", "roles": {"worker": "dsh"}}


class Agents(AgentCollection):
    worker: Agent


class Envs(EnvCollection):
    workspace: LocalEnv


@flow(agents=Agents, envs=Envs, params=FlowParams)
async def default_dsh(task, *, agents, envs, params, ctx):
    session = await agents['worker'].spawn()
    await agents['worker'].run(task, session=session, env=envs['workspace'])
