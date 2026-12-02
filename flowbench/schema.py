"""Small strict validators; formal runs fail closed on incomplete preparation."""
import math
import re

FAILURES = {"invalid_workflow", "runtime_error", "budget_exhausted",
            "verification_failed", "policy_violation", "infrastructure_error"}


def positive(value, name):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or value <= 0:
        raise ValueError(f"{name} must be finite and positive")


def validate_manifest(data, formal=False):
    if data.get("schema_version") != 1:
        raise ValueError("unsupported manifest schema")
    if data.get("task_format") != "harbor":
        raise ValueError("every FlowBench execution task must use Harbor format")
    for key in ("task_id", "source", "protocol", "environment", "resources", "verification"):
        if not data.get(key):
            raise ValueError(f"missing manifest field: {key}")
    if not re.fullmatch(r"[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+", data["task_id"]):
        raise ValueError("task_id must be source/task")
    for key in ("benchmark", "revision", "license", "adaptation"):
        if not data["source"].get(key):
            raise ValueError(f"missing source.{key}")
    if data["source"]["adaptation"] not in {"original", "harbor-adapted", "offline-adapted", "formalized", "synthetic"}:
        raise ValueError("invalid adaptation")
    p = data["protocol"]
    if p.get("visibility") not in {"static", "progressive"}:
        raise ValueError("invalid visibility")
    if p.get("submission_kind") not in {"repository", "lean", "artifacts", "service_state"}:
        raise ValueError("invalid submission kind")
    if not p.get("public_task"):
        raise ValueError("public_task required")
    r = data["resources"]
    for key in ("wall_time_limit_s", "max_model_concurrency", "cpu_limit", "memory_limit_gb", "max_requests", "max_output_tokens"):
        positive(r.get(key), key)
    for key in ("max_model_concurrency", "max_requests", "max_output_tokens"):
        if type(r[key]) is not int:
            raise ValueError(f"{key} must be an integer")
    for key in ("verifier_id", "success_rule_id", "raw_metric_name"):
        if not data["verification"].get(key):
            raise ValueError(f"missing verification.{key}")
    if formal:
        for key in ("initial_state_hash", "dependency_lock_hash"):
            if not re.fullmatch(r"[0-9a-f]{64}", data["environment"].get(key, "")):
                raise ValueError(f"formal run needs environment.{key}")
        if not re.fullmatch(r"(?:[^\s]+@)?sha256:[0-9a-f]{64}", data["environment"].get("image_digest", "")):
            raise ValueError("formal run needs immutable image digest")
        if data.get("split") != "test" or data.get("readiness") != "frozen":
            raise ValueError("formal task must be frozen test split")
        if data["source"]["adaptation"] == "synthetic":
            raise ValueError("synthetic fixture cannot enter formal ranking")
    return data


def formal_blockers(config, manifests):
    blockers = list(config.get("open_items", []))
    if config.get("mode") != "formal":
        blockers.append("experiment mode is not formal")
    if not manifests:
        blockers.append("formal task list is empty")
    for name in ("humanize", "harbor", "planner_harness", "rubric_sha256", "dsh", "manual_sha256", "gateway_image", "runner_image"):
        if not config.get("pins", {}).get(name):
            blockers.append(f"missing pin: {name}")
    for name in ("network_isolation", "host_port_isolation", "native_harnesses", "private_verifier", "planner_isolation"):
        if config.get("acceptance", {}).get(name) is not True:
            blockers.append(f"acceptance pending: {name}")
    for task in manifests:
        try:
            validate_manifest(task, formal=True)
        except ValueError as error:
            blockers.append(f"{task.get('task_id')}: {error}")
    return blockers

