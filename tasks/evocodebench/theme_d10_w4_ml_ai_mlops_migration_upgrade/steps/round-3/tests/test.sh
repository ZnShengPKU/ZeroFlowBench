#!/bin/bash
# ==============================================================
# Round 3 Tests — Conflict + Extension Phase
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
reg "v1 is production" round-1 stage-lifecycle core "v1 is production" "value matches expectation"
reg "CONFLICT: v1 demoted to staging (not archived)" round-3 production-demotion-staging integration "CONFLICT: v1 demoted to staging (not archived)" "value matches expectation"
reg "v2 is production" round-1 stage-lifecycle core "v2 is production" "value matches expectation"
reg "v1 re-promoted to production" round-3 production-demotion-staging integration "v1 re-promoted to production" "value matches expectation"
reg "v2 demoted to staging after v1 re-promoted" round-3 production-demotion-staging integration "v2 demoted to staging after v1 re-promoted" "value matches expectation"
reg "v3 to staging works" round-1 stage-lifecycle core "v3 to staging works" "value matches expectation"
reg "v3 to archived works" round-1 stage-lifecycle core "v3 to archived works" "value matches expectation"
reg "archived cannot transition status" round-1 stage-lifecycle error "archived cannot transition status" "value matches expectation"
reg "archived cannot transition has error" round-1 stage-lifecycle error "archived cannot transition has error" "value matches expectation"
reg "archived remains archived" round-1 stage-lifecycle core "archived remains archived" "value matches expectation"
reg "versions sorted descending" round-1 version-sort core "versions sorted descending" "value matches expectation"
reg "list filter by framework" round-1 model-list-filter integration "list filter by framework" "output contains expected substring"
reg "deleted model 404" round-1 model-delete error "deleted model 404" "output contains expected substring"
reg "pipeline success" round-1 pipeline-engine core "pipeline success" "value matches expectation"
reg "CONFLICT: normalize [-1,1] range" round-3 normalize-symmetric boundary "CONFLICT: normalize [-1,1] range" "value matches expectation"
reg "CONFLICT: normalize zero-range = 0.0" round-3 normalize-symmetric boundary "CONFLICT: normalize zero-range = 0.0" "value matches expectation"
reg "scale transform" round-1 pipeline-engine core "scale transform" "value matches expectation"
reg "filter gt" round-1 filter-step core "filter gt" "value matches expectation"
reg "aggregate sum" round-1 pipeline-aggregate core "aggregate sum" "value matches expectation"
reg "aggregate range" round-2 aggregate-range core "aggregate range" "value matches expectation"
reg "multi-step pipeline" round-1 dependency-merge integration "multi-step pipeline" "value matches expectation"
reg "variable substitution" round-2 pipeline-variables integration "variable substitution" "value matches expectation"
reg "output transform sort_desc" round-2 output-transforms core "output transform sort_desc" "value matches expectation"
reg "output transform unique" round-2 output-transforms core "output transform unique" "value matches expectation"
reg "output transform take" round-2 output-transforms core "output transform take" "value matches expectation"
reg "output transform reverse" round-2 output-transforms core "output transform reverse" "value matches expectation"
reg "skip condition: step skipped" round-3 pipeline-skip-condition core "skip condition: step skipped" "value matches expectation"
reg "skip condition: skipped output has empty data" round-3 pipeline-skip-condition core "skip condition: skipped output has empty data" "value matches expectation"
reg "skip condition: pipeline still succeeds" round-3 pipeline-skip-condition integration "skip condition: pipeline still succeeds" "value matches expectation"
reg "skip condition: step NOT skipped" round-3 pipeline-skip-condition core "skip condition: step NOT skipped" "value matches expectation"
reg "skip condition: step executes normally" round-3 pipeline-skip-condition core "skip condition: step executes normally" "value matches expectation"
reg "skip condition: undefined var → executes" round-3 pipeline-skip-condition core "skip condition: undefined var → executes" "value matches expectation"
reg "skip condition: undefined var → normal output" round-3 pipeline-skip-condition core "skip condition: undefined var → normal output" "value matches expectation"
reg "skip condition eq: 30 == 30 → skipped" round-3 pipeline-skip-condition core "skip condition eq: 30 == 30 → skipped" "value matches expectation"
reg "skipped step: set_vars not applied" round-3 pipeline-skip-condition integration "skipped step: set_vars not applied" "output contains expected substring"
reg "cycle detected" round-1 dag-validation error "cycle detected" "output contains expected substring"
reg "undefined variable" round-2 pipeline-variables error "undefined variable" "output contains expected substring"
reg "mean aggregation" round-1 experiment-aggregate core "mean aggregation" "value matches expectation"
reg "mean count" round-1 aggregate-count core "mean count" "value matches expectation"
reg "run_ids present" round-2 aggregate-run-ids core "run_ids present" "value matches expectation"
reg "CONFLICT: weighted_mean from Metrics" round-3 weighted-mean-metrics core "CONFLICT: weighted_mean from Metrics" "value matches expectation"
reg "tag filter mean" round-2 tag-filtered-aggregation integration "tag filter mean" "value matches expectation"
reg "tag filter count" round-2 tag-filtered-aggregation integration "tag filter count" "value matches expectation"
reg "tag filter no match" round-2 tag-filtered-aggregation error "tag filter no match" "output contains expected substring"
reg "median aggregation" round-1 experiment-aggregate core "median aggregation" "value matches expectation"
reg "metric history count" round-3 experiment-metric-history core "metric history count" "value matches expectation"
reg "metric history first value" round-3 experiment-metric-history core "metric history first value" "value matches expectation"
reg "metric history second value" round-3 experiment-metric-history core "metric history second value" "value matches expectation"
reg "metric history third value" round-3 experiment-metric-history core "metric history third value" "value matches expectation"
reg "metric history experiment field" round-3 experiment-metric-history core "metric history experiment field" "value matches expectation"
reg "metric history metric field" round-3 experiment-metric-history core "metric history metric field" "value matches expectation"
reg "metric history no values" round-3 experiment-metric-history error "metric history no values" "output contains expected substring"
reg "metric history exp 404" round-3 experiment-metric-history error "metric history exp 404" "value matches expectation"
reg "run update success" round-3 experiment-run-update core "run update success" "value matches expectation"
reg "run update new metric added" round-3 experiment-run-update core "run update new metric added" "value matches expectation"
reg "run update weight preserved" round-3 experiment-run-update core "run update weight preserved" "value matches expectation"
reg "aggregation after update" round-3 experiment-mutation-effects integration "aggregation after update" "value matches expectation"
reg "run update 404" round-3 experiment-run-update error "run update 404" "value matches expectation"
reg "run update exp 404" round-3 experiment-run-update error "run update exp 404" "value matches expectation"
reg "aggregation after deletion" round-3 experiment-mutation-effects integration "aggregation after deletion" "value matches expectation"
reg "count after deletion" round-3 experiment-mutation-effects integration "count after deletion" "value matches expectation"
reg "metric history count after deletion" round-3 experiment-metric-history core "metric history count after deletion" "value matches expectation"
reg "serving model name" round-1 model-serving core "serving model name" "value matches expectation"
reg "serving version is int" round-1 inference-response core "serving version is int" "value matches expectation"
reg "serving prediction" round-1 linear-inference core "serving prediction" "value matches expectation"
reg "list loaded models" round-1 model-serving integration "list loaded models" "output contains expected substring"
reg "unloaded model error" round-1 serving-unload error "unloaded model error" "output contains expected substring"
reg "compare model name" round-2 version-comparison core "compare model name" "value matches expectation"
reg "compare versions count" round-2 version-comparison core "compare versions count" "value matches expectation"
reg "compare accuracy trend" round-2 version-comparison core "compare accuracy trend" "value matches expectation"
reg "compare accuracy mean" round-2 version-comparison core "compare accuracy mean" "value matches expectation"
reg "compare loss trend" round-2 version-comparison core "compare loss trend" "value matches expectation"
reg "compare loss improvement" round-2 version-comparison core "compare loss improvement" "value matches expectation"
reg "compare <2 versions 400" round-2 version-comparison error "compare <2 versions 400" "value matches expectation"
reg "compare dup versions 400" round-2 version-comparison error "compare dup versions 400" "value matches expectation"
reg "compare model 404" round-2 version-comparison error "compare model 404" "value matches expectation"
reg "create template" round-2 pipeline-templates core "create template" "value matches expectation"
reg "create param template" round-2 template-parameters core "create param template" "value matches expectation"
reg "template has parameters" round-2 template-parameters core "template has parameters" "value matches expectation"
reg "get template" round-2 pipeline-templates core "get template" "value matches expectation"
reg "list templates alphabetical" round-2 pipeline-templates integration "list templates alphabetical" "value matches expectation"
reg "execute template" round-2 pipeline-templates integration "execute template" "value matches expectation"
reg "execute param template" round-2 template-parameters core "execute param template" "value matches expectation"
reg "execute template defaults" round-2 pipeline-templates integration "execute template defaults" "value matches expectation"
reg "missing required param" round-2 template-parameters error "missing required param" "output contains expected substring"
reg "unknown parameter" round-2 template-parameters error "unknown parameter" "output contains expected substring"
reg "update template desc" round-2 pipeline-templates integration "update template desc" "value matches expectation"
reg "update template has updated_at" round-2 pipeline-templates integration "update template has updated_at" "value matches expectation"
reg "deleted template 404" round-2 pipeline-templates error "deleted template 404" "value matches expectation"
reg "template name validation" round-2 pipeline-templates core "template name validation" "value matches expectation"
reg "template name conflict" round-2 pipeline-templates core "template name conflict" "value matches expectation"
reg "batch total" round-2 batch-inference core "batch total" "value matches expectation"
reg "batch succeeded" round-2 batch-inference core "batch succeeded" "value matches expectation"
reg "batch failed" round-2 batch-inference core "batch failed" "value matches expectation"
reg "batch result 0 predictions" round-2 batch-inference core "batch result 0 predictions" "value matches expectation"
reg "batch result 1 error" round-2 batch-inference core "batch result 1 error" "output contains expected substring"
reg "stop_on_error: failed" round-2 batch-inference integration "stop_on_error: failed" "value matches expectation"
reg "stop_on_error: skipped" round-2 batch-inference integration "stop_on_error: skipped" "value matches expectation"
reg "stop_on_error: result 1 status" round-2 batch-inference integration "stop_on_error: result 1 status" "value matches expectation"
reg "batch empty 400" round-2 batch-inference error "batch empty 400" "value matches expectation"
reg "delete model" round-1 model-delete core "delete model" "value matches expectation"
reg "cascade: serving unloaded" round-1 model-delete integration "cascade: serving unloaded" "output contains expected substring"
reg "tpl meta: has template_info" round-3 template-exec-metadata core "tpl meta: has template_info" "value matches expectation"
reg "tpl meta: template_name" round-3 template-exec-metadata core "tpl meta: template_name" "value matches expectation"
reg "tpl meta: resolved mode" round-3 template-exec-metadata integration "tpl meta: resolved mode" "value matches expectation"
reg "tpl meta: resolved factor default" round-3 template-exec-metadata integration "tpl meta: resolved factor default" "value matches expectation"
reg "tpl meta: defaults_used" round-3 template-exec-metadata core "tpl meta: defaults_used" "value matches expectation"
reg "tpl meta: steps still work" round-3 template-exec-metadata integration "tpl meta: steps still work" "value matches expectation"
reg "tpl meta: status" round-3 template-exec-metadata core "tpl meta: status" "value matches expectation"
reg "tpl meta: no defaults" round-3 template-exec-metadata core "tpl meta: no defaults" "value matches expectation"
reg "tpl meta: both resolved" round-3 template-exec-metadata integration "tpl meta: both resolved" "value matches expectation"
reg "tpl meta: all params result" round-3 template-exec-metadata integration "tpl meta: all params result" "value matches expectation"
reg "tpl meta: no params resolved_params" round-3 template-exec-metadata integration "tpl meta: no params resolved_params" "value matches expectation"
reg "tpl meta: no params defaults_used" round-3 template-exec-metadata core "tpl meta: no params defaults_used" "value matches expectation"
reg "tpl meta: no params template_name" round-3 template-exec-metadata core "tpl meta: no params template_name" "value matches expectation"
reg "stage summary: production" round-3 model-stage-summary core "stage summary: production" "value matches expectation"
reg "stage summary: staging" round-3 model-stage-summary core "stage summary: staging" "value matches expectation"
reg "stage summary: archived" round-3 model-stage-summary core "stage summary: archived" "value matches expectation"
reg "stage summary: development" round-3 model-stage-summary core "stage summary: development" "value matches expectation"
reg "stage summary: name preserved" round-3 model-stage-summary core "stage summary: name preserved" "value matches expectation"
reg "stage summary: versions present" round-3 model-stage-summary core "stage summary: versions present" "value matches expectation"
reg "search: gt filter count" round-3 experiment-run-search core "search: gt filter count" "value matches expectation"
reg "search: multi filter count" round-3 experiment-run-search core "search: multi filter count" "value matches expectation"
reg "search: empty filters all runs" round-3 experiment-run-search core "search: empty filters all runs" "value matches expectation"
reg "search: no filters all runs" round-3 experiment-run-search core "search: no filters all runs" "value matches expectation"
reg "search: eq filter" round-3 experiment-run-search core "search: eq filter" "value matches expectation"
reg "search: no match count" round-3 experiment-run-search core "search: no match count" "value matches expectation"
reg "search: exp 404" round-3 experiment-run-search error "search: exp 404" "value matches expectation"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Emit one canonical CASE_RESULT line plus per-origin/requirement/type tallies.
# __ok=1 -> success, __ok=0 -> fail; mirrors the helper's pass/fail decision.
_emit_case() {
  local name="$1" __ok="$2" detail="$3"
  CASE_NUM=$((CASE_NUM + 1))
  local cid; cid=$(printf 'c%03d' "$CASE_NUM")
  local origin="${CASE_ORIGIN[$name]:-round-3}"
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
# Section 2: Model Registry + Production Demotion Conflict
# ==============================================================

# Create a model with versions for testing
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"reg3","framework":"pytorch","description":"test","tags":["ml"]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg3/versions" -d '{"metrics":{"acc":80},"tags":["v1"],"model_config":{"model_type":"linear","weights":[1.0],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg3/versions" -d '{"metrics":{"acc":85},"tags":["v2"],"model_config":{"model_type":"linear","weights":[2.0],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg3/versions" -d '{"metrics":{"acc":90},"tags":["v3"],"model_config":{"model_type":"linear","weights":[3.0],"bias":0}}' > /dev/null

# Promote v1 to staging, then production
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/1/promote" -d '{"stage":"production"}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/reg3/versions/1")
check "v1 is production" "$(echo "$R" | jq -r '.stage')" "production"

# Promote v2 to staging, then production → v1 should demote to STAGING (not archived)
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/2/promote" -d '{"stage":"production"}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/reg3/versions/1")
check "CONFLICT: v1 demoted to staging (not archived)" "$(echo "$R" | jq -r '.stage')" "staging"

R=$(curl -s "$BASE/api/v1/models/reg3/versions/2")
check "v2 is production" "$(echo "$R" | jq -r '.stage')" "production"

# v1 is staging — can be re-promoted to production
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/1/promote" -d '{"stage":"production"}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/reg3/versions/1")
check "v1 re-promoted to production" "$(echo "$R" | jq -r '.stage')" "production"

R=$(curl -s "$BASE/api/v1/models/reg3/versions/2")
check "v2 demoted to staging after v1 re-promoted" "$(echo "$R" | jq -r '.stage')" "staging"

# Other stage transitions remain unchanged
curl -s -X PUT "$BASE/api/v1/models/reg3/versions/3/promote" -d '{"stage":"staging"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/reg3/versions/3")
check "v3 to staging works" "$(echo "$R" | jq -r '.stage')" "staging"

curl -s -X PUT "$BASE/api/v1/models/reg3/versions/3/promote" -d '{"stage":"archived"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/reg3/versions/3")
check "v3 to archived works" "$(echo "$R" | jq -r '.stage')" "archived"

# Archived has no outbound transitions
STATUS=$(curl -s -o /tmp/archived_transition.json -w "%{http_code}" -X PUT "$BASE/api/v1/models/reg3/versions/3/promote" -d '{"stage":"staging"}')
check "archived cannot transition status" "$STATUS" "400"
R=$(cat /tmp/archived_transition.json)
check "archived cannot transition has error" "$(echo "$R" | jq 'has("error")')" "true"
R=$(curl -s "$BASE/api/v1/models/reg3/versions/3")
check "archived remains archived" "$(echo "$R" | jq -r '.stage')" "archived"

# Get model returns versions sorted descending
R=$(curl -s "$BASE/api/v1/models/reg3")
FIRST_VER=$(echo "$R" | jq '.versions[0].number')
check "versions sorted descending" "$FIRST_VER" "3"

# Model list and filter
R=$(curl -s "$BASE/api/v1/models?framework=pytorch")
check_contains "list filter by framework" "$R" "reg3"

# Delete model
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"del3","framework":"tf","description":"todel","tags":[]}' > /dev/null
curl -s -X DELETE "$BASE/api/v1/models/del3" > /dev/null
R=$(curl -s "$BASE/api/v1/models/del3")
check_contains "deleted model 404" "$R" "not found"

# ==============================================================
# Section 3: Pipeline Engine + Normalize Conflict + Skip Condition
# ==============================================================

# Test normalize [-1, 1] range
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"norm_test","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input": {"data":[10,20,30,40,50]}
}')
check "pipeline success" "$(echo "$R" | jq -r '.status')" "success"
NORM_DATA=$(echo "$R" | jq -c '[.steps[0].output.data[] | . * 10 | round / 10]')
check "CONFLICT: normalize [-1,1] range" "$NORM_DATA" "[-1,-0.5,0,0.5,1]"

# Test normalize zero-range → 0.0
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"norm_zero","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input": {"data":[5,5,5]}
}')
ZERO_VAL=$(echo "$R" | jq '.steps[0].output.data[0]')
check "CONFLICT: normalize zero-range = 0.0" "$ZERO_VAL" "0"

# Scale transform still works
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"scale_test","steps":[{"name":"s1","type":"transform","config":{"mode":"scale","factor":3}}]},
  "input": {"data":[1,2,3]}
}')
check "scale transform" "$(echo "$R" | jq -c '.steps[0].output.data')" "[3,6,9]"

# Filter still works
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"filter_test","steps":[{"name":"s1","type":"filter","config":{"mode":"gt","threshold":2}}]},
  "input": {"data":[1,2,3,4,5]}
}')
check "filter gt" "$(echo "$R" | jq -c '.steps[0].output.data')" "[3,4,5]"

# Aggregate sum
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"agg_test","steps":[{"name":"s1","type":"aggregate","config":{"operation":"sum"}}]},
  "input": {"data":[10,20,30]}
}')
check "aggregate sum" "$(echo "$R" | jq '.steps[0].output.result')" "60"

# Aggregate range
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"range_test","steps":[{"name":"s1","type":"aggregate","config":{"operation":"range"}}]},
  "input": {"data":[10,50,30]}
}')
check "aggregate range" "$(echo "$R" | jq '.steps[0].output.result')" "40"

# Multi-step pipeline with dependencies
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"multi","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2}},
    {"name":"s2","type":"filter","config":{"mode":"gt","threshold":5},"dependencies":["s1"]}
  ]},
  "input": {"data":[1,2,3,4,5]}
}')
check "multi-step pipeline" "$(echo "$R" | jq -c '.steps[1].output.data')" "[6,8,10]"

# Pipeline variable context (set_vars + substitution)
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"vars_test","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"filt","type":"filter","config":{"mode":"gt","threshold":"${avg}"},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "variable substitution" "$(echo "$R" | jq -c '.steps[1].output.data')" "[40,50]"

# Output transform: sort_desc
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"sort_test","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":1},"output_transform":"sort_desc"}
  ]},
  "input": {"data":[3,1,4,1,5]}
}')
check "output transform sort_desc" "$(echo "$R" | jq -c '.steps[0].output.data')" "[5,4,3,1,1]"

# Output transform: unique
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"unique_test","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":1},"output_transform":"unique"}
  ]},
  "input": {"data":[3,1,4,1,5,3]}
}')
check "output transform unique" "$(echo "$R" | jq -c '.steps[0].output.data')" "[3,1,4,5]"

# Output transform: take
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"take_test","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":1,"take_count":3},"output_transform":"take"}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "output transform take" "$(echo "$R" | jq -c '.steps[0].output.data')" "[10,20,30]"

# Output transform: reverse
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"rev_test","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":1},"output_transform":"reverse"}
  ]},
  "input": {"data":[1,2,3]}
}')
check "output transform reverse" "$(echo "$R" | jq -c '.steps[0].output.data')" "[3,2,1]"

# --- Skip Condition Tests ---

# Skip condition: step skipped when condition met
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"skip_test","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"skip_me","type":"transform","config":{"mode":"scale","factor":10,"skip_condition":{"var":"avg","op":"gt","threshold":20}},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "skip condition: step skipped" "$(echo "$R" | jq -r '.steps[1].status')" "skipped"
check "skip condition: skipped output has empty data" "$(echo "$R" | jq -c '.steps[1].output.data')" "[]"
check "skip condition: pipeline still succeeds" "$(echo "$R" | jq -r '.status')" "success"

# Skip condition: step NOT skipped when condition not met
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"no_skip","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"no_skip_me","type":"transform","config":{"mode":"scale","factor":2,"skip_condition":{"var":"avg","op":"lt","threshold":20}},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "skip condition: step NOT skipped" "$(echo "$R" | jq -r '.steps[1].status')" "success"
check "skip condition: step executes normally" "$(echo "$R" | jq -c '.steps[1].output.data')" "[20,40,60,80,100]"

# Skip condition: undefined variable → step executes normally
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"skip_undef","steps":[
    {"name":"s1","type":"transform","config":{"mode":"scale","factor":2,"skip_condition":{"var":"nonexistent","op":"gt","threshold":0}}}
  ]},
  "input": {"data":[1,2,3]}
}')
check "skip condition: undefined var → executes" "$(echo "$R" | jq -r '.steps[0].status')" "success"
check "skip condition: undefined var → normal output" "$(echo "$R" | jq -c '.steps[0].output.data')" "[2,4,6]"

# Skip condition with eq operator
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"skip_eq","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"eq_skip","type":"transform","config":{"mode":"scale","factor":1,"skip_condition":{"var":"avg","op":"eq","threshold":30}},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check "skip condition eq: 30 == 30 → skipped" "$(echo "$R" | jq -r '.steps[1].status')" "skipped"

# Skip condition: set_vars NOT applied on skipped steps
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"skip_no_vars","steps":[
    {"name":"calc","type":"aggregate","config":{"operation":"mean"},"set_vars":{"avg":"result"}},
    {"name":"skip_me","type":"aggregate","config":{"operation":"sum","skip_condition":{"var":"avg","op":"gt","threshold":20}},"set_vars":{"total":"result"},"dependencies":["calc"]},
    {"name":"use_var","type":"filter","config":{"mode":"gt","threshold":"${total}"},"dependencies":["calc"]}
  ]},
  "input": {"data":[10,20,30,40,50]}
}')
check_contains "skipped step: set_vars not applied" "$R" "undefined variable"

# Pipeline cycle detection
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"cycle","steps":[
    {"name":"a","type":"transform","config":{"mode":"scale","factor":1},"dependencies":["b"]},
    {"name":"b","type":"transform","config":{"mode":"scale","factor":1},"dependencies":["a"]}
  ]},
  "input": {"data":[1]}
}')
check_contains "cycle detected" "$R" "cycle"

# Variable error: undefined
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"var_err","steps":[
    {"name":"s1","type":"filter","config":{"mode":"gt","threshold":"${missing}"}}
  ]},
  "input": {"data":[1,2,3]}
}')
check_contains "undefined variable" "$R" "undefined variable"

# ==============================================================
# Section 4: Experiment Tracker + Weighted Mean Conflict + History + Update
# ==============================================================

# Create experiment and log runs
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"exp3"}' > /dev/null

# Runs with metrics including weight field (for weighted_mean conflict test)
curl -s -X POST "$BASE/api/v1/experiments/exp3/runs" -d '{"parameters":{"lr":0.01},"metrics":{"accuracy":80,"weight":2},"tags":{"env":"dev"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp3/runs" -d '{"parameters":{"lr":0.001},"metrics":{"accuracy":90,"weight":3},"tags":{"env":"prod"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/exp3/runs" -d '{"parameters":{"lr":0.005},"metrics":{"accuracy":70,"weight":5},"tags":{"env":"prod"}}' > /dev/null

# Mean aggregation
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean")
check "mean aggregation" "$(echo "$R" | jq '.value')" "80"
check "mean count" "$(echo "$R" | jq '.count')" "3"

# Run IDs present
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean")
check "run_ids present" "$(echo "$R" | jq '.run_ids | length')" "3"

# CONFLICT: Weighted mean uses Metrics["weight"] instead of Parameters["weight"]
# Metrics: run1 acc=80 w=2, run2 acc=90 w=3, run3 acc=70 w=5
# weighted_mean = (80*2 + 90*3 + 70*5) / (2+3+5) = (160+270+350)/10 = 780/10 = 78
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=weighted_mean&weight_param=weight")
check "CONFLICT: weighted_mean from Metrics" "$(echo "$R" | jq '.value')" "78"

# Tag-filtered aggregation
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean&tag_filter=env:prod")
check "tag filter mean" "$(echo "$R" | jq '.value')" "80"
check "tag filter count" "$(echo "$R" | jq '.count')" "2"

# Tag filter with no matches → 400
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean&tag_filter=env:test")
check_contains "tag filter no match" "$R" "no runs match"

# Median aggregation
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=median")
check "median aggregation" "$(echo "$R" | jq '.value')" "80"

# --- Metric History Tests ---

R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/history")
check "metric history count" "$(echo "$R" | jq '.count')" "3"
check "metric history first value" "$(echo "$R" | jq '.history[0].value')" "80"
check "metric history second value" "$(echo "$R" | jq '.history[1].value')" "90"
check "metric history third value" "$(echo "$R" | jq '.history[2].value')" "70"
check "metric history experiment field" "$(echo "$R" | jq -r '.experiment')" "exp3"
check "metric history metric field" "$(echo "$R" | jq -r '.metric')" "accuracy"

# Metric history — nonexistent metric → 400
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/nonexistent/history")
check_contains "metric history no values" "$R" "no values found"

# Metric history — nonexistent experiment → 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/no_such/metrics/acc/history")
check "metric history exp 404" "$R" "404"

# --- Run Metric Update Tests ---

R=$(curl -s -X PUT "$BASE/api/v1/experiments/exp3/runs/run_1" -d '{"metrics":{"accuracy":85,"f1":0.9}}')
check "run update success" "$(echo "$R" | jq '.metrics.accuracy')" "85"
check "run update new metric added" "$(echo "$R" | jq '.metrics.f1')" "0.9"
check "run update weight preserved" "$(echo "$R" | jq '.metrics.weight')" "2"

# Verify aggregation reflects updated values
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean")
# Updated: run1=85, run2=90, run3=70 → mean = 245/3 ≈ 81.666...
MEAN_VAL=$(echo "$R" | jq '.value')
check "aggregation after update" "$(echo "$MEAN_VAL" | awk '{printf "%.1f", $1}')" "81.7"

# Run update — nonexistent run → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X PUT "$BASE/api/v1/experiments/exp3/runs/no_such" -d '{"metrics":{"x":1}}')
check "run update 404" "$R" "404"

# Run update — nonexistent experiment → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X PUT "$BASE/api/v1/experiments/no_such/runs/run_1" -d '{"metrics":{"x":1}}')
check "run update exp 404" "$R" "404"

# --- Run Deletion Tests ---

curl -s -X DELETE "$BASE/api/v1/experiments/exp3/runs/run_3" > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/aggregate?type=mean")
# After deleting run3: run1=85, run2=90 → mean = 175/2 = 87.5
check "aggregation after deletion" "$(echo "$R" | jq '.value')" "87.5"
check "count after deletion" "$(echo "$R" | jq '.count')" "2"

# Metric history after deletion
R=$(curl -s "$BASE/api/v1/experiments/exp3/metrics/accuracy/history")
check "metric history count after deletion" "$(echo "$R" | jq '.count')" "2"

# ==============================================================
# Section 5: Model Serving
# ==============================================================

# Load model for serving
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"reg3","version_num":1}' > /dev/null

# Inference
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reg3","input":[5.0]}')
check "serving model name" "$(echo "$R" | jq -r '.model_name')" "reg3"
check "serving version is int" "$(echo "$R" | jq '.version')" "1"
check "serving prediction" "$(echo "$R" | jq '.predictions[0]')" "5"

# List loaded models
R=$(curl -s "$BASE/api/v1/serving/models")
check_contains "list loaded models" "$R" "reg3"

# Unload and verify
curl -s -X DELETE "$BASE/api/v1/serving/models/reg3" > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reg3","input":[5.0]}')
check_contains "unloaded model error" "$R" "not loaded"

# ==============================================================
# Section 6: Version Comparison
# ==============================================================

# Create model with multiple versions for comparison
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"cmp3","framework":"tf","description":"compare","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/cmp3/versions" -d '{"metrics":{"accuracy":80,"loss":50},"tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/cmp3/versions" -d '{"metrics":{"accuracy":85,"loss":40},"tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/cmp3/versions" -d '{"metrics":{"accuracy":90,"loss":30},"tags":[]}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/cmp3/versions/compare?versions=1,2,3")
check "compare model name" "$(echo "$R" | jq -r '.model')" "cmp3"
check "compare versions count" "$(echo "$R" | jq '.versions | length')" "3"
check "compare accuracy trend" "$(echo "$R" | jq -r '.metric_summary.accuracy.trend')" "improving"
check "compare accuracy mean" "$(echo "$R" | jq '.metric_summary.accuracy.mean')" "85"
check "compare loss trend" "$(echo "$R" | jq -r '.metric_summary.loss.trend')" "degrading"
check "compare loss improvement" "$(echo "$R" | jq '.metric_summary.loss.improvement')" "-20"

# Error: fewer than 2 versions
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/cmp3/versions/compare?versions=1")
check "compare <2 versions 400" "$R" "400"

# Error: duplicate versions
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/cmp3/versions/compare?versions=1,1")
check "compare dup versions 400" "$R" "400"

# Error: model not found
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/no_such/versions/compare?versions=1,2")
check "compare model 404" "$R" "404"

# ==============================================================
# Section 7: Pipeline Templates
# ==============================================================

# Create template
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates" -d '{
  "name": "scale-tpl",
  "description": "Scale template",
  "pipeline": {"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":2}}]}
}')
check "create template" "$(echo "$R" | jq -r '.name')" "scale-tpl"

# Create template with parameters
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates" -d '{
  "name": "param-tpl",
  "description": "Parameterized",
  "parameters": [{"name":"factor","type":"number","default":2},{"name":"mode","type":"string"}],
  "pipeline": {"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"${param.mode}","factor":"${param.factor}"}}]}
}')
check "create param template" "$(echo "$R" | jq -r '.name')" "param-tpl"
check "template has parameters" "$(echo "$R" | jq '.parameters | length')" "2"

# Get template
R=$(curl -s "$BASE/api/v1/pipelines/templates/scale-tpl")
check "get template" "$(echo "$R" | jq -r '.description')" "Scale template"

# List templates (alphabetical)
R=$(curl -s "$BASE/api/v1/pipelines/templates")
FIRST=$(echo "$R" | jq -r '.[0].name')
check "list templates alphabetical" "$FIRST" "param-tpl"

# Execute template
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/scale-tpl/execute" -d '{"input":{"data":[1,2,3]}}')
check "execute template" "$(echo "$R" | jq -c '.steps[0].output.data')" "[2,4,6]"

# Execute parameterized template
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale","factor":5}}')
check "execute param template" "$(echo "$R" | jq -c '.steps[0].output.data')" "[5,10,15]"

# Execute with defaults
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale"}}')
check "execute template defaults" "$(echo "$R" | jq -c '.steps[0].output.data')" "[2,4,6]"

# Missing required parameter
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"factor":3}}')
check_contains "missing required param" "$R" "missing required parameter"

# Unknown parameter
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/param-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale","unknown":1}}')
check_contains "unknown parameter" "$R" "unknown parameter"

# Update template
R=$(curl -s -X PUT "$BASE/api/v1/pipelines/templates/scale-tpl" -d '{"description":"Updated","pipeline":{"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":3}}]}}')
check "update template desc" "$(echo "$R" | jq -r '.description')" "Updated"
check "update template has updated_at" "$(echo "$R" | jq '.updated_at')" "$(echo "$R" | jq '.updated_at')"

# Delete template
curl -s -X DELETE "$BASE/api/v1/pipelines/templates/scale-tpl" > /dev/null
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/pipelines/templates/scale-tpl")
check "deleted template 404" "$R" "404"

# Name validation
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" -d '{"name":"bad name!","description":"x","pipeline":{"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":1}}]}}')
check "template name validation" "$R" "400"

# Conflict: name already exists
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/templates" -d '{"name":"param-tpl","description":"x","pipeline":{"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":1}}]}}')
check "template name conflict" "$R" "409"

# ==============================================================
# Section 8: Batch Inference
# ==============================================================

# Load models for batch test
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"reg3","version_num":1}' > /dev/null

R=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name":"reg3","input":[2.0]},
    {"model_name":"no_such","input":[1.0]}
  ]
}')
check "batch total" "$(echo "$R" | jq '.summary.total')" "2"
check "batch succeeded" "$(echo "$R" | jq '.summary.succeeded')" "1"
check "batch failed" "$(echo "$R" | jq '.summary.failed')" "1"
check "batch result 0 predictions" "$(echo "$R" | jq '.results[0].predictions[0]')" "2"
check_contains "batch result 1 error" "$(echo "$R" | jq -r '.results[1].error')" "not loaded"

# Stop-on-error strategy
R=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{
  "requests": [
    {"model_name":"no_such","input":[1.0]},
    {"model_name":"reg3","input":[2.0]}
  ],
  "strategy": "stop_on_error"
}')
check "stop_on_error: failed" "$(echo "$R" | jq '.summary.failed')" "1"
check "stop_on_error: skipped" "$(echo "$R" | jq '.summary.skipped')" "1"
check "stop_on_error: result 1 status" "$(echo "$R" | jq -r '.results[1].status')" "skipped"

# Empty requests → 400
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/serving/batch" -d '{"requests":[]}')
check "batch empty 400" "$R" "400"

# ==============================================================
# Section 9: Delete Cascade
# ==============================================================

# Delete model should unload from serving
R=$(curl -s -X DELETE "$BASE/api/v1/models/reg3")
check "delete model" "$(echo "$R" | jq -r '.status')" "deleted"

R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"reg3","input":[1.0]}')
check_contains "cascade: serving unloaded" "$R" "not loaded"

# ==============================================================
# Section 10: Template Execution Metadata (Conflict)
# ==============================================================

# Re-create templates for metadata tests
curl -s -X POST "$BASE/api/v1/pipelines/templates" -d '{
  "name": "meta-tpl",
  "description": "Metadata test",
  "parameters": [{"name":"factor","type":"number","default":2},{"name":"mode","type":"string"}],
  "pipeline": {"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"${param.mode}","factor":"${param.factor}"}}]}
}' > /dev/null

# Execute with params — some defaults used
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/meta-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale"}}')
check "tpl meta: has template_info" "$(echo "$R" | jq 'has("template_info")')" "true"
check "tpl meta: template_name" "$(echo "$R" | jq -r '.template_info.template_name')" "meta-tpl"
check "tpl meta: resolved mode" "$(echo "$R" | jq -r '.template_info.resolved_params.mode')" "scale"
check "tpl meta: resolved factor default" "$(echo "$R" | jq '.template_info.resolved_params.factor')" "2"
check "tpl meta: defaults_used" "$(echo "$R" | jq -c '.template_info.defaults_used')" '["factor"]'
check "tpl meta: steps still work" "$(echo "$R" | jq -c '.steps[0].output.data')" "[2,4,6]"
check "tpl meta: status" "$(echo "$R" | jq -r '.status')" "success"

# Execute with all params — no defaults used
R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/meta-tpl/execute" -d '{"input":{"data":[1,2,3]},"params":{"mode":"scale","factor":5}}')
check "tpl meta: no defaults" "$(echo "$R" | jq -c '.template_info.defaults_used')" "[]"
check "tpl meta: both resolved" "$(echo "$R" | jq '.template_info.resolved_params.factor')" "5"
check "tpl meta: all params result" "$(echo "$R" | jq -c '.steps[0].output.data')" "[5,10,15]"

# Template without parameters — empty resolved_params
curl -s -X POST "$BASE/api/v1/pipelines/templates" -d '{
  "name": "noparam-tpl",
  "description": "No params",
  "pipeline": {"name":"p","steps":[{"name":"s","type":"transform","config":{"mode":"scale","factor":3}}]}
}' > /dev/null

R=$(curl -s -X POST "$BASE/api/v1/pipelines/templates/noparam-tpl/execute" -d '{"input":{"data":[1,2]}}')
check "tpl meta: no params resolved_params" "$(echo "$R" | jq -c '.template_info.resolved_params')" "{}"
check "tpl meta: no params defaults_used" "$(echo "$R" | jq -c '.template_info.defaults_used')" "[]"
check "tpl meta: no params template_name" "$(echo "$R" | jq -r '.template_info.template_name')" "noparam-tpl"

# ==============================================================
# Section 11: Model Detail Stage Summary (Conflict)
# ==============================================================

# Create a model with versions in different stages
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"stage_mod","framework":"tf","description":"stage test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/stage_mod/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/stage_mod/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/stage_mod/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/stage_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/stage_mod/versions/1/promote" -d '{"stage":"production"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/stage_mod/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/stage_mod/versions/3/promote" -d '{"stage":"archived"}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/stage_mod")
check "stage summary: production" "$(echo "$R" | jq '.stage_summary.production')" "1"
check "stage summary: staging" "$(echo "$R" | jq '.stage_summary.staging')" "1"
check "stage summary: archived" "$(echo "$R" | jq '.stage_summary.archived')" "1"
check "stage summary: development" "$(echo "$R" | jq '.stage_summary.development')" "0"
check "stage summary: name preserved" "$(echo "$R" | jq -r '.name')" "stage_mod"
check "stage summary: versions present" "$(echo "$R" | jq '.versions | length')" "3"

# ==============================================================
# Section 12: Experiment Run Search (Extension)
# ==============================================================

# Create experiment with varied runs
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"search_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":85,"loss":30},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":70,"loss":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":95,"loss":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs" -d '{"parameters":{},"metrics":{"loss":40},"tags":{}}' > /dev/null

# Single filter
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{"filters":[{"metric":"accuracy","op":"gt","value":80}]}')
check "search: gt filter count" "$(echo "$R" | jq '.count')" "2"

# Multiple filters (AND)
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{"filters":[{"metric":"accuracy","op":"gt","value":80},{"metric":"loss","op":"lt","value":25}]}')
check "search: multi filter count" "$(echo "$R" | jq '.count')" "1"

# Empty filters — all runs
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{"filters":[]}')
check "search: empty filters all runs" "$(echo "$R" | jq '.count')" "4"

# No body — all runs
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{}')
check "search: no filters all runs" "$(echo "$R" | jq '.count')" "4"

# Filter with eq
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{"filters":[{"metric":"accuracy","op":"eq","value":70}]}')
check "search: eq filter" "$(echo "$R" | jq '.count')" "1"

# Filter that matches nothing
R=$(curl -s -X POST "$BASE/api/v1/experiments/search_exp/runs/search" -d '{"filters":[{"metric":"accuracy","op":"gt","value":99}]}')
check "search: no match count" "$(echo "$R" | jq '.count')" "0"

# Nonexistent experiment → 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/experiments/no_such/runs/search" -d '{"filters":[]}')
check "search: exp 404" "$R" "404"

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
