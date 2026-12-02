"""Static network-none Harbor provider for hosts lacking its egress BPF support.

Only single-container Linux tasks are supported. Every phase stays disconnected;
public/allowlist requests are rejected, not silently weakened.
"""
from pathlib import Path

from harbor.environments.docker.docker import DockerEnvironment
from harbor.models.task.config import NetworkMode, TaskOS


class OfflineDockerEnvironment(DockerEnvironment):
    @staticmethod
    def _egress_control_kernel_support():
        return False  # Static Docker network namespace isolation needs no BPF.

    def __init__(self, *args, **kwargs):
        config = kwargs['task_env_config']
        if config.os != TaskOS.LINUX:
            raise ValueError('offline adapter only supports Linux')
        if (Path(kwargs['environment_dir']) / 'docker-compose.yaml').exists():
            raise ValueError('offline adapter does not accept task-defined service networks')
        if kwargs.get('extra_docker_compose'):
            raise ValueError('offline adapter does not accept network overlays')
        # Original Frontier graders build untrusted candidates as user 'agent'.
        # Only the separately instantiated tests environment may switch UIDs.
        self._trusted_verifier_identity = Path(kwargs['environment_dir']).name == 'tests'
        super().__init__(*args, **kwargs)

    @property
    def capabilities(self):
        return super().capabilities.model_copy(update={'disable_internet': True, 'dynamic_network_policy': True, 'stream': False, 'docker_compose': False})

    @property
    def _docker_compose_paths(self):
        paths = [*super()._docker_compose_paths, Path(__file__).with_name('offline-compose.yaml')]
        if self._trusted_verifier_identity:
            paths.append(Path(__file__).with_name('verifier-identity-compose.yaml'))
        return paths

    def validate_network_policy_support(self, network_policy=None):
        policy = network_policy or self.network_policy
        if policy.network_mode != NetworkMode.NO_NETWORK:
            raise ValueError('offline provider requires no-network for every phase')

    async def _apply_network_policy(self, network_policy):
        self.validate_network_policy_support(network_policy)

