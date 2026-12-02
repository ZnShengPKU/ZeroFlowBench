#!/bin/bash
# ====================================================================
# Round 2 Tests — Platform Enhancement Phase 1
#
# Evolution testing: covers all Round 1 valid behavior + Round 2 changes
# Corrections: normalize zero-range -> 0.5, aggregation run_ids
# Extensions: version comparison (mean/trend/dup detection),
#   pipeline templates (PUT update, name validation, sort param, parameters),
#   batch inference (summary, stop_on_error strategy),
#   pipeline aggregate range,
#   pipeline variable context + output transforms,
#   tag-filtered experiment aggregation,
#   template parameters with substitution,
#   experiment run deletion
# ====================================================================

PASS=0
FAIL=0
TOTAL=0
BASE="http://localhost:8080"

mkdir -p /logs/verifier

# --- Cleanup ---
pkill -f 'gomlops' 2>/dev/null || true
sleep 0.5
rm -rf /app/data/registry/* /app/data/experiments/* /app/data/models/*

# --- Build and start ---
cd /app
go build -o gomlops . 2>&1 || { echo "BUILD FAILED"; echo "0.0" > /logs/verifier/reward.txt; exit 0; }
./gomlops &
SERVER_PID=$!

# Wait for server to be ready
for i in $(seq 1 30); do
  curl -s "$BASE/health" > /dev/null 2>&1 && break
  sleep 1
done

# --- per-case metadata + canonical CASE_RESULT logging (augment-only) ---
CASE_NUM=0
declare -A CASE_ORIGIN CASE_REQ CASE_TYPE CASE_INTENT CASE_EXPECTED
declare -A ORIGIN_TOTAL ORIGIN_SUCCESS REQ_TOTAL REQ_SUCCESS TYPE_TOTAL TYPE_SUCCESS FAILCAT

# Per-case metadata registry (keyed by the desc passed to the check* helpers).
# origin_step = round that first introduced the requirement (round-1 = baseline
# gomlops contracts re-tested cumulatively; round-2 = this round's additions).
reg() { CASE_ORIGIN["$1"]="$2"; CASE_REQ["$1"]="$3"; CASE_TYPE["$1"]="$4"; CASE_INTENT["$1"]="$5"; CASE_EXPECTED["$1"]="$6"; }
reg "health check" round-1 health integration "health check" "value matches expectation"
reg "register model" round-1 model-registry core "register model" "value matches expectation"
reg "duplicate model 409" round-1 model-registry error "duplicate model 409" "HTTP status 409"
reg "versions sorted descending" round-1 version-sort core "versions sorted descending" "value matches expectation"
reg "v1 promoted to production" round-1 stage-lifecycle core "v1 promoted to production" "value matches expectation"
reg "invalid transition dev->production" round-1 stage-lifecycle error "invalid transition dev->production" "HTTP status match"
reg "auto-demote v1 when v2 promoted to production" round-1 production-demotion integration "auto-demote v1 when v2 promoted to production" "value matches expectation"
reg "v2 now in production" round-1 production-demotion core "v2 now in production" "value matches expectation"
reg "list models framework filter" round-1 model-list-filter integration "list models framework filter" "value matches expectation"
reg "list models tag filter" round-1 model-list-filter integration "list models tag filter" "value matches expectation"
reg "pipeline scale" round-1 pipeline-engine core "pipeline scale" "value matches expectation"
reg "step status" round-1 step-metadata core "step status" "value matches expectation"
reg "step has duration_ms" round-1 step-metadata core "step has duration_ms" "value matches expectation"
reg "pipeline offset" round-1 pipeline-engine core "pipeline offset" "value matches expectation"
reg "normalize min-max" round-1 normalize-transform core "normalize min-max" "value matches expectation"
reg "normalize zero-range returns 0.5" round-2 normalize-zero-range boundary "normalize zero-range returns 0.5" "value matches expectation"
reg "normalize zero-range all 0.5" round-2 normalize-zero-range boundary "normalize zero-range all 0.5" "value matches expectation"
reg "filter gt" round-1 filter-step core "filter gt" "value matches expectation"
reg "filter lt" round-1 filter-step core "filter lt" "value matches expectation"
reg "filter eq" round-1 filter-step core "filter eq" "value matches expectation"
reg "filter ne" round-1 filter-step core "filter ne" "value matches expectation"
reg "pipeline dependency merge" round-1 dependency-merge integration "pipeline dependency merge" "value matches expectation"
reg "aggregate sum" round-1 pipeline-aggregate core "aggregate sum" "value matches expectation"
reg "aggregate range" round-2 aggregate-range core "aggregate range" "value matches expectation"
reg "aggregate range single element" round-2 aggregate-range boundary "aggregate range single element" "value matches expectation"
reg "validate passes" round-1 validate-step core "validate passes" "value matches expectation"
reg "export csv format" round-1 export-step core "export csv format" "value matches expectation"
reg "pipeline cycle detection" round-1 dag-validation error "pipeline cycle detection" "HTTP status match"
reg "variable: aggregate mean" round-2 pipeline-variables integration "variable: aggregate mean" "value matches expectation"
reg "variable: filter using variable threshold" round-2 pipeline-variables integration "variable: filter using variable threshold" "value matches expectation"
reg "variable+transform: filter gte then sort_desc" round-2 pipeline-variables integration "variable+transform: filter gte then sort_desc" "value matches expectation"
reg "variable: count" round-2 pipeline-variables integration "variable: count" "value matches expectation"
reg "variable: scale by count" round-2 pipeline-variables integration "variable: scale by count" "value matches expectation"
reg "output transform sort_asc" round-2 output-transforms core "output transform sort_asc" "value matches expectation"
reg "output transform sort_desc" round-2 output-transforms core "output transform sort_desc" "value matches expectation"
reg "output transform unique" round-2 output-transforms core "output transform unique" "value matches expectation"
reg "output transform reverse" round-2 output-transforms core "output transform reverse" "value matches expectation"
reg "output transform take" round-2 output-transforms core "output transform take" "value matches expectation"
reg "transform applied before dependent step" round-2 output-transforms integration "transform applied before dependent step" "value matches expectation"
reg "aggregate on transformed unique data" round-2 output-transforms integration "aggregate on transformed unique data" "value matches expectation"
reg "mean accuracy" round-1 experiment-aggregate core "mean accuracy" "value matches expectation"
reg "accuracy count" round-1 aggregate-count core "accuracy count" "value matches expectation"
reg "accuracy run_ids" round-2 aggregate-run-ids core "accuracy run_ids" "value matches expectation"
reg "f1 mean skips missing" round-1 aggregate-skip core "f1 mean skips missing" "value matches expectation"
reg "f1 count" round-1 aggregate-count core "f1 count" "value matches expectation"
reg "f1 run_ids" round-2 aggregate-run-ids core "f1 run_ids" "value matches expectation"
reg "weighted mean" round-1 weighted-mean core "weighted mean" "value matches expectation"
reg "tag filter env:prod accuracy mean" round-2 tag-filtered-aggregation integration "tag filter env:prod accuracy mean" "value matches expectation"
reg "tag filter env:prod count" round-2 tag-filtered-aggregation integration "tag filter env:prod count" "value matches expectation"
reg "tag filter env:prod run_ids" round-2 tag-filtered-aggregation integration "tag filter env:prod run_ids" "value matches expectation"
reg "tag filter env:dev accuracy mean" round-2 tag-filtered-aggregation integration "tag filter env:dev accuracy mean" "value matches expectation"
reg "tag filter env:dev count" round-2 tag-filtered-aggregation integration "tag filter env:dev count" "value matches expectation"
reg "tag filter env:dev run_ids" round-2 tag-filtered-aggregation integration "tag filter env:dev run_ids" "value matches expectation"
reg "tag filter env:prod f1 mean" round-2 tag-filtered-aggregation integration "tag filter env:prod f1 mean" "value matches expectation"
reg "tag filter env:prod f1 count" round-2 tag-filtered-aggregation integration "tag filter env:prod f1 count" "value matches expectation"
reg "tag filter no match 400" round-2 tag-filtered-aggregation error "tag filter no match 400" "HTTP status 400"
reg "tag filter error message" round-2 tag-filtered-aggregation error "tag filter error message" "output contains expected substring"
reg "pre-delete mean" round-2 experiment-run-delete integration "pre-delete mean" "value matches expectation"
reg "pre-delete count" round-2 experiment-run-delete integration "pre-delete count" "value matches expectation"
reg "delete run 200" round-2 experiment-run-delete core "delete run 200" "HTTP status 200"
reg "post-delete count decreased" round-2 experiment-run-delete integration "post-delete count decreased" "value matches expectation"
reg "post-delete run_ids excludes deleted" round-2 experiment-run-delete integration "post-delete run_ids excludes deleted" "value matches expectation"
reg "post-delete-two mean changed" round-2 experiment-run-delete integration "post-delete-two mean changed" "value matches expectation"
reg "post-delete-two count" round-2 experiment-run-delete integration "post-delete-two count" "value matches expectation"
reg "delete nonexistent run 404" round-2 experiment-run-delete error "delete nonexistent run 404" "HTTP status 404"
reg "delete run from nonexistent experiment 404" round-2 experiment-run-delete error "delete run from nonexistent experiment 404" "HTTP status 404"
reg "median" round-1 experiment-aggregate core "median" "value matches expectation"
reg "p95" round-1 percentile core "p95" "value matches expectation"
reg "p99" round-1 percentile core "p99" "value matches expectation"
reg "list experiments" round-1 experiment-tracker core "list experiments" "value matches expectation"
reg "load by stage and infer" round-1 model-serving core "load by stage and infer" "value matches expectation"
reg "inference version from stage load" round-1 inference-response core "inference version from stage load" "value matches expectation"
reg "linear inference" round-1 linear-inference core "linear inference" "value matches expectation"
reg "inference version is integer" round-1 inference-response core "inference version is integer" "value matches expectation"
reg "inference has latency_ms" round-1 inference-response core "inference has latency_ms" "value matches expectation"
reg "infer after unload fails" round-1 serving-unload error "infer after unload fails" "output contains expected substring"
reg "polynomial x=3" round-1 polynomial-inference core "polynomial x=3" "value matches expectation"
reg "polynomial x=0" round-1 polynomial-inference boundary "polynomial x=0" "value matches expectation"
reg "compare sorted ascending first" round-2 version-comparison core "compare sorted ascending first" "value matches expectation"
reg "compare sorted ascending last" round-2 version-comparison core "compare sorted ascending last" "value matches expectation"
reg "compare model name" round-2 version-comparison core "compare model name" "value matches expectation"
reg "accuracy improvement" round-2 version-comparison core "accuracy improvement" "value matches expectation"
reg "accuracy min" round-2 version-comparison core "accuracy min" "value matches expectation"
reg "accuracy max" round-2 version-comparison core "accuracy max" "value matches expectation"
reg "accuracy mean" round-2 version-comparison core "accuracy mean" "value matches expectation"
reg "accuracy trend improving" round-2 version-comparison core "accuracy trend improving" "value matches expectation"
reg "loss improvement" round-2 version-comparison core "loss improvement" "value matches expectation"
reg "loss first" round-2 version-comparison core "loss first" "value matches expectation"
reg "loss last" round-2 version-comparison core "loss last" "value matches expectation"
reg "loss mean" round-2 version-comparison core "loss mean" "value matches expectation"
reg "loss trend degrading" round-2 version-comparison core "loss trend degrading" "value matches expectation"
reg "compare returns requested count" round-2 version-comparison core "compare returns requested count" "value matches expectation"
reg "sparse accuracy improvement" round-2 version-comparison boundary "sparse accuracy improvement" "value matches expectation"
reg "sparse accuracy mean" round-2 version-comparison boundary "sparse accuracy mean" "value matches expectation"
reg "sparse accuracy trend" round-2 version-comparison boundary "sparse accuracy trend" "value matches expectation"
reg "single-version metric improvement" round-2 version-comparison boundary "single-version metric improvement" "value matches expectation"
reg "single-version metric mean" round-2 version-comparison boundary "single-version metric mean" "value matches expectation"
reg "single-version metric trend stable" round-2 version-comparison boundary "single-version metric trend stable" "value matches expectation"
reg "sparse loss first" round-2 version-comparison boundary "sparse loss first" "value matches expectation"
reg "sparse loss last" round-2 version-comparison boundary "sparse loss last" "value matches expectation"
reg "sparse loss mean" round-2 version-comparison boundary "sparse loss mean" "value matches expectation"
reg "compare 404 for nonexistent model" round-2 version-comparison error "compare 404 for nonexistent model" "HTTP status 404"
reg "compare 400 for nonexistent version" round-2 version-comparison error "compare 400 for nonexistent version" "HTTP status 400"
reg "compare 400 for single version" round-2 version-comparison error "compare 400 for single version" "HTTP status 400"
reg "compare 400 for duplicate versions" round-2 version-comparison error "compare 400 for duplicate versions" "HTTP status 400"
reg "create template 201" round-2 pipeline-templates core "create template 201" "HTTP status 201"
reg "template name validation spaces/special chars" round-2 pipeline-templates error "template name validation spaces/special chars" "HTTP status match"
reg "template name validation empty" round-2 pipeline-templates error "template name validation empty" "HTTP status match"
reg "template name validation dots" round-2 pipeline-templates error "template name validation dots" "HTTP status match"
reg "duplicate template 409" round-2 pipeline-templates error "duplicate template 409" "HTTP status 409"
reg "create second template" round-2 pipeline-templates core "create second template" "HTTP status match"
reg "list templates count" round-2 pipeline-templates integration "list templates count" "value matches expectation"
reg "list default sort: alpha-first comes first" round-2 pipeline-templates integration "list default sort: alpha-first comes first" "value matches expectation"
reg "list default sort: scale2x comes second" round-2 pipeline-templates integration "list default sort: scale2x comes second" "value matches expectation"
reg "list sort by created_at: scale2x first" round-2 pipeline-templates integration "list sort by created_at: scale2x first" "value matches expectation"
reg "list sort by created_at: alpha-first second" round-2 pipeline-templates integration "list sort by created_at: alpha-first second" "value matches expectation"
reg "get template name" round-2 pipeline-templates core "get template name" "value matches expectation"
reg "get template description" round-2 pipeline-templates core "get template description" "value matches expectation"
reg "template has created_at" round-2 pipeline-templates core "template has created_at" "value matches expectation"
reg "template updated_at is null before update" round-2 pipeline-templates core "template updated_at is null before update" "value matches expectation"
reg "non-parameterized template has null parameters" round-2 template-parameters core "non-parameterized template has null parameters" "value matches expectation"
reg "update template description" round-2 pipeline-templates integration "update template description" "value matches expectation"
reg "update sets updated_at" round-2 pipeline-templates integration "update sets updated_at" "value matches expectation"
reg "get after update shows new description" round-2 pipeline-templates integration "get after update shows new description" "value matches expectation"
reg "get after update has updated_at" round-2 pipeline-templates integration "get after update has updated_at" "value matches expectation"
reg "execute updated template (scale by 3)" round-2 pipeline-templates integration "execute updated template (scale by 3)" "value matches expectation"
reg "update nonexistent template 404" round-2 pipeline-templates error "update nonexistent template 404" "HTTP status 404"
reg "create parameterized template 201" round-2 template-parameters core "create parameterized template 201" "HTTP status 201"
reg "parameterized template has 2 parameters" round-2 template-parameters core "parameterized template has 2 parameters" "value matches expectation"
reg "parameter 1 name" round-2 template-parameters core "parameter 1 name" "value matches expectation"
reg "parameter 1 type" round-2 template-parameters core "parameter 1 type" "value matches expectation"
reg "parameter 1 default" round-2 template-parameters core "parameter 1 default" "value matches expectation"
reg "parameter 2 name" round-2 template-parameters core "parameter 2 name" "value matches expectation"
reg "execute with params: scale by 5" round-2 template-parameters integration "execute with params: scale by 5" "value matches expectation"
reg "execute with default param: scale by 2" round-2 template-parameters integration "execute with default param: scale by 2" "value matches expectation"
reg "missing required param 400" round-2 template-parameters error "missing required param 400" "HTTP status 400"
reg "missing required param message" round-2 template-parameters error "missing required param message" "output contains expected substring"
reg "unknown param 400" round-2 template-parameters error "unknown param 400" "HTTP status 400"
reg "unknown param message" round-2 template-parameters error "unknown param message" "output contains expected substring"
reg "delete template" round-2 pipeline-templates core "delete template" "HTTP status match"
reg "get deleted template 404" round-2 pipeline-templates error "get deleted template 404" "HTTP status 404"
reg "execute nonexistent template 404" round-2 pipeline-templates error "execute nonexistent template 404" "HTTP status 404"
reg "delete nonexistent template 404" round-2 pipeline-templates error "delete nonexistent template 404" "HTTP status 404"
reg "batch success prediction" round-2 batch-inference core "batch success prediction" "value matches expectation"
reg "batch success version" round-2 batch-inference core "batch success version" "value matches expectation"
reg "batch success model_name" round-2 batch-inference core "batch success model_name" "value matches expectation"
reg "batch error for unloaded" round-2 batch-inference error "batch error for unloaded" "output contains expected substring"
reg "batch has total_latency_ms" round-2 batch-inference core "batch has total_latency_ms" "value matches expectation"
reg "batch summary total" round-2 batch-inference core "batch summary total" "value matches expectation"
reg "batch summary succeeded" round-2 batch-inference core "batch summary succeeded" "value matches expectation"
reg "batch summary failed" round-2 batch-inference core "batch summary failed" "value matches expectation"
reg "stop_on_error first succeeds" round-2 batch-inference integration "stop_on_error first succeeds" "value matches expectation"
reg "stop_on_error second fails" round-2 batch-inference integration "stop_on_error second fails" "output contains expected substring"
reg "stop_on_error third skipped" round-2 batch-inference integration "stop_on_error third skipped" "value matches expectation"
reg "skipped has model_name" round-2 batch-inference core "skipped has model_name" "value matches expectation"
reg "stop_on_error summary total" round-2 batch-inference integration "stop_on_error summary total" "value matches expectation"
reg "stop_on_error summary succeeded" round-2 batch-inference integration "stop_on_error summary succeeded" "value matches expectation"
reg "stop_on_error summary failed" round-2 batch-inference integration "stop_on_error summary failed" "value matches expectation"
reg "stop_on_error summary skipped" round-2 batch-inference integration "stop_on_error summary skipped" "value matches expectation"
reg "stop_on_error first fails" round-2 batch-inference integration "stop_on_error first fails" "output contains expected substring"
reg "stop_on_error skip after first failure" round-2 batch-inference integration "stop_on_error skip after first failure" "value matches expectation"
reg "stop_on_error skip third too" round-2 batch-inference integration "stop_on_error skip third too" "value matches expectation"
reg "stop_on_error all-fail succeeded=0" round-2 batch-inference integration "stop_on_error all-fail succeeded=0" "value matches expectation"
reg "stop_on_error all-fail failed=1" round-2 batch-inference integration "stop_on_error all-fail failed=1" "value matches expectation"
reg "stop_on_error all-fail skipped=2" round-2 batch-inference integration "stop_on_error all-fail skipped=2" "value matches expectation"
reg "stop_on_error all-success succeeded=2" round-2 batch-inference integration "stop_on_error all-success succeeded=2" "value matches expectation"
reg "stop_on_error all-success failed=0" round-2 batch-inference integration "stop_on_error all-success failed=0" "value matches expectation"
reg "stop_on_error all-success skipped=0" round-2 batch-inference integration "stop_on_error all-success skipped=0" "value matches expectation"
reg "empty batch 400" round-2 batch-inference error "empty batch 400" "HTTP status 400"
reg "delete cascades to serving" round-1 model-delete integration "delete cascades to serving" "output contains expected substring"
reg "delete nonexistent 404" round-1 model-delete error "delete nonexistent 404" "HTTP status 404"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Emit one canonical CASE_RESULT line plus per-origin/requirement/type tallies.
# __ok=1 -> success, __ok=0 -> fail; mirrors the helper's pass/fail decision.
_emit_case() {
  local name="$1" __ok="$2" detail="$3"
  CASE_NUM=$((CASE_NUM + 1))
  local cid; cid=$(printf 'c%03d' "$CASE_NUM")
  local origin="${CASE_ORIGIN[$name]:-round-2}"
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
  TOTAL=$((TOTAL + 1))
  local __ok
  if [ "$1" = "$2" ]; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$3" "$__ok" "$1"
}

check_contains() {
  TOTAL=$((TOTAL + 1))
  local __ok
  if echo "$1" | grep -q "$2"; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$3" "$__ok" "$1"
}

check_status() {
  TOTAL=$((TOTAL + 1))
  local __ok
  if [ "$1" = "$2" ]; then
    PASS=$((PASS + 1))
    __ok=1
  else
    FAIL=$((FAIL + 1))
    __ok=0
  fi
  _emit_case "$3" "$__ok" "$1"
}

# ====================================================================
# Section 1: Health Check
# ====================================================================
RESP=$(curl -s "$BASE/health")
check "$(echo "$RESP" | jq -r '.status')" "ok" "health check"

# ====================================================================
# Section 2: Model Registry (evolution)
# ====================================================================
RESP=$(curl -s -X POST "$BASE/api/v1/models" -d '{"name":"testmodel","framework":"pytorch","description":"test model","tags":["ml","prod"]}')
check "$(echo "$RESP" | jq -r '.name')" "testmodel" "register model"

# Duplicate model → 409
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models" -d '{"name":"testmodel","framework":"tf","description":"dup"}')
check_status "$STATUS" "409" "duplicate model 409"

# Create versions with metrics and model configs
curl -s -X POST "$BASE/api/v1/models/testmodel/versions" \
  -d '{"metrics":{"accuracy":80,"loss":50},"tags":["v1"],"model_config":{"model_type":"linear","weights":[1.0,2.0],"bias":0.5}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/testmodel/versions" \
  -d '{"metrics":{"accuracy":85,"loss":40},"tags":["v2"],"model_config":{"model_type":"linear","weights":[1.5,2.5],"bias":0.3}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/testmodel/versions" \
  -d '{"metrics":{"accuracy":90,"loss":30},"tags":["v3"],"model_config":{"model_type":"polynomial","coefficients":[5.0,-3.0,1.0]}}' > /dev/null

# Get model - versions sorted descending (latest first)
RESP=$(curl -s "$BASE/api/v1/models/testmodel")
check "$(echo "$RESP" | jq '.versions[0].number')" "3" "versions sorted descending"

# Promote v1 through stages
curl -s -X PUT "$BASE/api/v1/models/testmodel/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/testmodel/versions/1/promote" -d '{"stage":"production"}' > /dev/null
RESP=$(curl -s "$BASE/api/v1/models/testmodel/versions/1")
check "$(echo "$RESP" | jq -r '.stage')" "production" "v1 promoted to production"

# Invalid stage transition: dev → production directly
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X PUT "$BASE/api/v1/models/testmodel/versions/3/promote" -d '{"stage":"production"}')
check_status "$STATUS" "400" "invalid transition dev->production"

# Promote v2 to staging then production → auto-demotes v1 to archived
curl -s -X PUT "$BASE/api/v1/models/testmodel/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/testmodel/versions/2/promote" -d '{"stage":"production"}' > /dev/null
RESP=$(curl -s "$BASE/api/v1/models/testmodel/versions/1")
check "$(echo "$RESP" | jq -r '.stage')" "archived" "auto-demote v1 when v2 promoted to production"
RESP=$(curl -s "$BASE/api/v1/models/testmodel/versions/2")
check "$(echo "$RESP" | jq -r '.stage')" "production" "v2 now in production"

# List models with framework filter
RESP=$(curl -s "$BASE/api/v1/models?framework=pytorch")
check "$(echo "$RESP" | jq 'length')" "1" "list models framework filter"

# List models with tag filter
RESP=$(curl -s "$BASE/api/v1/models?tag=ml")
check "$(echo "$RESP" | jq 'length')" "1" "list models tag filter"

# ====================================================================
# Section 3: Pipeline Engine (evolution + correction + new aggregation
#   + variable context + output transforms)
# ====================================================================

# Scale transform
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"scale","factor":2.0}}]},
  "input":{"data":[1,2,3]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "2,4,6" "pipeline scale"
check "$(echo "$RESP" | jq -r '.steps[0].status')" "success" "step status"
check "$(echo "$RESP" | jq '.steps[0] | has("duration_ms")')" "true" "step has duration_ms"

# Offset transform
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"offset","offset":10}}]},
  "input":{"data":[1,2,3]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "11,12,13" "pipeline offset"

# Normalize standard (non-zero range)
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input":{"data":[0,5,10]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "0,0.5,1" "normalize min-max"

# CORRECTION: Normalize zero-range returns 0.5
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input":{"data":[5,5,5]}
}')
check "$(echo "$RESP" | jq '.steps[0].output.data[0]')" "0.5" "normalize zero-range returns 0.5"
check "$(echo "$RESP" | jq '.steps[0].output.data[2]')" "0.5" "normalize zero-range all 0.5"

# Filter gt
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"filter","config":{"mode":"gt","threshold":3}}]},
  "input":{"data":[1,2,3,4,5]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "4,5" "filter gt"

# Filter lt
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"filter","config":{"mode":"lt","threshold":3}}]},
  "input":{"data":[1,2,3,4,5]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "1,2" "filter lt"

# Filter eq
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"filter","config":{"mode":"eq","threshold":3}}]},
  "input":{"data":[1,2,3,4,5]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "3" "filter eq"

# Filter ne
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"filter","config":{"mode":"ne","threshold":3}}]},
  "input":{"data":[1,2,3,4,5]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "1,2,4,5" "filter ne"

# Pipeline dependency merge (s1,s2 no deps → executed first; s3 depends on both → last)
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":10}},
    {"name":"s2","type":"transform","config":{"mode":"scale","factor":100}},
    {"name":"s3","type":"aggregate","config":{"operation":"sum"},"dependencies":["s1","s2"]}
  ]},
  "input":{"data":[1,2]}
}')
# s1: [10,20], s2: [100,200], merged to s3: [10,20,100,200], sum=330
check "$(echo "$RESP" | jq '.steps[2].output.result')" "330" "pipeline dependency merge"

# Aggregate sum
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"aggregate","config":{"operation":"sum"}}]},
  "input":{"data":[10,20,30]}
}')
check "$(echo "$RESP" | jq '.steps[0].output.result')" "60" "aggregate sum"

# NEW: Aggregate range = max - min
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"aggregate","config":{"operation":"range"}}]},
  "input":{"data":[10,50,20,40]}
}')
check "$(echo "$RESP" | jq '.steps[0].output.result')" "40" "aggregate range"

# Aggregate range with single element -> 0
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"aggregate","config":{"operation":"range"}}]},
  "input":{"data":[42]}
}')
check "$(echo "$RESP" | jq '.steps[0].output.result')" "0" "aggregate range single element"

# Validate
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"validate","config":{"min_value":0,"max_value":100}}]},
  "input":{"data":[10,50,90]}
}')
check "$(echo "$RESP" | jq '.steps[0].output.valid')" "true" "validate passes"

# Export csv
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"export","config":{"format":"csv"}}]},
  "input":{"data":[1,2,3]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.format')" "csv" "export csv format"

# Cycle detection
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[
    {"name":"a","type":"transform","config":{"mode":"identity"},"dependencies":["b"]},
    {"name":"b","type":"transform","config":{"mode":"identity"},"dependencies":["a"]}
  ]},
  "input":{"data":[1]}
}')
check_status "$STATUS" "400" "pipeline cycle detection"

# --- Pipeline Variable Context ---

# Variable: aggregate mean, then filter using the mean as threshold via dependency chain
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"var_test","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"filt","type":"filter","config":{"mode":"gt","threshold":"${avg}"},"dependencies":["calc"]}
  ]},
  "input":{"data":[10,20,30,40,50]}
}')
# calc: mean([10,20,30,40,50]) = 30, sets avg=30
# filt: depends on calc, gets data [10,20,30,40,50] from calc passthrough, threshold=${avg}=30
# filter gt 30: [40,50]
check "$(echo "$RESP" | jq '.steps[0].output.result')" "30" "variable: aggregate mean"
check "$(echo "$RESP" | jq -r '.steps[1].output.data | map(tostring) | join(",")')" "40,50" "variable: filter using variable threshold"

# Variable with sort_desc transform: aggregate mean, then filter gte using var, sort result descending
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"var_sort","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"above","type":"filter","config":{"mode":"gte","threshold":"${avg}"},"dependencies":["calc"],"output_transform":"sort_desc"}
  ]},
  "input":{"data":[10,20,30,40,50]}
}')
# calc: mean = 30. above: gte 30 → [30,40,50], sort_desc → [50,40,30]
check "$(echo "$RESP" | jq -r '.steps[1].output.data | map(tostring) | join(",")')" "50,40,30" "variable+transform: filter gte then sort_desc"

# Variable with scale: aggregate count, then scale by count
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"var_scale","steps":[
    {"name":"cnt","type":"aggregate","config":{"operation":"count"},"set_vars":{"n":"result"}},
    {"name":"scaled","type":"transform","config":{"mode":"scale","factor":"${n}"},"dependencies":["cnt"]}
  ]},
  "input":{"data":[2,4,6]}
}')
# cnt: count=3, sets n=3. scaled: depends on cnt, gets data [2,4,6] from cnt passthrough, factor=${n}=3
# scale by 3: [6,12,18]
check "$(echo "$RESP" | jq '.steps[0].output.result')" "3" "variable: count"
check "$(echo "$RESP" | jq -r '.steps[1].output.data | map(tostring) | join(",")')" "6,12,18" "variable: scale by count"

# --- Pipeline Output Transforms ---

# sort_asc
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"identity"},"output_transform":"sort_asc"}]},
  "input":{"data":[30,10,50,20,40]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "10,20,30,40,50" "output transform sort_asc"

# sort_desc
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"identity"},"output_transform":"sort_desc"}]},
  "input":{"data":[30,10,50,20,40]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "50,40,30,20,10" "output transform sort_desc"

# unique (preserve first occurrence order)
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"identity"},"output_transform":"unique"}]},
  "input":{"data":[10,20,10,30,20,40]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "10,20,30,40" "output transform unique"

# reverse
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"identity"},"output_transform":"reverse"}]},
  "input":{"data":[1,2,3,4,5]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "5,4,3,2,1" "output transform reverse"

# take (first 3 elements)
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[{"name":"s1","type":"transform","config":{"mode":"identity","take_count":3},"output_transform":"take"}]},
  "input":{"data":[10,20,30,40,50]}
}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "10,20,30" "output transform take"

# Transform + set_vars interaction: unique first, then extract count from transformed output
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline":{"name":"t","steps":[
    {"name":"prep","type":"transform","config":{"mode":"identity"},"output_transform":"unique"},
    {"name":"stats","type":"aggregate","config":{"operation":"count"},"dependencies":["prep"]}
  ]},
  "input":{"data":[10,10,20,20,30]}
}')
# prep: identity → [10,10,20,20,30], unique → [10,20,30]
# stats: depends on prep, gets data [10,20,30], count = 3
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "10,20,30" "transform applied before dependent step"
check "$(echo "$RESP" | jq '.steps[1].output.result')" "3" "aggregate on transformed unique data"

# ====================================================================
# Section 4: Experiment Tracker (evolution + correction + tag filter + run delete)
# ====================================================================

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp1"}' > /dev/null

# Log runs with different metrics and tags
R1=$(curl -s -X POST "$BASE/api/v1/experiments/exp1/runs" \
  -d '{"parameters":{"lr":0.01,"weight":2},"metrics":{"accuracy":80,"f1":75},"tags":{"env":"dev"}}')
RUN1_ID=$(echo "$R1" | jq -r '.id')

R2=$(curl -s -X POST "$BASE/api/v1/experiments/exp1/runs" \
  -d '{"parameters":{"lr":0.02,"weight":3},"metrics":{"accuracy":85},"tags":{"env":"prod"}}')
RUN2_ID=$(echo "$R2" | jq -r '.id')

R3=$(curl -s -X POST "$BASE/api/v1/experiments/exp1/runs" \
  -d '{"parameters":{"lr":0.03,"weight":5},"metrics":{"accuracy":90,"f1":88},"tags":{"env":"prod"}}')
RUN3_ID=$(echo "$R3" | jq -r '.id')

# Mean accuracy: (80+85+90)/3 = 85
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=mean")
check "$(echo "$RESP" | jq '.value')" "85" "mean accuracy"
check "$(echo "$RESP" | jq '.count')" "3" "accuracy count"

# CORRECTION: run_ids in aggregation
RUN_IDS=$(echo "$RESP" | jq -r '.run_ids | join(",")')
check "$RUN_IDS" "$RUN1_ID,$RUN2_ID,$RUN3_ID" "accuracy run_ids"

# F1 mean: only runs 1,3 have f1 -> (75+88)/2 = 81.5
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/f1/aggregate?type=mean")
check "$(echo "$RESP" | jq '.value')" "81.5" "f1 mean skips missing"
check "$(echo "$RESP" | jq '.count')" "2" "f1 count"
F1_RUN_IDS=$(echo "$RESP" | jq -r '.run_ids | join(",")')
check "$F1_RUN_IDS" "$RUN1_ID,$RUN3_ID" "f1 run_ids"

# Weighted mean: (80*2+85*3+90*5)/(2+3+5) = 865/10 = 86.5
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=weighted_mean&weight_param=weight")
check "$(echo "$RESP" | jq '.value')" "86.5" "weighted mean"

# --- Tag-Filtered Aggregation ---

# Filter by env:prod → only runs 2,3 → accuracy mean = (85+90)/2 = 87.5
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=mean&tag_filter=env:prod")
check "$(echo "$RESP" | jq '.value')" "87.5" "tag filter env:prod accuracy mean"
check "$(echo "$RESP" | jq '.count')" "2" "tag filter env:prod count"
TF_IDS=$(echo "$RESP" | jq -r '.run_ids | join(",")')
check "$TF_IDS" "$RUN2_ID,$RUN3_ID" "tag filter env:prod run_ids"

# Filter by env:dev → only run 1 → accuracy mean = 80
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=mean&tag_filter=env:dev")
check "$(echo "$RESP" | jq '.value')" "80" "tag filter env:dev accuracy mean"
check "$(echo "$RESP" | jq '.count')" "1" "tag filter env:dev count"
TF_IDS=$(echo "$RESP" | jq -r '.run_ids | join(",")')
check "$TF_IDS" "$RUN1_ID" "tag filter env:dev run_ids"

# Filter by env:prod for f1 → only run 3 (has both env:prod and f1) → f1 = 88
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/f1/aggregate?type=mean&tag_filter=env:prod")
check "$(echo "$RESP" | jq '.value')" "88" "tag filter env:prod f1 mean"
check "$(echo "$RESP" | jq '.count')" "1" "tag filter env:prod f1 count"

# Filter by nonexistent tag → 400 "no runs match"
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=mean&tag_filter=env:staging")
check_status "$STATUS" "400" "tag filter no match 400"
RESP=$(curl -s "$BASE/api/v1/experiments/exp1/metrics/accuracy/aggregate?type=mean&tag_filter=env:staging")
check_contains "$(echo "$RESP" | jq -r '.error')" "no runs match" "tag filter error message"

# --- Experiment Run Deletion ---

# Create a separate experiment for deletion tests
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp_del"}' > /dev/null
RD1=$(curl -s -X POST "$BASE/api/v1/experiments/exp_del/runs" \
  -d '{"parameters":{},"metrics":{"score":100},"tags":{}}')
RD1_ID=$(echo "$RD1" | jq -r '.id')
RD2=$(curl -s -X POST "$BASE/api/v1/experiments/exp_del/runs" \
  -d '{"parameters":{},"metrics":{"score":200},"tags":{}}')
RD2_ID=$(echo "$RD2" | jq -r '.id')
RD3=$(curl -s -X POST "$BASE/api/v1/experiments/exp_del/runs" \
  -d '{"parameters":{},"metrics":{"score":300},"tags":{}}')
RD3_ID=$(echo "$RD3" | jq -r '.id')

# Before deletion: mean = (100+200+300)/3 = 200, count=3
RESP=$(curl -s "$BASE/api/v1/experiments/exp_del/metrics/score/aggregate?type=mean")
check "$(echo "$RESP" | jq '.value')" "200" "pre-delete mean"
check "$(echo "$RESP" | jq '.count')" "3" "pre-delete count"

# Delete run 2 (score=200)
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/experiments/exp_del/runs/$RD2_ID")
check_status "$STATUS" "200" "delete run 200"

# After deletion: mean = (100+300)/2 = 200 (same mean), count=2, run_ids changed
RESP=$(curl -s "$BASE/api/v1/experiments/exp_del/metrics/score/aggregate?type=mean")
check "$(echo "$RESP" | jq '.count')" "2" "post-delete count decreased"
DEL_IDS=$(echo "$RESP" | jq -r '.run_ids | join(",")')
check "$DEL_IDS" "$RD1_ID,$RD3_ID" "post-delete run_ids excludes deleted"

# Delete run 1 (score=100) → now only run 3 (300)
curl -s -X DELETE "$BASE/api/v1/experiments/exp_del/runs/$RD1_ID" > /dev/null
RESP=$(curl -s "$BASE/api/v1/experiments/exp_del/metrics/score/aggregate?type=mean")
check "$(echo "$RESP" | jq '.value')" "300" "post-delete-two mean changed"
check "$(echo "$RESP" | jq '.count')" "1" "post-delete-two count"

# Delete nonexistent run → 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/experiments/exp_del/runs/nonexistent_run")
check_status "$STATUS" "404" "delete nonexistent run 404"

# Delete from nonexistent experiment → 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/experiments/no_such_exp/runs/run_1")
check_status "$STATUS" "404" "delete run from nonexistent experiment 404"

# --- Percentile tests ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp_pct"}' > /dev/null
for v in 10 20 30 40 50; do
  curl -s -X POST "$BASE/api/v1/experiments/exp_pct/runs" \
    -d "{\"parameters\":{},\"metrics\":{\"val\":$v},\"tags\":{}}" > /dev/null
done

# Median of [10,20,30,40,50] = 30
RESP=$(curl -s "$BASE/api/v1/experiments/exp_pct/metrics/val/aggregate?type=median")
check "$(echo "$RESP" | jq '.value')" "30" "median"

# P95: rank=0.95*4=3.8, interp 40*0.2+50*0.8=48
RESP=$(curl -s "$BASE/api/v1/experiments/exp_pct/metrics/val/aggregate?type=p95")
check "$(echo "$RESP" | jq '.value')" "48" "p95"

# P99: rank=0.99*4=3.96, interp 40*0.04+50*0.96=49.6
RESP=$(curl -s "$BASE/api/v1/experiments/exp_pct/metrics/val/aggregate?type=p99")
check "$(echo "$RESP" | jq '.value')" "49.6" "p99"

# List experiments
RESP=$(curl -s "$BASE/api/v1/experiments")
check "$(echo "$RESP" | jq 'length')" "3" "list experiments"

# ====================================================================
# Section 5: Model Serving (evolution)
# ====================================================================

# Load by stage (v2 is in production)
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"testmodel","stage":"production"}' > /dev/null
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"testmodel","input":[1.0,2.0]}')
# v2 linear: weights=[1.5,2.5], bias=0.3 => 1*1.5+2*2.5+0.3 = 1.5+5+0.3 = 6.8
check "$(echo "$RESP" | jq '.predictions[0]')" "6.8" "load by stage and infer"
check "$(echo "$RESP" | jq '.version')" "2" "inference version from stage load"

# Load v1 (linear: weights=[1,2], bias=0.5)
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"testmodel","version_num":1}' > /dev/null

# Linear inference: 1*1+2*2+0.5 = 5.5
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"testmodel","input":[1.0,2.0]}')
check "$(echo "$RESP" | jq '.predictions[0]')" "5.5" "linear inference"
check "$(echo "$RESP" | jq '.version')" "1" "inference version is integer"
check "$(echo "$RESP" | jq 'has("latency_ms")')" "true" "inference has latency_ms"

# Unload and verify inference fails
curl -s -X DELETE "$BASE/api/v1/serving/models/testmodel" > /dev/null
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"testmodel","input":[1.0]}')
check_contains "$RESP" "not loaded" "infer after unload fails"

# Load v3 (polynomial: coefficients=[5,-3,1])
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"testmodel","version_num":3}' > /dev/null

# Polynomial x=3: 5*1+(-3)*3+1*9 = 5-9+9 = 5
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"testmodel","input":[3.0]}')
check "$(echo "$RESP" | jq '.predictions[0]')" "5" "polynomial x=3"

# Polynomial x=0: 5*1+(-3)*0+1*0 = 5
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"testmodel","input":[0.0]}')
check "$(echo "$RESP" | jq '.predictions[0]')" "5" "polynomial x=0"

# ====================================================================
# Section 6: Model Version Comparison (NEW — with mean, trend, dup detection)
# ====================================================================

# Create v4 with sparse metrics (has accuracy but not loss, adds f1_score)
curl -s -X POST "$BASE/api/v1/models/testmodel/versions" \
  -d '{"metrics":{"accuracy":100,"f1_score":90},"tags":["v4"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null

# Compare versions 1,2,3
RESP=$(curl -s "$BASE/api/v1/models/testmodel/versions/compare?versions=1,2,3")
check "$(echo "$RESP" | jq '.versions[0].number')" "1" "compare sorted ascending first"
check "$(echo "$RESP" | jq '.versions[2].number')" "3" "compare sorted ascending last"
check "$(echo "$RESP" | jq -r '.model')" "testmodel" "compare model name"

# Metric summary for accuracy: min=80, max=90, first=80(v1), last=90(v3), improvement=10, mean=85, trend=improving
check "$(echo "$RESP" | jq '.metric_summary.accuracy.improvement')" "10" "accuracy improvement"
check "$(echo "$RESP" | jq '.metric_summary.accuracy.min')" "80" "accuracy min"
check "$(echo "$RESP" | jq '.metric_summary.accuracy.max')" "90" "accuracy max"
check "$(echo "$RESP" | jq '.metric_summary.accuracy.mean')" "85" "accuracy mean"
check "$(echo "$RESP" | jq -r '.metric_summary.accuracy.trend')" "improving" "accuracy trend improving"

# Metric summary for loss: min=30, max=50, first=50(v1), last=30(v3), improvement=-20, mean=40, trend=degrading
check "$(echo "$RESP" | jq '.metric_summary.loss.improvement')" "-20" "loss improvement"
check "$(echo "$RESP" | jq '.metric_summary.loss.first')" "50" "loss first"
check "$(echo "$RESP" | jq '.metric_summary.loss.last')" "30" "loss last"
check "$(echo "$RESP" | jq '.metric_summary.loss.mean')" "40" "loss mean"
check "$(echo "$RESP" | jq -r '.metric_summary.loss.trend')" "degrading" "loss trend degrading"

# Compare with sparse metrics: versions 1,3,4
RESP=$(curl -s "$BASE/api/v1/models/testmodel/versions/compare?versions=1,3,4")
check "$(echo "$RESP" | jq '.versions | length')" "3" "compare returns requested count"
# accuracy: v1=80, v3=90, v4=100 -> first=80, last=100, improvement=20, mean=90
check "$(echo "$RESP" | jq '.metric_summary.accuracy.improvement')" "20" "sparse accuracy improvement"
check "$(echo "$RESP" | jq '.metric_summary.accuracy.mean')" "90" "sparse accuracy mean"
check "$(echo "$RESP" | jq -r '.metric_summary.accuracy.trend')" "improving" "sparse accuracy trend"
# f1_score: only v4=90 -> first=90, last=90, improvement=0, mean=90, trend=stable
check "$(echo "$RESP" | jq '.metric_summary.f1_score.improvement')" "0" "single-version metric improvement"
check "$(echo "$RESP" | jq '.metric_summary.f1_score.mean')" "90" "single-version metric mean"
check "$(echo "$RESP" | jq -r '.metric_summary.f1_score.trend')" "stable" "single-version metric trend stable"
# loss: v1=50, v3=30 (v4 has no loss) -> first=50, last=30, improvement=-20, mean=40
check "$(echo "$RESP" | jq '.metric_summary.loss.first')" "50" "sparse loss first"
check "$(echo "$RESP" | jq '.metric_summary.loss.last')" "30" "sparse loss last"
check "$(echo "$RESP" | jq '.metric_summary.loss.mean')" "40" "sparse loss mean"

# Error cases
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/nonexistent/versions/compare?versions=1,2")
check_status "$STATUS" "404" "compare 404 for nonexistent model"

STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/testmodel/versions/compare?versions=1,99")
check_status "$STATUS" "400" "compare 400 for nonexistent version"

STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/testmodel/versions/compare?versions=1")
check_status "$STATUS" "400" "compare 400 for single version"

# Duplicate version numbers -> 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/testmodel/versions/compare?versions=1,2,1")
check_status "$STATUS" "400" "compare 400 for duplicate versions"

# ====================================================================
# Section 7: Pipeline Templates (NEW — with PUT, name validation, sort, parameters)
# ====================================================================

# Create template
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"scale2x","description":"Scale by 2","pipeline":{"name":"scale","steps":[{"name":"s1","type":"transform","config":{"mode":"scale","factor":2}}]}}')
check_status "$STATUS" "201" "create template 201"

# Name validation: invalid characters -> 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"bad name!","description":"invalid","pipeline":{"name":"p","steps":[]}}')
check_status "$STATUS" "400" "template name validation spaces/special chars"

# Name validation: empty name -> 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"","description":"empty","pipeline":{"name":"p","steps":[]}}')
check_status "$STATUS" "400" "template name validation empty"

# Name validation: dots not allowed -> 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"my.template","description":"dots","pipeline":{"name":"p","steps":[]}}')
check_status "$STATUS" "400" "template name validation dots"

# Duplicate -> 409
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"scale2x","description":"dup","pipeline":{"name":"d","steps":[]}}')
check_status "$STATUS" "409" "duplicate template 409"

# Create a second template (for sort testing)
sleep 0.1
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"alpha-first","description":"Should be first alphabetically","pipeline":{"name":"a","steps":[{"name":"s1","type":"transform","config":{"mode":"offset","offset":1}}]}}')
check_status "$STATUS" "201" "create second template"

# List templates (default sort by name ascending)
RESP=$(curl -s "$BASE/api/v1/pipelines/templates")
check "$(echo "$RESP" | jq 'length')" "2" "list templates count"
check "$(echo "$RESP" | jq -r '.[0].name')" "alpha-first" "list default sort: alpha-first comes first"
check "$(echo "$RESP" | jq -r '.[1].name')" "scale2x" "list default sort: scale2x comes second"

# List templates sorted by created_at (scale2x was created first)
RESP=$(curl -s "$BASE/api/v1/pipelines/templates?sort=created_at")
check "$(echo "$RESP" | jq -r '.[0].name')" "scale2x" "list sort by created_at: scale2x first"
check "$(echo "$RESP" | jq -r '.[1].name')" "alpha-first" "list sort by created_at: alpha-first second"

# Get template
RESP=$(curl -s "$BASE/api/v1/pipelines/templates/scale2x")
check "$(echo "$RESP" | jq -r '.name')" "scale2x" "get template name"
check "$(echo "$RESP" | jq -r '.description')" "Scale by 2" "get template description"
check "$(echo "$RESP" | jq 'has("created_at")')" "true" "template has created_at"
check "$(echo "$RESP" | jq '.updated_at')" "null" "template updated_at is null before update"
check "$(echo "$RESP" | jq '.parameters')" "null" "non-parameterized template has null parameters"

# Update template (PUT)
RESP=$(curl -s -X PUT "$BASE/api/v1/pipelines/templates/scale2x" \
  -d '{"description":"Scale by 3 now","pipeline":{"name":"scale3","steps":[{"name":"s1","type":"transform","config":{"mode":"scale","factor":3}}]}}')
check "$(echo "$RESP" | jq -r '.description')" "Scale by 3 now" "update template description"
check "$(echo "$RESP" | jq '.updated_at != null')" "true" "update sets updated_at"

# Verify update persisted
RESP=$(curl -s "$BASE/api/v1/pipelines/templates/scale2x")
check "$(echo "$RESP" | jq -r '.description')" "Scale by 3 now" "get after update shows new description"
check "$(echo "$RESP" | jq '.updated_at != null')" "true" "get after update has updated_at"

# Execute updated template (now scale by 3)
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/scale2x/execute" \
  -d '{"input":{"data":[3,4,5]}}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "9,12,15" "execute updated template (scale by 3)"

# Update nonexistent template -> 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X PUT "$BASE/api/v1/pipelines/templates/nonexistent" \
  -d '{"description":"nope","pipeline":{"name":"p","steps":[]}}')
check_status "$STATUS" "404" "update nonexistent template 404"

# --- Template Parameters ---

# Create parameterized template
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" \
  -d '{"name":"param-scale","description":"Parameterized scale","parameters":[{"name":"factor","type":"number","default":2.0},{"name":"mode","type":"string"}],"pipeline":{"name":"p","steps":[{"name":"s1","type":"transform","config":{"mode":"${param.mode}","factor":"${param.factor}"}}]}}')
check_status "$STATUS" "201" "create parameterized template 201"

# Get parameterized template — verify parameters field
RESP=$(curl -s "$BASE/api/v1/pipelines/templates/param-scale")
check "$(echo "$RESP" | jq '.parameters | length')" "2" "parameterized template has 2 parameters"
check "$(echo "$RESP" | jq -r '.parameters[0].name')" "factor" "parameter 1 name"
check "$(echo "$RESP" | jq -r '.parameters[0].type')" "number" "parameter 1 type"
check "$(echo "$RESP" | jq '.parameters[0].default')" "2" "parameter 1 default"
check "$(echo "$RESP" | jq -r '.parameters[1].name')" "mode" "parameter 2 name"

# Execute with all params: factor=5, mode=scale → scale by 5 → [5,10,15]
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"factor":5,"mode":"scale"}}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "5,10,15" "execute with params: scale by 5"

# Execute with default factor: mode=scale, factor uses default=2 → [2,4,6]
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale"}}')
check "$(echo "$RESP" | jq -r '.steps[0].output.data | map(tostring) | join(",")')" "2,4,6" "execute with default param: scale by 2"

# Missing required param (mode has no default) → 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"factor":3}}')
check_status "$STATUS" "400" "missing required param 400"
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"factor":3}}')
check_contains "$(echo "$RESP" | jq -r '.error')" "missing required parameter" "missing required param message"

# Unknown param → 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale","factor":2,"unknown":5}}')
check_status "$STATUS" "400" "unknown param 400"
RESP=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-scale/execute" \
  -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale","factor":2,"unknown":5}}')
check_contains "$(echo "$RESP" | jq -r '.error')" "unknown parameter" "unknown param message"

# Delete templates
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/pipelines/templates/scale2x")
check_status "$STATUS" "200" "delete template"

# Get deleted -> 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/pipelines/templates/scale2x")
check_status "$STATUS" "404" "get deleted template 404"

# Execute nonexistent -> 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates/nonexistent/execute" \
  -d '{"input":{}}')
check_status "$STATUS" "404" "execute nonexistent template 404"

# Delete nonexistent template -> 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/pipelines/templates/nonexistent")
check_status "$STATUS" "404" "delete nonexistent template 404"

# ====================================================================
# Section 8: Batch Inference (NEW — with summary, stop_on_error)
# ====================================================================

# testmodel is loaded with v3 (polynomial [5,-3,1])
# Batch independent: one success (testmodel x=2 -> 5-6+4=3), one error (not loaded)
RESP=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name": "testmodel", "input": [2.0]},
    {"model_name": "notloaded", "input": [1.0]}
  ]
}')
check "$(echo "$RESP" | jq '.results[0].predictions[0]')" "3" "batch success prediction"
check "$(echo "$RESP" | jq '.results[0].version')" "3" "batch success version"
check "$(echo "$RESP" | jq -r '.results[0].model_name')" "testmodel" "batch success model_name"
check_contains "$(echo "$RESP" | jq -r '.results[1].error')" "not loaded" "batch error for unloaded"
check "$(echo "$RESP" | jq 'has("total_latency_ms")')" "true" "batch has total_latency_ms"
# Summary in independent mode
check "$(echo "$RESP" | jq '.summary.total')" "2" "batch summary total"
check "$(echo "$RESP" | jq '.summary.succeeded')" "1" "batch summary succeeded"
check "$(echo "$RESP" | jq '.summary.failed')" "1" "batch summary failed"

# Batch with stop_on_error: first succeeds, second fails, third should be skipped
RESP=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name": "testmodel", "input": [1.0]},
    {"model_name": "notloaded", "input": [1.0]},
    {"model_name": "testmodel", "input": [2.0]}
  ],
  "strategy": "stop_on_error"
}')
# First request: success (polynomial x=1 -> 5-3+1=3)
check "$(echo "$RESP" | jq '.results[0].predictions[0]')" "3" "stop_on_error first succeeds"
# Second request: error
check_contains "$(echo "$RESP" | jq -r '.results[1].error')" "not loaded" "stop_on_error second fails"
# Third request: skipped
check "$(echo "$RESP" | jq -r '.results[2].status')" "skipped" "stop_on_error third skipped"
check "$(echo "$RESP" | jq -r '.results[2].model_name')" "testmodel" "skipped has model_name"
# Summary with stop_on_error
check "$(echo "$RESP" | jq '.summary.total')" "3" "stop_on_error summary total"
check "$(echo "$RESP" | jq '.summary.succeeded')" "1" "stop_on_error summary succeeded"
check "$(echo "$RESP" | jq '.summary.failed')" "1" "stop_on_error summary failed"
check "$(echo "$RESP" | jq '.summary.skipped')" "1" "stop_on_error summary skipped"

# Batch stop_on_error where first request fails -> all others skipped
RESP=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name": "notloaded", "input": [1.0]},
    {"model_name": "testmodel", "input": [1.0]},
    {"model_name": "testmodel", "input": [2.0]}
  ],
  "strategy": "stop_on_error"
}')
check_contains "$(echo "$RESP" | jq -r '.results[0].error')" "not loaded" "stop_on_error first fails"
check "$(echo "$RESP" | jq -r '.results[1].status')" "skipped" "stop_on_error skip after first failure"
check "$(echo "$RESP" | jq -r '.results[2].status')" "skipped" "stop_on_error skip third too"
check "$(echo "$RESP" | jq '.summary.succeeded')" "0" "stop_on_error all-fail succeeded=0"
check "$(echo "$RESP" | jq '.summary.failed')" "1" "stop_on_error all-fail failed=1"
check "$(echo "$RESP" | jq '.summary.skipped')" "2" "stop_on_error all-fail skipped=2"

# Batch stop_on_error where all succeed
RESP=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name": "testmodel", "input": [0.0]},
    {"model_name": "testmodel", "input": [1.0]}
  ],
  "strategy": "stop_on_error"
}')
check "$(echo "$RESP" | jq '.summary.succeeded')" "2" "stop_on_error all-success succeeded=2"
check "$(echo "$RESP" | jq '.summary.failed')" "0" "stop_on_error all-success failed=0"
check "$(echo "$RESP" | jq '.summary.skipped')" "0" "stop_on_error all-success skipped=0"

# Empty batch -> 400
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/serving/batch" \
  -d '{"requests":[]}')
check_status "$STATUS" "400" "empty batch 400"

# ====================================================================
# Section 9: Delete Cascade (evolution)
# ====================================================================
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"delmodel","framework":"tf","description":"del"}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/delmodel/versions" \
  -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"delmodel","version_num":1}' > /dev/null
curl -s -X DELETE "$BASE/api/v1/models/delmodel" > /dev/null
RESP=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"delmodel","input":[1]}')
check_contains "$RESP" "not loaded" "delete cascades to serving"

# Delete nonexistent model -> 404
STATUS=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/models/nonexistent_model")
check_status "$STATUS" "404" "delete nonexistent 404"

# ====================================================================
# Summary
# ====================================================================
kill $SERVER_PID 2>/dev/null || true
wait $SERVER_PID 2>/dev/null || true

echo ""
echo "=============================="
echo "=============================="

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
