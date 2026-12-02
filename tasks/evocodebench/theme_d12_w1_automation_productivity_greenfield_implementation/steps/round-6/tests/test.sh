#!/usr/bin/env bash
# Round 6 tests for flowr:
#   F24  Named locks (workflow top-level + per-step; exclusive/shared capacity;
#                     atomic multi-acquire; deadlock detection; report + plan + graph)
#   F25  flowr diff <runA> <runB>
#   F26  flowr lint <workflow.yaml>
# Plus a regression subset from R1-R5.
# Intentionally does NOT use `set -e`.

mkdir -p /logs/verifier

FAIL=0
PASS=0
say()  { echo "[test] $*"; }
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
reg "flowr binary missing from PATH"           base      binary-exists      boundary     "flowr binary missing from PATH" "flowr binary missing from PATH"
reg "Reg-1 basic run exits 0"                  round-1   execution          core         "Reg-1 basic run exits 0" "Reg-1 basic run exits 0"
reg "Reg-1 basic rc"                           round-1   execution          core         "Reg-1 basic rc" "Reg-1 basic rc"
reg "Reg-1 report.json exists"                 round-1   execution          integration  "Reg-1 report.json exists" "Reg-1 report.json exists"
reg "Reg-1 report missing"                     round-1   execution          integration  "Reg-1 report missing" "Reg-1 report missing"
reg "Reg-2 cycle exit 2"                       round-1   cycle-detect       error        "Reg-2 cycle exit 2" "Reg-2 cycle exit 2"
reg "Reg-2 cycle code"                         round-1   cycle-detect       error        "Reg-2 cycle code" "Reg-2 cycle code"
reg "Reg-3 unknown dep exit 3"                 round-1   unknown-dep        error        "Reg-3 unknown dep exit 3" "Reg-3 unknown dep exit 3"
reg "Reg-3 unknown dep code"                   round-1   unknown-dep        error        "Reg-3 unknown dep code" "Reg-3 unknown dep code"
reg "Reg-4 retry attempts=3"                   round-3   F12                core         "Reg-4 retry attempts=3" "Reg-4 retry attempts=3"
reg "Reg-4 attempts"                           round-3   F12                core         "Reg-4 attempts: \$ATT" "Reg-4 attempts: \$ATT"
reg "Reg-5 cached on rerun"                    round-2   F7                 integration  "Reg-5 cached on rerun" "Reg-5 cached on rerun"
reg "Reg-5 cache status"                       round-2   F7                 core         "Reg-5 cache status: \$STAT" "Reg-5 cache status: \$STAT"
reg "Reg-6 foreach cells ok"                   round-3   F15                core         "Reg-6 foreach cells ok" "Reg-6 foreach cells ok"
reg "Reg-6"                                    round-3   F15                core         "Reg-6 \$S0/\$S1" "Reg-6 \$S0/\$S1"
reg "Reg-7 secret leaked"                      round-4   F18                core         "Reg-7 secret leaked" "Reg-7 secret leaked"
reg "Reg-7 secret redacted"                    round-4   F18                integration  "Reg-7 secret redacted" "Reg-7 secret redacted"
reg "Reg-8 artifact present"                   round-4   F19                core         "Reg-8 artifact present" "Reg-8 artifact present"
reg "Reg-8 artifact"                           round-4   F19                core         "Reg-8 artifact: \$P" "Reg-8 artifact: \$P"
reg "Reg-9 timeout fired"                      round-5   F21                boundary     "Reg-9 timeout fired" "Reg-9 timeout fired"
reg "Reg-9 err="                               round-5   F21                core         "Reg-9 err=\$ERR to=\$TO" "Reg-9 err=\$ERR to=\$TO"
reg "Reg-10 --param injected"                  round-5   F22                core         "Reg-10 --param injected" "Reg-10 --param injected"
reg "Reg-10 param"                             round-5   F22                core         "Reg-10 param" "Reg-10 param"
reg "Reg-11 graph exit 0"                      round-5   F23                core         "Reg-11 graph exit 0" "Reg-11 graph exit 0"
reg "Reg-11 graph rc"                          round-5   F23                core         "Reg-11 graph rc" "Reg-11 graph rc"
reg "Reg-11 graph edge"                        round-5   F23                core         "Reg-11 graph edge" "Reg-11 graph edge"
reg "F24-a both ok under exclusive lock"       round-6   F24                core         "F24-a both ok under exclusive lock" "F24-a both ok under exclusive lock"
reg "F24-a"                                    round-6   F24                core         "F24-a \$SA/\$SB" "F24-a \$SA/\$SB"
reg "F24-b two lock_acquired events"           round-6   F24                integration  "F24-b two lock_acquired events" "F24-b two lock_acquired events"
reg "F24-b acquired"                           round-6   F24                core         "F24-b acquired: \$EVA" "F24-b acquired: \$EVA"
reg "F24-b two lock_released events"           round-6   F24                integration  "F24-b two lock_released events" "F24-b two lock_released events"
reg "F24-b released"                           round-6   F24                core         "F24-b released: \$EVR" "F24-b released: \$EVR"
reg "F24-c locks_requested populated"          round-6   F24                core         "F24-c locks_requested populated" "F24-c locks_requested populated"
reg "F24-c"                                    round-6   F24                core         "F24-c: \$LR" "F24-c: \$LR"
reg "F24-d declared list"                      round-6   F24                core         "F24-d declared list" "F24-d declared list"
reg "F24-d declared"                           round-6   F24                core         "F24-d declared: \$DECL" "F24-d declared: \$DECL"
reg "F24-d acquisitions=2"                     round-6   F24                core         "F24-d acquisitions=2" "F24-d acquisitions=2"
reg "F24-d acq"                                round-6   F24                core         "F24-d acq: \$ACQ" "F24-d acq: \$ACQ"
reg "F24-d deadlocked=false"                   round-6   F24                core         "F24-d deadlocked=false" "F24-d deadlocked=false"
reg "F24-d dl"                                 round-6   F24                core         "F24-d dl: \$DL" "F24-d dl: \$DL"
reg "F24-e shared holders ok"                  round-6   F24                core         "F24-e shared holders ok" "F24-e shared holders ok"
reg "F24-e"                                    round-6   F24                core         "F24-e \$R1S/\$R2S" "F24-e \$R1S/\$R2S"
reg "F24-e two acquisitions"                   round-6   F24                core         "F24-e two acquisitions" "F24-e two acquisitions"
reg "F24-e acq"                                round-6   F24                core         "F24-e acq: \$ACQ" "F24-e acq: \$ACQ"
reg "F24-f invalid mode exit 4"                round-6   F24                error        "F24-f invalid mode exit 4" "F24-f invalid mode exit 4"
reg "F24-f rc"                                 round-6   F24                core         "F24-f rc" "F24-f rc"
reg "F24-g unknown lock exit 4"                round-6   F24                error        "F24-g unknown lock exit 4" "F24-g unknown lock exit 4"
reg "F24-g rc"                                 round-6   F24                core         "F24-g rc" "F24-g rc"
reg "F24-h capacity on exclusive exit 4"       round-6   F24                error        "F24-h capacity on exclusive exit 4" "F24-h capacity on exclusive exit 4"
reg "F24-h rc"                                 round-6   F24                core         "F24-h rc" "F24-h rc"
reg "F24-i lock+locks exit 4"                  round-6   F24                error        "F24-i lock+locks exit 4" "F24-i lock+locks exit 4"
reg "F24-i rc"                                 round-6   F24                core         "F24-i rc" "F24-i rc"
reg "F24-j shared on exclusive decl exit 4"    round-6   F24                error        "F24-j shared on exclusive decl exit 4" "F24-j shared on exclusive decl exit 4"
reg "F24-j rc"                                 round-6   F24                core         "F24-j rc" "F24-j rc"
reg "F24-k plan.locks_declared sorted"         round-6   F24                core         "F24-k plan.locks_declared sorted" "F24-k plan.locks_declared sorted"
reg "F24-k decl"                               round-6   F24                core         "F24-k decl: \$DECL" "F24-k decl: \$DECL"
reg "F24-k plan step locks_requested present"  round-6   F24                core         "F24-k plan step locks_requested present" "F24-k plan step locks_requested present"
reg "F24-k lr"                                 round-6   F24                core         "F24-k lr: \$LR" "F24-k lr: \$LR"
reg "F24-l cached neutral locks"               round-6   F24                integration  "F24-l cached neutral locks" "F24-l cached neutral locks"
reg "F24-l"                                    round-6   F24                core         "F24-l \$STAT/\$LR/\$LW" "F24-l \$STAT/\$LR/\$LW"
reg "F24-m dotted lock edge"                   round-6   F24                core         "F24-m dotted lock edge" "F24-m dotted lock edge"
reg "F24-m"                                    round-6   F24                core         "F24-m: \$(cat /tmp/glk.dot)" "F24-m: \$(cat /tmp/glk.dot)"
reg "F24-n invalid lock name exit 4"           round-6   F24                error        "F24-n invalid lock name exit 4" "F24-n invalid lock name exit 4"
reg "F24-n rc"                                 round-6   F24                core         "F24-n rc" "F24-n rc"
reg "F24-o no-lock step neutral"               round-6   F24                core         "F24-o no-lock step neutral" "F24-o no-lock step neutral"
reg "F24-o"                                    round-6   F24                core         "F24-o \$LW/\$LR/\$DECL" "F24-o \$LW/\$LR/\$DECL"
reg "F25-a diff exit 0"                        round-6   F25                integration  "F25-a diff exit 0" "F25-a diff exit 0"
reg "F25-a rc"                                 round-6   F25                core         "F25-a rc" "F25-a rc"
reg "F25-a run_a/run_b echoed"                 round-6   F25                core         "F25-a run_a/run_b echoed" "F25-a run_a/run_b echoed"
reg "F25-a ids"                                round-6   F25                core         "F25-a ids" "F25-a ids"
reg "F25-b common a,b"                         round-6   F25                core         "F25-b common a,b" "F25-b common a,b"
reg "F25-b"                                    round-6   F25                core         "F25-b: \$COM" "F25-b: \$COM"
reg "F25-c missing run exit 5"                 round-6   F25                error        "F25-c missing run exit 5" "F25-c missing run exit 5"
reg "F25-c rc"                                 round-6   F25                core         "F25-c rc" "F25-c rc"
reg "F25-d same id exit 4"                     round-6   F25                error        "F25-d same id exit 4" "F25-d same id exit 4"
reg "F25-d rc"                                 round-6   F25                core         "F25-d rc" "F25-d rc"
reg "F25-e single arg exit 4"                  round-6   F25                error        "F25-e single arg exit 4" "F25-e single arg exit 4"
reg "F25-e rc"                                 round-6   F25                core         "F25-e rc" "F25-e rc"
reg "F25-f unsupported flag exit 4"            round-6   F25                error        "F25-f unsupported flag exit 4" "F25-f unsupported flag exit 4"
reg "F25-f rc"                                 round-6   F25                core         "F25-f rc" "F25-f rc"
reg "F25-g duration delta_ms present"          round-6   F25                core         "F25-g duration delta_ms present" "F25-g duration delta_ms present"
reg "F25-g"                                    round-6   F25                core         "F25-g" "F25-g"
reg "F25-h diff."                              round-6   F25                integration  "F25-h diff.\$K present" "F25-h diff.\$K present"
reg "F25-h missing"                            round-6   F25                core         "F25-h missing \$K" "F25-h missing \$K"
reg "F25-i only_in_b=[c]"                      round-6   F25                core         "F25-i only_in_b=[c]" "F25-i only_in_b=[c]"
reg "F25-i"                                    round-6   F25                core         "F25-i: \$OIB" "F25-i: \$OIB"
reg "F25-j params.only_in_a={}"                round-6   F25                core         "F25-j params.only_in_a={}" "F25-j params.only_in_a={}"
reg "F25-j"                                    round-6   F25                core         "F25-j: \$PA" "F25-j: \$PA"
reg "F25-k only-step exit 0"                   round-6   F25                core         "F25-k only-step exit 0" "F25-k only-step exit 0"
reg "F25-k rc"                                 round-6   F25                core         "F25-k rc" "F25-k rc"
reg "F25-l unknown --only-step exit 3"         round-6   F25                error        "F25-l unknown --only-step exit 3" "F25-l unknown --only-step exit 3"
reg "F25-l rc"                                 round-6   F25                core         "F25-l rc" "F25-l rc"
reg "F25-m locks acquisition delta=-1"         round-6   F25                core         "F25-m locks acquisition delta=-1" "F25-m locks acquisition delta=-1"
reg "F25-m delta"                              round-6   F25                core         "F25-m delta: \$DELTA" "F25-m delta: \$DELTA"
reg "F26-a clean exit 0"                       round-6   F26                core         "F26-a clean exit 0" "F26-a clean exit 0"
reg "F26-a rc"                                 round-6   F26                core         "F26-a rc" "F26-a rc"
reg "F26-a warnings=0"                         round-6   F26                core         "F26-a warnings=0" "F26-a warnings=0"
reg "F26-a wc"                                 round-6   F26                core         "F26-a wc: \$WC" "F26-a wc: \$WC"
reg "F26-a 10 rules listed"                    round-6   F26                core         "F26-a 10 rules listed" "F26-a 10 rules listed"
reg "F26-a rules"                              round-6   F26                core         "F26-a rules: \$RC" "F26-a rules: \$RC"
reg "F26-b LINT001 scalar retries"             round-6   F26                core         "F26-b LINT001 scalar retries" "F26-b LINT001 scalar retries"
reg "F26-b"                                    round-6   F26                core         "F26-b: \$CNT" "F26-b: \$CNT"
reg "F26-c LINT003 tiny timeout"               round-6   F26                boundary     "F26-c LINT003 tiny timeout" "F26-c LINT003 tiny timeout"
reg "F26-c"                                    round-6   F26                core         "F26-c: \$CNT" "F26-c: \$CNT"
reg "F26-d LINT005 shared cap1"                round-6   F26                core         "F26-d LINT005 shared cap1" "F26-d LINT005 shared cap1"
reg "F26-d"                                    round-6   F26                core         "F26-d: \$CNT" "F26-d: \$CNT"
reg "F26-e LINT007 unused secret"              round-6   F26                core         "F26-e LINT007 unused secret" "F26-e LINT007 unused secret"
reg "F26-e"                                    round-6   F26                core         "F26-e: \$CNT" "F26-e: \$CNT"
reg "F26-f LINT009 one-value matrix"           round-6   F26                core         "F26-f LINT009 one-value matrix" "F26-f LINT009 one-value matrix"
reg "F26-f"                                    round-6   F26                core         "F26-f: \$CNT" "F26-f: \$CNT"
reg "F26-g LINT010 unused lock"                round-6   F26                core         "F26-g LINT010 unused lock" "F26-g LINT010 unused lock"
reg "F26-g"                                    round-6   F26                core         "F26-g: \$CNT" "F26-g: \$CNT"
reg "F26-h strict exit 7"                      round-6   F26                core         "F26-h strict exit 7" "F26-h strict exit 7"
reg "F26-h rc"                                 round-6   F26                core         "F26-h rc" "F26-h rc"
reg "F26-i strict clean exit 0"                round-6   F26                core         "F26-i strict clean exit 0" "F26-i strict clean exit 0"
reg "F26-i rc"                                 round-6   F26                core         "F26-i rc" "F26-i rc"
reg "F26-j text format exit 0"                 round-6   F26                core         "F26-j text format exit 0" "F26-j text format exit 0"
reg "F26-j rc"                                 round-6   F26                core         "F26-j rc" "F26-j rc"
reg "F26-j text rule"                          round-6   F26                core         "F26-j text rule:step" "F26-j text rule:step"
reg "F26-j content"                            round-6   F26                core         "F26-j content" "F26-j content"
reg "F26-j text summary"                       round-6   F26                core         "F26-j text summary" "F26-j text summary"
reg "F26-j summary"                            round-6   F26                core         "F26-j summary" "F26-j summary"
reg "F26-k workflow-level dash in text"        round-6   F26                integration  "F26-k workflow-level dash in text" "F26-k workflow-level dash in text"
reg "F26-k"                                    round-6   F26                core         "F26-k: \$(cat /tmp/lintT2.txt)" "F26-k: \$(cat /tmp/lintT2.txt)"
reg "F26-l invalid --format exit 4"            round-6   F26                error        "F26-l invalid --format exit 4" "F26-l invalid --format exit 4"
reg "F26-l rc"                                 round-6   F26                core         "F26-l rc" "F26-l rc"
reg "F26-m missing workflow exit 5"            round-6   F26                error        "F26-m missing workflow exit 5" "F26-m missing workflow exit 5"
reg "F26-m rc"                                 round-6   F26                core         "F26-m rc" "F26-m rc"
reg "F26-n unsupported flag exit 4"            round-6   F26                error        "F26-n unsupported flag exit 4" "F26-n unsupported flag exit 4"
reg "F26-n rc"                                 round-6   F26                core         "F26-n rc" "F26-n rc"
reg "F26-o cycle exit 2 in lint"               round-6   F26                error        "F26-o cycle exit 2 in lint" "F26-o cycle exit 2 in lint"
reg "F26-o rc"                                 round-6   F26                core         "F26-o rc" "F26-o rc"
reg "F26-p unknown dep exit 3 in lint"         round-6   F26                error        "F26-p unknown dep exit 3 in lint" "F26-p unknown dep exit 3 in lint"
reg "F26-p rc"                                 round-6   F26                core         "F26-p rc" "F26-p rc"

# emit_case(status, message) — called from pass()/fail() in addition to their
# original counters; emits one CASE_RESULT line and accumulates tallies. Looks up
# metadata by the static key of the message; the decision itself is unchanged.
emit_case() {
    local status="$1"; shift
    local msg="$*"
    local key; key="$(_key "$msg")"
    CASE_NUM=$((CASE_NUM + 1))
    local cid; cid=$(printf 'c%03d' "$CASE_NUM")
    local origin="${CASE_ORIGIN[$key]:-round-6}"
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


WORK=$(mktemp -d /tmp/flowr_r6_XXXXXX)
cd "$WORK" || exit 99

FLOWR=$(command -v flowr || true)
if [ -z "$FLOWR" ] || [ ! -x "$FLOWR" ]; then
  fail "flowr binary missing from PATH"
  echo "0" > /logs/verifier/reward.txt
  exit 0
fi

##################################################################
# Regression subset (R1-R5 contracts still hold)
##################################################################

cat > wf_reg1.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo A > a.out"
  - name: b
    cmd: "cat a.out > b.out"
    needs: [a]
Y
rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id reg1 > /dev/null 2>&1
[ "$?" = "0" ] && pass "Reg-1 basic run exits 0" || fail "Reg-1 basic rc"
[ -f .flowr/runs/reg1/report.json ] && pass "Reg-1 report.json exists" || fail "Reg-1 report missing"

cat > wf_cyc.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [b]
  - name: b
    cmd: "true"
    needs: [a]
Y
$FLOWR inspect wf_cyc.yaml > /dev/null 2>&1
[ "$?" = "2" ] && pass "Reg-2 cycle exit 2" || fail "Reg-2 cycle code"

cat > wf_un.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [ghost]
Y
$FLOWR inspect wf_un.yaml > /dev/null 2>&1
[ "$?" = "3" ] && pass "Reg-3 unknown dep exit 3" || fail "Reg-3 unknown dep code"

cat > wf_retry.yaml <<'Y'
version: 1
steps:
  - name: flaky
    cmd: "exit 1"
    retry: {count: 2, backoff: fixed, initial_ms: 10}
    on_failure: continue
Y
rm -rf .flowr
$FLOWR run wf_retry.yaml --run-id reg4 > /dev/null 2>&1
ATT=$(jq -r '.steps.flaky.attempts' .flowr/runs/reg4/report.json)
[ "$ATT" = "3" ] && pass "Reg-4 retry attempts=3" || fail "Reg-4 attempts: $ATT"

cat > wf_cache.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "echo hi > artifact.bin"
    outputs: ["artifact.bin"]
Y
rm -rf .flowr artifact.bin
$FLOWR run wf_cache.yaml --run-id regC1 > /dev/null 2>&1
$FLOWR run wf_cache.yaml --run-id regC2 > /dev/null 2>&1
STAT=$(jq -r '.steps.build.status' .flowr/runs/regC2/report.json)
[ "$STAT" = "cached" ] && pass "Reg-5 cached on rerun" || fail "Reg-5 cache status: $STAT"

cat > wf_fe.yaml <<'Y'
version: 1
steps:
  - name: f
    foreach:
      items: ["x","y"]
    cmd: "echo ${FLOWR_FOREACH_ITEM}"
Y
rm -rf .flowr
$FLOWR run wf_fe.yaml --run-id reg6 > /dev/null 2>&1
S0=$(jq -r '.steps["f[idx=0]"].status' .flowr/runs/reg6/report.json)
S1=$(jq -r '.steps["f[idx=1]"].status' .flowr/runs/reg6/report.json)
[ "$S0" = "ok" ] && [ "$S1" = "ok" ] && pass "Reg-6 foreach cells ok" || fail "Reg-6 $S0/$S1"

cat > wf_sec.yaml <<'Y'
version: 1
secrets:
  keys: ["SECRET_TOKEN"]
steps:
  - name: leak
    cmd: "echo token=${secret.SECRET_TOKEN}"
Y
rm -rf .flowr
SECRET_TOKEN="supersecret" $FLOWR run wf_sec.yaml --run-id reg7 > /dev/null 2>&1
if grep -q "supersecret" .flowr/runs/reg7/steps/leak/stdout 2>/dev/null; then
  fail "Reg-7 secret leaked"
else
  pass "Reg-7 secret redacted"
fi

cat > wf_art.yaml <<'Y'
version: 1
steps:
  - name: mk
    cmd: "echo aa > out.txt"
    artifacts:
      - {name: a1, path: out.txt, required: true}
Y
rm -rf .flowr out.txt
$FLOWR run wf_art.yaml --run-id reg8 > /dev/null 2>&1
P=$(jq -r '.steps.mk.artifacts[0].present' .flowr/runs/reg8/report.json)
[ "$P" = "true" ] && pass "Reg-8 artifact present" || fail "Reg-8 artifact: $P"

cat > wf_tm.yaml <<'Y'
version: 1
steps:
  - name: slow
    cmd: "sleep 5"
    timeout_ms: 300
Y
rm -rf .flowr
$FLOWR run wf_tm.yaml --run-id reg9 > /dev/null 2>&1
ERR=$(jq -r '.steps.slow.error' .flowr/runs/reg9/report.json)
TO=$(jq -r '.steps.slow.timed_out' .flowr/runs/reg9/report.json)
[ "$ERR" = "timeout" ] && [ "$TO" = "true" ] && pass "Reg-9 timeout fired" || fail "Reg-9 err=$ERR to=$TO"

cat > wf_pm.yaml <<'Y'
version: 1
steps:
  - name: e
    cmd: "echo ${X} > outpm.txt"
Y
rm -rf .flowr outpm.txt
$FLOWR run wf_pm.yaml --run-id reg10 --param X=hello > /dev/null 2>&1
grep -q "hello" outpm.txt && pass "Reg-10 --param injected" || fail "Reg-10 param"

cat > wf_g.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "true"
  - name: test
    cmd: "true"
    needs: [build]
Y
$FLOWR graph wf_g.yaml > /tmp/regg.dot 2>/dev/null
[ "$?" = "0" ] && pass "Reg-11 graph exit 0" || fail "Reg-11 graph rc"
grep -q '"build" -> "test";' /tmp/regg.dot && pass "Reg-11 graph edge" || fail "Reg-11 graph edge"

##################################################################
# F24 - Named locks
##################################################################

# F24-a: basic exclusive lock serializes two steps, both finish ok
cat > wf_lk1.yaml <<'Y'
version: 1
locks:
  deploy_slot:
    mode: exclusive
steps:
  - name: a
    cmd: "sleep 0.2"
    lock: deploy_slot
  - name: b
    cmd: "sleep 0.2"
    lock: deploy_slot
Y
rm -rf .flowr
$FLOWR run wf_lk1.yaml --run-id lk1 --max-parallel 4 > /dev/null 2>&1
SA=$(jq -r '.steps.a.status' .flowr/runs/lk1/report.json)
SB=$(jq -r '.steps.b.status' .flowr/runs/lk1/report.json)
[ "$SA" = "ok" ] && [ "$SB" = "ok" ] && pass "F24-a both ok under exclusive lock" || fail "F24-a $SA/$SB"

# F24-b: lock_acquired / lock_released events
EVA=$(grep -c '"event":"lock_acquired"' .flowr/runs/lk1/events.ndjson)
EVR=$(grep -c '"event":"lock_released"' .flowr/runs/lk1/events.ndjson)
[ "$EVA" = "2" ] && pass "F24-b two lock_acquired events" || fail "F24-b acquired: $EVA"
[ "$EVR" = "2" ] && pass "F24-b two lock_released events" || fail "F24-b released: $EVR"

# F24-c: locks_requested per step
LR=$(jq -rc '.steps.a.locks_requested' .flowr/runs/lk1/report.json)
echo "$LR" | grep -q '"name":"deploy_slot"' && echo "$LR" | grep -q '"mode":"exclusive"' && pass "F24-c locks_requested populated" || fail "F24-c: $LR"

# F24-d: locks_summary top-level
DECL=$(jq -rc '.locks_summary.declared' .flowr/runs/lk1/report.json)
ACQ=$(jq -r '.locks_summary.acquisitions' .flowr/runs/lk1/report.json)
DL=$(jq -r '.locks_summary.deadlocked' .flowr/runs/lk1/report.json)
[ "$DECL" = '["deploy_slot"]' ] && pass "F24-d declared list" || fail "F24-d declared: $DECL"
[ "$ACQ" = "2" ] && pass "F24-d acquisitions=2" || fail "F24-d acq: $ACQ"
[ "$DL" = "false" ] && pass "F24-d deadlocked=false" || fail "F24-d dl: $DL"

# F24-e: shared lock with capacity 2 allows concurrent holders
cat > wf_lk2.yaml <<'Y'
version: 1
locks:
  readonly_db:
    mode: shared
    capacity: 2
steps:
  - name: r1
    cmd: "sleep 0.1"
    locks:
      - {name: readonly_db, mode: shared}
  - name: r2
    cmd: "sleep 0.1"
    locks:
      - {name: readonly_db, mode: shared}
Y
rm -rf .flowr
$FLOWR run wf_lk2.yaml --run-id lk2 --max-parallel 4 > /dev/null 2>&1
R1S=$(jq -r '.steps.r1.status' .flowr/runs/lk2/report.json)
R2S=$(jq -r '.steps.r2.status' .flowr/runs/lk2/report.json)
[ "$R1S" = "ok" ] && [ "$R2S" = "ok" ] && pass "F24-e shared holders ok" || fail "F24-e $R1S/$R2S"
ACQ=$(jq -r '.locks_summary.acquisitions' .flowr/runs/lk2/report.json)
[ "$ACQ" = "2" ] && pass "F24-e two acquisitions" || fail "F24-e acq: $ACQ"

# F24-f: invalid mode on top-level lock → exit 4
cat > wf_lk3.yaml <<'Y'
version: 1
locks:
  x:
    mode: bogus
steps:
  - name: a
    cmd: "true"
    lock: x
Y
$FLOWR run wf_lk3.yaml --run-id lk3 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-f invalid mode exit 4" || fail "F24-f rc"

# F24-g: unknown lock reference → exit 4
cat > wf_lk4.yaml <<'Y'
version: 1
locks:
  exists:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
    lock: nonexistent
Y
$FLOWR run wf_lk4.yaml --run-id lk4 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-g unknown lock exit 4" || fail "F24-g rc"

# F24-h: capacity on exclusive → exit 4
cat > wf_lk5.yaml <<'Y'
version: 1
locks:
  x:
    mode: exclusive
    capacity: 5
steps:
  - name: a
    cmd: "true"
    lock: x
Y
$FLOWR run wf_lk5.yaml --run-id lk5 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-h capacity on exclusive exit 4" || fail "F24-h rc"

# F24-i: lock: + locks: mutual exclusion → exit 4
cat > wf_lk6.yaml <<'Y'
version: 1
locks:
  x:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
    lock: x
    locks: [{name: x, mode: exclusive}]
Y
$FLOWR run wf_lk6.yaml --run-id lk6 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-i lock+locks exit 4" || fail "F24-i rc"

# F24-j: shared request on exclusive-declared lock → exit 4
cat > wf_lk7.yaml <<'Y'
version: 1
locks:
  x:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
    locks: [{name: x, mode: shared}]
Y
$FLOWR run wf_lk7.yaml --run-id lk7 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-j shared on exclusive decl exit 4" || fail "F24-j rc"

# F24-k: plan.json has locks_declared and per-step locks_requested
cat > wf_lk9.yaml <<'Y'
version: 1
locks:
  slot1:
    mode: exclusive
  slot2:
    mode: shared
    capacity: 3
steps:
  - name: a
    cmd: "true"
    lock: slot1
  - name: b
    cmd: "true"
    locks:
      - {name: slot2, mode: shared}
Y
rm -rf .flowr
$FLOWR run wf_lk9.yaml --dry-run --run-id lk9 > /tmp/plan_lk9.json 2>&1
DECL=$(jq -rc '.locks_declared' /tmp/plan_lk9.json)
[ "$DECL" = '["slot1","slot2"]' ] && pass "F24-k plan.locks_declared sorted" || fail "F24-k decl: $DECL"
LR=$(jq -rc '.steps[0].locks_requested' /tmp/plan_lk9.json)
[ "$LR" != "null" ] && [ "$LR" != "[]" ] && pass "F24-k plan step locks_requested present" || fail "F24-k lr: $LR"

# F24-l: cached step reports neutral lock fields
cat > wf_lk10.yaml <<'Y'
version: 1
locks:
  x:
    mode: exclusive
steps:
  - name: a
    cmd: "echo hi > artL10.bin"
    outputs: ["artL10.bin"]
    lock: x
Y
rm -rf .flowr artL10.bin
$FLOWR run wf_lk10.yaml --run-id lk10a > /dev/null 2>&1
$FLOWR run wf_lk10.yaml --run-id lk10b > /dev/null 2>&1
STAT=$(jq -r '.steps.a.status' .flowr/runs/lk10b/report.json)
LR=$(jq -rc '.steps.a.locks_requested' .flowr/runs/lk10b/report.json)
LW=$(jq -r '.steps.a.locks_wait_ms' .flowr/runs/lk10b/report.json)
[ "$STAT" = "cached" ] && [ "$LR" = "[]" ] && [ "$LW" = "0" ] && pass "F24-l cached neutral locks" || fail "F24-l $STAT/$LR/$LW"

# F24-m: graph dotted edge for lock conflict
cat > wf_lk11.yaml <<'Y'
version: 1
locks:
  slot:
    mode: exclusive
steps:
  - name: apple
    cmd: "true"
    lock: slot
  - name: banana
    cmd: "true"
    lock: slot
Y
$FLOWR graph wf_lk11.yaml > /tmp/glk.dot 2>/dev/null
grep -q '"apple" -> "banana" \[style="dotted"\];' /tmp/glk.dot && pass "F24-m dotted lock edge" || fail "F24-m: $(cat /tmp/glk.dot)"

# F24-n: invalid lock identifier → exit 4
cat > wf_lk12.yaml <<'Y'
version: 1
locks:
  "1bad":
    mode: exclusive
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_lk12.yaml --run-id lk12 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F24-n invalid lock name exit 4" || fail "F24-n rc"

# F24-o: step with zero locks reports locks_wait_ms=0 and []
cat > wf_lk13.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_lk13.yaml --run-id lk13 > /dev/null 2>&1
LW=$(jq -r '.steps.a.locks_wait_ms' .flowr/runs/lk13/report.json)
LR=$(jq -rc '.steps.a.locks_requested' .flowr/runs/lk13/report.json)
DECL=$(jq -rc '.locks_summary.declared' .flowr/runs/lk13/report.json)
[ "$LW" = "0" ] && [ "$LR" = "[]" ] && [ "$DECL" = "[]" ] && pass "F24-o no-lock step neutral" || fail "F24-o $LW/$LR/$DECL"

##################################################################
# F25 - flowr diff
##################################################################

rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id dA > /dev/null 2>&1
$FLOWR run wf_reg1.yaml --run-id dB > /dev/null 2>&1
$FLOWR diff dA dB > /tmp/diff1.json 2>/dev/null
[ "$?" = "0" ] && pass "F25-a diff exit 0" || fail "F25-a rc"
RA=$(jq -r '.run_a' /tmp/diff1.json)
RB=$(jq -r '.run_b' /tmp/diff1.json)
[ "$RA" = "dA" ] && [ "$RB" = "dB" ] && pass "F25-a run_a/run_b echoed" || fail "F25-a ids"

COM=$(jq -rc '.steps.common | keys | sort' /tmp/diff1.json)
[ "$COM" = '["a","b"]' ] && pass "F25-b common a,b" || fail "F25-b: $COM"

$FLOWR diff dA nonexistent_run > /dev/null 2>&1
[ "$?" = "5" ] && pass "F25-c missing run exit 5" || fail "F25-c rc"

$FLOWR diff dA dA > /dev/null 2>&1
[ "$?" = "4" ] && pass "F25-d same id exit 4" || fail "F25-d rc"

$FLOWR diff dA > /dev/null 2>&1
[ "$?" = "4" ] && pass "F25-e single arg exit 4" || fail "F25-e rc"

$FLOWR diff dA dB --resume xx > /dev/null 2>&1
[ "$?" = "4" ] && pass "F25-f unsupported flag exit 4" || fail "F25-f rc"

DEL=$(jq -r '.total_duration_ms | has("delta_ms")' /tmp/diff1.json)
[ "$DEL" = "true" ] && pass "F25-g duration delta_ms present" || fail "F25-g"

for K in cache_summary timeouts_summary artifacts_summary locks_summary; do
  V=$(jq -r ".$K" /tmp/diff1.json)
  if [ "$V" != "null" ] && [ -n "$V" ]; then
    pass "F25-h diff.$K present"
  else
    fail "F25-h missing $K"
  fi
done

# F25-i: steps asymmetric
cat > wf_extra.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo A > a.out"
  - name: b
    cmd: "cat a.out > b.out"
    needs: [a]
  - name: c
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id dsym_a > /dev/null 2>&1
$FLOWR run wf_extra.yaml --run-id dsym_b > /dev/null 2>&1
$FLOWR diff dsym_a dsym_b > /tmp/diff_sym.json 2>/dev/null
OIB=$(jq -rc '.steps.only_in_b' /tmp/diff_sym.json)
[ "$OIB" = '["c"]' ] && pass "F25-i only_in_b=[c]" || fail "F25-i: $OIB"

PA=$(jq -rc '.params.only_in_a' /tmp/diff1.json)
[ "$PA" = "{}" ] && pass "F25-j params.only_in_a={}" || fail "F25-j: $PA"

# Recreate the pair used by the filter checks; F25 requires both run
# directories to exist before --only-step/--skip-step validation applies.
rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id dA > /dev/null 2>&1
$FLOWR run wf_reg1.yaml --run-id dB > /dev/null 2>&1
$FLOWR diff dA dB --only-step a > /tmp/diff_only.json 2>/dev/null
[ "$?" = "0" ] && pass "F25-k only-step exit 0" || fail "F25-k rc"

$FLOWR diff dA dB --only-step ghost > /dev/null 2>&1
[ "$?" = "3" ] && pass "F25-l unknown --only-step exit 3" || fail "F25-l rc"

# F25-m: diff locks_summary includes delta
cat > wf_lkdiff.yaml <<'Y'
version: 1
locks:
  x:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
    lock: x
Y
rm -rf .flowr
$FLOWR run wf_lkdiff.yaml --run-id dlk1 > /dev/null 2>&1
$FLOWR run wf_reg1.yaml --run-id dlk2 > /dev/null 2>&1
$FLOWR diff dlk1 dlk2 > /tmp/diffLK.json 2>/dev/null
DELTA=$(jq -r '.locks_summary.acquisitions.delta' /tmp/diffLK.json)
# run dlk1 (one acq) vs dlk2 (zero) → delta = 0 - 1 = -1
[ "$DELTA" = "-1" ] && pass "F25-m locks acquisition delta=-1" || fail "F25-m delta: $DELTA"

##################################################################
# F26 - flowr lint
##################################################################

cat > wf_clean.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
Y
$FLOWR lint wf_clean.yaml > /tmp/lint1.json 2>/dev/null
[ "$?" = "0" ] && pass "F26-a clean exit 0" || fail "F26-a rc"
WC=$(jq -r '.summary.warnings' /tmp/lint1.json)
[ "$WC" = "0" ] && pass "F26-a warnings=0" || fail "F26-a wc: $WC"
RC=$(jq -r '.rules_checked | length' /tmp/lint1.json)
[ "$RC" = "10" ] && pass "F26-a 10 rules listed" || fail "F26-a rules: $RC"

cat > wf_L001.yaml <<'Y'
version: 1
steps:
  - name: flaky
    cmd: "true"
    retries: 3
Y
$FLOWR lint wf_L001.yaml > /tmp/l1.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT001")] | length' /tmp/l1.json)
[ "$CNT" = "1" ] && pass "F26-b LINT001 scalar retries" || fail "F26-b: $CNT"

cat > wf_L003.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    timeout_ms: 50
Y
$FLOWR lint wf_L003.yaml > /tmp/l3.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT003")] | length' /tmp/l3.json)
[ "$CNT" = "1" ] && pass "F26-c LINT003 tiny timeout" || fail "F26-c: $CNT"

cat > wf_L005.yaml <<'Y'
version: 1
locks:
  x:
    mode: shared
    capacity: 1
steps:
  - name: a
    cmd: "true"
    locks:
      - {name: x, mode: shared}
Y
$FLOWR lint wf_L005.yaml > /tmp/l5.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT005")] | length' /tmp/l5.json)
[ "$CNT" = "1" ] && pass "F26-d LINT005 shared cap1" || fail "F26-d: $CNT"

cat > wf_L007.yaml <<'Y'
version: 1
secrets:
  keys: ["NEVER_USED"]
steps:
  - name: a
    cmd: "true"
Y
$FLOWR lint wf_L007.yaml > /tmp/l7.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT007")] | length' /tmp/l7.json)
[ "$CNT" = "1" ] && pass "F26-e LINT007 unused secret" || fail "F26-e: $CNT"

cat > wf_L009.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    matrix:
      os: [only_one]
Y
$FLOWR lint wf_L009.yaml > /tmp/l9.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT009")] | length' /tmp/l9.json)
[ "$CNT" = "1" ] && pass "F26-f LINT009 one-value matrix" || fail "F26-f: $CNT"

cat > wf_L010.yaml <<'Y'
version: 1
locks:
  never_used:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
Y
$FLOWR lint wf_L010.yaml > /tmp/l10.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT010")] | length' /tmp/l10.json)
[ "$CNT" = "1" ] && pass "F26-g LINT010 unused lock" || fail "F26-g: $CNT"

# --strict-warnings exit 7 when warnings
$FLOWR lint wf_L001.yaml --strict-warnings > /dev/null 2>&1
[ "$?" = "7" ] && pass "F26-h strict exit 7" || fail "F26-h rc"

$FLOWR lint wf_clean.yaml --strict-warnings > /dev/null 2>&1
[ "$?" = "0" ] && pass "F26-i strict clean exit 0" || fail "F26-i rc"

# text format
$FLOWR lint wf_L001.yaml --format text > /tmp/lintT.txt 2>/dev/null
[ "$?" = "0" ] && pass "F26-j text format exit 0" || fail "F26-j rc"
grep -q '^LINT001:flaky ' /tmp/lintT.txt && pass "F26-j text rule:step" || fail "F26-j content"
grep -q '^summary: warnings=' /tmp/lintT.txt && pass "F26-j text summary" || fail "F26-j summary"

$FLOWR lint wf_L007.yaml --format text > /tmp/lintT2.txt 2>/dev/null
grep -q '^LINT007:- ' /tmp/lintT2.txt && pass "F26-k workflow-level dash in text" || fail "F26-k: $(cat /tmp/lintT2.txt)"

$FLOWR lint wf_clean.yaml --format xml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F26-l invalid --format exit 4" || fail "F26-l rc"

$FLOWR lint /does/not/exist.yaml > /dev/null 2>&1
[ "$?" = "5" ] && pass "F26-m missing workflow exit 5" || fail "F26-m rc"

$FLOWR lint wf_clean.yaml --max-parallel 2 > /dev/null 2>&1
[ "$?" = "4" ] && pass "F26-n unsupported flag exit 4" || fail "F26-n rc"

# cycle / unknown dep propagate to lint
$FLOWR lint wf_cyc.yaml > /dev/null 2>&1
[ "$?" = "2" ] && pass "F26-o cycle exit 2 in lint" || fail "F26-o rc"

$FLOWR lint wf_un.yaml > /dev/null 2>&1
[ "$?" = "3" ] && pass "F26-p unknown dep exit 3 in lint" || fail "F26-p rc"

##################################################################
# Final reward
##################################################################

TOTAL=$((PASS+FAIL))
echo "==================================================="
echo "==================================================="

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

if [ "$FAIL" = "0" ] && [ "$PASS" -gt 0 ]; then
  echo "1" > /logs/verifier/reward.txt
else
  echo "0" > /logs/verifier/reward.txt
fi
exit 0
