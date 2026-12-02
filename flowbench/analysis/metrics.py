import itertools
import math
import random
import statistics
from collections import defaultdict


def efficiency(success, cost, online_s, ref_cost, ref_s, alpha=0.5):
    if not 0 <= alpha <= 1:
        raise ValueError("alpha must be in [0, 1]")
    if min(ref_cost, ref_s) <= 0:
        return None
    if not success:
        return 0.0
    if min(cost, online_s) <= 0:
        return None  # Mock/free measurements cannot support cost-ratio claims.
    return 1 / (1 + (cost / ref_cost) ** alpha * (online_s / ref_s) ** (1 - alpha))


def pair_outcome(a, b, alpha=0.5, tolerance=0.05):
    if a["success"] != b["success"]:
        return float(a["success"])
    if not a["success"]:
        return 0.5
    if min(a["total_cost"], b["total_cost"], a["online_wall_s"], b["online_wall_s"]) <= 0:
        return None
    delta = alpha * math.log(a["total_cost"] / b["total_cost"]) + (1-alpha) * math.log(a["online_wall_s"] / b["online_wall_s"])
    return 0.5 if abs(delta) <= tolerance else float(delta < 0)


def fit_elo(pairs, names):
    """Batch Bradley–Terry with half-wins for ties, L2=0.01, mean Elo=1500.

    This is an Elo-style display, not online order-dependent Elo updates.
    """
    ratings = dict.fromkeys(names, 0.0)
    for _ in range(600):
        gradient = {n: -0.01 * r for n, r in ratings.items()}
        for a, b, score in pairs:
            p = 1 / (1 + math.exp(max(-40, min(40, ratings[b] - ratings[a]))))
            gradient[a] += score - p
            gradient[b] -= score - p
        step = 0.5 / max(1, len(pairs))
        ratings = {n: r + step * gradient[n] for n, r in ratings.items()}
        center = statistics.mean(ratings.values()) if ratings else 0
        ratings = {n: r-center for n, r in ratings.items()}
    return {n: 1500 + r * 400 / math.log(10) for n, r in ratings.items()}


def interval(values):
    values = sorted(values)
    return [values[int(0.025 * (len(values)-1))], values[int(0.975 * (len(values)-1))]]


def summarize(rows, allow_mock=False, bootstrap=200, seed=42):
    if not rows:
        raise ValueError("no results")
    if any(r.get("mode") != "formal" for r in rows) and not allow_mock:
        raise ValueError("non-formal/mock results require --allow-mock; not a benchmark leaderboard")
    excluded = [r for r in rows if r.get("failure_category") == "infrastructure_error"]
    rows = [r for r in rows if r.get("failure_category") != "infrastructure_error"]
    seen = set()
    for row in rows:
        key = (row["group"], row["task_id"], row["trial_index"])
        if key in seen:
            raise ValueError("duplicate trial identity; resolve reruns explicitly")
        seen.add(key)
    group_rows = defaultdict(list)
    for r in rows:
        group_rows[r["group"]].append(r)
    rng = random.Random(seed)
    output = {}
    for name, records in sorted(group_rows.items()):
        task_rows = defaultdict(list)
        for r in records:
            task_rows[r["task_id"]].append(r)
        task_means = [statistics.mean(r["success"] for r in rs) for rs in task_rows.values()]
        samples = [statistics.mean(rng.choices(task_means, k=len(task_means))) for _ in range(bootstrap)]
        wins = sum(r["success"] for r in records)
        cost = sum(r["total_cost"] for r in records)
        output[name] = {"trials": len(records), "tasks": len(task_rows),
                        "success_rate": statistics.mean(task_means), "success_ci95": interval(samples),
                        "total_cost": cost, "cost_per_success": cost/wins if wins else None,
                        "cost_per_success_note": "no successes" if not wins else None,
                        "mean_online_wall_s": statistics.mean(r["online_wall_s"] for r in records),
                        "invalid_flow_rate": sum(r.get("failure_category") == "invalid_workflow" for r in records)/len(records)}
    # Compare on common tasks; expose coverage instead of subtracting incomparable pools.
    baseline = {r["task_id"] for r in group_rows.get("B0", [])}
    for name, records in group_rows.items():
        common = baseline & {r["task_id"] for r in records}
        def macro(rs):
            return statistics.mean(statistics.mean(r["success"] for r in rs if r["task_id"] == t) for t in common)
        output[name]["gain_vs_B0"] = macro(records) - macro(group_rows["B0"]) if common else None
        output[name]["gain_task_coverage"] = len(common)
    paired = defaultdict(list)
    by_trial = defaultdict(list)
    for r in rows:
        by_trial[(r["task_id"], r["trial_index"])].append(r)
    for (task, _), records in by_trial.items():
        for a, b in itertools.combinations(sorted(records, key=lambda r: r["group"]), 2):
            score = pair_outcome(a, b)
            if score is not None:
                paired[task].append((a["group"], b["group"], score))
    pairs = [p for ps in paired.values() for p in ps]
    elo = fit_elo(pairs, sorted(output)) if pairs else {}
    boot_elo = defaultdict(list)
    if paired:
        for _ in range(bootstrap):
            sample = [p for task in rng.choices(sorted(paired), k=len(paired)) for p in paired[task]]
            for name, value in fit_elo(sample, sorted(output)).items():
                boot_elo[name].append(value)
    for name in output:
        output[name]["elo"] = elo.get(name)
        output[name]["elo_ci95"] = interval(boot_elo[name]) if boot_elo[name] else None
    return {"mode": "mock-integration-only" if any(r.get("mode") != "formal" for r in rows) else "formal",
            "groups": output, "excluded_infrastructure_errors": len(excluded), "elo_pairs": len(pairs),
            "bootstrap_unit": "task", "bootstrap_seed": seed,
            "notes": ["Mock success is fixture plumbing, not model ability.", "No cost-ratio Elo or efficiency for zero-cost successful mocks."] if allow_mock else []}

