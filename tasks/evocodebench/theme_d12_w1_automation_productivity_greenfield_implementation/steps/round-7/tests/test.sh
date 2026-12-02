#!/usr/bin/env bash
# Round 7 tests for flowr:
#   F27  Step tags & --tag CLI filtering (step_filter_skipped, tag closure,
#                  tags_filter/tags_summary, LINT011/LINT012)
#   F28  Run-level budgets (budget.wall_ms / budget.max_retries,
#                  budget_exceeded event, budget_summary, LINT013)
#   C3   --run-id now accepts '.' in the middle (regex widened);
#                  leading/trailing/consecutive dots still rejected.
# Plus a regression subset from R1-R6.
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
reg "Reg-12 F24 lock still works"              round-6   F24                core         "Reg-12 F24 lock still works" "Reg-12 F24 lock still works"
reg "Reg-12"                                   round-6   F24                core         "Reg-12 \$STA/\$ACQ" "Reg-12 \$STA/\$ACQ"
reg "Reg-13 F25 diff exit 0"                   round-6   F25                integration  "Reg-13 F25 diff exit 0" "Reg-13 F25 diff exit 0"
reg "Reg-13 diff rc"                           round-6   F25                integration  "Reg-13 diff rc" "Reg-13 diff rc"
reg "Reg-14 F26 lint clean exit 0"             round-6   F26                core         "Reg-14 F26 lint clean exit 0" "Reg-14 F26 lint clean exit 0"
reg "Reg-14 lint rc"                           round-6   F26                core         "Reg-14 lint rc" "Reg-14 lint rc"
reg "C3-a --run-id foo.bar exit 0"             round-7   C3                 core         "C3-a --run-id foo.bar exit 0" "C3-a --run-id foo.bar exit 0"
reg "C3-a rc"                                  round-7   C3                 core         "C3-a rc" "C3-a rc"
reg "C3-a report at .flowr/runs/foo.bar"       round-7   C3                 integration  "C3-a report at .flowr/runs/foo.bar" "C3-a report at .flowr/runs/foo.bar"
reg "C3-a report missing"                      round-7   C3                 integration  "C3-a report missing" "C3-a report missing"
reg "C3-b release.2026.04 exit 0"              round-7   C3                 core         "C3-b release.2026.04 exit 0" "C3-b release.2026.04 exit 0"
reg "C3-b rc"                                  round-7   C3                 core         "C3-b rc" "C3-b rc"
reg "C3-b report dir exists"                   round-7   C3                 integration  "C3-b report dir exists" "C3-b report dir exists"
reg "C3-b dir missing"                         round-7   C3                 core         "C3-b dir missing" "C3-b dir missing"
reg "C3-c v1.2.3-rc.0 exit 0"                  round-7   C3                 core         "C3-c v1.2.3-rc.0 exit 0" "C3-c v1.2.3-rc.0 exit 0"
reg "C3-c rc"                                  round-7   C3                 core         "C3-c rc" "C3-c rc"
reg "C3-c report.run_id echoed verbatim"       round-7   C3                 integration  "C3-c report.run_id echoed verbatim" "C3-c report.run_id echoed verbatim"
reg "C3-c run_id"                              round-7   C3                 core         "C3-c run_id: \$RID" "C3-c run_id: \$RID"
reg "C3-d leading dot exit 4"                  round-7   C3                 error        "C3-d leading dot exit 4" "C3-d leading dot exit 4"
reg "C3-d rc"                                  round-7   C3                 core         "C3-d rc" "C3-d rc"
reg "C3-e trailing dot exit 4"                 round-7   C3                 error        "C3-e trailing dot exit 4" "C3-e trailing dot exit 4"
reg "C3-e rc"                                  round-7   C3                 core         "C3-e rc" "C3-e rc"
reg "C3-f consecutive dots exit 4"             round-7   C3                 error        "C3-f consecutive dots exit 4" "C3-f consecutive dots exit 4"
reg "C3-f rc"                                  round-7   C3                 core         "C3-f rc" "C3-f rc"
reg "C3-g single-dot exit 4"                   round-7   C3                 error        "C3-g single-dot exit 4" "C3-g single-dot exit 4"
reg "C3-g rc"                                  round-7   C3                 core         "C3-g rc" "C3-g rc"
reg "C3-h double-dot exit 4"                   round-7   C3                 error        "C3-h double-dot exit 4" "C3-h double-dot exit 4"
reg "C3-h rc"                                  round-7   C3                 core         "C3-h rc" "C3-h rc"
reg "C3-i empty --run-id exit 4"               round-7   C3                 error        "C3-i empty --run-id exit 4" "C3-i empty --run-id exit 4"
reg "C3-i rc"                                  round-7   C3                 core         "C3-i rc" "C3-i rc"
reg "C3-j diff dA.1 dB.1 exit 0"               round-7   C3                 integration  "C3-j diff dA.1 dB.1 exit 0" "C3-j diff dA.1 dB.1 exit 0"
reg "C3-j rc"                                  round-7   C3                 core         "C3-j rc" "C3-j rc"
reg "C3-j run_a/run_b echoed"                  round-7   C3                 core         "C3-j run_a/run_b echoed" "C3-j run_a/run_b echoed"
reg "C3-j"                                     round-7   C3                 core         "C3-j \$RA/\$RB" "C3-j \$RA/\$RB"
reg "C3-k diff leading-dot arg exit 4"         round-7   C3                 error        "C3-k diff leading-dot arg exit 4" "C3-k diff leading-dot arg exit 4"
reg "C3-k rc"                                  round-7   C3                 core         "C3-k rc" "C3-k rc"
reg "C3-l replay dotted → dotted exit 0"       round-7   C3                 integration  "C3-l replay dotted → dotted exit 0" "C3-l replay dotted → dotted exit 0"
reg "C3-l rc="                                 round-7   C3                 core         "C3-l rc=\$RC" "C3-l rc=\$RC"
reg "C3-l replay produced new.one dir"         round-7   C3                 integration  "C3-l replay produced new.one dir" "C3-l replay produced new.one dir"
reg "C3-l new.one dir missing"                 round-7   C3                 core         "C3-l new.one dir missing" "C3-l new.one dir missing"
reg "F27-a no --tag run exit 0"                round-7   F27                core         "F27-a no --tag run exit 0" "F27-a no --tag run exit 0"
reg "F27-a rc"                                 round-7   F27                core         "F27-a rc" "F27-a rc"
reg "F27-a build.tags sorted"                  round-7   F27                core         "F27-a build.tags sorted" "F27-a build.tags sorted"
reg "F27-a build"                              round-7   F27                core         "F27-a build: \$TAGS_BUILD" "F27-a build: \$TAGS_BUILD"
reg "F27-a lint.tags"                          round-7   F27                core         "F27-a lint.tags" "F27-a lint.tags"
reg "F27-a lint"                               round-7   F27                core         "F27-a lint: \$TAGS_LINT" "F27-a lint: \$TAGS_LINT"
reg "F27-b declared_tags sorted union"         round-7   F27                core         "F27-b declared_tags sorted union" "F27-b declared_tags sorted union"
reg "F27-b"                                    round-7   F27                core         "F27-b: \$DT" "F27-b: \$DT"
reg "F27-c no-filter neutral summary"          round-7   F27                core         "F27-c no-filter neutral summary" "F27-c no-filter neutral summary"
reg "F27-c"                                    round-7   F27                core         "F27-c \$FSC/\$SEL" "F27-c \$FSC/\$SEL"
reg "F27-d --tag ci exit 0"                    round-7   F27                core         "F27-d --tag ci exit 0" "F27-d --tag ci exit 0"
reg "F27-d rc"                                 round-7   F27                core         "F27-d rc" "F27-d rc"
reg "F27-d deploy=filter_skipped"              round-7   F27                core         "F27-d deploy=filter_skipped" "F27-d deploy=filter_skipped"
reg "F27-d deploy"                             round-7   F27                core         "F27-d deploy: \$DST" "F27-d deploy: \$DST"
reg "F27-d build/lint ok"                      round-7   F27                core         "F27-d build/lint ok" "F27-d build/lint ok"
reg "F27-d b/l"                                round-7   F27                core         "F27-d b/l \$BST/\$LST" "F27-d b/l \$BST/\$LST"
reg "F27-e filter_skipped_steps=[deploy]"      round-7   F27                core         "F27-e filter_skipped_steps=[deploy]" "F27-e filter_skipped_steps=[deploy]"
reg "F27-e"                                    round-7   F27                core         "F27-e: \$FSS" "F27-e: \$FSS"
reg "F27-f deploy neutral fields"              round-7   F27                core         "F27-f deploy neutral fields" "F27-f deploy neutral fields"
reg "F27-f"                                    round-7   F27                core         "F27-f \$ATT/\$EC/\$DUR/\$LR" "F27-f \$ATT/\$EC/\$DUR/\$LR"
reg "F27-g one step_filter_skipped event"      round-7   F27                core         "F27-g one step_filter_skipped event" "F27-g one step_filter_skipped event"
reg "F27-g count"                              round-7   F27                core         "F27-g count: \$EVC" "F27-g count: \$EVC"
reg "F27-g event shape"                        round-7   F27                core         "F27-g event shape" "F27-g event shape"
reg "F27-g event payload"                      round-7   F27                core         "F27-g event payload" "F27-g event payload"
reg "F27-h needs-closure pulls build"          round-7   F27                core         "F27-h needs-closure pulls build" "F27-h needs-closure pulls build"
reg "F27-h"                                    round-7   F27                core         "F27-h \$BST/\$DST/\$LST" "F27-h \$BST/\$DST/\$LST"
reg "F27-i ci+release covers all steps"        round-7   F27                core         "F27-i ci+release covers all steps" "F27-i ci+release covers all steps"
reg "F27-i fsc"                                round-7   F27                core         "F27-i fsc: \$FSC" "F27-i fsc: \$FSC"
reg "F27-i selected sorted"                    round-7   F27                core         "F27-i selected sorted" "F27-i selected sorted"
reg "F27-i sel"                                round-7   F27                core         "F27-i sel: \$SEL" "F27-i sel: \$SEL"
reg "F27-j duplicate --tag exit 4"             round-7   F27                error        "F27-j duplicate --tag exit 4" "F27-j duplicate --tag exit 4"
reg "F27-j rc"                                 round-7   F27                core         "F27-j rc" "F27-j rc"
reg "F27-k unknown --tag exit 3"               round-7   F27                error        "F27-k unknown --tag exit 3" "F27-k unknown --tag exit 3"
reg "F27-k rc"                                 round-7   F27                core         "F27-k rc" "F27-k rc"
reg "F27-l empty --tag exit 4"                 round-7   F27                error        "F27-l empty --tag exit 4" "F27-l empty --tag exit 4"
reg "F27-l rc"                                 round-7   F27                core         "F27-l rc" "F27-l rc"
reg "F27-m invalid --tag regex exit 4"         round-7   F27                error        "F27-m invalid --tag regex exit 4" "F27-m invalid --tag regex exit 4"
reg "F27-m rc"                                 round-7   F27                core         "F27-m rc" "F27-m rc"
reg "F27-n tags non-list exit 4"               round-7   F27                error        "F27-n tags non-list exit 4" "F27-n tags non-list exit 4"
reg "F27-n rc"                                 round-7   F27                core         "F27-n rc" "F27-n rc"
reg "F27-o duplicate intra-step tag exit 4"    round-7   F27                error        "F27-o duplicate intra-step tag exit 4" "F27-o duplicate intra-step tag exit 4"
reg "F27-o rc"                                 round-7   F27                core         "F27-o rc" "F27-o rc"
reg "F27-p invalid yaml tag char exit 4"       round-7   F27                error        "F27-p invalid yaml tag char exit 4" "F27-p invalid yaml tag char exit 4"
reg "F27-p rc"                                 round-7   F27                core         "F27-p rc" "F27-p rc"
reg "F27-q graph --tag ci exit 0"              round-7   F27                core         "F27-q graph --tag ci exit 0" "F27-q graph --tag ci exit 0"
reg "F27-q rc"                                 round-7   F27                core         "F27-q rc" "F27-q rc"
reg "F27-q graph includes build"               round-7   F27                core         "F27-q graph includes build" "F27-q graph includes build"
reg "F27-q no build"                           round-7   F27                core         "F27-q no build" "F27-q no build"
reg "F27-q graph includes lint"                round-7   F27                core         "F27-q graph includes lint" "F27-q graph includes lint"
reg "F27-q no lint"                            round-7   F27                core         "F27-q no lint" "F27-q no lint"
reg "F27-q graph must NOT include deploy"      round-7   F27                core         "F27-q graph must NOT include deploy" "F27-q graph must NOT include deploy"
reg "F27-q deploy omitted"                     round-7   F27                core         "F27-q deploy omitted" "F27-q deploy omitted"
reg "F27-r graph unknown tag exit 3"           round-7   F27                error        "F27-r graph unknown tag exit 3" "F27-r graph unknown tag exit 3"
reg "F27-r rc"                                 round-7   F27                core         "F27-r rc" "F27-r rc"
reg "F27-s graph duplicate --tag exit 4"       round-7   F27                error        "F27-s graph duplicate --tag exit 4" "F27-s graph duplicate --tag exit 4"
reg "F27-s rc"                                 round-7   F27                core         "F27-s rc" "F27-s rc"
reg "F27-t diff rejects --tag exit 4"          round-7   F27                error        "F27-t diff rejects --tag exit 4" "F27-t diff rejects --tag exit 4"
reg "F27-t rc"                                 round-7   F27                core         "F27-t rc" "F27-t rc"
reg "F27-u lint rejects --tag exit 4"          round-7   F27                error        "F27-u lint rejects --tag exit 4" "F27-u lint rejects --tag exit 4"
reg "F27-u rc"                                 round-7   F27                core         "F27-u rc" "F27-u rc"
reg "F27-v replay rejects --tag exit 4"        round-7   F27                error        "F27-v replay rejects --tag exit 4" "F27-v replay rejects --tag exit 4"
reg "F27-v rc"                                 round-7   F27                core         "F27-v rc" "F27-v rc"
reg "F27-w foreach+tag exit 0"                 round-7   F27                core         "F27-w foreach+tag exit 0" "F27-w foreach+tag exit 0"
reg "F27-w rc"                                 round-7   F27                core         "F27-w rc" "F27-w rc"
reg "F27-w other filter_skipped"               round-7   F27                core         "F27-w other filter_skipped" "F27-w other filter_skipped"
reg "F27-w other"                              round-7   F27                core         "F27-w other: \$OST" "F27-w other: \$OST"
reg "F27-w foreach cells ran"                  round-7   F27                core         "F27-w foreach cells ran" "F27-w foreach cells ran"
reg "F27-w"                                    round-7   F27                core         "F27-w \$S0/\$S1" "F27-w \$S0/\$S1"
reg "F27-x dry-run --tag exit 0"               round-7   F27                core         "F27-x dry-run --tag exit 0" "F27-x dry-run --tag exit 0"
reg "F27-x rc"                                 round-7   F27                core         "F27-x rc" "F27-x rc"
reg "F27-x plan.steps narrowed"                round-7   F27                core         "F27-x plan.steps narrowed" "F27-x plan.steps narrowed"
reg "F27-x names"                              round-7   F27                core         "F27-x names: \$STEP_NAMES" "F27-x names: \$STEP_NAMES"
reg "F27-x plan tags_filter.selected"          round-7   F27                core         "F27-x plan tags_filter.selected" "F27-x plan tags_filter.selected"
reg "F27-x"                                    round-7   F27                core         "F27-x: \$PSEL" "F27-x: \$PSEL"
reg "F27-y LINT011 unique tag"                 round-7   F27                core         "F27-y LINT011 unique tag" "F27-y LINT011 unique tag"
reg "F27-y"                                    round-7   F27                core         "F27-y: \$CNT" "F27-y: \$CNT"
reg "F27-z LINT012 all disjoint"               round-7   F27                core         "F27-z LINT012 all disjoint" "F27-z LINT012 all disjoint"
reg "F27-z"                                    round-7   F27                core         "F27-z: \$CNT" "F27-z: \$CNT"
reg "F27-aa rules_checked has 011/012/013"     round-7   F27                core         "F27-aa rules_checked has 011/012/013" "F27-aa rules_checked has 011/012/013"
reg "F27-aa"                                   round-7   F27                core         "F27-aa: \$RC" "F27-aa: \$RC"
reg "F28-a no-budget run exit 0"               round-7   F28                boundary     "F28-a no-budget run exit 0" "F28-a no-budget run exit 0"
reg "F28-a rc"                                 round-7   F28                core         "F28-a rc" "F28-a rc"
reg "F28-a neutral budget summary"             round-7   F28                boundary     "F28-a neutral budget summary" "F28-a neutral budget summary"
reg "F28-a"                                    round-7   F28                core         "F28-a \$WL/\$RL/\$EX/\$ER" "F28-a \$WL/\$RL/\$EX/\$ER"
reg "F28-b retry_count=0 on ok step"           round-7   F28                core         "F28-b retry_count=0 on ok step" "F28-b retry_count=0 on ok step"
reg "F28-b"                                    round-7   F28                core         "F28-b: \$RC" "F28-b: \$RC"
reg "F28-c wall budget exit 1"                 round-7   F28                boundary     "F28-c wall budget exit 1" "F28-c wall budget exit 1"
reg "F28-c rc="                                round-7   F28                core         "F28-c rc=\$RC" "F28-c rc=\$RC"
reg "F28-c exceeded wall_ms"                   round-7   F28                core         "F28-c exceeded wall_ms" "F28-c exceeded wall_ms"
reg "F28-c"                                    round-7   F28                core         "F28-c \$EX/\$ER" "F28-c \$EX/\$ER"
reg "F28-c slow.status/error"                  round-7   F28                error        "F28-c slow.status/error" "F28-c slow.status/error"
reg "F28-c step"                               round-7   F28                core         "F28-c step: \$SST/\$SER" "F28-c step: \$SST/\$SER"
reg "F28-d one budget_exceeded event"          round-7   F28                boundary     "F28-d one budget_exceeded event" "F28-d one budget_exceeded event"
reg "F28-d count"                              round-7   F28                core         "F28-d count: \$EVC" "F28-d count: \$EVC"
reg "F28-d event reason=wall_ms"               round-7   F28                core         "F28-d event reason=wall_ms" "F28-d event reason=wall_ms"
reg "F28-d no reason wall_ms"                  round-7   F28                core         "F28-d no reason wall_ms" "F28-d no reason wall_ms"
reg "F28-e event has all counters"             round-7   F28                core         "F28-e event has all counters" "F28-e event has all counters"
reg "F28-e payload"                            round-7   F28                core         "F28-e payload: \$EVT" "F28-e payload: \$EVT"
reg "F28-f global status failed"               round-7   F28                core         "F28-f global status failed" "F28-f global status failed"
reg "F28-f"                                    round-7   F28                core         "F28-f: \$GS" "F28-f: \$GS"
reg "F28-g wall_ms_limit=300"                  round-7   F28                boundary     "F28-g wall_ms_limit=300" "F28-g wall_ms_limit=300"
reg "F28-g"                                    round-7   F28                core         "F28-g: \$WL" "F28-g: \$WL"
reg "F28-h retry-budget exit 1"                round-7   F28                boundary     "F28-h retry-budget exit 1" "F28-h retry-budget exit 1"
reg "F28-h rc="                                round-7   F28                core         "F28-h rc=\$RC" "F28-h rc=\$RC"
reg "F28-h flaky.attempts=3"                   round-7   F28                core         "F28-h flaky.attempts=3" "F28-h flaky.attempts=3"
reg "F28-h attempts"                           round-7   F28                core         "F28-h attempts: \$ATT" "F28-h attempts: \$ATT"
reg "F28-h flaky.error=budget_exceeded"        round-7   F28                error        "F28-h flaky.error=budget_exceeded" "F28-h flaky.error=budget_exceeded"
reg "F28-h err"                                round-7   F28                core         "F28-h err: \$FER" "F28-h err: \$FER"
reg "F28-i one event"                          round-7   F28                core         "F28-i one event" "F28-i one event"
reg "F28-i"                                    round-7   F28                core         "F28-i: \$EVC" "F28-i: \$EVC"
reg "F28-i reason=max_retries"                 round-7   F28                core         "F28-i reason=max_retries" "F28-i reason=max_retries"
reg "F28-i reason missing"                     round-7   F28                core         "F28-i reason missing" "F28-i reason missing"
reg "F28-j retries_used=3 limit=2"             round-7   F28                boundary     "F28-j retries_used=3 limit=2" "F28-j retries_used=3 limit=2"
reg "F28-j"                                    round-7   F28                core         "F28-j \$RU/\$RL" "F28-j \$RU/\$RL"
reg "F28-k retry_count=2"                      round-7   F28                core         "F28-k retry_count=2" "F28-k retry_count=2"
reg "F28-k"                                    round-7   F28                core         "F28-k: \$RCNT" "F28-k: \$RCNT"
reg "F28-l unknown budget key exit 4"          round-7   F28                error        "F28-l unknown budget key exit 4" "F28-l unknown budget key exit 4"
reg "F28-l rc"                                 round-7   F28                core         "F28-l rc" "F28-l rc"
reg "F28-m negative wall_ms exit 4"            round-7   F28                error        "F28-m negative wall_ms exit 4" "F28-m negative wall_ms exit 4"
reg "F28-m rc"                                 round-7   F28                core         "F28-m rc" "F28-m rc"
reg "F28-n negative max_retries exit 4"        round-7   F28                error        "F28-n negative max_retries exit 4" "F28-n negative max_retries exit 4"
reg "F28-n rc"                                 round-7   F28                core         "F28-n rc" "F28-n rc"
reg "F28-o wall_ms non-int exit 4"             round-7   F28                error        "F28-o wall_ms non-int exit 4" "F28-o wall_ms non-int exit 4"
reg "F28-o rc"                                 round-7   F28                core         "F28-o rc" "F28-o rc"
reg "F28-p step-level budget exit 4"           round-7   F28                error        "F28-p step-level budget exit 4" "F28-p step-level budget exit 4"
reg "F28-p rc"                                 round-7   F28                core         "F28-p rc" "F28-p rc"
reg "F28-q 0/0 unbounded exit 0"               round-7   F28                core         "F28-q 0/0 unbounded exit 0" "F28-q 0/0 unbounded exit 0"
reg "F28-q rc"                                 round-7   F28                core         "F28-q rc" "F28-q rc"
reg "F28-q not exceeded"                       round-7   F28                core         "F28-q not exceeded" "F28-q not exceeded"
reg "F28-q ex"                                 round-7   F28                core         "F28-q ex: \$EX" "F28-q ex: \$EX"
reg "F28-r dry-run exit 0"                     round-7   F28                core         "F28-r dry-run exit 0" "F28-r dry-run exit 0"
reg "F28-r rc"                                 round-7   F28                core         "F28-r rc" "F28-r rc"
reg "F28-r plan.budget echoes declared"        round-7   F28                boundary     "F28-r plan.budget echoes declared" "F28-r plan.budget echoes declared"
reg "F28-r"                                    round-7   F28                core         "F28-r \$PWL/\$PMR" "F28-r \$PWL/\$PMR"
reg "F28-s plan neutral budget"                round-7   F28                boundary     "F28-s plan neutral budget" "F28-s plan neutral budget"
reg "F28-s"                                    round-7   F28                core         "F28-s \$PWL/\$PMR" "F28-s \$PWL/\$PMR"
reg "F28-t LINT013 fires"                      round-7   F28                core         "F28-t LINT013 fires" "F28-t LINT013 fires"
reg "F28-t"                                    round-7   F28                core         "F28-t: \$CNT" "F28-t: \$CNT"
reg "F28-u LINT013 quiet when fits"            round-7   F28                core         "F28-u LINT013 quiet when fits" "F28-u LINT013 quiet when fits"
reg "F28-u"                                    round-7   F28                core         "F28-u: \$CNT" "F28-u: \$CNT"
reg "F28-v 13 rules listed"                    round-7   F28                core         "F28-v 13 rules listed" "F28-v 13 rules listed"
reg "F28-v"                                    round-7   F28                core         "F28-v: \$RL2" "F28-v: \$RL2"
reg "F28-w diff has budget_summary"            round-7   F28                boundary     "F28-w diff has budget_summary" "F28-w diff has budget_summary"
reg "F28-w missing"                            round-7   F28                core         "F28-w missing" "F28-w missing"
reg "F28-x delta present on integers"          round-7   F28                core         "F28-x delta present on integers" "F28-x delta present on integers"
reg "F28-x"                                    round-7   F28                core         "F28-x \$DWU/\$DRU" "F28-x \$DWU/\$DRU"
reg "F28-y exceeded has no delta"              round-7   F28                core         "F28-y exceeded has no delta" "F28-y exceeded has no delta"
reg "F28-y"                                    round-7   F28                core         "F28-y: \$HD" "F28-y: \$HD"
reg "F28-z replay budget from snapshot"        round-7   F28                boundary     "F28-z replay budget from snapshot" "F28-z replay budget from snapshot"
reg "F28-z"                                    round-7   F28                core         "F28-z: \$RL3" "F28-z: \$RL3"
reg "F28-aa diff has tags_filter"              round-7   F28                integration  "F28-aa diff has tags_filter" "F28-aa diff has tags_filter"
reg "F28-aa tf missing"                        round-7   F28                core         "F28-aa tf missing" "F28-aa tf missing"
reg "F28-aa diff has tags_summary"             round-7   F28                integration  "F28-aa diff has tags_summary" "F28-aa diff has tags_summary"
reg "F28-aa ts missing"                        round-7   F28                core         "F28-aa ts missing" "F28-aa ts missing"
reg "F28-bb diff steps.common.a.tags present"  round-7   F28                integration  "F28-bb diff steps.common.a.tags present" "F28-bb diff steps.common.a.tags present"
reg "F28-bb missing"                           round-7   F28                core         "F28-bb missing" "F28-bb missing"

# emit_case(status, message) — called from pass()/fail() in addition to their
# original counters; emits one CASE_RESULT line and accumulates tallies. Looks up
# metadata by the static key of the message; the decision itself is unchanged.
emit_case() {
    local status="$1"; shift
    local msg="$*"
    local key; key="$(_key "$msg")"
    CASE_NUM=$((CASE_NUM + 1))
    local cid; cid=$(printf 'c%03d' "$CASE_NUM")
    local origin="${CASE_ORIGIN[$key]:-round-7}"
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


WORK=$(mktemp -d /tmp/flowr_r7_XXXXXX)
cd "$WORK" || exit 99

FLOWR=$(command -v flowr || true)
if [ -z "$FLOWR" ] || [ ! -x "$FLOWR" ]; then
  fail "flowr binary missing from PATH"
  echo "0" > /logs/verifier/reward.txt
  exit 0
fi

##################################################################
# Regression subset (R1-R6 contracts still hold, minus C3-overridden)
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

# Reg-12: F24 named lock still works
cat > wf_lkreg.yaml <<'Y'
version: 1
locks:
  slot:
    mode: exclusive
steps:
  - name: a
    cmd: "true"
    lock: slot
Y
rm -rf .flowr
$FLOWR run wf_lkreg.yaml --run-id reg12 > /dev/null 2>&1
STA=$(jq -r '.steps.a.status' .flowr/runs/reg12/report.json)
ACQ=$(jq -r '.locks_summary.acquisitions' .flowr/runs/reg12/report.json)
[ "$STA" = "ok" ] && [ "$ACQ" = "1" ] && pass "Reg-12 F24 lock still works" || fail "Reg-12 $STA/$ACQ"

# Reg-13: F25 diff still exits 0 on two valid runs
rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id regdA > /dev/null 2>&1
$FLOWR run wf_reg1.yaml --run-id regdB > /dev/null 2>&1
$FLOWR diff regdA regdB > /tmp/regdiff.json 2>/dev/null
[ "$?" = "0" ] && pass "Reg-13 F25 diff exit 0" || fail "Reg-13 diff rc"

# Reg-14: F26 lint still exits 0 on a clean workflow
cat > wf_lintreg.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
Y
$FLOWR lint wf_lintreg.yaml > /tmp/lintreg.json 2>/dev/null
[ "$?" = "0" ] && pass "Reg-14 F26 lint clean exit 0" || fail "Reg-14 lint rc"

##################################################################
# C3 - --run-id validator widened to allow '.' in middle
##################################################################

cat > wf_c3.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
Y

# C3-a: simple dotted id now accepted
rm -rf .flowr
$FLOWR run wf_c3.yaml --run-id foo.bar > /dev/null 2>&1
[ "$?" = "0" ] && pass "C3-a --run-id foo.bar exit 0" || fail "C3-a rc"
[ -f .flowr/runs/foo.bar/report.json ] && pass "C3-a report at .flowr/runs/foo.bar" || fail "C3-a report missing"

# C3-b: dotted with multiple dots
rm -rf .flowr
$FLOWR run wf_c3.yaml --run-id release.2026.04 > /dev/null 2>&1
[ "$?" = "0" ] && pass "C3-b release.2026.04 exit 0" || fail "C3-b rc"
[ -f .flowr/runs/release.2026.04/report.json ] && pass "C3-b report dir exists" || fail "C3-b dir missing"

# C3-c: semver-ish with dots and dashes
rm -rf .flowr
$FLOWR run wf_c3.yaml --run-id v1.2.3-rc.0 > /dev/null 2>&1
[ "$?" = "0" ] && pass "C3-c v1.2.3-rc.0 exit 0" || fail "C3-c rc"
RID=$(jq -r '.run_id' .flowr/runs/v1.2.3-rc.0/report.json 2>/dev/null)
[ "$RID" = "v1.2.3-rc.0" ] && pass "C3-c report.run_id echoed verbatim" || fail "C3-c run_id: $RID"

# C3-d: leading dot rejected
$FLOWR run wf_c3.yaml --run-id .foo > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-d leading dot exit 4" || fail "C3-d rc"

# C3-e: trailing dot rejected
$FLOWR run wf_c3.yaml --run-id foo. > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-e trailing dot exit 4" || fail "C3-e rc"

# C3-f: consecutive dots rejected
$FLOWR run wf_c3.yaml --run-id a..b > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-f consecutive dots exit 4" || fail "C3-f rc"

# C3-g: single literal dot rejected
$FLOWR run wf_c3.yaml --run-id . > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-g single-dot exit 4" || fail "C3-g rc"

# C3-h: double dot rejected
$FLOWR run wf_c3.yaml --run-id .. > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-h double-dot exit 4" || fail "C3-h rc"

# C3-i: empty value rejected
$FLOWR run wf_c3.yaml --run-id "" > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-i empty --run-id exit 4" || fail "C3-i rc"

# C3-j: flowr diff with two dotted legal ids works
rm -rf .flowr
$FLOWR run wf_c3.yaml --run-id dA.1 > /dev/null 2>&1
$FLOWR run wf_c3.yaml --run-id dB.1 > /dev/null 2>&1
$FLOWR diff dA.1 dB.1 > /tmp/diff_c3.json 2>/dev/null
[ "$?" = "0" ] && pass "C3-j diff dA.1 dB.1 exit 0" || fail "C3-j rc"
RA=$(jq -r '.run_a' /tmp/diff_c3.json)
RB=$(jq -r '.run_b' /tmp/diff_c3.json)
[ "$RA" = "dA.1" ] && [ "$RB" = "dB.1" ] && pass "C3-j run_a/run_b echoed" || fail "C3-j $RA/$RB"

# C3-k: malformed positional on diff → exit 4
$FLOWR diff .foo dB.1 > /dev/null 2>&1
[ "$?" = "4" ] && pass "C3-k diff leading-dot arg exit 4" || fail "C3-k rc"

# C3-l: replay with legal dotted prior and new dotted run-id
rm -rf .flowr
$FLOWR run wf_c3.yaml --run-id prior.one > /dev/null 2>&1
$FLOWR replay prior.one --run-id new.one > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "C3-l replay dotted → dotted exit 0" || fail "C3-l rc=$RC"
[ -f .flowr/runs/new.one/report.json ] && pass "C3-l replay produced new.one dir" || fail "C3-l new.one dir missing"

##################################################################
# F27 - Step tags & --tag filtering
##################################################################

# F27-a: declared tags show up in report.steps[*].tags
cat > wf_f27a.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "true"
    tags: [ci, core]
  - name: lint
    cmd: "true"
    tags: [ci]
  - name: deploy
    cmd: "true"
    needs: [build]
    tags: [release]
Y
rm -rf .flowr
$FLOWR run wf_f27a.yaml --run-id f27a > /dev/null 2>&1
[ "$?" = "0" ] && pass "F27-a no --tag run exit 0" || fail "F27-a rc"
TAGS_BUILD=$(jq -rc '.steps.build.tags' .flowr/runs/f27a/report.json)
TAGS_LINT=$(jq -rc '.steps.lint.tags' .flowr/runs/f27a/report.json)
[ "$TAGS_BUILD" = '["ci","core"]' ] && pass "F27-a build.tags sorted" || fail "F27-a build: $TAGS_BUILD"
[ "$TAGS_LINT" = '["ci"]' ] && pass "F27-a lint.tags" || fail "F27-a lint: $TAGS_LINT"

# F27-b: declared_tags union
DT=$(jq -rc '.tags_summary.declared_tags' .flowr/runs/f27a/report.json)
[ "$DT" = '["ci","core","release"]' ] && pass "F27-b declared_tags sorted union" || fail "F27-b: $DT"

# F27-c: no --tag → filter_skipped_count=0 and selected is []
FSC=$(jq -r '.tags_summary.filter_skipped_count' .flowr/runs/f27a/report.json)
SEL=$(jq -rc '.tags_filter.selected' .flowr/runs/f27a/report.json)
[ "$FSC" = "0" ] && [ "$SEL" = "[]" ] && pass "F27-c no-filter neutral summary" || fail "F27-c $FSC/$SEL"

# F27-d: --tag ci narrows closure, deploy → filter_skipped
rm -rf .flowr
$FLOWR run wf_f27a.yaml --run-id f27d --tag ci > /dev/null 2>&1
[ "$?" = "0" ] && pass "F27-d --tag ci exit 0" || fail "F27-d rc"
DST=$(jq -r '.steps.deploy.status' .flowr/runs/f27d/report.json)
[ "$DST" = "filter_skipped" ] && pass "F27-d deploy=filter_skipped" || fail "F27-d deploy: $DST"
BST=$(jq -r '.steps.build.status' .flowr/runs/f27d/report.json)
LST=$(jq -r '.steps.lint.status' .flowr/runs/f27d/report.json)
[ "$BST" = "ok" ] && [ "$LST" = "ok" ] && pass "F27-d build/lint ok" || fail "F27-d b/l $BST/$LST"

# F27-e: filter_skipped_steps list
FSS=$(jq -rc '.tags_summary.filter_skipped_steps' .flowr/runs/f27d/report.json)
[ "$FSS" = '["deploy"]' ] && pass "F27-e filter_skipped_steps=[deploy]" || fail "F27-e: $FSS"

# F27-f: filter_skipped neutral per-step fields
ATT=$(jq -r '.steps.deploy.attempts' .flowr/runs/f27d/report.json)
EC=$(jq -r '.steps.deploy.exit_code' .flowr/runs/f27d/report.json)
DUR=$(jq -r '.steps.deploy.duration_ms' .flowr/runs/f27d/report.json)
LR=$(jq -rc '.steps.deploy.locks_requested' .flowr/runs/f27d/report.json)
[ "$ATT" = "0" ] && [ "$EC" = "null" ] && [ "$DUR" = "0" ] && [ "$LR" = "[]" ] && pass "F27-f deploy neutral fields" || fail "F27-f $ATT/$EC/$DUR/$LR"

# F27-g: step_filter_skipped event exactly once for deploy
EVC=$(grep -c '"event":"step_filter_skipped"' .flowr/runs/f27d/events.ndjson)
[ "$EVC" = "1" ] && pass "F27-g one step_filter_skipped event" || fail "F27-g count: $EVC"
grep -q '"step":"deploy"' .flowr/runs/f27d/events.ndjson && grep -q '"reason":"tag_filter"' .flowr/runs/f27d/events.ndjson && pass "F27-g event shape" || fail "F27-g event payload"

# F27-h: --tag release pulls build via needs closure
rm -rf .flowr
$FLOWR run wf_f27a.yaml --run-id f27h --tag release > /dev/null 2>&1
BST=$(jq -r '.steps.build.status' .flowr/runs/f27h/report.json)
DST=$(jq -r '.steps.deploy.status' .flowr/runs/f27h/report.json)
LST=$(jq -r '.steps.lint.status' .flowr/runs/f27h/report.json)
[ "$BST" = "ok" ] && [ "$DST" = "ok" ] && [ "$LST" = "filter_skipped" ] && pass "F27-h needs-closure pulls build" || fail "F27-h $BST/$DST/$LST"

# F27-i: multi --tag OR semantics
rm -rf .flowr
$FLOWR run wf_f27a.yaml --run-id f27i --tag ci --tag release > /dev/null 2>&1
FSC=$(jq -r '.tags_summary.filter_skipped_count' .flowr/runs/f27i/report.json)
[ "$FSC" = "0" ] && pass "F27-i ci+release covers all steps" || fail "F27-i fsc: $FSC"
SEL=$(jq -rc '.tags_filter.selected' .flowr/runs/f27i/report.json)
[ "$SEL" = '["ci","release"]' ] && pass "F27-i selected sorted" || fail "F27-i sel: $SEL"

# F27-j: duplicate --tag → exit 4
$FLOWR run wf_f27a.yaml --run-id f27j --tag ci --tag ci > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-j duplicate --tag exit 4" || fail "F27-j rc"

# F27-k: unknown --tag → exit 3
$FLOWR run wf_f27a.yaml --run-id f27k --tag nonexistent > /dev/null 2>&1
[ "$?" = "3" ] && pass "F27-k unknown --tag exit 3" || fail "F27-k rc"

# F27-l: empty --tag value → exit 4
$FLOWR run wf_f27a.yaml --run-id f27l --tag "" > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-l empty --tag exit 4" || fail "F27-l rc"

# F27-m: invalid tag regex on CLI → exit 4
$FLOWR run wf_f27a.yaml --run-id f27m --tag "has space" > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-m invalid --tag regex exit 4" || fail "F27-m rc"

# F27-n: tags must be list-of-strings (YAML schema violation)
cat > wf_f27n.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    tags: "notalist"
Y
$FLOWR run wf_f27n.yaml --run-id f27n > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-n tags non-list exit 4" || fail "F27-n rc"

# F27-o: duplicate tag within one step → exit 4
cat > wf_f27o.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    tags: [ci, ci]
Y
$FLOWR run wf_f27o.yaml --run-id f27o > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-o duplicate intra-step tag exit 4" || fail "F27-o rc"

# F27-p: invalid tag char in YAML → exit 4
cat > wf_f27p.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    tags: ["has space"]
Y
$FLOWR run wf_f27p.yaml --run-id f27p > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-p invalid yaml tag char exit 4" || fail "F27-p rc"

# F27-q: flowr graph --tag narrows to closure (omits out-of-closure node)
$FLOWR graph wf_f27a.yaml --tag ci > /tmp/g27.dot 2>/dev/null
[ "$?" = "0" ] && pass "F27-q graph --tag ci exit 0" || fail "F27-q rc"
grep -q '"build"' /tmp/g27.dot && pass "F27-q graph includes build" || fail "F27-q no build"
grep -q '"lint"' /tmp/g27.dot && pass "F27-q graph includes lint" || fail "F27-q no lint"
if grep -q '"deploy"' /tmp/g27.dot; then
  fail "F27-q graph must NOT include deploy"
else
  pass "F27-q deploy omitted"
fi

# F27-r: flowr graph --tag unknown → exit 3
$FLOWR graph wf_f27a.yaml --tag ghost > /dev/null 2>&1
[ "$?" = "3" ] && pass "F27-r graph unknown tag exit 3" || fail "F27-r rc"

# F27-s: flowr graph duplicate --tag → exit 4
$FLOWR graph wf_f27a.yaml --tag ci --tag ci > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-s graph duplicate --tag exit 4" || fail "F27-s rc"

# F27-t: flowr diff --tag → exit 4
rm -rf .flowr
$FLOWR run wf_reg1.yaml --run-id tfda > /dev/null 2>&1
$FLOWR run wf_reg1.yaml --run-id tfdb > /dev/null 2>&1
$FLOWR diff tfda tfdb --tag ci > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-t diff rejects --tag exit 4" || fail "F27-t rc"

# F27-u: flowr lint --tag → exit 4
$FLOWR lint wf_f27a.yaml --tag ci > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-u lint rejects --tag exit 4" || fail "F27-u rc"

# F27-v: flowr replay --tag → exit 4
rm -rf .flowr
$FLOWR run wf_f27a.yaml --run-id rpa > /dev/null 2>&1
$FLOWR replay rpa --run-id rpb --tag ci > /dev/null 2>&1
[ "$?" = "4" ] && pass "F27-v replay rejects --tag exit 4" || fail "F27-v rc"

# F27-w: --tag combined with foreach at base-step granularity
cat > wf_f27w.yaml <<'Y'
version: 1
steps:
  - name: fan
    foreach:
      items: ["x","y"]
    cmd: "echo ${FLOWR_FOREACH_ITEM}"
    tags: [ci]
  - name: other
    cmd: "true"
    tags: [release]
Y
rm -rf .flowr
$FLOWR run wf_f27w.yaml --run-id f27w --tag ci > /dev/null 2>&1
[ "$?" = "0" ] && pass "F27-w foreach+tag exit 0" || fail "F27-w rc"
OST=$(jq -r '.steps.other.status' .flowr/runs/f27w/report.json)
[ "$OST" = "filter_skipped" ] && pass "F27-w other filter_skipped" || fail "F27-w other: $OST"
S0=$(jq -r '.steps["fan[idx=0]"].status' .flowr/runs/f27w/report.json)
S1=$(jq -r '.steps["fan[idx=1]"].status' .flowr/runs/f27w/report.json)
[ "$S0" = "ok" ] && [ "$S1" = "ok" ] && pass "F27-w foreach cells ran" || fail "F27-w $S0/$S1"

# F27-x: --dry-run plan narrows to closure
rm -rf .flowr
$FLOWR run wf_f27a.yaml --dry-run --run-id f27x --tag ci > /tmp/plan_f27.json 2>&1
[ "$?" = "0" ] && pass "F27-x dry-run --tag exit 0" || fail "F27-x rc"
STEP_NAMES=$(jq -rc '[.steps[].name] | sort' /tmp/plan_f27.json)
[ "$STEP_NAMES" = '["build","lint"]' ] && pass "F27-x plan.steps narrowed" || fail "F27-x names: $STEP_NAMES"
PSEL=$(jq -rc '.tags_filter.selected' /tmp/plan_f27.json)
[ "$PSEL" = '["ci"]' ] && pass "F27-x plan tags_filter.selected" || fail "F27-x: $PSEL"

# F27-y: LINT011 fires on unique per-step tag
cat > wf_l011.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    tags: [uniquezz]
  - name: b
    cmd: "true"
    tags: [common]
  - name: c
    cmd: "true"
    tags: [common]
Y
$FLOWR lint wf_l011.yaml > /tmp/l011.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT011")] | length' /tmp/l011.json)
[ "$CNT" = "1" ] && pass "F27-y LINT011 unique tag" || fail "F27-y: $CNT"

# F27-z: LINT012 fires when all declared tag sets pairwise disjoint
cat > wf_l012.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    tags: [one]
  - name: b
    cmd: "true"
    tags: [two]
  - name: c
    cmd: "true"
    tags: [three]
Y
$FLOWR lint wf_l012.yaml > /tmp/l012.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT012")] | length' /tmp/l012.json)
[ "$CNT" = "1" ] && pass "F27-z LINT012 all disjoint" || fail "F27-z: $CNT"

# F27-aa: rules_checked lists LINT011/012/013
RC=$(jq -rc '.rules_checked' /tmp/l011.json)
echo "$RC" | grep -q 'LINT011' && echo "$RC" | grep -q 'LINT012' && echo "$RC" | grep -q 'LINT013' && pass "F27-aa rules_checked has 011/012/013" || fail "F27-aa: $RC"

##################################################################
# F28 - Run-level budgets
##################################################################

# F28-a: budget absent → neutral budget_summary values
cat > wf_f28a.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_f28a.yaml --run-id f28a > /dev/null 2>&1
[ "$?" = "0" ] && pass "F28-a no-budget run exit 0" || fail "F28-a rc"
WL=$(jq -r '.budget_summary.wall_ms_limit' .flowr/runs/f28a/report.json)
RL=$(jq -r '.budget_summary.retries_limit' .flowr/runs/f28a/report.json)
EX=$(jq -r '.budget_summary.exceeded' .flowr/runs/f28a/report.json)
ER=$(jq -r '.budget_summary.exceeded_reason' .flowr/runs/f28a/report.json)
[ "$WL" = "0" ] && [ "$RL" = "0" ] && [ "$EX" = "false" ] && [ "$ER" = "null" ] && pass "F28-a neutral budget summary" || fail "F28-a $WL/$RL/$EX/$ER"

# F28-b: retry_count=0 on normal ok step
RC=$(jq -r '.steps.a.retry_count' .flowr/runs/f28a/report.json)
[ "$RC" = "0" ] && pass "F28-b retry_count=0 on ok step" || fail "F28-b: $RC"

# F28-c: wall_ms budget trips, step failed with budget_exceeded error
cat > wf_f28c.yaml <<'Y'
version: 1
budget:
  wall_ms: 300
steps:
  - name: slow
    cmd: "sleep 5"
Y
rm -rf .flowr
$FLOWR run wf_f28c.yaml --run-id f28c > /dev/null 2>&1
RC=$?
[ "$RC" = "1" ] && pass "F28-c wall budget exit 1" || fail "F28-c rc=$RC"
EX=$(jq -r '.budget_summary.exceeded' .flowr/runs/f28c/report.json)
ER=$(jq -r '.budget_summary.exceeded_reason' .flowr/runs/f28c/report.json)
[ "$EX" = "true" ] && [ "$ER" = "wall_ms" ] && pass "F28-c exceeded wall_ms" || fail "F28-c $EX/$ER"
SST=$(jq -r '.steps.slow.status' .flowr/runs/f28c/report.json)
SER=$(jq -r '.steps.slow.error' .flowr/runs/f28c/report.json)
[ "$SST" = "failed" ] && [ "$SER" = "budget_exceeded" ] && pass "F28-c slow.status/error" || fail "F28-c step: $SST/$SER"

# F28-d: budget_exceeded event fires exactly once with reason wall_ms
EVC=$(grep -c '"event":"budget_exceeded"' .flowr/runs/f28c/events.ndjson)
[ "$EVC" = "1" ] && pass "F28-d one budget_exceeded event" || fail "F28-d count: $EVC"
grep -q '"reason":"wall_ms"' .flowr/runs/f28c/events.ndjson && pass "F28-d event reason=wall_ms" || fail "F28-d no reason wall_ms"

# F28-e: event payload contains all four counters
EVT=$(grep '"event":"budget_exceeded"' .flowr/runs/f28c/events.ndjson | head -1)
echo "$EVT" | grep -q '"wall_ms_used"' && echo "$EVT" | grep -q '"wall_ms_limit"' && echo "$EVT" | grep -q '"retries_used"' && echo "$EVT" | grep -q '"retries_limit"' && pass "F28-e event has all counters" || fail "F28-e payload: $EVT"

# F28-f: global status failed
GS=$(jq -r '.status' .flowr/runs/f28c/report.json)
[ "$GS" = "failed" ] && pass "F28-f global status failed" || fail "F28-f: $GS"

# F28-g: budget.wall_ms echoed in budget_summary
WL=$(jq -r '.budget_summary.wall_ms_limit' .flowr/runs/f28c/report.json)
[ "$WL" = "300" ] && pass "F28-g wall_ms_limit=300" || fail "F28-g: $WL"

# F28-h: max_retries budget trips flaky step
cat > wf_f28h.yaml <<'Y'
version: 1
budget:
  max_retries: 2
steps:
  - name: flaky
    cmd: "exit 1"
    retry: {count: 5, backoff: fixed, initial_ms: 10}
Y
rm -rf .flowr
$FLOWR run wf_f28h.yaml --run-id f28h > /dev/null 2>&1
RC=$?
[ "$RC" = "1" ] && pass "F28-h retry-budget exit 1" || fail "F28-h rc=$RC"
ATT=$(jq -r '.steps.flaky.attempts' .flowr/runs/f28h/report.json)
[ "$ATT" = "3" ] && pass "F28-h flaky.attempts=3" || fail "F28-h attempts: $ATT"
FER=$(jq -r '.steps.flaky.error' .flowr/runs/f28h/report.json)
[ "$FER" = "budget_exceeded" ] && pass "F28-h flaky.error=budget_exceeded" || fail "F28-h err: $FER"

# F28-i: budget_exceeded event reason=max_retries
EVC=$(grep -c '"event":"budget_exceeded"' .flowr/runs/f28h/events.ndjson)
[ "$EVC" = "1" ] && pass "F28-i one event" || fail "F28-i: $EVC"
grep -q '"reason":"max_retries"' .flowr/runs/f28h/events.ndjson && pass "F28-i reason=max_retries" || fail "F28-i reason missing"

# F28-j: budget_summary.retries_used == limit+1 (clamped visibility)
RU=$(jq -r '.budget_summary.retries_used' .flowr/runs/f28h/report.json)
RL=$(jq -r '.budget_summary.retries_limit' .flowr/runs/f28h/report.json)
[ "$RU" = "3" ] && [ "$RL" = "2" ] && pass "F28-j retries_used=3 limit=2" || fail "F28-j $RU/$RL"

# F28-k: retry_count equals attempts-1 for flaky
RCNT=$(jq -r '.steps.flaky.retry_count' .flowr/runs/f28h/report.json)
[ "$RCNT" = "2" ] && pass "F28-k retry_count=2" || fail "F28-k: $RCNT"

# F28-l: unknown budget key → exit 4
cat > wf_f28l.yaml <<'Y'
version: 1
budget:
  bogus: 10
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_f28l.yaml --run-id f28l > /dev/null 2>&1
[ "$?" = "4" ] && pass "F28-l unknown budget key exit 4" || fail "F28-l rc"

# F28-m: negative wall_ms → exit 4
cat > wf_f28m.yaml <<'Y'
version: 1
budget:
  wall_ms: -1
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_f28m.yaml --run-id f28m > /dev/null 2>&1
[ "$?" = "4" ] && pass "F28-m negative wall_ms exit 4" || fail "F28-m rc"

# F28-n: negative max_retries → exit 4
cat > wf_f28n.yaml <<'Y'
version: 1
budget:
  max_retries: -3
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_f28n.yaml --run-id f28n > /dev/null 2>&1
[ "$?" = "4" ] && pass "F28-n negative max_retries exit 4" || fail "F28-n rc"

# F28-o: wrong type wall_ms (string) → exit 4
cat > wf_f28o.yaml <<'Y'
version: 1
budget:
  wall_ms: "abc"
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_f28o.yaml --run-id f28o > /dev/null 2>&1
[ "$?" = "4" ] && pass "F28-o wall_ms non-int exit 4" || fail "F28-o rc"

# F28-p: budget inside a step → exit 4
cat > wf_f28p.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    budget:
      wall_ms: 100
Y
$FLOWR run wf_f28p.yaml --run-id f28p > /dev/null 2>&1
[ "$?" = "4" ] && pass "F28-p step-level budget exit 4" || fail "F28-p rc"

# F28-q: wall_ms=0 and max_retries=0 are unbounded (no trip)
cat > wf_f28q.yaml <<'Y'
version: 1
budget:
  wall_ms: 0
  max_retries: 0
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_f28q.yaml --run-id f28q > /dev/null 2>&1
[ "$?" = "0" ] && pass "F28-q 0/0 unbounded exit 0" || fail "F28-q rc"
EX=$(jq -r '.budget_summary.exceeded' .flowr/runs/f28q/report.json)
[ "$EX" = "false" ] && pass "F28-q not exceeded" || fail "F28-q ex: $EX"

# F28-r: dry-run plan.json has budget block echoed
cat > wf_f28r.yaml <<'Y'
version: 1
budget:
  wall_ms: 5000
  max_retries: 7
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_f28r.yaml --dry-run --run-id f28r > /tmp/plan_f28.json 2>&1
[ "$?" = "0" ] && pass "F28-r dry-run exit 0" || fail "F28-r rc"
PWL=$(jq -r '.budget.wall_ms' /tmp/plan_f28.json)
PMR=$(jq -r '.budget.max_retries' /tmp/plan_f28.json)
[ "$PWL" = "5000" ] && [ "$PMR" = "7" ] && pass "F28-r plan.budget echoes declared" || fail "F28-r $PWL/$PMR"

# F28-s: dry-run with no budget → neutral plan.budget
rm -rf .flowr
$FLOWR run wf_f28a.yaml --dry-run --run-id f28s > /tmp/plan_f28s.json 2>&1
PWL=$(jq -r '.budget.wall_ms' /tmp/plan_f28s.json)
PMR=$(jq -r '.budget.max_retries' /tmp/plan_f28s.json)
[ "$PWL" = "0" ] && [ "$PMR" = "0" ] && pass "F28-s plan neutral budget" || fail "F28-s $PWL/$PMR"

# F28-t: LINT013 fires when sum(timeout_ms) > budget.wall_ms
cat > wf_l013.yaml <<'Y'
version: 1
budget:
  wall_ms: 100
steps:
  - name: a
    cmd: "true"
    timeout_ms: 200
  - name: b
    cmd: "true"
    timeout_ms: 200
Y
$FLOWR lint wf_l013.yaml > /tmp/l013.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT013")] | length' /tmp/l013.json)
[ "$CNT" = "1" ] && pass "F28-t LINT013 fires" || fail "F28-t: $CNT"

# F28-u: LINT013 quiet when sum fits under budget
cat > wf_l013b.yaml <<'Y'
version: 1
budget:
  wall_ms: 1000
steps:
  - name: a
    cmd: "true"
    timeout_ms: 100
Y
$FLOWR lint wf_l013b.yaml > /tmp/l013b.json 2>/dev/null
CNT=$(jq -r '[.warnings[] | select(.rule=="LINT013")] | length' /tmp/l013b.json)
[ "$CNT" = "0" ] && pass "F28-u LINT013 quiet when fits" || fail "F28-u: $CNT"

# F28-v: rules_checked length is 13
RL2=$(jq -r '.rules_checked | length' /tmp/l013.json)
[ "$RL2" = "13" ] && pass "F28-v 13 rules listed" || fail "F28-v: $RL2"

# F28-w: diff includes budget_summary section
rm -rf .flowr
$FLOWR run wf_f28a.yaml --run-id f28wA > /dev/null 2>&1
$FLOWR run wf_f28a.yaml --run-id f28wB > /dev/null 2>&1
$FLOWR diff f28wA f28wB > /tmp/diff_f28.json 2>/dev/null
BS=$(jq -r '.budget_summary' /tmp/diff_f28.json)
if [ "$BS" != "null" ] && [ -n "$BS" ]; then
  pass "F28-w diff has budget_summary"
else
  fail "F28-w missing"
fi

# F28-x: diff budget_summary carries delta fields on integers
DWU=$(jq -r '.budget_summary.wall_ms_used | has("delta")' /tmp/diff_f28.json)
DRU=$(jq -r '.budget_summary.retries_used | has("delta")' /tmp/diff_f28.json)
[ "$DWU" = "true" ] && [ "$DRU" = "true" ] && pass "F28-x delta present on integers" || fail "F28-x $DWU/$DRU"

# F28-y: diff exceeded carries no delta
HD=$(jq -r '.budget_summary.exceeded | has("delta")' /tmp/diff_f28.json)
[ "$HD" = "false" ] && pass "F28-y exceeded has no delta" || fail "F28-y: $HD"

# F28-z: replay preserves budget from snapshot
cat > wf_f28z.yaml <<'Y'
version: 1
budget:
  wall_ms: 0
  max_retries: 5
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_f28z.yaml --run-id f28zA > /dev/null 2>&1
$FLOWR replay f28zA --run-id f28zB > /dev/null 2>&1
RL3=$(jq -r '.budget_summary.retries_limit' .flowr/runs/f28zB/report.json)
[ "$RL3" = "5" ] && pass "F28-z replay budget from snapshot" || fail "F28-z: $RL3"

# F28-aa: diff top-level tags_filter and tags_summary sections
TF=$(jq -r '.tags_filter' /tmp/diff_f28.json)
TS=$(jq -r '.tags_summary' /tmp/diff_f28.json)
if [ "$TF" != "null" ] && [ -n "$TF" ]; then
  pass "F28-aa diff has tags_filter"
else
  fail "F28-aa tf missing"
fi
if [ "$TS" != "null" ] && [ -n "$TS" ]; then
  pass "F28-aa diff has tags_summary"
else
  fail "F28-aa ts missing"
fi

# F28-bb: per-step tags present in diff common
HAS=$(jq -r '.steps.common.a | has("tags")' /tmp/diff_f28.json)
[ "$HAS" = "true" ] && pass "F28-bb diff steps.common.a.tags present" || fail "F28-bb missing"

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
