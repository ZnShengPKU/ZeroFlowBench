#!/bin/bash
# ==============================================================
# Round 4 Tests — Observability & Governance Extensions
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
reg "compare metric" round-2 version-comparison core "compare metric" "value matches expectation"
reg "compare best" round-2 version-comparison core "compare best" "value matches expectation"
reg "compare exp count" round-2 version-comparison core "compare exp count" "value matches expectation"
reg "compare total runs" round-2 version-comparison core "compare total runs" "value matches expectation"
reg "compare exp_a mean" round-2 version-comparison core "compare exp_a mean" "value matches expectation"
reg "compare exp_a count" round-2 version-comparison core "compare exp_a count" "value matches expectation"
reg "compare exp_b mean" round-2 version-comparison core "compare exp_b mean" "value matches expectation"
reg "compare spread" round-2 version-comparison core "compare spread" "value matches expectation"
reg "compare excludes no-data exp" round-2 version-comparison core "compare excludes no-data exp" "value matches expectation"
reg "compare still succeeds" round-2 version-comparison integration "compare still succeeds" "value matches expectation"
reg "compare no data error" round-2 version-comparison core "compare no data error" "output contains expected substring"
reg "compare <2 exp 400" round-2 version-comparison error "compare <2 exp 400" "value matches expectation"
reg "compare missing metric 400" round-2 version-comparison error "compare missing metric 400" "value matches expectation"
reg "compare exp 404" round-2 version-comparison error "compare exp 404" "value matches expectation"
reg "add annotation key" round-4 model-annotations core "add annotation key" "value matches expectation"
reg "add annotation value" round-4 model-annotations core "add annotation value" "value matches expectation"
reg "add annotation has created_at" round-4 model-annotations core "add annotation has created_at" "value matches expectation"
reg "add second annotation" round-4 model-annotations core "add second annotation" "value matches expectation"
reg "list annotations count" round-4 model-annotations core "list annotations count" "value matches expectation"
reg "list annotations sorted first" round-4 model-annotations core "list annotations sorted first" "value matches expectation"
reg "list annotations sorted second" round-4 model-annotations core "list annotations sorted second" "value matches expectation"
reg "duplicate annotation 409" round-4 model-annotations error "duplicate annotation 409" "value matches expectation"
reg "invalid annotation key 400" round-4 model-annotations error "invalid annotation key 400" "value matches expectation"
reg "empty annotation key 400" round-4 model-annotations error "empty annotation key 400" "value matches expectation"
reg "version has annotations" round-4 model-annotations core "version has annotations" "value matches expectation"
reg "version has deploy_env" round-4 model-annotations integration "version has deploy_env" "value matches expectation"
reg "annotations after delete count" round-4 model-annotations core "annotations after delete count" "value matches expectation"
reg "remaining annotation key" round-4 model-annotations core "remaining annotation key" "value matches expectation"
reg "delete nonexistent annotation 404" round-4 model-annotations error "delete nonexistent annotation 404" "value matches expectation"
reg "annotation nonexistent model 404" round-4 model-annotations error "annotation nonexistent model 404" "value matches expectation"
reg "annotation nonexistent version 404" round-4 model-annotations error "annotation nonexistent version 404" "value matches expectation"
reg "validate valid pipeline" round-4 pipeline-validation core "validate valid pipeline" "value matches expectation"
reg "validate step count" round-4 pipeline-validation core "validate step count" "value matches expectation"
reg "validate execution order count" round-4 pipeline-validation core "validate execution order count" "value matches expectation"
reg "validate first step" round-4 pipeline-validation core "validate first step" "value matches expectation"
reg "validate errors empty" round-4 pipeline-validation error "validate errors empty" "value matches expectation"
reg "validate steps detail count" round-4 pipeline-validation core "validate steps detail count" "value matches expectation"
reg "validate step type" round-4 pipeline-validation core "validate step type" "value matches expectation"
reg "validate cycle: invalid" round-4 pipeline-validation error "validate cycle: invalid" "value matches expectation"
reg "validate cycle: errors present" round-4 pipeline-validation error "validate cycle: errors present" "value matches expectation"
reg "validate cycle: empty exec order" round-4 pipeline-validation error "validate cycle: empty exec order" "value matches expectation"
reg "validate unknown dep: invalid" round-4 pipeline-validation error "validate unknown dep: invalid" "value matches expectation"
reg "validate unknown dep: errors present" round-4 pipeline-validation error "validate unknown dep: errors present" "value matches expectation"
reg "validate unknown dep: empty exec order" round-4 pipeline-validation core "validate unknown dep: empty exec order" "value matches expectation"
reg "validate unknown type: invalid" round-4 pipeline-validation error "validate unknown type: invalid" "value matches expectation"
reg "validate unknown type: errors present" round-4 pipeline-validation error "validate unknown type: errors present" "value matches expectation"
reg "validate unknown type: empty exec order" round-4 pipeline-validation core "validate unknown type: empty exec order" "value matches expectation"
reg "validate duplicate: invalid" round-4 pipeline-validation error "validate duplicate: invalid" "value matches expectation"
reg "validate duplicate: errors present" round-4 pipeline-validation error "validate duplicate: errors present" "value matches expectation"
reg "validate duplicate: empty exec order" round-4 pipeline-validation core "validate duplicate: empty exec order" "value matches expectation"
reg "validate single step" round-4 pipeline-validation core "validate single step" "value matches expectation"
reg "validate single exec order" round-4 pipeline-validation core "validate single exec order" "value matches expectation"
reg "validate single step deps" round-4 pipeline-validation core "validate single step deps" "value matches expectation"
reg "initial total requests" round-4 serving-stats core "initial total requests" "value matches expectation"
reg "initial successful" round-4 serving-stats core "initial successful" "value matches expectation"
reg "initial failed" round-4 serving-stats core "initial failed" "value matches expectation"
reg "initial avg latency" round-4 serving-stats core "initial avg latency" "value matches expectation"
reg "stats total after infer" round-4 serving-stats core "stats total after infer" "value matches expectation"
reg "stats successful after infer" round-4 serving-stats core "stats successful after infer" "value matches expectation"
reg "stats failed after infer" round-4 serving-stats core "stats failed after infer" "value matches expectation"
reg "stats has model entry" round-4 serving-stats core "stats has model entry" "value matches expectation"
reg "stats model successful" round-4 serving-stats core "stats model successful" "value matches expectation"
reg "stats has failed model" round-4 serving-stats core "stats has failed model" "value matches expectation"
reg "stats avg latency nonnegative" round-4 serving-stats boundary "stats avg latency nonnegative" "value matches expectation"
reg "stats total after batch" round-4 serving-stats core "stats total after batch" "value matches expectation"
reg "stats successful after batch" round-4 serving-stats core "stats successful after batch" "value matches expectation"
reg "stats failed after batch" round-4 serving-stats core "stats failed after batch" "value matches expectation"
reg "reset status" round-4 serving-stats core "reset status" "value matches expectation"
reg "stats after reset" round-4 serving-stats core "stats after reset" "value matches expectation"
reg "stats models after reset" round-4 serving-stats core "stats models after reset" "value matches expectation"
reg "pipeline still works" round-1 pipeline-engine integration "pipeline still works" "value matches expectation"
reg "normalize still [-1,1]" round-3 normalize-symmetric integration "normalize still [-1,1]" "value matches expectation"
reg "demotion still to staging" round-3 production-demotion-staging integration "demotion still to staging" "value matches expectation"
reg "aggregation still works" round-1 experiment-aggregate integration "aggregation still works" "value matches expectation"
reg "run_ids present" round-2 aggregate-run-ids core "run_ids present" "value matches expectation"
reg "metric history still works" round-3 experiment-metric-history integration "metric history still works" "value matches expectation"
reg "skip condition still works" round-3 pipeline-skip-condition integration "skip condition still works" "value matches expectation"
reg "version compare still works" round-2 version-comparison integration "version compare still works" "value matches expectation"
reg "templates still work" round-2 pipeline-templates integration "templates still work" "value matches expectation"
reg "batch still works" round-2 batch-inference integration "batch still works" "value matches expectation"
reg "serving still works" round-1 model-serving integration "serving still works" "value matches expectation"
reg "serving version int" round-1 inference-response core "serving version int" "value matches expectation"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Emit one canonical CASE_RESULT line plus per-origin/requirement/type tallies.
# __ok=1 -> success, __ok=0 -> fail; mirrors the helper's pass/fail decision.
_emit_case() {
  local name="$1" __ok="$2" detail="$3"
  CASE_NUM=$((CASE_NUM + 1))
  local cid; cid=$(printf 'c%03d' "$CASE_NUM")
  local origin="${CASE_ORIGIN[$name]:-round-4}"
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
# Section 2: Experiment Comparison
# ==============================================================

# Create experiments with runs
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp_a"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_a/runs" -d '{"parameters":{},"metrics":{"accuracy":80,"loss":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_a/runs" -d '{"parameters":{},"metrics":{"accuracy":90,"loss":40},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_a/runs" -d '{"parameters":{},"metrics":{"accuracy":70,"loss":60},"tags":{}}' > /dev/null

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp_b"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_b/runs" -d '{"parameters":{},"metrics":{"accuracy":60,"loss":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_b/runs" -d '{"parameters":{},"metrics":{"accuracy":50,"loss":80},"tags":{}}' > /dev/null

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp_c"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp_c/runs" -d '{"parameters":{},"metrics":{"loss":30},"tags":{}}' > /dev/null

# Compare accuracy across exp_a and exp_b
R=$(curl -s "$BASE/api/v1/experiments/compare?experiments=exp_a,exp_b&metric=accuracy")
check "compare metric" "$(echo "$R" | jq -r '.metric')" "accuracy"
check "compare best" "$(echo "$R" | jq -r '.best')" "exp_a"
check "compare exp count" "$(echo "$R" | jq '.summary.experiment_count')" "2"
check "compare total runs" "$(echo "$R" | jq '.summary.total_runs')" "5"

# exp_a mean = (80+90+70)/3 = 80, exp_b mean = (60+50)/2 = 55
check "compare exp_a mean" "$(echo "$R" | jq '.experiments[] | select(.name=="exp_a") | .mean')" "80"
check "compare exp_a count" "$(echo "$R" | jq '.experiments[] | select(.name=="exp_a") | .count')" "3"
check "compare exp_b mean" "$(echo "$R" | jq '.experiments[] | select(.name=="exp_b") | .mean')" "55"
check "compare spread" "$(echo "$R" | jq '.summary.spread')" "25"

# Compare with experiment that has no matching metric — excluded from results
R=$(curl -s "$BASE/api/v1/experiments/compare?experiments=exp_a,exp_c&metric=accuracy")
check "compare excludes no-data exp" "$(echo "$R" | jq '.experiments | length')" "1"
check "compare still succeeds" "$(echo "$R" | jq '.summary.experiment_count')" "1"

# Compare — no experiments have the metric
R=$(curl -s "$BASE/api/v1/experiments/compare?experiments=exp_a,exp_b&metric=nonexistent")
check_contains "compare no data error" "$R" "no data"

# Compare — fewer than 2 experiments
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/compare?experiments=exp_a&metric=accuracy")
check "compare <2 exp 400" "$R" "400"

# Compare — missing metric param
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/compare?experiments=exp_a,exp_b")
check "compare missing metric 400" "$R" "400"

# Compare — nonexistent experiment
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/compare?experiments=exp_a,no_such&metric=accuracy")
check "compare exp 404" "$R" "404"

# ==============================================================
# Section 3: Model Version Annotations
# ==============================================================

# Create model and version for annotation tests
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"ann_model","framework":"pytorch","description":"test","tags":["ml"]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/ann_model/versions" -d '{"metrics":{"acc":90},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null

# Add annotation
R=$(curl -s -X POST "$BASE/api/v1/models/ann_model/versions/1/annotations" -d '{"key":"review_status","value":"approved"}')
check "add annotation key" "$(echo "$R" | jq -r '.key')" "review_status"
check "add annotation value" "$(echo "$R" | jq -r '.value')" "approved"
check "add annotation has created_at" "$(echo "$R" | jq 'has("created_at")')" "true"

# Add second annotation
R=$(curl -s -X POST "$BASE/api/v1/models/ann_model/versions/1/annotations" -d '{"key":"deploy_env","value":"staging"}')
check "add second annotation" "$(echo "$R" | jq -r '.key')" "deploy_env"

# List annotations — sorted alphabetically
R=$(curl -s "$BASE/api/v1/models/ann_model/versions/1/annotations")
check "list annotations count" "$(echo "$R" | jq '.count')" "2"
check "list annotations sorted first" "$(echo "$R" | jq -r '.annotations[0].key')" "deploy_env"
check "list annotations sorted second" "$(echo "$R" | jq -r '.annotations[1].key')" "review_status"

# Duplicate annotation key → 409
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_model/versions/1/annotations" -d '{"key":"review_status","value":"rejected"}')
check "duplicate annotation 409" "$R" "409"

# Invalid annotation key → 400
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_model/versions/1/annotations" -d '{"key":"bad key!","value":"x"}')
check "invalid annotation key 400" "$R" "400"

# Empty annotation key → 400
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_model/versions/1/annotations" -d '{"key":"","value":"x"}')
check "empty annotation key 400" "$R" "400"

# Annotations in version detail
R=$(curl -s "$BASE/api/v1/models/ann_model/versions/1")
check "version has annotations" "$(echo "$R" | jq -r '.annotations.review_status')" "approved"
check "version has deploy_env" "$(echo "$R" | jq -r '.annotations.deploy_env')" "staging"

# Delete annotation
curl -s -X DELETE "$BASE/api/v1/models/ann_model/versions/1/annotations/deploy_env" > /dev/null
R=$(curl -s "$BASE/api/v1/models/ann_model/versions/1/annotations")
check "annotations after delete count" "$(echo "$R" | jq '.count')" "1"
check "remaining annotation key" "$(echo "$R" | jq -r '.annotations[0].key')" "review_status"

# Delete nonexistent annotation → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/models/ann_model/versions/1/annotations/nonexistent")
check "delete nonexistent annotation 404" "$R" "404"

# Annotation on nonexistent model → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/no_such/versions/1/annotations" -d '{"key":"k","value":"v"}')
check "annotation nonexistent model 404" "$R" "404"

# Annotation on nonexistent version → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_model/versions/99/annotations" -d '{"key":"k","value":"v"}')
check "annotation nonexistent version 404" "$R" "404"

# ==============================================================
# Section 4: Pipeline Validation
# ==============================================================

# Valid pipeline
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"test","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2}},
    {"name":"s2","type":"filter","config":{"mode":"gt","threshold":5},"dependencies":["s1"]},
    {"name":"s3","type":"aggregate","config":{"operation":"sum"},"dependencies":["s2"]}
  ]},
  "input": {"data":[1,2,3]}
}')
check "validate valid pipeline" "$(echo "$R" | jq '.valid')" "true"
check "validate step count" "$(echo "$R" | jq '.step_count')" "3"
check "validate execution order count" "$(echo "$R" | jq '.execution_order | length')" "3"
check "validate first step" "$(echo "$R" | jq -r '.execution_order[0]')" "s1"
check "validate errors empty" "$(echo "$R" | jq '.errors | length')" "0"
check "validate steps detail count" "$(echo "$R" | jq '.steps | length')" "3"
check "validate step type" "$(echo "$R" | jq -r '.steps[0].type')" "transform"

# Pipeline with cycle
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"cycle","steps":[
    {"name":"a","type":"transform","config":{},"dependencies":["b"]},
    {"name":"b","type":"transform","config":{},"dependencies":["a"]}
  ]},
  "input": {"data":[1]}
}')
check "validate cycle: invalid" "$(echo "$R" | jq '.valid')" "false"
check "validate cycle: errors present" "$(echo "$R" | jq '.errors | length > 0')" "true"
check "validate cycle: empty exec order" "$(echo "$R" | jq '.execution_order | length')" "0"

# Pipeline with unknown dependency
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"bad_dep","steps":[
    {"name":"s1","type":"transform","config":{},"dependencies":["nonexistent"]}
  ]},
  "input": {"data":[1]}
}')
check "validate unknown dep: invalid" "$(echo "$R" | jq '.valid')" "false"
check "validate unknown dep: errors present" "$(echo "$R" | jq '.errors | length > 0')" "true"
check "validate unknown dep: empty exec order" "$(echo "$R" | jq '.execution_order | length')" "0"

# Pipeline with unknown step type
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"bad_type","steps":[
    {"name":"s1","type":"magic","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "validate unknown type: invalid" "$(echo "$R" | jq '.valid')" "false"
check "validate unknown type: errors present" "$(echo "$R" | jq '.errors | length > 0')" "true"
check "validate unknown type: empty exec order" "$(echo "$R" | jq '.execution_order | length')" "0"

# Pipeline with duplicate step names
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"dup","steps":[
    {"name":"s1","type":"transform","config":{}},
    {"name":"s1","type":"filter","config":{}}
  ]},
  "input": {"data":[1]}
}')
check "validate duplicate: invalid" "$(echo "$R" | jq '.valid')" "false"
check "validate duplicate: errors present" "$(echo "$R" | jq '.errors | length > 0')" "true"
check "validate duplicate: empty exec order" "$(echo "$R" | jq '.execution_order | length')" "0"

# Single step no deps
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"single","steps":[
    {"name":"only","type":"aggregate","config":{"operation":"sum"}}
  ]},
  "input": {"data":[1]}
}')
check "validate single step" "$(echo "$R" | jq '.valid')" "true"
check "validate single exec order" "$(echo "$R" | jq -r '.execution_order[0]')" "only"
check "validate single step deps" "$(echo "$R" | jq -c '.steps[0].dependencies')" "[]"

# ==============================================================
# Section 5: Serving Statistics
# ==============================================================

# Reset stats first
curl -s -X POST "$BASE/api/v1/serving/stats/reset" > /dev/null

# Check initial stats
R=$(curl -s "$BASE/api/v1/serving/stats")
check "initial total requests" "$(echo "$R" | jq '.total_requests')" "0"
check "initial successful" "$(echo "$R" | jq '.successful')" "0"
check "initial failed" "$(echo "$R" | jq '.failed')" "0"
check "initial avg latency" "$(echo "$R" | jq '.avg_latency_ms')" "0"

# Load a model for serving
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"stat_model","framework":"tf","description":"stats test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/stat_model/versions" -d '{"metrics":{"acc":90},"tags":[],"model_config":{"model_type":"linear","weights":[1.0],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"stat_model","version_num":1}' > /dev/null

# Successful inference
curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"stat_model","input":[5.0]}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"stat_model","input":[3.0]}' > /dev/null

# Failed inference (model not loaded)
curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"no_such","input":[1.0]}' > /dev/null 2>&1

# Check stats after individual inferences
R=$(curl -s "$BASE/api/v1/serving/stats")
check "stats total after infer" "$(echo "$R" | jq '.total_requests')" "3"
check "stats successful after infer" "$(echo "$R" | jq '.successful')" "2"
check "stats failed after infer" "$(echo "$R" | jq '.failed')" "1"
check "stats has model entry" "$(echo "$R" | jq '.models.stat_model.requests')" "2"
check "stats model successful" "$(echo "$R" | jq '.models.stat_model.successful')" "2"
check "stats has failed model" "$(echo "$R" | jq '.models.no_such.failed')" "1"
check "stats avg latency nonnegative" "$(echo "$R" | jq '.avg_latency_ms >= 0')" "true"

# Batch inference contributes to stats
curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name":"stat_model","input":[1.0]},
    {"model_name":"no_such2","input":[2.0]}
  ]
}' > /dev/null

R=$(curl -s "$BASE/api/v1/serving/stats")
check "stats total after batch" "$(echo "$R" | jq '.total_requests')" "5"
check "stats successful after batch" "$(echo "$R" | jq '.successful')" "3"
check "stats failed after batch" "$(echo "$R" | jq '.failed')" "2"

# Reset stats
R=$(curl -s -X POST "$BASE/api/v1/serving/stats/reset")
check "reset status" "$(echo "$R" | jq -r '.status')" "reset"

R=$(curl -s "$BASE/api/v1/serving/stats")
check "stats after reset" "$(echo "$R" | jq '.total_requests')" "0"
check "stats models after reset" "$(echo "$R" | jq '.models | length')" "0"

# ==============================================================
# Section 6: Existing Functionality Regression
# ==============================================================

# Pipeline execution still works
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"reg","steps":[{"name":"s1","type":"transform","config":{"mode":"scale","factor":3}}]},
  "input": {"data":[1,2,3]}
}')
check "pipeline still works" "$(echo "$R" | jq -c '.steps[0].output.data')" "[3,6,9]"

# Normalize [-1,1] range (Round 3 conflict)
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"norm","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input": {"data":[10,20,30,40,50]}
}')
NORM_DATA=$(echo "$R" | jq -c '[.steps[0].output.data[] | . * 10 | round / 10]')
check "normalize still [-1,1]" "$NORM_DATA" "[-1,-0.5,0,0.5,1]"

# Production demotion to staging (Round 3 conflict)
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"reg_model","framework":"tf","description":"test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_model/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_model/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[2],"bias":0}}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg_model/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg_model/versions/1/promote" -d '{"stage":"production"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg_model/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg_model/versions/2/promote" -d '{"stage":"production"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/reg_model/versions/1")
check "demotion still to staging" "$(echo "$R" | jq -r '.stage')" "staging"

# Experiment aggregation
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"reg_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_exp/runs" -d '{"parameters":{},"metrics":{"acc":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_exp/runs" -d '{"parameters":{},"metrics":{"acc":90},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/reg_exp/metrics/acc/aggregate?type=mean")
check "aggregation still works" "$(echo "$R" | jq '.value')" "85"
check "run_ids present" "$(echo "$R" | jq '.run_ids | length')" "2"

# Metric history (Round 3 extension)
R=$(curl -s "$BASE/api/v1/experiments/reg_exp/metrics/acc/history")
check "metric history still works" "$(echo "$R" | jq '.count')" "2"

# Skip condition (Round 3 extension)
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"skip","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"skip_me","type":"transform","config":{"mode":"scale","factor":10,"skip_condition":{"var":"avg","op":"gt","threshold":20}},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "skip condition still works" "$(echo "$R" | jq -r '.steps[1].status')" "skipped"

# Version comparison (Round 2 extension)
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"cmp_model","framework":"tf","description":"compare","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/cmp_model/versions" -d '{"metrics":{"acc":80},"tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/cmp_model/versions" -d '{"metrics":{"acc":90},"tags":[]}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/cmp_model/versions/compare?versions=1,2")
check "version compare still works" "$(echo "$R" | jq -r '.metric_summary.acc.trend')" "improving"

# Templates (Round 2 extension)
curl -s -X POST "$BASE/api/v1/pipelines/templates" -d '{"name":"tpl","description":"test","pipeline":{"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":2}}]}}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/tpl/execute" -d '{"input":{"data":[1,2,3]}}')
check "templates still work" "$(echo "$R" | jq -c '.steps[0].output.data')" "[2,4,6]"

# Batch inference (Round 2 extension)
curl -s -X POST "$BASE/api/v1/serving/stats/reset" > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"stat_model","version_num":1}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [{"model_name":"stat_model","input":[2.0]}]
}')
check "batch still works" "$(echo "$R" | jq '.summary.succeeded')" "1"

# Model serving
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"stat_model","input":[5.0]}')
check "serving still works" "$(echo "$R" | jq '.predictions[0]')" "5"
check "serving version int" "$(echo "$R" | jq '.version')" "1"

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
