"""Deterministic grading from trusted planner/execution/verifier records."""
import math


def grade(planner, execution, rubric):
    result = {"rubric_id": rubric["rubric_id"], "evaluated_model": planner["planner_model"],
              "score": 0, "raw_reward": None,
              "eligible_for_ranking": planner.get("mode") == "formal" and (execution is None or execution.get("mode") == "formal"),
              "failure_category": None, "gates": {}}
    if planner["status"] == "infrastructure_error" or (execution and execution.get("failure_category") == "infrastructure_error"):
        result.update(score=None, failure_category="infrastructure_error", eligible_for_ranking=False)
        return result
    if planner["status"] == "submitted" and execution is None:
        result.update(score=None, failure_category="infrastructure_error", eligible_for_ranking=False)
        return result
    limits = rubric["planner"]
    checks = {
        "planner_budget": (0 < planner["turns_used"] and (limits["max_turns"] is None or planner["turns_used"] <= limits["max_turns"]) and
                           (limits.get("wall_time_limit_s") is None or planner["wall_s"] <= limits["wall_time_limit_s"]) and
                           (limits.get("max_output_tokens") is None or planner["output_tokens"] <= limits["max_output_tokens"])),
        "planner_policy": planner["status"] != "planner_policy_violation",
        "single_valid_artifact": planner["status"] == "submitted" and planner.get("receipt", {}).get("status") == "validated-not-executed",
        "frozen_artifact": bool(execution and execution.get("workflow_sha256") == planner.get("workflow_sha256") and planner.get("workflow_sha256")),
        "execution_policy": bool(execution and execution.get("failure_category") != "policy_violation")}
    result["gates"] = checks
    if execution and execution.get("task_id") != planner.get("task_id"):
        raise ValueError("execution belongs to a different Harbor task")
    if not all(checks.values()):
        result["failure_category"] = next(k for k, v in checks.items() if not v)
        return result
    if execution.get("task_format") != "harbor":
        raise ValueError("rubric accepts only Harbor execution tasks")
    raw = execution["raw_score"]
    if not isinstance(raw, (int, float)) or not math.isfinite(raw):
        raise ValueError("verifier raw reward must be finite")
    if execution.get("success") not in (0, 1):
        raise ValueError("success must be binary, using a preregistered Harbor reward rule")
    result.update(score=int(execution["success"] and execution.get("failure_category") is None), raw_reward=raw,
                  failure_category=execution.get("failure_category"),
                  eligible_for_ranking=planner["mode"] == execution["mode"] == "formal")
    return result
