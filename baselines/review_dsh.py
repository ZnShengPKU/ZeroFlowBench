from hmz.flows import Agent, AgentCollection, EnvCollection, FlowParams, LocalEnv, flow

FLOWBENCH = {'schema_version': 1, 'entrypoint': 'solve', 'roles': {'worker': 'dsh', 'reviewer': 'dsh'}}

class Agents(AgentCollection):
    worker: Agent
    reviewer: Agent

class Envs(EnvCollection):
    workspace: LocalEnv

@flow(agents=Agents, envs=Envs, params=FlowParams)
async def solve(task, *, agents, envs, params, ctx):
    worker = await agents['worker'].spawn()
    await agents['worker'].run(task, session=worker, env=envs['workspace'])
    reviewer = await agents['reviewer'].spawn()
    review = await agents['reviewer'].run('Review the current work against this task. Check concrete evidence, identify remaining errors, and report them.\n' + task,
                                        session=reviewer, env=envs['workspace'])
    await agents['worker'].run('Address the review, then validate and finish the original task.\n' + str(review), session=worker, env=envs['workspace'])
