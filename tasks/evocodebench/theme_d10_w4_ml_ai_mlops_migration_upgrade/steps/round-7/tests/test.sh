#!/bin/bash
# ==============================================================
# Round 7 Tests — Extension + Correction (Final Polish)
# ==============================================================

mkdir -p /logs/verifier

BASE="http://localhost:8080"
PASS=0
FAIL=0

# --- per-case metadata + canonical CASE_RESULT logging (augment-only) ---
CASE_NUM=0
declare -A CASE_ORIGIN CASE_REQ CASE_TYPE CASE_INTENT CASE_EXPECTED
declare -A ORIGIN_TOTAL ORIGIN_SUCCESS REQ_TOTAL REQ_SUCCESS TYPE_TOTAL TYPE_SUCCESS FAILCAT

# Per-case metadata registry (keyed by the desc passed to the check* helpers).
# origin_step = round that first introduced the requirement; later rounds re-test
# earlier requirements (origin points back to the introducing round).
reg() { CASE_ORIGIN["$1"]="$2"; CASE_REQ["$1"]="$3"; CASE_TYPE["$1"]="$4"; CASE_INTENT["$1"]="$5"; CASE_EXPECTED["$1"]="$6"; }
reg "health check" round-1 health integration "health check" "value matches expectation"
reg "leaderboard: experiment" round-7 experiment-leaderboard core "leaderboard: experiment" "value matches expectation"
reg "leaderboard: metric" round-7 experiment-leaderboard core "leaderboard: metric" "value matches expectation"
reg "leaderboard: order" round-7 experiment-leaderboard core "leaderboard: order" "value matches expectation"
reg "leaderboard: total_runs" round-7 experiment-leaderboard core "leaderboard: total_runs" "value matches expectation"
reg "leaderboard: entries count" round-7 experiment-leaderboard core "leaderboard: entries count" "value matches expectation"
reg "leaderboard: rank 1 value" round-7 experiment-leaderboard core "leaderboard: rank 1 value" "value matches expectation"
reg "leaderboard: rank 1 rank" round-7 experiment-leaderboard core "leaderboard: rank 1 rank" "value matches expectation"
reg "leaderboard: rank 2 value" round-7 experiment-leaderboard core "leaderboard: rank 2 value" "value matches expectation"
reg "leaderboard: rank 4 value" round-7 experiment-leaderboard core "leaderboard: rank 4 value" "value matches expectation"
reg "leaderboard: has parameters" round-7 experiment-leaderboard core "leaderboard: has parameters" "value matches expectation"
reg "leaderboard: has metrics" round-7 experiment-leaderboard core "leaderboard: has metrics" "value matches expectation"
reg "leaderboard asc: first value" round-7 experiment-leaderboard core "leaderboard asc: first value" "value matches expectation"
reg "leaderboard asc: last value" round-7 experiment-leaderboard core "leaderboard asc: last value" "value matches expectation"
reg "leaderboard limit: entries count" round-7 experiment-leaderboard core "leaderboard limit: entries count" "value matches expectation"
reg "leaderboard limit: total_runs still 4" round-7 experiment-leaderboard core "leaderboard limit: total_runs still 4" "value matches expectation"
reg "leaderboard limit: top 2" round-7 experiment-leaderboard core "leaderboard limit: top 2" "value matches expectation"
reg "leaderboard limit: second" round-7 experiment-leaderboard core "leaderboard limit: second" "value matches expectation"
reg "leaderboard loss: total_runs" round-7 experiment-leaderboard core "leaderboard loss: total_runs" "value matches expectation"
reg "leaderboard loss asc: first value" round-7 experiment-leaderboard core "leaderboard loss asc: first value" "value matches expectation"
reg "tie-breaking: rank 1 value" round-7 experiment-leaderboard boundary "tie-breaking: rank 1 value" "value matches expectation"
reg "tie-breaking: ordered" round-7 experiment-leaderboard boundary "tie-breaking: ordered" "value matches expectation"
reg "leaderboard: missing metric 400" round-7 experiment-leaderboard error "leaderboard: missing metric 400" "value matches expectation"
reg "leaderboard: invalid order 400" round-7 experiment-leaderboard error "leaderboard: invalid order 400" "value matches expectation"
reg "leaderboard: exp 404" round-7 experiment-leaderboard error "leaderboard: exp 404" "value matches expectation"
reg "reload: initially healthy" round-7 serving-reload core "reload: initially healthy" "value matches expectation"
reg "reload: loaded stage dev" round-7 serving-reload core "reload: loaded stage dev" "value matches expectation"
reg "reload: stale after promote" round-7 serving-reload core "reload: stale after promote" "value matches expectation"
reg "reload: status" round-7 serving-reload core "reload: status" "value matches expectation"
reg "reload: model name" round-7 serving-reload core "reload: model name" "value matches expectation"
reg "reload: version" round-7 serving-reload core "reload: version" "value matches expectation"
reg "reload: stage updated" round-7 serving-reload core "reload: stage updated" "value matches expectation"
reg "reload: healthy after reload" round-7 serving-reload core "reload: healthy after reload" "value matches expectation"
reg "reload: stages match" round-7 serving-reload core "reload: stages match" "value matches expectation"
reg "reload: not loaded 404" round-7 serving-reload error "reload: not loaded 404" "value matches expectation"
reg "reload: inference works" round-7 serving-reload core "reload: inference works" "value matches expectation"
reg "delete run: returns id" round-7 run-delete-returns-data core "delete run: returns id" "value matches expectation"
reg "delete run: returns metrics" round-7 run-delete-returns-data core "delete run: returns metrics" "value matches expectation"
reg "delete run: returns params" round-7 run-delete-returns-data core "delete run: returns params" "value matches expectation"
reg "delete run: returns created_at" round-7 run-delete-returns-data core "delete run: returns created_at" "value is present (non-null)"
reg "delete run: count after delete" round-7 run-delete-returns-data integration "delete run: count after delete" "value matches expectation"
reg "delete run: leaderboard total" round-7 run-delete-returns-data core "delete run: leaderboard total" "value matches expectation"
reg "delete run: leaderboard top" round-7 run-delete-returns-data core "delete run: leaderboard top" "value matches expectation"
reg "delete run: summary count" round-7 run-delete-returns-data integration "delete run: summary count" "value matches expectation"
reg "delete run: nonexistent 404" round-7 run-delete-returns-data error "delete run: nonexistent 404" "value matches expectation"
reg "warmup: status" round-7 serving-warmup core "warmup: status" "value matches expectation"
reg "warmup: model name" round-7 serving-warmup core "warmup: model name" "value matches expectation"
reg "warmup: version" round-7 serving-warmup core "warmup: version" "value matches expectation"
reg "warmup: has latency" round-7 serving-warmup core "warmup: has latency" "value is present (non-null)"
reg "warmup: not loaded 404" round-7 serving-warmup error "warmup: not loaded 404" "value matches expectation"
reg "summary: experiment" round-7 experiment-summary core "summary: experiment" "value matches expectation"
reg "summary: metric" round-7 experiment-summary core "summary: metric" "value matches expectation"
reg "summary: count" round-7 experiment-summary core "summary: count" "value matches expectation"
reg "summary: min" round-7 experiment-summary core "summary: min" "value matches expectation"
reg "summary: max" round-7 experiment-summary core "summary: max" "value matches expectation"
reg "summary: mean" round-7 experiment-summary core "summary: mean" "value matches expectation"
reg "summary: median even" round-7 experiment-summary core "summary: median even" "value matches expectation"
reg "summary: median odd" round-7 experiment-summary core "summary: median odd" "value matches expectation"
reg "summary: mean odd" round-7 experiment-summary core "summary: mean odd" "value matches expectation"
reg "summary: single count" round-7 experiment-summary core "summary: single count" "value matches expectation"
reg "summary: single min=max=mean=median" round-7 experiment-summary core "summary: single min=max=mean=median" "value matches expectation"
reg "summary: single median" round-7 experiment-summary core "summary: single median" "value matches expectation"
reg "summary: missing metric 400" round-7 experiment-summary error "summary: missing metric 400" "value matches expectation"
reg "summary: no runs with metric 400" round-7 experiment-summary error "summary: no runs with metric 400" "value matches expectation"
reg "summary: exp 404" round-7 experiment-summary error "summary: exp 404" "value matches expectation"
reg "validate self-dep: invalid" round-7 validate-self-dep error "validate self-dep: invalid" "value matches expectation"
reg "validate self-dep: error msg" round-7 validate-self-dep error "validate self-dep: error msg" "output contains expected substring"
reg "validate self-dep: empty exec order" round-7 validate-self-dep error "validate self-dep: empty exec order" "value matches expectation"
reg "validate self-dep mixed: invalid" round-7 validate-self-dep error "validate self-dep mixed: invalid" "value matches expectation"
reg "validate self-dep mixed: error" round-7 validate-self-dep error "validate self-dep mixed: error" "output contains expected substring"
reg "validate valid: still passes" round-4 pipeline-validation core "validate valid: still passes" "value matches expectation"
reg "validate empty name: still works" round-5 validate-empty-name error "validate empty name: still works" "value matches expectation"
reg "validate dup format: invalid" round-4 pipeline-validation error "validate dup format: invalid" "value matches expectation"
reg "validate dup format: quoted name" round-4 pipeline-validation core "validate dup format: quoted name" "output contains expected substring"
reg "validate triple dup: invalid" round-4 pipeline-validation error "validate triple dup: invalid" "value matches expectation"
reg "validate triple dup: one error" round-4 pipeline-validation error "validate triple dup: one error" "value matches expectation"
reg "validate two dups: invalid" round-4 pipeline-validation error "validate two dups: invalid" "value matches expectation"
reg "validate two dups: two errors" round-4 pipeline-validation error "validate two dups: two errors" "value matches expectation"
reg "validate no dup: valid" round-4 pipeline-validation core "validate no dup: valid" "value matches expectation"
reg "R6 regression: trimmed mean" round-6 trimmed-mean core "R6 regression: trimmed mean" "value matches expectation"
reg "R6 regression: csv header" round-6 csv-header-export core "R6 regression: csv header" "value matches expectation"
reg "R6 regression: version diff delta" round-6 version-diff core "R6 regression: version diff delta" "value matches expectation"
reg "R6 regression: health check" round-1 regression integration "R6 regression: health check" "value matches expectation"
reg "R5 regression: clone works" round-1 regression integration "R5 regression: clone works" "value matches expectation"
reg "R5 regression: version filter" round-5 model-version-filter core "R5 regression: version filter" "value matches expectation"
reg "R5 regression: strategy echo" round-1 regression integration "R5 regression: strategy echo" "value matches expectation"
reg "R4 regression: stats" round-1 regression integration "R4 regression: stats" "value matches expectation"
reg "R3 regression: normalize [-1,1]" round-3 normalize-symmetric boundary "R3 regression: normalize [-1,1]" "value matches expectation"
reg "R3 regression: demotion to staging" round-3 production-demotion-staging integration "R3 regression: demotion to staging" "value matches expectation"
reg "R1 regression: version is int" round-1 inference-response core "R1 regression: version is int" "value matches expectation"
reg "cross: leaderboard on clone total" round-7 experiment-leaderboard core "cross: leaderboard on clone total" "value matches expectation"
reg "cross: leaderboard on clone top" round-7 experiment-leaderboard core "cross: leaderboard on clone top" "value matches expectation"
reg "cross: leaderboard on clone experiment name" round-7 experiment-leaderboard core "cross: leaderboard on clone experiment name" "value matches expectation"
reg "cross: lb after delete top" round-1 regression integration "cross: lb after delete top" "value matches expectation"
reg "cross: lb total after delete" round-1 regression integration "cross: lb total after delete" "value matches expectation"
reg "cross: summary after delete max" round-1 regression integration "cross: summary after delete max" "value matches expectation"
reg "cross: neg leaderboard asc first" round-7 experiment-leaderboard core "cross: neg leaderboard asc first" "value matches expectation"
reg "cross: neg leaderboard asc last" round-7 experiment-leaderboard core "cross: neg leaderboard asc last" "value matches expectation"
reg "cross: neg leaderboard desc first" round-7 experiment-leaderboard core "cross: neg leaderboard desc first" "value matches expectation"
reg "cross: combo errors invalid" round-1 regression integration "cross: combo errors invalid" "value matches expectation"
reg "cross: combo self-dep error" round-1 regression integration "cross: combo self-dep error" "output contains expected substring"
reg "cross: combo unknown dep error" round-1 regression integration "cross: combo unknown dep error" "output contains expected substring"
reg "cross: summary on clone count" round-1 regression integration "cross: summary on clone count" "value matches expectation"
reg "cross: summary on clone mean" round-1 regression integration "cross: summary on clone mean" "value matches expectation"
reg "cross: summary on clone median" round-1 regression integration "cross: summary on clone median" "value matches expectation"
reg "cross: warmup after reload" round-7 serving-reload core "cross: warmup after reload" "value matches expectation"
reg "cross: warmup latency" round-7 serving-warmup core "cross: warmup latency" "value is present (non-null)"
reg "cross: all ties total" round-1 regression integration "cross: all ties total" "value matches expectation"
reg "cross: ties order 1<2" round-1 regression integration "cross: ties order 1<2" "value matches expectation"
reg "cross: ties order 2<3" round-1 regression integration "cross: ties order 2<3" "value matches expectation"
reg "cross: ties order 3<4" round-1 regression integration "cross: ties order 3<4" "value matches expectation"
reg "cross: dup+self invalid" round-1 regression integration "cross: dup+self invalid" "value matches expectation"
reg "cross: dup+self has dup error" round-1 regression integration "cross: dup+self has dup error" "output contains expected substring"
reg "cross: dup+self has self-dep error" round-1 regression integration "cross: dup+self has self-dep error" "output contains expected substring"
reg "cross: summary neg min" round-1 regression integration "cross: summary neg min" "value matches expectation"
reg "cross: summary neg max" round-1 regression integration "cross: summary neg max" "value matches expectation"
reg "cross: summary neg count" round-1 regression integration "cross: summary neg count" "value matches expectation"
reg "cross: limit=1 count" round-1 regression integration "cross: limit=1 count" "value matches expectation"
reg "cross: limit=1 is top" round-1 regression integration "cross: limit=1 is top" "value matches expectation"
reg "cross: limit > total entries" round-1 regression integration "cross: limit > total entries" "value matches expectation"
reg "cross: lb top == summary max" round-1 regression integration "cross: lb top == summary max" "value matches expectation"
reg "cross: lb total == summary count" round-1 regression integration "cross: lb total == summary count" "value matches expectation"
reg "cross: trimmed mean before delete" round-6 trimmed-mean core "cross: trimmed mean before delete" "value matches expectation"
reg "cross: trimmed mean after delete" round-6 trimmed-mean core "cross: trimmed mean after delete" "value matches expectation"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Emit one canonical CASE_RESULT line plus per-origin/requirement/type tallies.
# __ok=1 -> success, __ok=0 -> fail; mirrors the helper's pass/fail decision.
_emit_case() {
  local name="$1" __ok="$2" detail="$3"
  CASE_NUM=$((CASE_NUM + 1))
  local cid; cid=$(printf 'c%03d' "$CASE_NUM")
  local origin="${CASE_ORIGIN[$name]:-round-7}"
  local req="${CASE_REQ[$name]:-unspecified}"
  local ctype="${CASE_TYPE[$name]:-core}"
  local intent="${CASE_INTENT[$name]:-$name}"
  local expected="${CASE_EXPECTED[$name]:-n/a}"
  local status actual
  if [ "$__ok" = "1" ]; then
    status=success; actual="matched expectation"; detail=""
  else
    status=fail; actual="$(_san "$detail")"
    FAILCAT["$req"]=$(( ${FAILCAT["$req"]:-0} + 1 ))
  fi
  ORIGIN_TOTAL["$origin"]=$(( ${ORIGIN_TOTAL["$origin"]:-0} + 1 ))
  REQ_TOTAL["$req"]=$(( ${REQ_TOTAL["$req"]:-0} + 1 ))
  TYPE_TOTAL["$ctype"]=$(( ${TYPE_TOTAL["$ctype"]:-0} + 1 ))
  if [ "$status" = "success" ]; then
    ORIGIN_SUCCESS["$origin"]=$(( ${ORIGIN_SUCCESS["$origin"]:-0} + 1 ))
    REQ_SUCCESS["$req"]=$(( ${REQ_SUCCESS["$req"]:-0} + 1 ))
    TYPE_SUCCESS["$ctype"]=$(( ${TYPE_SUCCESS["$ctype"]:-0} + 1 ))
  fi
  printf 'CASE_RESULT case_id=%s origin_step=%s requirement_ref=%s case_type=%s status=%s intent="%s" scenario="%s" input="%s" expected="%s" actual="%s" failure_reason="%s"\n' \
    "$cid" "$origin" "$req" "$ctype" "$status" "$(_san "$intent")" "$(_san "$name")" "n/a" "$(_san "$expected")" "$actual" "$(_san "$detail")"
}

check() {
  local desc="$1" actual="$2" expected="$3"
  local __ok
  if [ "$actual" = "$expected" ]; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$desc" "$__ok" "$actual"
}

check_contains() {
  local desc="$1" actual="$2" expected="$3"
  local __ok
  if echo "$actual" | grep -q "$expected"; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$desc" "$__ok" "$actual"
}

check_not_null() {
  local desc="$1" actual="$2"
  local __ok
  if [ "$actual" != "null" ] && [ -n "$actual" ]; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$desc" "$__ok" "$actual"
}

# Build and start server
pkill -f 'gomlops' 2>/dev/null || true
sleep 0.5
rm -rf /app/data/registry/* /app/data/experiments/* /app/data/models/*
cd /app
go build -o gomlops . 2>&1 || { echo "BUILD FAILED"; echo "0.0" > /logs/verifier/reward.txt; exit 0; }
./gomlops &
SERVER_PID=$!

# Wait for server
for i in $(seq 1 30); do
  if curl -s "$BASE/health" | grep -q "ok"; then break; fi
  sleep 1
done

# ==============================================================
# Section 1: Health Check
# ==============================================================

R=$(curl -s "$BASE/health")
check "health check" "$(echo "$R" | jq -r '.status')" "ok"

# ==============================================================
# Section 2: Experiment Leaderboard
# ==============================================================

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"lb_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_exp/runs" -d '{"parameters":{"lr":0.01},"metrics":{"accuracy":70,"loss":60},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_exp/runs" -d '{"parameters":{"lr":0.001},"metrics":{"accuracy":90,"loss":30},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_exp/runs" -d '{"parameters":{"lr":0.005},"metrics":{"accuracy":85,"loss":40},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_exp/runs" -d '{"parameters":{"lr":0.002},"metrics":{"accuracy":95,"loss":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_exp/runs" -d '{"parameters":{"lr":0.003},"metrics":{"loss":50},"tags":{}}' > /dev/null

# Leaderboard desc (default)
R=$(curl -s "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=accuracy")
check "leaderboard: experiment" "$(echo "$R" | jq -r '.experiment')" "lb_exp"
check "leaderboard: metric" "$(echo "$R" | jq -r '.metric')" "accuracy"
check "leaderboard: order" "$(echo "$R" | jq -r '.order')" "desc"
check "leaderboard: total_runs" "$(echo "$R" | jq '.total_runs')" "4"
check "leaderboard: entries count" "$(echo "$R" | jq '.entries | length')" "4"
check "leaderboard: rank 1 value" "$(echo "$R" | jq '.entries[0].value')" "95"
check "leaderboard: rank 1 rank" "$(echo "$R" | jq '.entries[0].rank')" "1"
check "leaderboard: rank 2 value" "$(echo "$R" | jq '.entries[1].value')" "90"
check "leaderboard: rank 4 value" "$(echo "$R" | jq '.entries[3].value')" "70"
check "leaderboard: has parameters" "$(echo "$R" | jq '.entries[0].parameters.lr')" "0.002"
check "leaderboard: has metrics" "$(echo "$R" | jq '.entries[0].metrics.accuracy')" "95"

# Leaderboard asc
R=$(curl -s "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=accuracy&order=asc")
check "leaderboard asc: first value" "$(echo "$R" | jq '.entries[0].value')" "70"
check "leaderboard asc: last value" "$(echo "$R" | jq '.entries[3].value')" "95"

# Leaderboard with limit
R=$(curl -s "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=accuracy&limit=2")
check "leaderboard limit: entries count" "$(echo "$R" | jq '.entries | length')" "2"
check "leaderboard limit: total_runs still 4" "$(echo "$R" | jq '.total_runs')" "4"
check "leaderboard limit: top 2" "$(echo "$R" | jq '.entries[0].value')" "95"
check "leaderboard limit: second" "$(echo "$R" | jq '.entries[1].value')" "90"

# Leaderboard for loss metric (includes run_5 which has no accuracy)
R=$(curl -s "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=loss&order=asc")
check "leaderboard loss: total_runs" "$(echo "$R" | jq '.total_runs')" "5"
check "leaderboard loss asc: first value" "$(echo "$R" | jq '.entries[0].value')" "20"

# Tie-breaking: runs with same metric sorted by run_id ascending
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"tie_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tie_exp/runs" -d '{"parameters":{},"metrics":{"score":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tie_exp/runs" -d '{"parameters":{},"metrics":{"score":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tie_exp/runs" -d '{"parameters":{},"metrics":{"score":90},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/tie_exp/leaderboard?metric=score")
RANK2_ID=$(echo "$R" | jq -r '.entries[1].run_id')
RANK3_ID=$(echo "$R" | jq -r '.entries[2].run_id')
check "tie-breaking: rank 1 value" "$(echo "$R" | jq '.entries[0].value')" "90"
check "tie-breaking: ordered" "$([ "$RANK2_ID" \< "$RANK3_ID" ] && echo "yes" || echo "no")" "yes"

# Missing metric param -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/lb_exp/leaderboard")
check "leaderboard: missing metric 400" "$R" "400"

# Invalid order -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=accuracy&order=invalid")
check "leaderboard: invalid order 400" "$R" "400"

# Nonexistent experiment -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/no_such/leaderboard?metric=accuracy")
check "leaderboard: exp 404" "$R" "404"

# ==============================================================
# Section 3: Serving Model Reload
# ==============================================================

curl -s -X POST "$BASE/api/v1/models" -d '{"name":"reload_mod","framework":"tf","description":"reload test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reload_mod/versions" -d '{"metrics":{"acc":80},"tags":[],"model_config":{"model_type":"linear","weights":[1.0],"bias":0}}' > /dev/null

# Load version 1
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"reload_mod","version_num":1}' > /dev/null

# Health check: healthy
R=$(curl -s "$BASE/api/v1/serving/models/reload_mod/health")
check "reload: initially healthy" "$(echo "$R" | jq -r '.status')" "healthy"
check "reload: loaded stage dev" "$(echo "$R" | jq -r '.loaded_stage')" "development"

# Promote in registry
curl -s -X PUT "$BASE/api/v1/models/reload_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null

# Health check: stale
R=$(curl -s "$BASE/api/v1/serving/models/reload_mod/health")
check "reload: stale after promote" "$(echo "$R" | jq -r '.status')" "stale"

# Reload
R=$(curl -s -X POST "$BASE/api/v1/serving/models/reload_mod/reload")
check "reload: status" "$(echo "$R" | jq -r '.status')" "reloaded"
check "reload: model name" "$(echo "$R" | jq -r '.model_name')" "reload_mod"
check "reload: version" "$(echo "$R" | jq '.version_num')" "1"
check "reload: stage updated" "$(echo "$R" | jq -r '.stage')" "staging"

# Health check: healthy again
R=$(curl -s "$BASE/api/v1/serving/models/reload_mod/health")
check "reload: healthy after reload" "$(echo "$R" | jq -r '.status')" "healthy"
check "reload: stages match" "$(echo "$R" | jq '.stage_match')" "true"

# Reload not-loaded model -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/serving/models/not_loaded/reload")
check "reload: not loaded 404" "$R" "404"

# Inference still works after reload
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reload_mod","input":[5.0]}')
check "reload: inference works" "$(echo "$R" | jq '.predictions[0]')" "5"

# ==============================================================
# Section 4: Experiment Run Deletion Returns Data (Correction)
# ==============================================================

# Create experiment with runs for deletion testing
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"del_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_exp/runs" -d '{"parameters":{"lr":0.01},"metrics":{"acc":70},"tags":{"type":"baseline"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_exp/runs" -d '{"parameters":{"lr":0.02},"metrics":{"acc":85},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_exp/runs" -d '{"parameters":{"lr":0.03},"metrics":{"acc":90},"tags":{}}' > /dev/null

# Get the run IDs
R=$(curl -s "$BASE/api/v1/experiments/del_exp")
RUN1_ID=$(echo "$R" | jq -r '.runs[0].id')

# Delete run 1 — should return the deleted run data
R=$(curl -s -X DELETE "$BASE/api/v1/experiments/del_exp/runs/$RUN1_ID")
check "delete run: returns id" "$(echo "$R" | jq -r '.id')" "$RUN1_ID"
check "delete run: returns metrics" "$(echo "$R" | jq '.metrics.acc')" "70"
check "delete run: returns params" "$(echo "$R" | jq '.parameters.lr')" "0.01"
check_not_null "delete run: returns created_at" "$(echo "$R" | jq -r '.created_at')"

# Verify run is gone
R=$(curl -s "$BASE/api/v1/experiments/del_exp")
check "delete run: count after delete" "$(echo "$R" | jq '.runs | length')" "2"

# Leaderboard reflects deletion
R=$(curl -s "$BASE/api/v1/experiments/del_exp/leaderboard?metric=acc")
check "delete run: leaderboard total" "$(echo "$R" | jq '.total_runs')" "2"
check "delete run: leaderboard top" "$(echo "$R" | jq '.entries[0].value')" "90"

# Summary reflects deletion
R=$(curl -s "$BASE/api/v1/experiments/del_exp/summary?metric=acc")
check "delete run: summary count" "$(echo "$R" | jq '.count')" "2"

# Delete nonexistent run -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/experiments/del_exp/runs/nonexistent")
check "delete run: nonexistent 404" "$R" "404"

# ==============================================================
# Section 4b: Serving Model Warmup
# ==============================================================

# Warmup an already-loaded model (reload_mod from Section 3)
R=$(curl -s -X POST "$BASE/api/v1/serving/models/reload_mod/warmup")
check "warmup: status" "$(echo "$R" | jq -r '.status')" "warmed_up"
check "warmup: model name" "$(echo "$R" | jq -r '.model_name')" "reload_mod"
check "warmup: version" "$(echo "$R" | jq '.version_num')" "1"
check_not_null "warmup: has latency" "$(echo "$R" | jq '.latency_ms')"

# Warmup not-loaded model -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/serving/models/not_loaded/warmup")
check "warmup: not loaded 404" "$R" "404"

# ==============================================================
# Section 5: Experiment Summary Statistics
# ==============================================================

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"sum_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_exp/runs" -d '{"parameters":{},"metrics":{"acc":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_exp/runs" -d '{"parameters":{},"metrics":{"acc":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_exp/runs" -d '{"parameters":{},"metrics":{"acc":90},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_exp/runs" -d '{"parameters":{},"metrics":{"acc":100},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_exp/runs" -d '{"parameters":{},"metrics":{"loss":5},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/sum_exp/summary?metric=acc")
check "summary: experiment" "$(echo "$R" | jq -r '.experiment')" "sum_exp"
check "summary: metric" "$(echo "$R" | jq -r '.metric')" "acc"
check "summary: count" "$(echo "$R" | jq '.count')" "4"
check "summary: min" "$(echo "$R" | jq '.min')" "70"
check "summary: max" "$(echo "$R" | jq '.max')" "100"
check "summary: mean" "$(echo "$R" | jq '.mean')" "85"
check "summary: median even" "$(echo "$R" | jq '.median')" "85"

# Summary with odd count
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"sum_odd"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_odd/runs" -d '{"parameters":{},"metrics":{"v":10},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_odd/runs" -d '{"parameters":{},"metrics":{"v":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_odd/runs" -d '{"parameters":{},"metrics":{"v":30},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/sum_odd/summary?metric=v")
check "summary: median odd" "$(echo "$R" | jq '.median')" "20"
check "summary: mean odd" "$(echo "$R" | jq '.mean')" "20"

# Summary with single run
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"sum_one"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/sum_one/runs" -d '{"parameters":{},"metrics":{"v":42},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/sum_one/summary?metric=v")
check "summary: single count" "$(echo "$R" | jq '.count')" "1"
check "summary: single min=max=mean=median" "$(echo "$R" | jq '.min')" "42"
check "summary: single median" "$(echo "$R" | jq '.median')" "42"

# Missing metric param -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/sum_exp/summary")
check "summary: missing metric 400" "$R" "400"

# No runs with metric -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/sum_exp/summary?metric=nonexistent")
check "summary: no runs with metric 400" "$R" "400"

# Nonexistent experiment -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/no_such/summary?metric=acc")
check "summary: exp 404" "$R" "404"

# ==============================================================
# Section 6: Pipeline Validate Self-Dependency (Correction)
# ==============================================================

# Self-dependency
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"self_dep","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2},"dependencies":["s1"]}
  ]},
  "input": {"data":[1,2,3]}
}')
check "validate self-dep: invalid" "$(echo "$R" | jq '.valid')" "false"
check_contains "validate self-dep: error msg" "$(echo "$R" | jq -r '.errors[]')" "depends on itself"
check "validate self-dep: empty exec order" "$(echo "$R" | jq '.execution_order | length')" "0"

# Self-dependency alongside other steps
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"mixed","steps":[
    {"name":"s1","type":"transform","config":{}},
    {"name":"s2","type":"filter","config":{},"dependencies":["s1","s2"]}
  ]},
  "input": {"data":[1]}
}')
check "validate self-dep mixed: invalid" "$(echo "$R" | jq '.valid')" "false"
check_contains "validate self-dep mixed: error" "$(echo "$R" | jq -r '.errors[]')" "depends on itself"

# Valid pipeline still passes
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"ok","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2}},
    {"name":"s2","type":"filter","config":{"mode":"gt","threshold":3},"dependencies":["s1"]}
  ]},
  "input": {"data":[1,2,3]}
}')
check "validate valid: still passes" "$(echo "$R" | jq '.valid')" "true"

# Empty name check still works (R5)
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"t","steps":[{"name":"","type":"transform","config":{}}]},
  "input": {"data":[1]}
}')
check "validate empty name: still works" "$(echo "$R" | jq '.valid')" "false"

# ==============================================================
# Section 7: Pipeline Validate Duplicate Step Name Format (Correction)
# ==============================================================

# Duplicate step name error should use quoted name format
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"dup_names","steps":[
    {"name":"step_a","type":"transform","config":{}},
    {"name":"step_a","type":"filter","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "validate dup format: invalid" "$(echo "$R" | jq '.valid')" "false"
# Error must include quotes around the name: "step_a" not just step_a
check_contains "validate dup format: quoted name" "$(echo "$R" | jq -r '.errors[]')" '"step_a"'

# Three steps with same name — still one error per name
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"triple_dup","steps":[
    {"name":"x","type":"transform","config":{}},
    {"name":"x","type":"filter","config":{}},
    {"name":"x","type":"aggregate","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "validate triple dup: invalid" "$(echo "$R" | jq '.valid')" "false"
DUP_ERRS=$(echo "$R" | jq '[.errors[] | select(test("duplicate"))] | length')
check "validate triple dup: one error" "$DUP_ERRS" "1"

# Two different duplicated names
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"two_dups","steps":[
    {"name":"a","type":"transform","config":{}},
    {"name":"b","type":"filter","config":{}},
    {"name":"a","type":"aggregate","config":{}},
    {"name":"b","type":"export","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "validate two dups: invalid" "$(echo "$R" | jq '.valid')" "false"
DUP_ERRS=$(echo "$R" | jq '[.errors[] | select(test("duplicate"))] | length')
check "validate two dups: two errors" "$DUP_ERRS" "2"

# No duplicates — valid
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"no_dup","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2}},
    {"name":"s2","type":"filter","config":{"mode":"gt","threshold":1},"dependencies":["s1"]}
  ]},
  "input": {"data":[1,2,3]}
}')
check "validate no dup: valid" "$(echo "$R" | jq '.valid')" "true"

# ==============================================================
# Section 8: Regression Tests (Prior Round Features)
# ==============================================================

# --- Trimmed Mean (R6 conflict) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"reg_trim"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_trim/runs" -d '{"parameters":{},"metrics":{"acc":60},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_trim/runs" -d '{"parameters":{},"metrics":{"acc":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_trim/runs" -d '{"parameters":{},"metrics":{"acc":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_trim/runs" -d '{"parameters":{},"metrics":{"acc":90},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/reg_trim/metrics/acc/aggregate?type=mean")
check "R6 regression: trimmed mean" "$(echo "$R" | jq '.value')" "75"

# --- CSV Header (R6 conflict) ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"csv","steps":[{"name":"s1","type":"export","config":{"format":"csv"}}]},
  "input": {"data":[10,20]}
}')
CSV_CONTENT=$(echo "$R" | jq -r '.steps[0].output.content')
check "R6 regression: csv header" "$(echo "$CSV_CONTENT" | head -c 11)" "index,value"

# --- Version Diff (R6 extension) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"reg_diff","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_diff/versions" -d '{"metrics":{"acc":80},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_diff/versions" -d '{"metrics":{"acc":90},"tags":[],"model_config":{"model_type":"linear","weights":[2],"bias":0}}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/reg_diff/versions/diff?v1=1&v2=2")
check "R6 regression: version diff delta" "$(echo "$R" | jq '.metric_diff.acc.delta')" "10"

# --- Serving Health Check (R6 extension) ---
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"reg_diff","version_num":1}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/reg_diff/health")
check "R6 regression: health check" "$(echo "$R" | jq -r '.status')" "healthy"

# --- Experiment Cloning (R5) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"reg_src7"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_src7/runs" -d '{"parameters":{},"metrics":{"acc":80},"tags":{}}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/experiments/reg_src7/clone" -d '{"new_name":"reg_cln7"}')
check "R5 regression: clone works" "$(echo "$R" | jq '.runs | length')" "1"

# --- Version Filter (R5) ---
R=$(curl -s "$BASE/api/v1/models/reg_diff/versions?min_metric=acc:85")
check "R5 regression: version filter" "$(echo "$R" | jq '.count')" "1"

# --- Batch Strategy (R5) ---
R=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{"requests":[{"model_name":"reload_mod","input":[1.0]}]}')
check "R5 regression: strategy echo" "$(echo "$R" | jq -r '.strategy')" "independent"

# --- Serving Stats (R4) ---
curl -s -X POST "$BASE/api/v1/serving/stats/reset" > /dev/null
curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reload_mod","input":[1.0]}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/stats")
check "R4 regression: stats" "$(echo "$R" | jq '.total_requests')" "1"

# --- Normalize [-1,1] (R3) ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"norm","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input": {"data":[10,20,30,40,50]}
}')
NORM_DATA=$(echo "$R" | jq -c '[.steps[0].output.data[] | . * 10 | round / 10]')
check "R3 regression: normalize [-1,1]" "$NORM_DATA" "[-1,-0.5,0,0.5,1]"

# --- Demotion to staging (R3) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"demote_r7","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/demote_r7/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/demote_r7/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r7/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r7/versions/1/promote" -d '{"stage":"production"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r7/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r7/versions/2/promote" -d '{"stage":"production"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/demote_r7/versions/1")
check "R3 regression: demotion to staging" "$(echo "$R" | jq -r '.stage')" "staging"

# --- Version is int (R1) ---
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reload_mod","input":[3.0]}')
check "R1 regression: version is int" "$(echo "$R" | jq '.version')" "1"

# ==============================================================
# Section 9: Cross-Feature Interactions
# ==============================================================

# --- Cross 1: Leaderboard on cloned experiment (R5 clone + R7 leaderboard) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"lb_src"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_src/runs" -d '{"parameters":{"lr":0.01},"metrics":{"f1":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_src/runs" -d '{"parameters":{"lr":0.02},"metrics":{"f1":90},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_src/runs" -d '{"parameters":{"lr":0.03},"metrics":{"f1":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/lb_src/clone" -d '{"new_name":"lb_clone"}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/lb_clone/leaderboard?metric=f1")
check "cross: leaderboard on clone total" "$(echo "$R" | jq '.total_runs')" "3"
check "cross: leaderboard on clone top" "$(echo "$R" | jq '.entries[0].value')" "90"
check "cross: leaderboard on clone experiment name" "$(echo "$R" | jq -r '.experiment')" "lb_clone"

# --- Cross 2: Delete run then check leaderboard update ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"drl_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/drl_exp/runs" -d '{"parameters":{},"metrics":{"v":100},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/drl_exp/runs" -d '{"parameters":{},"metrics":{"v":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/drl_exp/runs" -d '{"parameters":{},"metrics":{"v":75},"tags":{}}' > /dev/null
# Delete the top run (v=100)
TOP_ID=$(curl -s "$BASE/api/v1/experiments/drl_exp/leaderboard?metric=v" | jq -r '.entries[0].run_id')
curl -s -X DELETE "$BASE/api/v1/experiments/drl_exp/runs/$TOP_ID" > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/drl_exp/leaderboard?metric=v")
check "cross: lb after delete top" "$(echo "$R" | jq '.entries[0].value')" "75"
check "cross: lb total after delete" "$(echo "$R" | jq '.total_runs')" "2"
# Summary also reflects deletion
R=$(curl -s "$BASE/api/v1/experiments/drl_exp/summary?metric=v")
check "cross: summary after delete max" "$(echo "$R" | jq '.max')" "75"

# --- Cross 3: Leaderboard with negative metric values ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"neg_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/neg_exp/runs" -d '{"parameters":{},"metrics":{"loss":-5.0},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/neg_exp/runs" -d '{"parameters":{},"metrics":{"loss":-10.0},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/neg_exp/runs" -d '{"parameters":{},"metrics":{"loss":3.0},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/neg_exp/leaderboard?metric=loss&order=asc")
check "cross: neg leaderboard asc first" "$(echo "$R" | jq '.entries[0].value')" "-10"
check "cross: neg leaderboard asc last" "$(echo "$R" | jq '.entries[2].value')" "3"
R=$(curl -s "$BASE/api/v1/experiments/neg_exp/leaderboard?metric=loss&order=desc")
check "cross: neg leaderboard desc first" "$(echo "$R" | jq '.entries[0].value')" "3"

# --- Cross 4: Self-dep + unknown dep combined ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"combo_err","steps":[
    {"name":"a","type":"transform","config":{},"dependencies":["a","nonexistent"]}
  ]},
  "input": {"data":[1]}
}')
check "cross: combo errors invalid" "$(echo "$R" | jq '.valid')" "false"
ERRORS=$(echo "$R" | jq -r '.errors[]')
check_contains "cross: combo self-dep error" "$ERRORS" "depends on itself"
check_contains "cross: combo unknown dep error" "$ERRORS" "nonexistent"

# --- Cross 5: Summary on cloned experiment ---
R=$(curl -s "$BASE/api/v1/experiments/lb_clone/summary?metric=f1")
check "cross: summary on clone count" "$(echo "$R" | jq '.count')" "3"
check "cross: summary on clone mean" "$(echo "$R" | jq '.mean')" "80"
check "cross: summary on clone median" "$(echo "$R" | jq '.median')" "80"

# --- Cross 6: Warmup after reload ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"wu_mod","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/wu_mod/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[3.0],"bias":1.0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"wu_mod","version_num":1}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/wu_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/models/wu_mod/reload" > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/serving/models/wu_mod/warmup")
check "cross: warmup after reload" "$(echo "$R" | jq -r '.status')" "warmed_up"
check_not_null "cross: warmup latency" "$(echo "$R" | jq '.latency_ms')"

# --- Cross 7: Leaderboard with many ties (stable sort by run_id) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"ties_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/ties_exp/runs" -d '{"parameters":{},"metrics":{"v":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/ties_exp/runs" -d '{"parameters":{},"metrics":{"v":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/ties_exp/runs" -d '{"parameters":{},"metrics":{"v":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/ties_exp/runs" -d '{"parameters":{},"metrics":{"v":50},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/ties_exp/leaderboard?metric=v")
check "cross: all ties total" "$(echo "$R" | jq '.total_runs')" "4"
ID1=$(echo "$R" | jq -r '.entries[0].run_id')
ID2=$(echo "$R" | jq -r '.entries[1].run_id')
ID3=$(echo "$R" | jq -r '.entries[2].run_id')
ID4=$(echo "$R" | jq -r '.entries[3].run_id')
check "cross: ties order 1<2" "$([ "$ID1" \< "$ID2" ] && echo "yes" || echo "no")" "yes"
check "cross: ties order 2<3" "$([ "$ID2" \< "$ID3" ] && echo "yes" || echo "no")" "yes"
check "cross: ties order 3<4" "$([ "$ID3" \< "$ID4" ] && echo "yes" || echo "no")" "yes"

# --- Cross 8: Duplicate step names + self-dep combined ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"dup_self","steps":[
    {"name":"x","type":"transform","config":{},"dependencies":["x"]},
    {"name":"x","type":"filter","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "cross: dup+self invalid" "$(echo "$R" | jq '.valid')" "false"
ALL_ERRS=$(echo "$R" | jq -r '.errors[]')
check_contains "cross: dup+self has dup error" "$ALL_ERRS" 'duplicate step name: "x"'
check_contains "cross: dup+self has self-dep error" "$ALL_ERRS" "depends on itself"

# --- Cross 9: Summary with negative values ---
R=$(curl -s "$BASE/api/v1/experiments/neg_exp/summary?metric=loss")
check "cross: summary neg min" "$(echo "$R" | jq '.min')" "-10"
check "cross: summary neg max" "$(echo "$R" | jq '.max')" "3"
check "cross: summary neg count" "$(echo "$R" | jq '.count')" "3"

# --- Cross 10: Leaderboard limit=1 and limit > total ---
R=$(curl -s "$BASE/api/v1/experiments/lb_exp/leaderboard?metric=accuracy&limit=1")
check "cross: limit=1 count" "$(echo "$R" | jq '.entries | length')" "1"
check "cross: limit=1 is top" "$(echo "$R" | jq '.entries[0].value')" "95"
R=$(curl -s "$BASE/api/v1/experiments/neg_exp/leaderboard?metric=loss&limit=100")
check "cross: limit > total entries" "$(echo "$R" | jq '.entries | length')" "3"

# --- Cross 11: Summary + leaderboard consistency ---
# The leaderboard top value should match summary max (desc) / min (asc)
R_LB=$(curl -s "$BASE/api/v1/experiments/sum_exp/leaderboard?metric=acc")
R_SUM=$(curl -s "$BASE/api/v1/experiments/sum_exp/summary?metric=acc")
check "cross: lb top == summary max" "$(echo "$R_LB" | jq '.entries[0].value')" "$(echo "$R_SUM" | jq '.max')"
check "cross: lb total == summary count" "$(echo "$R_LB" | jq '.total_runs')" "$(echo "$R_SUM" | jq '.count')"

# --- Cross 12: Delete run then re-check trimmed mean (R6+R7 interaction) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"del_trim"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_trim/runs" -d '{"parameters":{},"metrics":{"m":10},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_trim/runs" -d '{"parameters":{},"metrics":{"m":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_trim/runs" -d '{"parameters":{},"metrics":{"m":30},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/del_trim/runs" -d '{"parameters":{},"metrics":{"m":40},"tags":{}}' > /dev/null
# Trimmed mean of [10,20,30,40] = (20+30)/2 = 25
R=$(curl -s "$BASE/api/v1/experiments/del_trim/metrics/m/aggregate?type=mean")
check "cross: trimmed mean before delete" "$(echo "$R" | jq '.value')" "25"
# Delete the lowest run (m=10)
DT_ID=$(curl -s "$BASE/api/v1/experiments/del_trim" | jq -r '.runs[] | select(.metrics.m == 10) | .id')
curl -s -X DELETE "$BASE/api/v1/experiments/del_trim/runs/$DT_ID" > /dev/null
# With 3 values, R6 uses regular arithmetic mean: (20+30+40)/3 = 30
R=$(curl -s "$BASE/api/v1/experiments/del_trim/metrics/m/aggregate?type=mean")
check "cross: trimmed mean after delete" "$(echo "$R" | jq '.value')" "30"

# ==============================================================
# RESULTS
# ==============================================================

TOTAL=$((PASS + FAIL))
echo ""
echo "============================="
echo "============================="

# --- Canonical machine-readable per-case summaries (no status= tokens here) ---
echo "CASE_SUMMARY total_cases=$TOTAL success_count=$PASS fail_count=$((TOTAL - PASS))"
for k in $(printf '%s\n' "${!ORIGIN_TOTAL[@]}" | sort); do
    t=${ORIGIN_TOTAL[$k]}; s=${ORIGIN_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_ORIGIN origin_step=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s\n' "${!REQ_TOTAL[@]}" | sort); do
    t=${REQ_TOTAL[$k]}; s=${REQ_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_REQUIREMENT requirement_ref=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s\n' "${!TYPE_TOTAL[@]}" | sort); do
    t=${TYPE_TOTAL[$k]}; s=${TYPE_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_TYPE case_type=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s\n' "${!FAILCAT[@]}" | sort); do
    echo "CASE_FAILURE_CATEGORY category=$k fail_count=${FAILCAT[$k]}"
done

if [ "$FAIL" -eq 0 ]; then
  echo "1.0" > /logs/verifier/reward.txt
else
  echo "0.0" > /logs/verifier/reward.txt
fi
