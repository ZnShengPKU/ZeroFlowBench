from hmz.flows import Agent, AgentCollection, EnvCollection, FlowParams, LocalEnv, flow

FLOWBENCH = {'schema_version': 1, 'entrypoint': 'solve', 'roles': {'planner': 'dsh', 'worker': 'dsh', 'reviewer': 'dsh'}}

class Agents(AgentCollection):
    planner: Agent
    worker: Agent
    reviewer: Agent

class Envs(EnvCollection):
    workspace: LocalEnv

@flow(agents=Agents, envs=Envs, params=FlowParams)
async def solve(task, *, agents, envs, params, ctx):
    planner = await agents['planner'].spawn()
    plan = await agents['planner'].run('Inspect the available context and make a concrete execution plan. Do not modify task state yet.\n' + task, session=planner, env=envs['workspace'])
    worker = await agents['worker'].spawn()
    await agents['worker'].run(task + '\nExecution plan:\n' + str(plan), session=worker, env=envs['workspace'])
    reviewer = await agents['reviewer'].spawn()
    findings = await agents['reviewer'].run('Validate the current result against the task and report remaining issues.\n' + task, session=reviewer, env=envs['workspace'])
    await agents['worker'].run('Correct any supported findings and finish.\n' + str(findings), session=worker, env=envs['workspace'])
