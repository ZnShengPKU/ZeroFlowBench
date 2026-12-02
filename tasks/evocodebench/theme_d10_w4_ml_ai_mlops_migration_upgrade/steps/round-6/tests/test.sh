#!/bin/bash
# ==============================================================
# Round 6 Tests — Conflict + Extension (9 items)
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
reg "CONFLICT: trimmed mean 5 values" round-6 trimmed-mean core "CONFLICT: trimmed mean 5 values" "value matches expectation"
reg "trimmed mean: count still 5" round-6 trimmed-mean core "trimmed mean: count still 5" "value matches expectation"
reg "regular mean < 4 values" round-6 trimmed-mean boundary "regular mean < 4 values" "value matches expectation"
reg "CONFLICT: trimmed mean 4 values" round-6 trimmed-mean core "CONFLICT: trimmed mean 4 values" "value matches expectation"
reg "trimmed mean 4: count is 4" round-6 trimmed-mean core "trimmed mean 4: count is 4" "value matches expectation"
reg "trimmed mean with tag filter" round-6 trimmed-mean core "trimmed mean with tag filter" "value matches expectation"
reg "trimmed mean tag count" round-6 trimmed-mean core "trimmed mean tag count" "value matches expectation"
reg "median unchanged" round-1 experiment-aggregate core "median unchanged" "value matches expectation"
reg "trimmed mean 6 values" round-6 trimmed-mean core "trimmed mean 6 values" "value matches expectation"
reg "trimmed mean 6 count" round-6 trimmed-mean core "trimmed mean 6 count" "value matches expectation"
reg "CONFLICT: csv has header" round-6 csv-header-export core "CONFLICT: csv has header" "value matches expectation"
reg "csv has data rows" round-6 csv-header-export core "csv has data rows" "output contains expected substring"
reg "csv has second row" round-6 csv-header-export core "csv has second row" "output contains expected substring"
reg "csv has third row" round-6 csv-header-export core "csv has third row" "output contains expected substring"
reg "csv empty: header present" round-6 csv-header-export core "csv empty: header present" "value matches expectation"
reg "csv single: has header" round-6 csv-header-export core "csv single: has header" "output contains expected substring"
reg "csv single: has data" round-6 csv-header-export core "csv single: has data" "output contains expected substring"
reg "json export unchanged" round-1 export-step core "json export unchanged" "value matches expectation"
reg "summary export unchanged" round-1 export-step core "summary export unchanged" "value matches expectation"
reg "CONFLICT: annotation key lowered" round-4 model-annotations core "CONFLICT: annotation key lowered" "value matches expectation"
reg "annotation value preserved" round-4 model-annotations core "annotation value preserved" "value matches expectation"
reg "annotation case dup: 409" round-4 model-annotations error "annotation case dup: 409" "value matches expectation"
reg "annotation case dup uppercase: 409" round-4 model-annotations error "annotation case dup uppercase: 409" "value matches expectation"
reg "get annotations: count" round-4 model-annotations core "get annotations: count" "value matches expectation"
reg "get annotations: keys lowercase" round-4 model-annotations core "get annotations: keys lowercase" "value matches expectation"
reg "delete annotation mixed case: 200" round-4 model-annotations core "delete annotation mixed case: 200" "value matches expectation"
reg "after delete: count 1" round-4 model-annotations integration "after delete: count 1" "value matches expectation"
reg "after delete: remaining key" round-4 model-annotations integration "after delete: remaining key" "value matches expectation"
reg "CONFLICT: tags deduped count" round-6 version-tag-dedup core "CONFLICT: tags deduped count" "value matches expectation"
reg "tags sorted first" round-6 version-tag-dedup core "tags sorted first" "value matches expectation"
reg "tags sorted second" round-6 version-tag-dedup core "tags sorted second" "value matches expectation"
reg "tags sorted third" round-6 version-tag-dedup core "tags sorted third" "value matches expectation"
reg "tags unique stays same" round-6 version-tag-dedup core "tags unique stays same" "value matches expectation"
reg "tags already sorted" round-6 version-tag-dedup core "tags already sorted" "value matches expectation"
reg "tags empty stays empty" round-6 version-tag-dedup boundary "tags empty stays empty" "value matches expectation"
reg "tags all dupes: count 1" round-6 version-tag-dedup core "tags all dupes: count 1" "value matches expectation"
reg "tags all dupes: value" round-6 version-tag-dedup core "tags all dupes: value" "value matches expectation"
reg "tags persist deduped" round-6 version-tag-dedup core "tags persist deduped" "value matches expectation"
reg "tags persist sorted" round-6 version-tag-dedup core "tags persist sorted" "value matches expectation"
reg "diff: model name" round-6 version-diff core "diff: model name" "value matches expectation"
reg "diff: v1" round-6 version-diff core "diff: v1" "value matches expectation"
reg "diff: v2" round-6 version-diff core "diff: v2" "value matches expectation"
reg "diff: accuracy delta" round-6 version-diff core "diff: accuracy delta" "value matches expectation"
reg "diff: accuracy v1" round-6 version-diff core "diff: accuracy v1" "value matches expectation"
reg "diff: accuracy v2" round-6 version-diff core "diff: accuracy v2" "value matches expectation"
reg "diff: loss delta" round-6 version-diff core "diff: loss delta" "value matches expectation"
reg "diff: f1 v1 (missing)" round-6 version-diff core "diff: f1 v1 (missing)" "value matches expectation"
reg "diff: f1 v2" round-6 version-diff core "diff: f1 v2" "value matches expectation"
reg "diff: f1 delta (null)" round-6 version-diff core "diff: f1 delta (null)" "value matches expectation"
reg "diff: stage v1" round-6 version-diff core "diff: stage v1" "value matches expectation"
reg "diff: stage v2" round-6 version-diff core "diff: stage v2" "value matches expectation"
reg "diff: tags v1" round-6 version-diff core "diff: tags v1" "value matches expectation"
reg "diff: tags v2" round-6 version-diff core "diff: tags v2" "value matches expectation"
reg "diff: v1-only metric v2 null" round-6 version-diff core "diff: v1-only metric v2 null" "value matches expectation"
reg "diff: v1-only metric v1 val" round-6 version-diff core "diff: v1-only metric v1 val" "value matches expectation"
reg "diff: v1-only metric delta null" round-6 version-diff core "diff: v1-only metric delta null" "value matches expectation"
reg "diff: v2-only metric v1 null" round-6 version-diff core "diff: v2-only metric v1 null" "value matches expectation"
reg "diff: v2-only metric v2 val" round-6 version-diff core "diff: v2-only metric v2 val" "value matches expectation"
reg "diff: missing v1 400" round-6 version-diff error "diff: missing v1 400" "value matches expectation"
reg "diff: same version 400" round-6 version-diff error "diff: same version 400" "value matches expectation"
reg "diff: model 404" round-6 version-diff error "diff: model 404" "value matches expectation"
reg "diff: version 404" round-6 version-diff error "diff: version 404" "value matches expectation"
reg "health: status healthy" round-6 serving-health-check core "health: status healthy" "value matches expectation"
reg "health: model name" round-6 serving-health-check core "health: model name" "value matches expectation"
reg "health: loaded version" round-6 serving-health-check core "health: loaded version" "value matches expectation"
reg "health: stage match" round-6 serving-health-check core "health: stage match" "value matches expectation"
reg "health: loaded stage" round-6 serving-health-check core "health: loaded stage" "value matches expectation"
reg "health: registry stage" round-6 serving-health-check core "health: registry stage" "value matches expectation"
reg "health: stale after promote" round-6 serving-health-check integration "health: stale after promote" "value matches expectation"
reg "health: stage mismatch" round-6 serving-health-check integration "health: stage mismatch" "value matches expectation"
reg "health: loaded still dev" round-6 serving-health-check integration "health: loaded still dev" "value matches expectation"
reg "health: registry now staging" round-6 serving-health-check integration "health: registry now staging" "value matches expectation"
reg "health: not loaded 404" round-6 serving-health-check error "health: not loaded 404" "value matches expectation"
reg "correlation: experiment" round-6 metric-correlation core "correlation: experiment" "value matches expectation"
reg "correlation: metric_x" round-6 metric-correlation core "correlation: metric_x" "value matches expectation"
reg "correlation: metric_y" round-6 metric-correlation core "correlation: metric_y" "value matches expectation"
reg "correlation: r is -1" round-6 metric-correlation core "correlation: r is -1" "value matches expectation"
reg "correlation: count" round-6 metric-correlation core "correlation: count" "value matches expectation"
reg "correlation positive: r is 1" round-6 metric-correlation core "correlation positive: r is 1" "value matches expectation"
reg "correlation positive: count" round-6 metric-correlation core "correlation positive: count" "value matches expectation"
reg "correlation zero stddev: r is 0" round-6 metric-correlation core "correlation zero stddev: r is 0" "value matches expectation"
reg "correlation: too few runs 400" round-6 metric-correlation error "correlation: too few runs 400" "value matches expectation"
reg "correlation: missing param 400" round-6 metric-correlation error "correlation: missing param 400" "value matches expectation"
reg "correlation: single metric 400" round-6 metric-correlation error "correlation: single metric 400" "value matches expectation"
reg "correlation: three metrics 400" round-6 metric-correlation error "correlation: three metrics 400" "value matches expectation"
reg "correlation: exp 404" round-6 metric-correlation error "correlation: exp 404" "value matches expectation"
reg "correlation partial: count 2" round-6 metric-correlation core "correlation partial: count 2" "value matches expectation"
reg "correlation partial: r is 1" round-6 metric-correlation core "correlation partial: r is 1" "value matches expectation"
reg "history record: id" round-6 pipeline-exec-history core "history record: id" "value matches expectation"
reg "history record: name" round-6 pipeline-exec-history core "history record: name" "value matches expectation"
reg "history record: status" round-6 pipeline-exec-history core "history record: status" "value matches expectation"
reg "history record: time" round-6 pipeline-exec-history core "history record: time" "value matches expectation"
reg "history record: steps" round-6 pipeline-exec-history core "history record: steps" "value matches expectation"
reg "history record: has timestamp" round-6 pipeline-exec-history core "history record: has timestamp" "value is present (non-null)"
reg "history list: total" round-6 pipeline-exec-history core "history list: total" "value matches expectation"
reg "history list: returned" round-6 pipeline-exec-history core "history list: returned" "value matches expectation"
reg "history list: first is pipe3" round-6 pipeline-exec-history core "history list: first is pipe3" "value matches expectation"
reg "history list: last is pipe1" round-6 pipeline-exec-history core "history list: last is pipe1" "value matches expectation"
reg "history list limited: returned" round-6 pipeline-exec-history boundary "history list limited: returned" "value matches expectation"
reg "history list limited: total still 3" round-6 pipeline-exec-history boundary "history list limited: total still 3" "value matches expectation"
reg "history list limited: most recent" round-6 pipeline-exec-history boundary "history list limited: most recent" "value matches expectation"
reg "history record: empty name 400" round-6 pipeline-exec-history error "history record: empty name 400" "value matches expectation"
reg "history record: sequential id" round-6 pipeline-exec-history core "history record: sequential id" "value matches expectation"
reg "rollback: pre-rollback stage" round-6 version-rollback core "rollback: pre-rollback stage" "value matches expectation"
reg "rollback: pre-rollback has lineage" round-5 model-lineage core "rollback: pre-rollback has lineage" "value matches expectation"
reg "rollback: status" round-6 version-rollback core "rollback: status" "value matches expectation"
reg "rollback: model" round-6 version-rollback core "rollback: model" "value matches expectation"
reg "rollback: version" round-6 version-rollback core "rollback: version" "value matches expectation"
reg "rollback: stage is development" round-6 version-rollback core "rollback: stage is development" "value matches expectation"
reg "rollback: verify stage" round-6 version-rollback core "rollback: verify stage" "value matches expectation"
reg "rollback: lineage cleared" round-5 model-lineage core "rollback: lineage cleared" "value matches expectation"
reg "rollback: annotations preserved" round-4 model-annotations core "rollback: annotations preserved" "value matches expectation"
reg "rollback: annotation key" round-4 model-annotations core "rollback: annotation key" "value matches expectation"
reg "rollback: model 404" round-6 version-rollback error "rollback: model 404" "value matches expectation"
reg "rollback: version 404" round-6 version-rollback error "rollback: version 404" "value matches expectation"
reg "rollback: idempotent" round-6 version-rollback core "rollback: idempotent" "value matches expectation"
reg "cross: rollback+diff stage v1 dev" round-6 version-rollback core "cross: rollback+diff stage v1 dev" "value matches expectation"
reg "cross: rollback+diff stage v2 stag" round-6 version-rollback core "cross: rollback+diff stage v2 stag" "value matches expectation"
reg "cross: rollback+diff acc delta" round-6 version-rollback core "cross: rollback+diff acc delta" "value matches expectation"
reg "cross: health after rollback: healthy" round-6 version-rollback core "cross: health after rollback: healthy" "value matches expectation"
reg "cross: health after rollback: stage dev" round-6 version-rollback core "cross: health after rollback: stage dev" "value matches expectation"
reg "cross: health stale after re-promote" round-6 serving-health-check core "cross: health stale after re-promote" "value matches expectation"
reg "cross: health healthy after re-rollback" round-6 version-rollback core "cross: health healthy after re-rollback" "value matches expectation"
reg "cross: diff deduped tags v1[0]" round-6 version-tag-dedup core "cross: diff deduped tags v1[0]" "value matches expectation"
reg "cross: diff deduped tags v1 len" round-6 version-tag-dedup core "cross: diff deduped tags v1 len" "value matches expectation"
reg "cross: diff deduped tags v2[0]" round-6 version-tag-dedup core "cross: diff deduped tags v2[0]" "value matches expectation"
reg "cross: csv neg has header" round-6 csv-header-export core "cross: csv neg has header" "output contains expected substring"
reg "cross: csv neg first val" round-1 regression integration "cross: csv neg first val" "output contains expected substring"
reg "cross: csv neg zero val" round-1 regression integration "cross: csv neg zero val" "output contains expected substring"
reg "cross: clone has 4 runs" round-1 regression integration "cross: clone has 4 runs" "value matches expectation"
reg "cross: trimmed mean on clone" round-6 trimmed-mean core "cross: trimmed mean on clone" "value matches expectation"
reg "cross: corr clone runs" round-1 regression integration "cross: corr clone runs" "value matches expectation"
reg "cross: correlation on clone" round-6 metric-correlation core "cross: correlation on clone" "value matches expectation"
reg "cross: correlation on clone count" round-6 metric-correlation core "cross: correlation on clone count" "value matches expectation"
reg "cross: rollback preserves ann count" round-6 version-rollback core "cross: rollback preserves ann count" "value matches expectation"
reg "cross: rollback ann key lowercase" round-6 annotation-case-insensitive core "cross: rollback ann key lowercase" "value matches expectation"
reg "cross: case dup after rollback 409" round-6 version-rollback error "cross: case dup after rollback 409" "value matches expectation"
reg "cross: history new record id=5" round-6 pipeline-exec-history core "cross: history new record id=5" "value matches expectation"
reg "cross: history limit=1 returns 1" round-1 regression integration "cross: history limit=1 returns 1" "value matches expectation"
reg "cross: history limit=1 most recent" round-1 regression integration "cross: history limit=1 most recent" "value matches expectation"
reg "cross: history limit=1 total=5" round-1 regression integration "cross: history limit=1 total=5" "value matches expectation"
reg "cross: diff empty metrics len" round-1 regression integration "cross: diff empty metrics len" "value matches expectation"
reg "cross: diff empty tags v1" round-1 regression integration "cross: diff empty tags v1" "value matches expectation"
reg "cross: diff empty tags v2" round-1 regression integration "cross: diff empty tags v2" "value matches expectation"
reg "cross: health on deduped-tag model" round-6 version-tag-dedup core "cross: health on deduped-tag model" "value matches expectation"
reg "cross: deduped tags len on served" round-6 version-tag-dedup core "cross: deduped tags len on served" "value matches expectation"
reg "cross: served model tags sorted" round-6 version-tag-dedup core "cross: served model tags sorted" "value matches expectation"
reg "cross: trimmed mean float vals" round-6 trimmed-mean core "cross: trimmed mean float vals" "value matches expectation"
reg "R5 regression: clone works" round-1 regression integration "R5 regression: clone works" "value matches expectation"
reg "R5 regression: clone name" round-1 regression integration "R5 regression: clone name" "value matches expectation"
reg "R5 regression: version filter" round-5 model-version-filter core "R5 regression: version filter" "value matches expectation"
reg "R5 regression: empty name invalid" round-1 regression integration "R5 regression: empty name invalid" "value matches expectation"
reg "R5 regression: strategy echo" round-1 regression integration "R5 regression: strategy echo" "value matches expectation"
reg "R3 regression: normalize [-1,1]" round-3 normalize-symmetric boundary "R3 regression: normalize [-1,1]" "value matches expectation"
reg "R1 regression: version is int" round-1 inference-response core "R1 regression: version is int" "value matches expectation"
reg "R4 regression: stats count" round-1 regression integration "R4 regression: stats count" "value matches expectation"
reg "R3 regression: demotion to staging" round-3 production-demotion-staging integration "R3 regression: demotion to staging" "value matches expectation"
reg "R5 regression: lineage exists" round-5 model-lineage core "R5 regression: lineage exists" "value matches expectation"
reg "R5 regression: dependency" round-1 regression integration "R5 regression: dependency" "value matches expectation"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Emit one canonical CASE_RESULT line plus per-origin/requirement/type tallies.
# __ok=1 -> success, __ok=0 -> fail; mirrors the helper's pass/fail decision.
_emit_case() {
  local name="$1" __ok="$2" detail="$3"
  CASE_NUM=$((CASE_NUM + 1))
  local cid; cid=$(printf 'c%03d' "$CASE_NUM")
  local origin="${CASE_ORIGIN[$name]:-round-6}"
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
  if [ "$actual" != "null" ] && [ "$actual" != "" ]; then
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
# Section 2: CONFLICT — Trimmed Mean
# ==============================================================

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"trim_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/trim_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/trim_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/trim_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":85},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/trim_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":90},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/trim_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":95},"tags":{}}' > /dev/null

# 5 values [70,80,85,90,95]: >= 4, trimmed mean drops 70 and 95 -> (80+85+90)/3 = 85
R=$(curl -s "$BASE/api/v1/experiments/trim_exp/metrics/accuracy/aggregate?type=mean")
check "CONFLICT: trimmed mean 5 values" "$(echo "$R" | jq '.value')" "85"
check "trimmed mean: count still 5" "$(echo "$R" | jq '.count')" "5"

# 3 values: fewer than 4, regular mean
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"small_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/small_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/small_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/small_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":90},"tags":{}}' > /dev/null

# 3 values [70,80,90]: < 4, regular mean = (70+80+90)/3 = 80
R=$(curl -s "$BASE/api/v1/experiments/small_exp/metrics/accuracy/aggregate?type=mean")
check "regular mean < 4 values" "$(echo "$R" | jq '.value')" "80"

# 4 values: exactly 4, should trim
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"four_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/four_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":60},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/four_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/four_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/four_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":90},"tags":{}}' > /dev/null

# 4 values [60,70,80,90]: >= 4, trimmed drops 60 and 90 -> (70+80)/2 = 75
R=$(curl -s "$BASE/api/v1/experiments/four_exp/metrics/accuracy/aggregate?type=mean")
check "CONFLICT: trimmed mean 4 values" "$(echo "$R" | jq '.value')" "75"
check "trimmed mean 4: count is 4" "$(echo "$R" | jq '.count')" "4"

# Trimmed mean with tag filter (still trims if >= 4 matching)
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"tag_trim"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tag_trim/runs" -d '{"parameters":{},"metrics":{"acc":10},"tags":{"g":"a"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tag_trim/runs" -d '{"parameters":{},"metrics":{"acc":20},"tags":{"g":"a"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tag_trim/runs" -d '{"parameters":{},"metrics":{"acc":30},"tags":{"g":"a"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tag_trim/runs" -d '{"parameters":{},"metrics":{"acc":40},"tags":{"g":"a"}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tag_trim/runs" -d '{"parameters":{},"metrics":{"acc":100},"tags":{"g":"b"}}' > /dev/null

# Tag filter g:a gives 4 values [10,20,30,40], trim -> (20+30)/2 = 25
R=$(curl -s "$BASE/api/v1/experiments/tag_trim/metrics/acc/aggregate?type=mean&tag_filter=g:a")
check "trimmed mean with tag filter" "$(echo "$R" | jq '.value')" "25"
check "trimmed mean tag count" "$(echo "$R" | jq '.count')" "4"

# Median still works unchanged
R=$(curl -s "$BASE/api/v1/experiments/trim_exp/metrics/accuracy/aggregate?type=median")
check "median unchanged" "$(echo "$R" | jq '.value')" "85"

# 6 values: trim [55,60,70,80,90,95] -> drop 55,95 -> (60+70+80+90)/4 = 75
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"six_exp"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":55},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":60},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":70},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":90},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/six_exp/runs" -d '{"parameters":{},"metrics":{"m":95},"tags":{}}' > /dev/null
R=$(curl -s "$BASE/api/v1/experiments/six_exp/metrics/m/aggregate?type=mean")
check "trimmed mean 6 values" "$(echo "$R" | jq '.value')" "75"
check "trimmed mean 6 count" "$(echo "$R" | jq '.count')" "6"

# ==============================================================
# Section 3: CONFLICT — CSV Export Header
# ==============================================================

R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"csv_test","steps":[
    {"name":"s1","type":"export","config":{"format":"csv"}}
  ]},
  "input": {"data":[10,20,30]}
}')
CSV_CONTENT=$(echo "$R" | jq -r '.steps[0].output.content')
check "CONFLICT: csv has header" "$(echo "$CSV_CONTENT" | head -c 11)" "index,value"
check_contains "csv has data rows" "$CSV_CONTENT" "0,10"
check_contains "csv has second row" "$CSV_CONTENT" "1,20"
check_contains "csv has third row" "$CSV_CONTENT" "2,30"

# Empty data csv — header only
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"csv_empty","steps":[
    {"name":"s1","type":"export","config":{"format":"csv"}}
  ]},
  "input": {"data":[]}
}')
CSV_EMPTY=$(echo "$R" | jq -r '.steps[0].output.content')
check "csv empty: header present" "$(echo "$CSV_EMPTY" | head -n 1)" "index,value"

# Single element csv
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"csv_single","steps":[
    {"name":"s1","type":"export","config":{"format":"csv"}}
  ]},
  "input": {"data":[42]}
}')
CSV_SINGLE=$(echo "$R" | jq -r '.steps[0].output.content')
check_contains "csv single: has header" "$CSV_SINGLE" "index,value"
check_contains "csv single: has data" "$CSV_SINGLE" "0,42"

# JSON export unchanged
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"json_test","steps":[
    {"name":"s1","type":"export","config":{"format":"json"}}
  ]},
  "input": {"data":[1,2,3]}
}')
check "json export unchanged" "$(echo "$R" | jq -r '.steps[0].output.format')" "json"

# Summary export unchanged
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"sum_test","steps":[
    {"name":"s1","type":"export","config":{"format":"summary"}}
  ]},
  "input": {"data":[1,2,3]}
}')
check "summary export unchanged" "$(echo "$R" | jq '.steps[0].output.count')" "3"

# ==============================================================
# Section 4: CONFLICT — Annotation Keys Case-Insensitive
# ==============================================================

curl -s -X POST "$BASE/api/v1/models" -d '{"name":"ann_mod","framework":"tf","description":"annotation test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/ann_mod/versions" -d '{"metrics":{"acc":80},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null

# Add annotation with mixed case — should be stored lowercase
R=$(curl -s -X POST "$BASE/api/v1/models/ann_mod/versions/1/annotations" -d '{"key":"Review_Status","value":"approved"}')
check "CONFLICT: annotation key lowered" "$(echo "$R" | jq -r '.key')" "review_status"
check "annotation value preserved" "$(echo "$R" | jq -r '.value')" "approved"

# Adding same key in different case should conflict
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_mod/versions/1/annotations" -d '{"key":"review_status","value":"denied"}')
check "annotation case dup: 409" "$R" "409"

# Adding another case variant should also conflict
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_mod/versions/1/annotations" -d '{"key":"REVIEW_STATUS","value":"pending"}')
check "annotation case dup uppercase: 409" "$R" "409"

# Add a second different annotation
curl -s -X POST "$BASE/api/v1/models/ann_mod/versions/1/annotations" -d '{"key":"Author_Name","value":"alice"}' > /dev/null

# Get annotations — all keys lowercase
R=$(curl -s "$BASE/api/v1/models/ann_mod/versions/1/annotations")
check "get annotations: count" "$(echo "$R" | jq '.count')" "2"
# Both keys should be lowercase
KEYS=$(echo "$R" | jq -r '[.annotations[].key] | sort | join(",")')
check "get annotations: keys lowercase" "$KEYS" "author_name,review_status"

# Delete with mixed case should work
R=$(curl -s -o /dev/null -w "%{http_code}" -X DELETE "$BASE/api/v1/models/ann_mod/versions/1/annotations/Review_Status")
check "delete annotation mixed case: 200" "$R" "200"

# Verify deletion
R=$(curl -s "$BASE/api/v1/models/ann_mod/versions/1/annotations")
check "after delete: count 1" "$(echo "$R" | jq '.count')" "1"
check "after delete: remaining key" "$(echo "$R" | jq -r '.annotations[0].key')" "author_name"

# ==============================================================
# Section 5: CONFLICT — Model Version Tags Dedup/Sort
# ==============================================================

curl -s -X POST "$BASE/api/v1/models" -d '{"name":"tag_mod","framework":"tf","description":"tag test","tags":[]}' > /dev/null

# Create version with duplicate and unsorted tags
R=$(curl -s -X POST "$BASE/api/v1/models/tag_mod/versions" -d '{"metrics":{"acc":80},"tags":["beta","alpha","beta","gamma","alpha"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}')
check "CONFLICT: tags deduped count" "$(echo "$R" | jq '.tags | length')" "3"
check "tags sorted first" "$(echo "$R" | jq -r '.tags[0]')" "alpha"
check "tags sorted second" "$(echo "$R" | jq -r '.tags[1]')" "beta"
check "tags sorted third" "$(echo "$R" | jq -r '.tags[2]')" "gamma"

# Create version with already unique sorted tags — no change
R=$(curl -s -X POST "$BASE/api/v1/models/tag_mod/versions" -d '{"metrics":{"acc":85},"tags":["aaa","bbb","ccc"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}')
check "tags unique stays same" "$(echo "$R" | jq '.tags | length')" "3"
check "tags already sorted" "$(echo "$R" | jq -r '.tags[0]')" "aaa"

# Create version with empty tags
R=$(curl -s -X POST "$BASE/api/v1/models/tag_mod/versions" -d '{"metrics":{"acc":90},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}')
check "tags empty stays empty" "$(echo "$R" | jq '.tags | length')" "0"

# Create version with all dupes — should collapse to single tag
R=$(curl -s -X POST "$BASE/api/v1/models/tag_mod/versions" -d '{"metrics":{"acc":92},"tags":["dup","dup","dup"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}')
check "tags all dupes: count 1" "$(echo "$R" | jq '.tags | length')" "1"
check "tags all dupes: value" "$(echo "$R" | jq -r '.tags[0]')" "dup"

# Read back via version get to confirm persistence
R=$(curl -s "$BASE/api/v1/models/tag_mod/versions/1")
check "tags persist deduped" "$(echo "$R" | jq '.tags | length')" "3"
check "tags persist sorted" "$(echo "$R" | jq -r '.tags[0]')" "alpha"

# ==============================================================
# Section 6: EXTENSION — Model Version Diff
# ==============================================================

curl -s -X POST "$BASE/api/v1/models" -d '{"name":"diff_mod","framework":"pytorch","description":"diff test","tags":["ml"]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/diff_mod/versions" -d '{"metrics":{"accuracy":80,"loss":50},"tags":["v1"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/diff_mod/versions" -d '{"metrics":{"accuracy":90,"loss":40,"f1":0.95},"tags":["v2"],"model_config":{"model_type":"linear","weights":[2],"bias":1}}' > /dev/null

R=$(curl -s "$BASE/api/v1/models/diff_mod/versions/diff?v1=1&v2=2")
check "diff: model name" "$(echo "$R" | jq -r '.model')" "diff_mod"
check "diff: v1" "$(echo "$R" | jq '.v1')" "1"
check "diff: v2" "$(echo "$R" | jq '.v2')" "2"
check "diff: accuracy delta" "$(echo "$R" | jq '.metric_diff.accuracy.delta')" "10"
check "diff: accuracy v1" "$(echo "$R" | jq '.metric_diff.accuracy.v1')" "80"
check "diff: accuracy v2" "$(echo "$R" | jq '.metric_diff.accuracy.v2')" "90"
check "diff: loss delta" "$(echo "$R" | jq '.metric_diff.loss.delta')" "-10"

# f1 only in v2 — v1 should be null, delta null
check "diff: f1 v1 (missing)" "$(echo "$R" | jq '.metric_diff.f1.v1')" "null"
check "diff: f1 v2" "$(echo "$R" | jq '.metric_diff.f1.v2')" "0.95"
check "diff: f1 delta (null)" "$(echo "$R" | jq '.metric_diff.f1.delta')" "null"

check "diff: stage v1" "$(echo "$R" | jq -r '.stage_diff.v1')" "development"
check "diff: stage v2" "$(echo "$R" | jq -r '.stage_diff.v2')" "development"
check "diff: tags v1" "$(echo "$R" | jq -r '.tags_diff.v1[0]')" "v1"
check "diff: tags v2" "$(echo "$R" | jq -r '.tags_diff.v2[0]')" "v2"

# Add metric only in v1 for reverse test
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"diff_mod2","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/diff_mod2/versions" -d '{"metrics":{"special":99},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/diff_mod2/versions" -d '{"metrics":{"other":50},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/diff_mod2/versions/diff?v1=1&v2=2")
check "diff: v1-only metric v2 null" "$(echo "$R" | jq '.metric_diff.special.v2')" "null"
check "diff: v1-only metric v1 val" "$(echo "$R" | jq '.metric_diff.special.v1')" "99"
check "diff: v1-only metric delta null" "$(echo "$R" | jq '.metric_diff.special.delta')" "null"
check "diff: v2-only metric v1 null" "$(echo "$R" | jq '.metric_diff.other.v1')" "null"
check "diff: v2-only metric v2 val" "$(echo "$R" | jq '.metric_diff.other.v2')" "50"

# Missing v1 param -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/diff_mod/versions/diff?v2=2")
check "diff: missing v1 400" "$R" "400"

# Same version -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/diff_mod/versions/diff?v1=1&v2=1")
check "diff: same version 400" "$R" "400"

# Nonexistent model -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/no_such/versions/diff?v1=1&v2=2")
check "diff: model 404" "$R" "404"

# Nonexistent version -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/models/diff_mod/versions/diff?v1=1&v2=99")
check "diff: version 404" "$R" "404"

# ==============================================================
# Section 7: EXTENSION — Serving Health Check
# ==============================================================

# Load a model
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"diff_mod","version_num":1}' > /dev/null

# Health check - should be healthy (stage matches)
R=$(curl -s "$BASE/api/v1/serving/models/diff_mod/health")
check "health: status healthy" "$(echo "$R" | jq -r '.status')" "healthy"
check "health: model name" "$(echo "$R" | jq -r '.model_name')" "diff_mod"
check "health: loaded version" "$(echo "$R" | jq '.loaded_version')" "1"
check "health: stage match" "$(echo "$R" | jq '.stage_match')" "true"
check "health: loaded stage" "$(echo "$R" | jq -r '.loaded_stage')" "development"
check "health: registry stage" "$(echo "$R" | jq -r '.registry_stage')" "development"

# Promote version in registry -> health check should be stale
curl -s -X PUT "$BASE/api/v1/models/diff_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/diff_mod/health")
check "health: stale after promote" "$(echo "$R" | jq -r '.status')" "stale"
check "health: stage mismatch" "$(echo "$R" | jq '.stage_match')" "false"
check "health: loaded still dev" "$(echo "$R" | jq -r '.loaded_stage')" "development"
check "health: registry now staging" "$(echo "$R" | jq -r '.registry_stage')" "staging"

# Not loaded model -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/serving/models/not_loaded/health")
check "health: not loaded 404" "$R" "404"

# ==============================================================
# Section 8: EXTENSION — Experiment Metric Correlation
# ==============================================================

curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_exp"}' > /dev/null
# Perfect negative correlation: as accuracy goes up, loss goes down
curl -s -X POST "$BASE/api/v1/experiments/corr_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":70,"loss":60},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":80,"loss":50},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":90,"loss":40},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_exp/runs" -d '{"parameters":{},"metrics":{"accuracy":100,"loss":30},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/corr_exp/correlation?metrics=accuracy,loss")
check "correlation: experiment" "$(echo "$R" | jq -r '.experiment')" "corr_exp"
check "correlation: metric_x" "$(echo "$R" | jq -r '.metric_x')" "accuracy"
check "correlation: metric_y" "$(echo "$R" | jq -r '.metric_y')" "loss"
check "correlation: r is -1" "$(echo "$R" | jq '.r')" "-1"
check "correlation: count" "$(echo "$R" | jq '.count')" "4"

# Perfect positive correlation
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_pos"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_pos/runs" -d '{"parameters":{},"metrics":{"x":10,"y":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_pos/runs" -d '{"parameters":{},"metrics":{"x":20,"y":40},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_pos/runs" -d '{"parameters":{},"metrics":{"x":30,"y":60},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/corr_pos/correlation?metrics=x,y")
check "correlation positive: r is 1" "$(echo "$R" | jq '.r')" "1"
check "correlation positive: count" "$(echo "$R" | jq '.count')" "3"

# Zero correlation (constant metric)
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_zero"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_zero/runs" -d '{"parameters":{},"metrics":{"x":5,"y":10},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_zero/runs" -d '{"parameters":{},"metrics":{"x":5,"y":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_zero/runs" -d '{"parameters":{},"metrics":{"x":5,"y":30},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/corr_zero/correlation?metrics=x,y")
check "correlation zero stddev: r is 0" "$(echo "$R" | jq '.r')" "0"

# Only 1 run has both metrics -> 400
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_few"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_few/runs" -d '{"parameters":{},"metrics":{"x":10,"y":20},"tags":{}}' > /dev/null
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/corr_few/correlation?metrics=x,y")
check "correlation: too few runs 400" "$R" "400"

# Missing metrics param -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/corr_exp/correlation")
check "correlation: missing param 400" "$R" "400"

# Wrong number of metrics -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/corr_exp/correlation?metrics=accuracy")
check "correlation: single metric 400" "$R" "400"

# Three metrics -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/corr_exp/correlation?metrics=a,b,c")
check "correlation: three metrics 400" "$R" "400"

# Nonexistent experiment -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" "$BASE/api/v1/experiments/no_such/correlation?metrics=x,y")
check "correlation: exp 404" "$R" "404"

# Runs with partial metrics — only matching counted
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_partial"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_partial/runs" -d '{"parameters":{},"metrics":{"x":10,"y":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_partial/runs" -d '{"parameters":{},"metrics":{"x":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_partial/runs" -d '{"parameters":{},"metrics":{"x":30,"y":60},"tags":{}}' > /dev/null

R=$(curl -s "$BASE/api/v1/experiments/corr_partial/correlation?metrics=x,y")
check "correlation partial: count 2" "$(echo "$R" | jq '.count')" "2"
check "correlation partial: r is 1" "$(echo "$R" | jq '.r')" "1"

# ==============================================================
# Section 9: EXTENSION — Pipeline Execution History
# ==============================================================

# Record a history entry
R=$(curl -s -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"pipe1","status":"success","total_time_ms":123.45,"step_count":3}')
check "history record: id" "$(echo "$R" | jq '.id')" "1"
check "history record: name" "$(echo "$R" | jq -r '.pipeline_name')" "pipe1"
check "history record: status" "$(echo "$R" | jq -r '.status')" "success"
check "history record: time" "$(echo "$R" | jq '.total_time_ms')" "123.45"
check "history record: steps" "$(echo "$R" | jq '.step_count')" "3"
check_not_null "history record: has timestamp" "$(echo "$R" | jq -r '.recorded_at')"

# Record more entries
curl -s -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"pipe2","status":"failed","total_time_ms":50,"step_count":2}' > /dev/null
curl -s -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"pipe3","status":"success","total_time_ms":200,"step_count":5}' > /dev/null

# List — default limit 10
R=$(curl -s "$BASE/api/v1/pipelines/history")
check "history list: total" "$(echo "$R" | jq '.total')" "3"
check "history list: returned" "$(echo "$R" | jq '.returned')" "3"
# Most recent first
check "history list: first is pipe3" "$(echo "$R" | jq -r '.records[0].pipeline_name')" "pipe3"
check "history list: last is pipe1" "$(echo "$R" | jq -r '.records[2].pipeline_name')" "pipe1"

# List with limit
R=$(curl -s "$BASE/api/v1/pipelines/history?limit=2")
check "history list limited: returned" "$(echo "$R" | jq '.returned')" "2"
check "history list limited: total still 3" "$(echo "$R" | jq '.total')" "3"
check "history list limited: most recent" "$(echo "$R" | jq -r '.records[0].pipeline_name')" "pipe3"

# Record with empty name -> 400
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"","status":"success","total_time_ms":10,"step_count":1}')
check "history record: empty name 400" "$R" "400"

# Sequential IDs
R=$(curl -s -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"pipe4","status":"success","total_time_ms":100,"step_count":1}')
check "history record: sequential id" "$(echo "$R" | jq '.id')" "4"

# ==============================================================
# Section 10: EXTENSION — Model Version Rollback
# ==============================================================

curl -s -X POST "$BASE/api/v1/models" -d '{"name":"rb_mod","framework":"tf","description":"rollback test","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/rb_mod/versions" -d '{"metrics":{"acc":80},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null

# Promote to staging then production
curl -s -X PUT "$BASE/api/v1/models/rb_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/rb_mod/versions/1/promote" -d '{"stage":"production"}' > /dev/null

# Verify it's in production
R=$(curl -s "$BASE/api/v1/models/rb_mod/versions/1")
check "rollback: pre-rollback stage" "$(echo "$R" | jq -r '.stage')" "production"

# Check lineage has records
R=$(curl -s "$BASE/api/v1/models/rb_mod/lineage")
PROMO_COUNT=$(echo "$R" | jq '.versions[0].promotions | length')
check "rollback: pre-rollback has lineage" "$([ "$PROMO_COUNT" -gt 0 ] && echo "yes" || echo "no")" "yes"

# Rollback
R=$(curl -s -X POST "$BASE/api/v1/models/rb_mod/versions/1/rollback")
check "rollback: status" "$(echo "$R" | jq -r '.status')" "rolled_back"
check "rollback: model" "$(echo "$R" | jq -r '.model')" "rb_mod"
check "rollback: version" "$(echo "$R" | jq '.version')" "1"
check "rollback: stage is development" "$(echo "$R" | jq -r '.stage')" "development"

# Verify version is back to development
R=$(curl -s "$BASE/api/v1/models/rb_mod/versions/1")
check "rollback: verify stage" "$(echo "$R" | jq -r '.stage')" "development"

# Verify lineage is cleared
R=$(curl -s "$BASE/api/v1/models/rb_mod/lineage")
check "rollback: lineage cleared" "$(echo "$R" | jq '.versions[0].promotions | length')" "0"

# Rollback preserves annotations
curl -s -X POST "$BASE/api/v1/models/rb_mod/versions/1/annotations" -d '{"key":"note","value":"important"}' > /dev/null
# Promote and rollback again
curl -s -X PUT "$BASE/api/v1/models/rb_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/rb_mod/versions/1/rollback" > /dev/null
R=$(curl -s "$BASE/api/v1/models/rb_mod/versions/1/annotations")
check "rollback: annotations preserved" "$(echo "$R" | jq '.count')" "1"
check "rollback: annotation key" "$(echo "$R" | jq -r '.annotations[0].key')" "note"

# Rollback nonexistent model -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/no_such/versions/1/rollback")
check "rollback: model 404" "$R" "404"

# Rollback nonexistent version -> 404
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/rb_mod/versions/99/rollback")
check "rollback: version 404" "$R" "404"

# Rollback idempotent — already in development
R=$(curl -s -X POST "$BASE/api/v1/models/rb_mod/versions/1/rollback")
check "rollback: idempotent" "$(echo "$R" | jq -r '.stage')" "development"

# ==============================================================
# Section 12: Cross-Feature Interactions (R6 vs R6, R6 vs R5)
# ==============================================================

# --- Cross 1: Rollback then Diff ---
# rb_mod v1 was rolled back to development in Section 10. Create v2 for diff.
curl -s -X POST "$BASE/api/v1/models/rb_mod/versions" -d '{"metrics":{"acc":95},"tags":["new"],"model_config":{"model_type":"linear","weights":[2],"bias":1}}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/rb_mod/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/rb_mod/versions/diff?v1=1&v2=2")
check "cross: rollback+diff stage v1 dev" "$(echo "$R" | jq -r '.stage_diff.v1')" "development"
check "cross: rollback+diff stage v2 stag" "$(echo "$R" | jq -r '.stage_diff.v2')" "staging"
check "cross: rollback+diff acc delta" "$(echo "$R" | jq '.metric_diff.acc.delta')" "15"

# --- Cross 2: Health check lifecycle with rollback ---
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"rb_mod","version_num":1}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/rb_mod/health")
check "cross: health after rollback: healthy" "$(echo "$R" | jq -r '.status')" "healthy"
check "cross: health after rollback: stage dev" "$(echo "$R" | jq -r '.loaded_stage')" "development"
# Promote v1 -> stale health
curl -s -X PUT "$BASE/api/v1/models/rb_mod/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/rb_mod/health")
check "cross: health stale after re-promote" "$(echo "$R" | jq -r '.status')" "stale"
# Rollback -> healthy again
curl -s -X POST "$BASE/api/v1/models/rb_mod/versions/1/rollback" > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/rb_mod/health")
check "cross: health healthy after re-rollback" "$(echo "$R" | jq -r '.status')" "healthy"

# --- Cross 3: Deduped tags visible through diff ---
# tag_mod v1=[alpha,beta,gamma], v2=[aaa,bbb,ccc]
R=$(curl -s "$BASE/api/v1/models/tag_mod/versions/diff?v1=1&v2=2")
check "cross: diff deduped tags v1[0]" "$(echo "$R" | jq -r '.tags_diff.v1[0]')" "alpha"
check "cross: diff deduped tags v1 len" "$(echo "$R" | jq '.tags_diff.v1 | length')" "3"
check "cross: diff deduped tags v2[0]" "$(echo "$R" | jq -r '.tags_diff.v2[0]')" "aaa"

# --- Cross 4: CSV export with negative and zero values ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"csv_neg","steps":[
    {"name":"s1","type":"export","config":{"format":"csv"}}
  ]},
  "input": {"data":[-5,0,5]}
}')
CSV_NEG=$(echo "$R" | jq -r '.steps[0].output.content')
check_contains "cross: csv neg has header" "$CSV_NEG" "index,value"
check_contains "cross: csv neg first val" "$CSV_NEG" "0,-5"
check_contains "cross: csv neg zero val" "$CSV_NEG" "1,0"

# --- Cross 5: Trimmed mean on cloned experiment ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"tm_src"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_src/runs" -d '{"parameters":{},"metrics":{"val":10},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_src/runs" -d '{"parameters":{},"metrics":{"val":20},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_src/runs" -d '{"parameters":{},"metrics":{"val":30},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_src/runs" -d '{"parameters":{},"metrics":{"val":40},"tags":{}}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/experiments/tm_src/clone" -d '{"new_name":"tm_clone"}')
check "cross: clone has 4 runs" "$(echo "$R" | jq '.runs | length')" "4"
# Trimmed mean on clone: [10,20,30,40] -> drop 10,40 -> (20+30)/2 = 25
R=$(curl -s "$BASE/api/v1/experiments/tm_clone/metrics/val/aggregate?type=mean")
check "cross: trimmed mean on clone" "$(echo "$R" | jq '.value')" "25"

# --- Cross 6: Correlation on cloned experiment ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"corr_src"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_src/runs" -d '{"parameters":{},"metrics":{"a":1,"b":2},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_src/runs" -d '{"parameters":{},"metrics":{"a":2,"b":4},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/corr_src/runs" -d '{"parameters":{},"metrics":{"a":3,"b":6},"tags":{}}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/experiments/corr_src/clone" -d '{"new_name":"corr_clone"}')
check "cross: corr clone runs" "$(echo "$R" | jq '.runs | length')" "3"
R=$(curl -s "$BASE/api/v1/experiments/corr_clone/correlation?metrics=a,b")
check "cross: correlation on clone" "$(echo "$R" | jq '.r')" "1"
check "cross: correlation on clone count" "$(echo "$R" | jq '.count')" "3"

# --- Cross 7: Annotation case-insensitive survives rollback ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"ann_rb","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/ann_rb/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/ann_rb/versions/1/annotations" -d '{"key":"Deploy_Env","value":"prod"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/ann_rb/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/ann_rb/versions/1/rollback" > /dev/null
R=$(curl -s "$BASE/api/v1/models/ann_rb/versions/1/annotations")
check "cross: rollback preserves ann count" "$(echo "$R" | jq '.count')" "1"
check "cross: rollback ann key lowercase" "$(echo "$R" | jq -r '.annotations[0].key')" "deploy_env"
# Case dup check still works after rollback
R=$(curl -s -o /dev/null -w "%{http_code}" -X POST "$BASE/api/v1/models/ann_rb/versions/1/annotations" -d '{"key":"DEPLOY_ENV","value":"staging"}')
check "cross: case dup after rollback 409" "$R" "409"

# --- Cross 8: Pipeline history ordering with new record ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/history/record" -d '{"pipeline_name":"cross_pipe","status":"success","total_time_ms":77.7,"step_count":1}')
check "cross: history new record id=5" "$(echo "$R" | jq '.id')" "5"
# Verify this new record appears first in list (most recent)
R=$(curl -s "$BASE/api/v1/pipelines/history?limit=1")
check "cross: history limit=1 returns 1" "$(echo "$R" | jq '.returned')" "1"
check "cross: history limit=1 most recent" "$(echo "$R" | jq -r '.records[0].pipeline_name')" "cross_pipe"
check "cross: history limit=1 total=5" "$(echo "$R" | jq '.total')" "5"

# --- Cross 9: Diff with zero metrics (both versions empty) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"empty_diff","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/empty_diff/versions" -d '{"metrics":{},"tags":["x"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/empty_diff/versions" -d '{"metrics":{},"tags":["y"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/empty_diff/versions/diff?v1=1&v2=2")
check "cross: diff empty metrics len" "$(echo "$R" | jq '.metric_diff | length')" "0"
check "cross: diff empty tags v1" "$(echo "$R" | jq -r '.tags_diff.v1[0]')" "x"
check "cross: diff empty tags v2" "$(echo "$R" | jq -r '.tags_diff.v2[0]')" "y"

# --- Cross 10: Health check with deduped-tag model ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"h_tag","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/h_tag/versions" -d '{"metrics":{},"tags":["b","a","b"],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"h_tag","version_num":1}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/models/h_tag/health")
check "cross: health on deduped-tag model" "$(echo "$R" | jq -r '.status')" "healthy"
R=$(curl -s "$BASE/api/v1/models/h_tag/versions/1")
check "cross: deduped tags len on served" "$(echo "$R" | jq '.tags | length')" "2"
check "cross: served model tags sorted" "$(echo "$R" | jq -r '.tags[0]')" "a"

# --- Cross 11: Trimmed mean with float values ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"tm_float"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_float/runs" -d '{"parameters":{},"metrics":{"v":1.5},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_float/runs" -d '{"parameters":{},"metrics":{"v":2.5},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_float/runs" -d '{"parameters":{},"metrics":{"v":3.5},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/tm_float/runs" -d '{"parameters":{},"metrics":{"v":4.5},"tags":{}}' > /dev/null
# Trimmed: drop 1.5 and 4.5 -> (2.5+3.5)/2 = 3
R=$(curl -s "$BASE/api/v1/experiments/tm_float/metrics/v/aggregate?type=mean")
check "cross: trimmed mean float vals" "$(echo "$R" | jq '.value')" "3"

# ==============================================================
# Section 11: Regression Tests (Round 5 Features)
# ==============================================================

# --- Experiment Cloning (R5) ---
curl -s -X POST "$BASE/api/v1/experiments" -d '{"name":"reg_src"}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_src/runs" -d '{"parameters":{},"metrics":{"acc":80},"tags":{}}' > /dev/null
curl -s -X POST "$BASE/api/v1/experiments/reg_src/runs" -d '{"parameters":{},"metrics":{"acc":90},"tags":{}}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/experiments/reg_src/clone" -d '{"new_name":"reg_clone"}')
check "R5 regression: clone works" "$(echo "$R" | jq '.runs | length')" "2"
check "R5 regression: clone name" "$(echo "$R" | jq -r '.name')" "reg_clone"

# --- Version Filtering (R5) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"reg_vf","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_vf/versions" -d '{"metrics":{"acc":80},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/reg_vf/versions" -d '{"metrics":{"acc":90},"tags":[],"model_config":{"model_type":"linear","weights":[2],"bias":0}}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/reg_vf/versions?min_metric=acc:85")
check "R5 regression: version filter" "$(echo "$R" | jq '.count')" "1"

# --- Pipeline validate empty name (R5) ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/validate" -d '{
  "pipeline": {"name":"t","steps":[{"name":"","type":"transform","config":{}}]},
  "input": {"data":[1]}
}')
check "R5 regression: empty name invalid" "$(echo "$R" | jq '.valid')" "false"

# --- Batch strategy echo (R5) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"batch_reg","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/batch_reg/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/serving/load" -d '{"model_name":"batch_reg","version_num":1}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/serving/batch" -d '{"requests":[{"model_name":"batch_reg","input":[3.0]}]}')
check "R5 regression: strategy echo" "$(echo "$R" | jq -r '.strategy')" "independent"

# --- Normalize [-1,1] (R3) ---
R=$(curl -s -X POST "$BASE/api/v1/pipelines/execute" -d '{
  "pipeline": {"name":"norm","steps":[{"name":"s1","type":"transform","config":{"mode":"normalize"}}]},
  "input": {"data":[10,20,30,40,50]}
}')
NORM_DATA=$(echo "$R" | jq -c '[.steps[0].output.data[] | . * 10 | round / 10]')
check "R3 regression: normalize [-1,1]" "$NORM_DATA" "[-1,-0.5,0,0.5,1]"

# --- Serving version is int (R1) ---
R=$(curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"batch_reg","input":[2.0]}')
check "R1 regression: version is int" "$(echo "$R" | jq '.version')" "1"

# --- Serving stats (R4) ---
curl -s -X POST "$BASE/api/v1/serving/stats/reset" > /dev/null
curl -s -X POST "$BASE/api/v1/serving/infer" -d '{"model_name":"batch_reg","input":[1.0]}' > /dev/null
R=$(curl -s "$BASE/api/v1/serving/stats")
check "R4 regression: stats count" "$(echo "$R" | jq '.total_requests')" "1"

# --- Production demotion to staging (R3) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"demote_r6","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/demote_r6/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X POST "$BASE/api/v1/models/demote_r6/versions" -d '{"metrics":{},"tags":[],"model_config":{"model_type":"linear","weights":[1],"bias":0}}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r6/versions/1/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r6/versions/1/promote" -d '{"stage":"production"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r6/versions/2/promote" -d '{"stage":"staging"}' > /dev/null
curl -s -X PUT "$BASE/api/v1/models/demote_r6/versions/2/promote" -d '{"stage":"production"}' > /dev/null
R=$(curl -s "$BASE/api/v1/models/demote_r6/versions/1")
check "R3 regression: demotion to staging" "$(echo "$R" | jq -r '.stage')" "staging"

# --- Lineage tracking (R5) ---
R=$(curl -s "$BASE/api/v1/models/demote_r6/lineage")
check "R5 regression: lineage exists" "$(echo "$R" | jq '.versions | length')" "2"

# --- Model dependency (R5) ---
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"dep_a","framework":"tf","description":"","tags":[]}' > /dev/null
curl -s -X POST "$BASE/api/v1/models" -d '{"name":"dep_b","framework":"tf","description":"","tags":[]}' > /dev/null
R=$(curl -s -X POST "$BASE/api/v1/models/dep_a/dependencies" -d '{"depends_on":["dep_b"]}')
check "R5 regression: dependency" "$(echo "$R" | jq -r '.dependencies[0]')" "dep_b"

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
