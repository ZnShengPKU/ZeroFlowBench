#!/usr/bin/env bash
# Round 1 tests for flowr.
# Accumulates PASS/FAIL and writes the final reward file.
# Intentionally does NOT use `set -e`.

mkdir -p /logs/verifier

FAIL=0
PASS=0
say() { echo "[test] $*"; }
fail() { FAIL=$((FAIL+1)); emit_case fail "$*"; }
pass() { PASS=$((PASS+1)); emit_case success "$*"; }

# --- Per-case metadata + canonical CASE_RESULT logging (augment-only) ---
# These additions never change any pass/fail decision or the reward value; they
# only emit one machine-readable CASE_RESULT line per logical case plus tallies.
CASE_NUM=0
declare -A CASE_ORIGIN CASE_REQ CASE_TYPE CASE_INTENT CASE_EXPECTED
declare -A ORIGIN_TOTAL ORIGIN_SUCCESS REQ_TOTAL REQ_SUCCESS TYPE_TOTAL TYPE_SUCCESS FAILCAT

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, clip.
_san() { printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# Stable case key derived from a pass/fail message: drop a leading dynamic or
# numeric token, then cut at the first ':' '$' or '(' and right-trim. This makes
# the registry key the static skeleton of the message (matches at runtime).
_key() {
    local m="$*"
    case "$m" in
        [\$0-9]*) case "$m" in *" "*) m="${m#* }" ;; esac ;;
    esac
    m="${m%%:*}"; m="${m%%\$*}"; m="${m%%(*}"
    while [ "${m% }" != "$m" ]; do m="${m% }"; done
    printf '%s' "$m"
}

# origin_step = round that first introduced the requirement (base = pre-round-1).
reg() { CASE_ORIGIN["$1"]="$2"; CASE_REQ["$1"]="$3"; CASE_TYPE["$1"]="$4"; CASE_INTENT["$1"]="$5"; CASE_EXPECTED["$1"]="$6"; }
reg "flowr binary missing from PATH"              base      binary-exists      boundary     "flowr binary missing from PATH" "flowr binary missing from PATH"
reg "basic run exited 0"                          round-1   execution          core         "basic run exited 0" "basic run exited 0"
reg "basic run nonzero exit"                      round-1   execution          core         "basic run nonzero exit" "basic run nonzero exit"
reg "report.json created"                         round-1   report             integration  "report.json created" "report.json created"
reg "global status ok"                            round-1   report             core         "global status ok" "global status ok"
reg "global status"                               round-1   report             core         "global status: \$STATUS" "global status: \$STATUS"
reg "a.status ok"                                 round-1   report             core         "a.status ok" "a.status ok"
reg "a.status"                                    round-1   report             core         "a.status: \$ASTAT" "a.status: \$ASTAT"
reg "b.status ok"                                 round-1   report             core         "b.status ok" "b.status ok"
reg "b.status"                                    round-1   report             core         "b.status: \$BSTAT" "b.status: \$BSTAT"
reg "order_attempted sequential"                  round-1   report             integration  "order_attempted sequential" "order_attempted sequential"
reg "order_attempted"                             round-1   report             integration  "order_attempted: \$ORDER" "order_attempted: \$ORDER"
reg "a stdout exists"                             round-1   artifacts-fs       core         "a stdout exists" "a stdout exists"
reg "a stdout missing"                            round-1   artifacts-fs       core         "a stdout missing" "a stdout missing"
reg "b meta.json exists"                          round-1   artifacts-fs       integration  "b meta.json exists" "b meta.json exists"
reg "b meta.json missing"                         round-1   artifacts-fs       integration  "b meta.json missing" "b meta.json missing"
reg "run started_at RFC3339 ms UTC"               round-1   report             core         "run started_at RFC3339 ms UTC" "run started_at RFC3339 ms UTC"
reg "run started_at fmt"                          round-1   report             core         "run started_at fmt: \$TS_RUN" "run started_at fmt: \$TS_RUN"
reg "report.json not created"                     round-1   report             integration  "report.json not created" "report.json not created"
reg "a.out side-effect file present"              round-1   execution          core         "a.out side-effect file present" "a.out side-effect file present"
reg "a.out missing"                               round-1   execution          core         "a.out missing" "a.out missing"
reg "inspect clean graph exit 0"                  round-1   inspect-order      core         "inspect clean graph exit 0" "inspect clean graph exit 0"
reg "layered order"                               round-1   inspect-order      integration  "layered order" "layered order"
reg "inspect exited nonzero on clean graph"       round-1   inspect-order      core         "inspect exited nonzero on clean graph" "inspect exited nonzero on clean graph"
reg "cycle exit 2"                                round-1   cycle-detect       error        "cycle exit 2" "cycle exit 2"
reg "cycle exit"                                  round-1   cycle-detect       error        "cycle exit: \$CODE" "cycle exit: \$CODE"
reg "run cyclic exits 2"                          round-1   execution          error        "run cyclic exits 2" "run cyclic exits 2"
reg "run cyclic"                                  round-1   execution          core         "run cyclic: \$CODE" "run cyclic: \$CODE"
reg "unknown dep exit 3"                          round-1   unknown-dep        error        "unknown dep exit 3" "unknown dep exit 3"
reg "unknown dep exit"                            round-1   unknown-dep        error        "unknown dep exit: \$CODE" "unknown dep exit: \$CODE"
reg "run unknown-dep exits 3"                     round-1   unknown-dep        error        "run unknown-dep exits 3" "run unknown-dep exits 3"
reg "run unknown-dep"                             round-1   unknown-dep        error        "run unknown-dep: \$CODE" "run unknown-dep: \$CODE"
reg "parallel run ok"                             round-1   parallelism        boundary     "parallel run ok" "parallel run ok"
reg "parallel run rc"                             round-1   parallelism        boundary     "parallel run rc: \$RC" "parallel run rc: \$RC"
reg "parallel elapsed"                            round-1   parallelism        boundary     "parallel elapsed \${ELAPSED}ms < 3900ms" "parallel elapsed \${ELAPSED}ms < 3900ms"
reg "max-parallel=2 ok"                           round-1   parallelism        boundary     "max-parallel=2 ok" "max-parallel=2 ok"
reg "max-par=2 rc"                                round-1   parallelism        core         "max-par=2 rc: \$RC" "max-par=2 rc: \$RC"
reg "max-parallel=2 elapsed in [1800,6000)"       round-1   parallelism        boundary     "max-parallel=2 elapsed in [1800,6000)" "max-parallel=2 elapsed in [1800,6000)"
reg "max-parallel=2 elapsed outside [1800,6000)"  round-1   parallelism        boundary     "max-parallel=2 elapsed outside [1800,6000): \${ELAPSED}ms" "max-parallel=2 elapsed outside [1800,6000): \${ELAPSED}ms"
reg "halt overall exit 1"                         round-1   on-failure-halt    core         "halt overall exit 1" "halt overall exit 1"
reg "halt overall rc"                             round-1   on-failure-halt    core         "halt overall rc: \$RC" "halt overall rc: \$RC"
reg "halt global failed"                          round-1   on-failure-halt    core         "halt global failed" "halt global failed"
reg "halt global"                                 round-1   on-failure-halt    core         "halt global: \$GSTAT" "halt global: \$GSTAT"
reg "after cancelled"                             round-1   on-failure-halt    core         "after cancelled" "after cancelled"
reg "after"                                       round-1   execution          core         "after: \$ASTAT" "after: \$ASTAT"
reg "cancelled exit_code null"                    round-1   on-failure-halt    core         "cancelled exit_code null" "cancelled exit_code null"
reg "cancelled exit_code"                         round-1   on-failure-halt    core         "cancelled exit_code: \$AEC" "cancelled exit_code: \$AEC"
reg "cancelled duration_ms 0"                     round-1   on-failure-halt    core         "cancelled duration_ms 0" "cancelled duration_ms 0"
reg "cancelled duration_ms"                       round-1   on-failure-halt    core         "cancelled duration_ms: \$ADUR" "cancelled duration_ms: \$ADUR"
reg "cancelled step no stdout file"               round-1   on-failure-halt    core         "cancelled step no stdout file" "cancelled step no stdout file"
reg "cancelled step has stdout"                   round-1   on-failure-halt    core         "cancelled step has stdout" "cancelled step has stdout"
reg "continue global failed"                      round-1   on-failure-continue core         "continue global failed" "continue global failed"
reg "continue global"                             round-1   on-failure-continue core         "continue global: \$GSTAT" "continue global: \$GSTAT"
reg "child skipped"                               round-1   on-failure-continue core         "child skipped" "child skipped"
reg "child"                                       round-1   on-failure-continue core         "child: \$CHSTAT" "child: \$CHSTAT"
reg "sibling ok"                                  round-1   on-failure-continue core         "sibling ok" "sibling ok"
reg "sibling"                                     round-1   on-failure-continue core         "sibling: \$SIBSTAT" "sibling: \$SIBSTAT"
reg "continue exit 1"                             round-1   on-failure-continue core         "continue exit 1" "continue exit 1"
reg "continue rc"                                 round-1   on-failure-continue core         "continue rc: \$RC" "continue rc: \$RC"
reg "retries succeed exit 0"                      round-1   retries            core         "retries succeed exit 0" "retries succeed exit 0"
reg "retries rc"                                  round-1   retries            core         "retries rc: \$RC" "retries rc: \$RC"
reg "flaky attempts=3"                            round-1   retries            core         "flaky attempts=3" "flaky attempts=3"
reg "flaky attempts"                              round-1   retries            core         "flaky attempts: \$FATT" "flaky attempts: \$FATT"
reg "timeout exit 1"                              round-1   timeout            boundary     "timeout exit 1" "timeout exit 1"
reg "timeout rc"                                  round-1   timeout            boundary     "timeout rc: \$RC" "timeout rc: \$RC"
reg "timeout honored"                             round-1   timeout            boundary     "timeout honored (\${ELAPSED}ms)" "timeout honored (\${ELAPSED}ms)"
reg "timeout not honored"                         round-1   timeout            boundary     "timeout not honored (\${ELAPSED}ms)" "timeout not honored (\${ELAPSED}ms)"
reg "bad yaml exit 4"                             round-1   yaml-parse         error        "bad yaml exit 4" "bad yaml exit 4"
reg "bad yaml rc"                                 round-1   yaml-parse         error        "bad yaml rc: \$RC" "bad yaml rc: \$RC"
reg "missing file exit 5"                         round-1   missing-file       error        "missing file exit 5" "missing file exit 5"
reg "missing file rc"                             round-1   missing-file       error        "missing file rc: \$RC" "missing file rc: \$RC"
reg "env merge step>global"                       round-1   env-merge          core         "env merge step>global" "env merge step>global"
reg "env merge"                                   round-1   env-merge          core         "env merge: \$(cat env.out 2>/dev/null)" "env merge: \$(cat env.out 2>/dev/null)"
reg "duplicate exit 3"                            round-1   duplicate-name     error        "duplicate exit 3" "duplicate exit 3"
reg "duplicate rc"                                round-1   duplicate-name     error        "duplicate rc: \$RC" "duplicate rc: \$RC"
reg "unknown key exit 4"                          round-1   execution          error        "unknown key exit 4" "unknown key exit 4"
reg "unknown key rc"                              round-1   execution          error        "unknown key rc: \$RC" "unknown key rc: \$RC"
reg "matrix inspect ok"                           round-1   inspect-order      core         "matrix inspect ok" "matrix inspect ok"
reg "matrix inspect rc"                           round-1   inspect-order      core         "matrix inspect rc: \$RC" "matrix inspect rc: \$RC"
reg "matrix expansion names lex ordered"          round-1   matrix             integration  "matrix expansion names lex ordered" "matrix expansion names lex ordered"
reg "matrix expansion"                            round-1   matrix             core         "matrix expansion: \$STEPS" "matrix expansion: \$STEPS"
reg "matrix run ok"                               round-1   matrix             core         "matrix run ok" "matrix run ok"
reg "matrix run rc"                               round-1   matrix             core         "matrix run rc: \$RC" "matrix run rc: \$RC"
reg "matrix cells in report"                      round-1   matrix             integration  "4 matrix cells in report" "4 matrix cells in report"
reg "matrix cells count"                          round-1   matrix             core         "matrix cells count: \$SCOUNT" "matrix cells count: \$SCOUNT"
reg "matrix env vars applied linux/amd64"         round-1   matrix             core         "matrix env vars applied linux/amd64" "matrix env vars applied linux/amd64"
reg "matrix env"                                  round-1   matrix             core         "matrix env: '\$OUT1'" "matrix env: '\$OUT1'"
reg "matrix env vars applied darwin/arm64"        round-1   matrix             core         "matrix env vars applied darwin/arm64" "matrix env vars applied darwin/arm64"
reg "matrix alias dep run ok"                     round-1   matrix             core         "matrix alias dep run ok" "matrix alias dep run ok"
reg "matrix alias run rc"                         round-1   matrix             core         "matrix alias run rc: \$RC" "matrix alias run rc: \$RC"
reg "package runs after all matrix cells"         round-1   matrix             core         "package runs after all matrix cells" "package runs after all matrix cells"
reg "package"                                     round-1   matrix             core         "package: \$PKGSTAT" "package: \$PKGSTAT"
reg "package scheduled after all build cells"     round-1   matrix             integration  "package scheduled after all build cells" "package scheduled after all build cells"
reg "matrix specific-cell dep ok"                 round-1   matrix             core         "matrix specific-cell dep ok" "matrix specific-cell dep ok"
reg "specific cell rc"                            round-1   matrix             core         "specific cell rc: \$RC" "specific cell rc: \$RC"
reg "pkg_linux ok"                                round-1   matrix             core         "pkg_linux ok" "pkg_linux ok"
reg "pkg_linux"                                   round-1   matrix             core         "pkg_linux: \$PSTAT" "pkg_linux: \$PSTAT"
reg "interpolation run ok"                        round-1   interpolation      core         "interpolation run ok" "interpolation run ok"
reg "interp rc"                                   round-1   interpolation      core         "interp rc: \$RC" "interp rc: \$RC"
reg "interp produced hello-world"                 round-1   interpolation      core         "interp produced hello-world" "interp produced hello-world"
reg "interp got"                                  round-1   interpolation      core         "interp got: \$V" "interp got: \$V"
reg "undefined var exit 4"                        round-1   interpolation      error        "undefined var exit 4" "undefined var exit 4"
reg "undefined var rc"                            round-1   interpolation      error        "undefined var rc: \$RC" "undefined var rc: \$RC"
reg "undefined var error message"                 round-1   interpolation      error        "undefined var error message" "undefined var error message"
reg "no undefined-var message"                    round-1   execution          error        "no undefined-var message" "no undefined-var message"
reg "dollar-escape run ok"                        round-1   interpolation      core         "dollar-escape run ok" "dollar-escape run ok"
reg "dollar-escape rc"                            round-1   interpolation      core         "dollar-escape rc: \$RC" "dollar-escape rc: \$RC"
reg "literal \\"                                  round-1   interpolation      core         "literal \\\$ preserved (\\\$\\\$ -> \\\$)" "literal \\\$ preserved (\\\$\\\$ -> \\\$)"
reg "escape got"                                  round-1   execution          core         "escape got: \$V" "escape got: \$V"
reg "events.ndjson exists"                        round-1   events-log         integration  "events.ndjson exists" "events.ndjson exists"
reg "events.ndjson missing"                       round-1   events-log         integration  "events.ndjson missing" "events.ndjson missing"
reg "all events lines valid JSON"                 round-1   events-log         integration  "all events lines valid JSON" "all events lines valid JSON"
reg "invalid JSON lines"                          round-1   execution          error        "\$BAD invalid JSON lines" "\$BAD invalid JSON lines"
reg "first event run_started"                     round-1   execution          core         "first event run_started" "first event run_started"
reg "first event"                                 round-1   execution          core         "first event: \$FIRST" "first event: \$FIRST"
reg "last event run_finished"                     round-1   events-log         core         "last event run_finished" "last event run_finished"
reg "last event"                                  round-1   execution          core         "last event: \$LAST" "last event: \$LAST"
reg "two step_started events"                     round-1   events-log         integration  "two step_started events" "two step_started events"
reg "step_started count"                          round-1   events-log         core         "step_started count: \$STARTS" "step_started count: \$STARTS"
reg "two step_finished events"                    round-1   events-log         integration  "two step_finished events" "two step_finished events"
reg "step_finished count"                         round-1   events-log         core         "step_finished count: \$FINS" "step_finished count: \$FINS"
reg "run_finished status ok"                      round-1   events-log         core         "run_finished status ok" "run_finished status ok"
reg "run_finished status"                         round-1   events-log         core         "run_finished status: \$LSTAT" "run_finished status: \$LSTAT"
reg "step_finished status=timeout"                round-1   timeout            boundary     "step_finished status=timeout" "step_finished status=timeout"
reg "timeout status in events"                    round-1   timeout            boundary     "timeout status in events: \$TO" "timeout status in events: \$TO"
reg "--only-step run ok"                          round-1   selective-exec     core         "--only-step run ok" "--only-step run ok"
reg "--only-step rc"                              round-1   selective-exec     core         "--only-step rc: \$RC" "--only-step rc: \$RC"
reg "prep ran"                                    round-1   selective-exec     core         "prep ran (transitive dep)" "prep ran (transitive dep)"
reg "prep"                                        round-1   selective-exec     core         "prep: \$PSTAT" "prep: \$PSTAT"
reg "middle ran"                                  round-1   selective-exec     core         "middle ran" "middle ran"
reg "middle"                                      round-1   selective-exec     core         "middle: \$MSTAT" "middle: \$MSTAT"
reg "other skipped"                               round-1   selective-exec     core         "other skipped" "other skipped"
reg "other"                                       round-1   execution          core         "other: \$OSTAT" "other: \$OSTAT"
reg "final skipped"                               round-1   selective-exec     core         "final skipped" "final skipped"
reg "final"                                       round-1   selective-exec     core         "final: \$FSTAT" "final: \$FSTAT"
reg "--skip-step middle skipped"                  round-1   selective-exec     core         "--skip-step middle skipped" "--skip-step middle skipped"
reg "skip middle"                                 round-1   selective-exec     core         "skip middle: \$MSTAT" "skip middle: \$MSTAT"
reg "--skip-step dependent final skipped"         round-1   selective-exec     core         "--skip-step dependent final skipped" "--skip-step dependent final skipped"
reg "skip final"                                  round-1   selective-exec     core         "skip final: \$FSTAT" "skip final: \$FSTAT"
reg "prep still ok with --skip-step middle"       round-1   selective-exec     core         "prep still ok with --skip-step middle" "prep still ok with --skip-step middle"
reg "--only-step unknown exit 3"                  round-1   selective-exec     error        "--only-step unknown exit 3" "--only-step unknown exit 3"
reg "only unknown rc"                             round-1   selective-exec     error        "only unknown rc: \$RC" "only unknown rc: \$RC"
reg "bracket step name exit 4"                    round-1   execution          error        "bracket step name exit 4" "bracket step name exit 4"
reg "bracket step name rc"                        round-1   execution          core         "bracket step name rc: \$RC" "bracket step name rc: \$RC"
reg "bad env key exit 4"                          round-1   env-validation     error        "bad env key exit 4" "bad env key exit 4"
reg "bad env key rc"                              round-1   env-validation     error        "bad env key rc: \$RC" "bad env key rc: \$RC"
reg "builtins FLOWR_STEP FLOWR_RUN_ID"            round-1   interpolation      core         "builtins FLOWR_STEP FLOWR_RUN_ID" "builtins FLOWR_STEP FLOWR_RUN_ID"
reg "builtins"                                    round-1   interpolation      core         "builtins: \$V" "builtins: \$V"
reg "unclosed \\"                                 round-1   interpolation      error        "unclosed \\\${ exit 4" "unclosed \\\${ exit 4"
reg "unclosed rc"                                 round-1   interpolation      error        "unclosed rc: \$RC" "unclosed rc: \$RC"
reg "matrix cell meta.json path"                  round-1   matrix             integration  "matrix cell meta.json path" "matrix cell meta.json path"
reg "matrix meta path missing"                    round-1   matrix             core         "matrix meta path missing" "matrix meta path missing"
reg "meta.json name is expanded"                  round-1   artifacts-fs       integration  "meta.json name is expanded" "meta.json name is expanded"
reg "meta name"                                   round-1   execution          core         "meta name: \$MNAME" "meta name: \$MNAME"
reg "events.ndjson chronologically sorted"        round-1   events-log         integration  "events.ndjson chronologically sorted" "events.ndjson chronologically sorted"
reg "events not in chronological order"           round-1   events-log         integration  "events not in chronological order" "events not in chronological order"
reg "run missing file exit 5"                     round-1   missing-file       error        "run missing file exit 5" "run missing file exit 5"
reg "run missing file rc"                         round-1   missing-file       error        "run missing file rc: \$RC" "run missing file rc: \$RC"

# emit_case(status, message) — called from pass()/fail() in addition to their
# original counters; emits one CASE_RESULT line and accumulates tallies. Looks up
# metadata by the static key of the message; the decision itself is unchanged.
emit_case() {
    local status="$1"; shift
    local msg="$*"
    local key; key="$(_key "$msg")"
    CASE_NUM=$((CASE_NUM + 1))
    local cid; cid=$(printf 'c%03d' "$CASE_NUM")
    local origin="${CASE_ORIGIN[$key]:-round-1}"
    local req="${CASE_REQ[$key]:-regression}"
    local ctype="${CASE_TYPE[$key]:-core}"
    local intent="${CASE_INTENT[$key]:-$msg}"
    local expected="${CASE_EXPECTED[$key]:-$msg}"
    local actual reason
    if [ "$status" = "success" ]; then
        actual="matched expectation"; reason=""
    else
        actual="$(_san "$msg")"; reason="$(_san "$msg")"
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
        "$cid" "$origin" "$req" "$ctype" "$status" "$(_san "$intent")" "$(_san "$key")" "n/a" "$(_san "$expected")" "$actual" "$reason"
}


WORK=$(mktemp -d /tmp/flowr_r1_XXXXXX)
cd "$WORK" || exit 99

# 0. Binary must exist on PATH and run from any working directory.
FLOWR=$(command -v flowr || true)
if [ -z "$FLOWR" ] || [ ! -x "$FLOWR" ]; then
  fail "flowr binary missing from PATH"
  echo "0" > /logs/verifier/reward.txt
  exit 0
fi

RFC='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3}Z$'

# ---- Case 1: basic serial pipeline ----
cat > wf1.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo A > a.out"
  - name: b
    cmd: "cat a.out > b.out && echo B >> b.out"
    needs: [a]
Y
rm -rf .flowr
if $FLOWR run wf1.yaml --run-id r1 >/tmp/r1.out 2>&1; then
  pass "basic run exited 0"
else
  fail "basic run nonzero exit"
fi
if [ -f .flowr/runs/r1/report.json ]; then
  pass "report.json created"
  STATUS=$(jq -r .status .flowr/runs/r1/report.json)
  [ "$STATUS" = "ok" ] && pass "global status ok" || fail "global status: $STATUS"
  ASTAT=$(jq -r '.steps.a.status' .flowr/runs/r1/report.json)
  [ "$ASTAT" = "ok" ] && pass "a.status ok" || fail "a.status: $ASTAT"
  BSTAT=$(jq -r '.steps.b.status' .flowr/runs/r1/report.json)
  [ "$BSTAT" = "ok" ] && pass "b.status ok" || fail "b.status: $BSTAT"
  ORDER=$(jq -rc '.order_attempted' .flowr/runs/r1/report.json)
  [ "$ORDER" = '["a","b"]' ] && pass "order_attempted sequential" || fail "order_attempted: $ORDER"
  [ -f .flowr/runs/r1/steps/a/stdout ] && pass "a stdout exists" || fail "a stdout missing"
  [ -f .flowr/runs/r1/steps/b/meta.json ] && pass "b meta.json exists" || fail "b meta.json missing"
  TS_RUN=$(jq -r .started_at .flowr/runs/r1/report.json)
  echo "$TS_RUN" | grep -Eq "$RFC" && pass "run started_at RFC3339 ms UTC" || fail "run started_at fmt: $TS_RUN"
else
  fail "report.json not created"
fi
[ -f a.out ] && pass "a.out side-effect file present" || fail "a.out missing"

# ---- Case 2: inspect layered order ----
cat > wf2.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
  - name: b
    cmd: "true"
    needs: [a]
  - name: c
    cmd: "true"
    needs: [a]
  - name: d
    cmd: "true"
    needs: [b, c]
Y
if $FLOWR inspect wf2.yaml > /tmp/insp2.json 2>&1; then
  pass "inspect clean graph exit 0"
  ORD=$(jq -rc .order /tmp/insp2.json)
  [ "$ORD" = '[["a"],["b","c"],["d"]]' ] && pass "layered order" || fail "layered order: $ORD"
else
  fail "inspect exited nonzero on clean graph"
fi

# ---- Case 3: cycle detection ----
cat > wf3.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [c]
  - name: b
    cmd: "true"
    needs: [a]
  - name: c
    cmd: "true"
    needs: [b]
Y
$FLOWR inspect wf3.yaml > /tmp/insp3.json
CODE=$?
[ "$CODE" = "2" ] && pass "cycle exit 2" || fail "cycle exit: $CODE"
$FLOWR run wf3.yaml --run-id r3 > /tmp/r3.out 2>&1
CODE=$?
[ "$CODE" = "2" ] && pass "run cyclic exits 2" || fail "run cyclic: $CODE"

# ---- Case 4: unknown dep ----
cat > wf4.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [ghost]
Y
$FLOWR inspect wf4.yaml > /tmp/insp4.json
CODE=$?
[ "$CODE" = "3" ] && pass "unknown dep exit 3" || fail "unknown dep exit: $CODE"
$FLOWR run wf4.yaml --run-id r4 > /tmp/r4.out 2>&1
CODE=$?
[ "$CODE" = "3" ] && pass "run unknown-dep exits 3" || fail "run unknown-dep: $CODE"

# ---- Case 5: parallel execution ----
cat > wf5.yaml <<'Y'
version: 1
steps:
  - name: s1
    cmd: "sleep 1"
  - name: s2
    cmd: "sleep 1"
  - name: s3
    cmd: "sleep 1"
  - name: s4
    cmd: "sleep 1"
Y
rm -rf .flowr
T0=$(date +%s%3N)
$FLOWR run wf5.yaml --max-parallel 4 --run-id r5 > /tmp/r5.out 2>&1
RC=$?
T1=$(date +%s%3N)
ELAPSED=$((T1-T0))
[ "$RC" = "0" ] && pass "parallel run ok" || fail "parallel run rc: $RC"
if [ "$ELAPSED" -lt 3900 ]; then
  pass "parallel elapsed ${ELAPSED}ms < 3900ms"
else
  fail "parallel elapsed ${ELAPSED}ms >= 3900ms"
fi

# ---- Case 6: max-parallel respected ----
rm -rf .flowr
T0=$(date +%s%3N)
$FLOWR run wf5.yaml --max-parallel 2 --run-id r6 > /tmp/r6.out 2>&1
RC=$?
T1=$(date +%s%3N)
ELAPSED=$((T1-T0))
[ "$RC" = "0" ] && pass "max-parallel=2 ok" || fail "max-par=2 rc: $RC"
if [ "$ELAPSED" -ge 1800 ] && [ "$ELAPSED" -lt 6000 ]; then
  pass "max-parallel=2 elapsed in [1800,6000)"
else
  fail "max-parallel=2 elapsed outside [1800,6000): ${ELAPSED}ms"
fi

# ---- Case 7: halt on failure cancels rest ----
cat > wf7.yaml <<'Y'
version: 1
steps:
  - name: bad
    cmd: "exit 3"
  - name: after
    cmd: "echo should-not-run"
    needs: [bad]
  - name: parallel_good
    cmd: "sleep 0.2; echo ok"
Y
rm -rf .flowr
$FLOWR run wf7.yaml --max-parallel 4 --run-id r7 > /tmp/r7.out 2>&1
RC=$?
[ "$RC" = "1" ] && pass "halt overall exit 1" || fail "halt overall rc: $RC"
GSTAT=$(jq -r .status .flowr/runs/r7/report.json)
[ "$GSTAT" = "failed" ] && pass "halt global failed" || fail "halt global: $GSTAT"
ASTAT=$(jq -r '.steps.after.status' .flowr/runs/r7/report.json)
[ "$ASTAT" = "cancelled" ] && pass "after cancelled" || fail "after: $ASTAT"
AEC=$(jq -r '.steps.after.exit_code' .flowr/runs/r7/report.json)
[ "$AEC" = "null" ] && pass "cancelled exit_code null" || fail "cancelled exit_code: $AEC"
ADUR=$(jq -r '.steps.after.duration_ms' .flowr/runs/r7/report.json)
[ "$ADUR" = "0" ] && pass "cancelled duration_ms 0" || fail "cancelled duration_ms: $ADUR"
[ ! -f .flowr/runs/r7/steps/after/stdout ] && pass "cancelled step no stdout file" || fail "cancelled step has stdout"

# ---- Case 8: on_failure continue ----
cat > wf8.yaml <<'Y'
version: 1
steps:
  - name: bad
    cmd: "exit 5"
    on_failure: continue
  - name: child
    cmd: "echo should-be-skipped"
    needs: [bad]
  - name: sibling
    cmd: "echo sib"
Y
rm -rf .flowr
$FLOWR run wf8.yaml --run-id r8 > /tmp/r8.out 2>&1
RC=$?
GSTAT=$(jq -r .status .flowr/runs/r8/report.json)
[ "$GSTAT" = "failed" ] && pass "continue global failed" || fail "continue global: $GSTAT"
CHSTAT=$(jq -r '.steps.child.status' .flowr/runs/r8/report.json)
[ "$CHSTAT" = "skipped" ] && pass "child skipped" || fail "child: $CHSTAT"
SIBSTAT=$(jq -r '.steps.sibling.status' .flowr/runs/r8/report.json)
[ "$SIBSTAT" = "ok" ] && pass "sibling ok" || fail "sibling: $SIBSTAT"
[ "$RC" = "1" ] && pass "continue exit 1" || fail "continue rc: $RC"

# ---- Case 9: retries succeed eventually ----
cat > wf9.yaml <<'Y'
version: 1
steps:
  - name: flaky
    cmd: "f=/tmp/flaky_counter_r1; c=$$(cat $$f 2>/dev/null || echo 0); c=$$((c+1)); echo $$c > $$f; test $$c -ge 3"
    retries: 3
Y
rm -f /tmp/flaky_counter_r1
rm -rf .flowr
$FLOWR run wf9.yaml --run-id r9 > /tmp/r9.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "retries succeed exit 0" || fail "retries rc: $RC"
FATT=$(jq -r '.steps.flaky.attempts' .flowr/runs/r9/report.json)
[ "$FATT" = "3" ] && pass "flaky attempts=3" || fail "flaky attempts: $FATT"

# ---- Case 10: timeout ----
cat > wf10.yaml <<'Y'
version: 1
steps:
  - name: slow
    cmd: "sleep 5"
    timeout_ms: 500
Y
rm -rf .flowr
T0=$(date +%s%3N)
$FLOWR run wf10.yaml --run-id r10 > /tmp/r10.out 2>&1
RC=$?
T1=$(date +%s%3N)
ELAPSED=$((T1-T0))
[ "$RC" = "1" ] && pass "timeout exit 1" || fail "timeout rc: $RC"
if [ "$ELAPSED" -lt 4500 ]; then
  pass "timeout honored (${ELAPSED}ms)"
else
  fail "timeout not honored (${ELAPSED}ms)"
fi

# ---- Case 11: bad YAML and missing file ----
printf 'this is: : not: valid: yaml: [' > bad.yaml
$FLOWR inspect bad.yaml > /tmp/bad.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "bad yaml exit 4" || fail "bad yaml rc: $RC"
$FLOWR inspect /no/such/file.yaml > /tmp/miss.out 2>&1
RC=$?
[ "$RC" = "5" ] && pass "missing file exit 5" || fail "missing file rc: $RC"

# ---- Case 12: env merge ----
cat > wf12.yaml <<'Y'
version: 1
env:
  FOO: global
  BAR: keep
steps:
  - name: e
    cmd: "echo FOO=$FOO BAR=$BAR > env.out"
    env:
      FOO: step
Y
rm -rf .flowr env.out
$FLOWR run wf12.yaml --run-id r12 > /tmp/r12.out 2>&1
grep -q "FOO=step BAR=keep" env.out && pass "env merge step>global" || fail "env merge: $(cat env.out 2>/dev/null)"

# ---- Case 13: duplicate step ----
cat > wf13.yaml <<'Y'
version: 1
steps:
  - name: dup
    cmd: "true"
  - name: dup
    cmd: "true"
Y
$FLOWR inspect wf13.yaml > /tmp/dup.out 2>&1
RC=$?
[ "$RC" = "3" ] && pass "duplicate exit 3" || fail "duplicate rc: $RC"

# ---- Case 14: unknown step field ----
cat > wf14.yaml <<'Y'
version: 1
steps:
  - name: x
    cmd: "true"
    weird_key: 1
Y
$FLOWR inspect wf14.yaml > /tmp/uk.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "unknown key exit 4" || fail "unknown key rc: $RC"

# ---- Case 15: matrix expansion ----
cat > wf15.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "echo $FLOWR_MATRIX_os $FLOWR_MATRIX_arch"
    matrix:
      os: [linux, darwin]
      arch: [amd64, arm64]
Y
$FLOWR inspect wf15.yaml > /tmp/m.json 2>&1
RC=$?
[ "$RC" = "0" ] && pass "matrix inspect ok" || fail "matrix inspect rc: $RC"
STEPS=$(jq -rc .steps /tmp/m.json)
EXPECT='["build[arch=amd64,os=darwin]","build[arch=amd64,os=linux]","build[arch=arm64,os=darwin]","build[arch=arm64,os=linux]"]'
[ "$STEPS" = "$EXPECT" ] && pass "matrix expansion names lex ordered" || fail "matrix expansion: $STEPS"

rm -rf .flowr
$FLOWR run wf15.yaml --run-id r15 > /tmp/r15.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "matrix run ok" || fail "matrix run rc: $RC"
SCOUNT=$(jq -r '.steps | length' .flowr/runs/r15/report.json)
[ "$SCOUNT" = "4" ] && pass "4 matrix cells in report" || fail "matrix cells count: $SCOUNT"
# Each cell should have its env matrix vars applied.
OUT1=$(cat .flowr/runs/r15/steps/'build[arch=amd64,os=linux]'/stdout 2>/dev/null)
[ "$OUT1" = "linux amd64" ] && pass "matrix env vars applied linux/amd64" || fail "matrix env: '$OUT1'"
OUT2=$(cat .flowr/runs/r15/steps/'build[arch=arm64,os=darwin]'/stdout 2>/dev/null)
[ "$OUT2" = "darwin arm64" ] && pass "matrix env vars applied darwin/arm64" || fail "matrix env: '$OUT2'"

# ---- Case 16: matrix dependencies via base alias ----
cat > wf16.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "true"
    matrix:
      os: [linux, darwin]
  - name: package
    cmd: "echo done"
    needs: [build]
Y
rm -rf .flowr
$FLOWR run wf16.yaml --run-id r16 > /tmp/r16.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "matrix alias dep run ok" || fail "matrix alias run rc: $RC"
PKGSTAT=$(jq -r '.steps.package.status' .flowr/runs/r16/report.json)
[ "$PKGSTAT" = "ok" ] && pass "package runs after all matrix cells" || fail "package: $PKGSTAT"
# order_attempted: package must come AFTER all 2 build[...] cells.
ORD=$(jq -rc '.order_attempted' .flowr/runs/r16/report.json)
echo "$ORD" | jq -e '[index("build[os=darwin]"), index("build[os=linux]"), index("package")] | .[2] > .[0] and .[2] > .[1]' >/dev/null && pass "package scheduled after all build cells" || fail "order_attempted: $ORD"

# ---- Case 17: matrix specific cell dependency ----
cat > wf17.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "true"
    matrix:
      os: [linux, darwin]
  - name: pkg_linux
    cmd: "echo just-linux"
    needs: ["build[os=linux]"]
Y
rm -rf .flowr
$FLOWR run wf17.yaml --run-id r17 > /tmp/r17.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "matrix specific-cell dep ok" || fail "specific cell rc: $RC"
PSTAT=$(jq -r '.steps.pkg_linux.status' .flowr/runs/r17/report.json)
[ "$PSTAT" = "ok" ] && pass "pkg_linux ok" || fail "pkg_linux: $PSTAT"

# ---- Case 18: interpolation ${VAR} ----
cat > wf18.yaml <<'Y'
version: 1
env:
  GREETING: hello
steps:
  - name: interp
    cmd: "echo ${GREETING}-${NAME} > interp.out"
    env:
      NAME: world
Y
rm -rf .flowr interp.out
$FLOWR run wf18.yaml --run-id r18 > /tmp/r18.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "interpolation run ok" || fail "interp rc: $RC"
V=$(cat interp.out 2>/dev/null)
[ "$V" = "hello-world" ] && pass "interp produced hello-world" || fail "interp got: $V"

# ---- Case 19: undefined variable -> exit 4 ----
cat > wf19.yaml <<'Y'
version: 1
steps:
  - name: bad
    cmd: "echo ${DOES_NOT_EXIST_XYZ}"
Y
rm -rf .flowr
$FLOWR run wf19.yaml --run-id r19 > /tmp/r19.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "undefined var exit 4" || fail "undefined var rc: $RC"
grep -q "undefined variable" /tmp/r19.out && pass "undefined var error message" || fail "no undefined-var message"

# ---- Case 20: $$ escape produces literal $ char (observed via printf of the dollar char) ----
cat > wf20.yaml <<'Y'
version: 1
steps:
  - name: esc
    cmd: "printf '%s' 'X$$Y' > esc.out"
Y
rm -rf .flowr esc.out
$FLOWR run wf20.yaml --run-id r20 > /tmp/r20.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "dollar-escape run ok" || fail "dollar-escape rc: $RC"
V=$(cat esc.out 2>/dev/null)
[ "$V" = 'X$Y' ] && pass "literal \$ preserved (\$\$ -> \$)" || fail "escape got: $V"

# ---- Case 21: events.ndjson exists and is well-formed ----
cat > wf21.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
  - name: b
    cmd: "true"
    needs: [a]
Y
rm -rf .flowr
$FLOWR run wf21.yaml --run-id r21 > /tmp/r21.out 2>&1
EV=.flowr/runs/r21/events.ndjson
[ -f "$EV" ] && pass "events.ndjson exists" || fail "events.ndjson missing"
if [ -f "$EV" ]; then
  # Each line valid JSON
  BAD=$(awk 'NF' "$EV" | while read -r line; do echo "$line" | jq . >/dev/null 2>&1 || echo BAD; done | grep -c BAD)
  [ "$BAD" = "0" ] && pass "all events lines valid JSON" || fail "$BAD invalid JSON lines"
  FIRST=$(head -n1 "$EV" | jq -r .event)
  [ "$FIRST" = "run_started" ] && pass "first event run_started" || fail "first event: $FIRST"
  LAST=$(tail -n1 "$EV" | jq -r .event)
  [ "$LAST" = "run_finished" ] && pass "last event run_finished" || fail "last event: $LAST"
  STARTS=$(grep -c '"event":"step_started"' "$EV")
  FINS=$(grep -c '"event":"step_finished"' "$EV")
  [ "$STARTS" = "2" ] && pass "two step_started events" || fail "step_started count: $STARTS"
  [ "$FINS" = "2" ] && pass "two step_finished events" || fail "step_finished count: $FINS"
  # Status field in run_finished:
  LSTAT=$(tail -n1 "$EV" | jq -r .status)
  [ "$LSTAT" = "ok" ] && pass "run_finished status ok" || fail "run_finished status: $LSTAT"
fi

# ---- Case 22: events.ndjson timeout status ----
cat > wf22.yaml <<'Y'
version: 1
steps:
  - name: slow
    cmd: "sleep 5"
    timeout_ms: 300
Y
rm -rf .flowr
$FLOWR run wf22.yaml --run-id r22 > /tmp/r22.out 2>&1
EV=.flowr/runs/r22/events.ndjson
TO=$(grep '"event":"step_finished"' "$EV" 2>/dev/null | jq -r .status | head -n1)
[ "$TO" = "timeout" ] && pass "step_finished status=timeout" || fail "timeout status in events: $TO"

# ---- Case 23: --only-step closure ----
cat > wf23.yaml <<'Y'
version: 1
steps:
  - name: prep
    cmd: "echo prep > prep.out"
  - name: middle
    cmd: "cat prep.out > middle.out; echo mid >> middle.out"
    needs: [prep]
  - name: other
    cmd: "echo other > other.out"
  - name: final
    cmd: "cat middle.out > final.out"
    needs: [middle]
Y
rm -rf .flowr prep.out middle.out other.out final.out
$FLOWR run wf23.yaml --run-id r23 --only-step middle > /tmp/r23.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "--only-step run ok" || fail "--only-step rc: $RC"
PSTAT=$(jq -r '.steps.prep.status' .flowr/runs/r23/report.json)
MSTAT=$(jq -r '.steps.middle.status' .flowr/runs/r23/report.json)
OSTAT=$(jq -r '.steps.other.status' .flowr/runs/r23/report.json)
FSTAT=$(jq -r '.steps.final.status' .flowr/runs/r23/report.json)
[ "$PSTAT" = "ok" ] && pass "prep ran (transitive dep)" || fail "prep: $PSTAT"
[ "$MSTAT" = "ok" ] && pass "middle ran" || fail "middle: $MSTAT"
[ "$OSTAT" = "skipped" ] && pass "other skipped" || fail "other: $OSTAT"
[ "$FSTAT" = "skipped" ] && pass "final skipped" || fail "final: $FSTAT"

# ---- Case 24: --skip-step with dependents ----
rm -rf .flowr prep.out middle.out other.out final.out
$FLOWR run wf23.yaml --run-id r24 --skip-step middle > /tmp/r24.out 2>&1
RC=$?
MSTAT=$(jq -r '.steps.middle.status' .flowr/runs/r24/report.json 2>/dev/null)
[ "$MSTAT" = "skipped" ] && pass "--skip-step middle skipped" || fail "skip middle: $MSTAT"
FSTAT=$(jq -r '.steps.final.status' .flowr/runs/r24/report.json)
[ "$FSTAT" = "skipped" ] && pass "--skip-step dependent final skipped" || fail "skip final: $FSTAT"
PSTAT=$(jq -r '.steps.prep.status' .flowr/runs/r24/report.json)
[ "$PSTAT" = "ok" ] && pass "prep still ok with --skip-step middle" || fail "prep: $PSTAT"

# ---- Case 25: --only-step invalid name -> exit 3 ----
$FLOWR run wf23.yaml --run-id r25 --only-step ghost > /tmp/r25.out 2>&1
RC=$?
[ "$RC" = "3" ] && pass "--only-step unknown exit 3" || fail "only unknown rc: $RC"

# ---- Case 26: step name with '[' rejected ----
cat > wf26.yaml <<'Y'
version: 1
steps:
  - name: "bad[name]"
    cmd: "true"
Y
$FLOWR inspect wf26.yaml > /tmp/26.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "bracket step name exit 4" || fail "bracket step name rc: $RC"

# ---- Case 27: env key invalid -> exit 4 ----
cat > wf27.yaml <<'Y'
version: 1
steps:
  - name: x
    cmd: "true"
    env:
      "bad-name": "1"
Y
$FLOWR inspect wf27.yaml > /tmp/27.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "bad env key exit 4" || fail "bad env key rc: $RC"

# ---- Case 28: FLOWR_STEP and FLOWR_RUN_ID builtins ----
cat > wf28.yaml <<'Y'
version: 1
steps:
  - name: show
    cmd: "echo STEP=${FLOWR_STEP} RUN=${FLOWR_RUN_ID} > show.out"
Y
rm -rf .flowr show.out
$FLOWR run wf28.yaml --run-id custom-run > /tmp/r28.out 2>&1
V=$(cat show.out 2>/dev/null)
[ "$V" = "STEP=show RUN=custom-run" ] && pass "builtins FLOWR_STEP FLOWR_RUN_ID" || fail "builtins: $V"

# ---- Case 29: invalid interpolation syntax ----
cat > wf29.yaml <<'Y'
version: 1
steps:
  - name: bad
    cmd: "echo ${UNCLOSED"
Y
$FLOWR run wf29.yaml --run-id r29 > /tmp/r29.out 2>&1
RC=$?
[ "$RC" = "4" ] && pass "unclosed \${ exit 4" || fail "unclosed rc: $RC"

# ---- Case 30: matrix cell meta.json uses expanded name ----
cat > wf30.yaml <<'Y'
version: 1
steps:
  - name: t
    cmd: "true"
    matrix:
      k: [a, b]
Y
rm -rf .flowr
$FLOWR run wf30.yaml --run-id r30 > /tmp/r30.out 2>&1
[ -f ".flowr/runs/r30/steps/t[k=a]/meta.json" ] && pass "matrix cell meta.json path" || fail "matrix meta path missing"
MNAME=$(jq -r .name ".flowr/runs/r30/steps/t[k=a]/meta.json" 2>/dev/null)
[ "$MNAME" = "t[k=a]" ] && pass "meta.json name is expanded" || fail "meta name: $MNAME"

# ---- Case 31: events chronological ordering ----
EV=.flowr/runs/r30/events.ndjson
if [ -f "$EV" ]; then
  TSLIST=$(grep -o '"ts":"[^"]*"' "$EV" | sed 's/"ts":"//; s/"$//')
  SORTED=$(echo "$TSLIST" | sort)
  if [ "$TSLIST" = "$SORTED" ]; then
    pass "events.ndjson chronologically sorted"
  else
    fail "events not in chronological order"
  fi
fi

# ---- Case 32: exit 5 for missing workflow ----
$FLOWR run /no/such/file.yaml > /tmp/m5.out 2>&1
RC=$?
[ "$RC" = "5" ] && pass "run missing file exit 5" || fail "run missing file rc: $RC"

# ---- Final reward ----
# --- Canonical machine-readable per-case summaries (no status= tokens here) ---
echo "CASE_SUMMARY total_cases=$CASE_NUM success_count=$PASS fail_count=$FAIL"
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
  echo "1" > /logs/verifier/reward.txt
else
  echo "0" > /logs/verifier/reward.txt
fi
exit 0
