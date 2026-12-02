#!/usr/bin/env bash
# Round 4 tests for flowr: secrets (F18), artifacts (F19), dry-run (F20),
# plus a regression subset from rounds 1, 2, 3 (including R3's F15 foreach,
# F16 structured outputs, F17 resume).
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
reg "flowr binary missing from PATH"                base      binary-exists      boundary     "flowr binary missing from PATH" "flowr binary missing from PATH"
reg "Reg-1 basic run exits 0"                       round-1   execution          core         "Reg-1 basic run exits 0" "Reg-1 basic run exits 0"
reg "Reg-1 rc"                                      round-1   execution          core         "Reg-1 rc: \$RC" "Reg-1 rc: \$RC"
reg "Reg-1 report.json exists"                      round-1   execution          integration  "Reg-1 report.json exists" "Reg-1 report.json exists"
reg "Reg-1 report.json missing"                     round-1   execution          integration  "Reg-1 report.json missing" "Reg-1 report.json missing"
reg "Reg-1 events.ndjson exists"                    round-1   execution          integration  "Reg-1 events.ndjson exists" "Reg-1 events.ndjson exists"
reg "Reg-1 events.ndjson missing"                   round-1   execution          integration  "Reg-1 events.ndjson missing" "Reg-1 events.ndjson missing"
reg "Reg-2 layered order"                           round-1   inspect-order      integration  "Reg-2 layered order" "Reg-2 layered order"
reg "Reg-2 order"                                   round-1   inspect-order      integration  "Reg-2 order: \$ORD" "Reg-2 order: \$ORD"
reg "Reg-3 cycle exit 2"                            round-1   cycle-detect       error        "Reg-3 cycle exit 2" "Reg-3 cycle exit 2"
reg "Reg-3 cycle code"                              round-1   cycle-detect       error        "Reg-3 cycle code" "Reg-3 cycle code"
reg "Reg-4 unknown dep exit 3"                      round-1   unknown-dep        error        "Reg-4 unknown dep exit 3" "Reg-4 unknown dep exit 3"
reg "Reg-4 unknown dep code"                        round-1   unknown-dep        error        "Reg-4 unknown dep code" "Reg-4 unknown dep code"
reg "Reg-5 retry attempts=3"                        round-3   F12                core         "Reg-5 retry attempts=3" "Reg-5 retry attempts=3"
reg "Reg-5 attempts"                                round-3   F12                core         "Reg-5 attempts: \$ATT" "Reg-5 attempts: \$ATT"
reg "Reg-6 cond-skip status"                        round-3   F13                core         "Reg-6 cond-skip status" "Reg-6 cond-skip status"
reg "Reg-6 skip"                                    round-3   F13                core         "Reg-6 skip: \$SKP" "Reg-6 skip: \$SKP"
reg "Reg-6 do_me ok"                                round-3   F13                core         "Reg-6 do_me ok" "Reg-6 do_me ok"
reg "Reg-6 do"                                      round-3   F13                core         "Reg-6 do: \$DO" "Reg-6 do: \$DO"
reg "Reg-7 on_start fired"                          round-3   F14                core         "Reg-7 on_start fired" "Reg-7 on_start fired"
reg "Reg-7 on_start missing"                        round-3   F14                core         "Reg-7 on_start missing" "Reg-7 on_start missing"
reg "Reg-7 on_success fired"                        round-3   F14                core         "Reg-7 on_success fired" "Reg-7 on_success fired"
reg "Reg-7 on_success missing"                      round-3   F14                core         "Reg-7 on_success missing" "Reg-7 on_success missing"
reg "Reg-7 hooks.on_start.executed=true"            round-3   F14                integration  "Reg-7 hooks.on_start.executed=true" "Reg-7 hooks.on_start.executed=true"
reg "Reg-7 hook executed"                           round-3   F14                integration  "Reg-7 hook executed: \$HOKS" "Reg-7 hook executed: \$HOKS"
reg "Reg-8 second run cached"                       round-2   F7                 integration  "Reg-8 second run cached" "Reg-8 second run cached"
reg "Reg-8 second run status"                       round-2   F7                 core         "Reg-8 second run status: \$ST" "Reg-8 second run status: \$ST"
reg "Reg-9 foreach run ok"                          round-3   F15                core         "Reg-9 foreach run ok" "Reg-9 foreach run ok"
reg "Reg-9 rc"                                      round-3   F15                core         "Reg-9 rc: \$RC" "Reg-9 rc: \$RC"
reg "Reg-9 foreach expanded=3"                      round-3   F15                core         "Reg-9 foreach expanded=3" "Reg-9 foreach expanded=3"
reg "Reg-9 expanded"                                round-3   F15                core         "Reg-9 expanded: \$LEN" "Reg-9 expanded: \$LEN"
reg "Reg-9 foreach event"                           round-3   F15                core         "Reg-9 foreach event" "Reg-9 foreach event"
reg "Reg-9 foreach event missing"                   round-3   F15                core         "Reg-9 foreach event missing" "Reg-9 foreach event missing"
reg "Reg-10 structured outputs run ok"              round-3   F16                core         "Reg-10 structured outputs run ok" "Reg-10 structured outputs run ok"
reg "Reg-10 rc"                                     round-3   F16                core         "Reg-10 rc: \$RC" "Reg-10 rc: \$RC"
reg "Reg-10 step.output resolved"                   round-3   F16                core         "Reg-10 step.output resolved" "Reg-10 step.output resolved"
reg "Reg-10 consumer output"                        round-3   F16                core         "Reg-10 consumer output: \$OUT" "Reg-10 consumer output: \$OUT"
reg "Reg-11 resume exits 0"                         round-3   F17                integration  "Reg-11 resume exits 0" "Reg-11 resume exits 0"
reg "Reg-11 rc"                                     round-3   F17                core         "Reg-11 rc: \$RC" "Reg-11 rc: \$RC"
reg "Reg-11 a inherited"                            round-3   F17                integration  "Reg-11 a inherited" "Reg-11 a inherited"
reg "Reg-11 a status"                               round-3   F17                core         "Reg-11 a status: \$STA" "Reg-11 a status: \$STA"
reg "Reg-11 resumed_from"                           round-3   F17                integration  "Reg-11 resumed_from" "Reg-11 resumed_from"
reg "Reg-11 run_resumed event"                      round-3   F17                integration  "Reg-11 run_resumed event" "Reg-11 run_resumed event"
reg "Reg-11 run_resumed missing"                    round-3   F17                integration  "Reg-11 run_resumed missing" "Reg-11 run_resumed missing"
reg "F18-a run ok with secret"                      round-4   F18                core         "F18-a run ok with secret" "F18-a run ok with secret"
reg "F18-a rc"                                      round-4   F18                core         "F18-a rc: \$RC" "F18-a rc: \$RC"
reg "F18-a raw secret leaked in stdout"             round-4   F18                core         "F18-a raw secret leaked in stdout: \$STDO" "F18-a raw secret leaked in stdout: \$STDO"
reg "F18-a stdout redacted"                         round-4   F18                integration  "F18-a stdout redacted" "F18-a stdout redacted"
reg "F18-a stdout not redacted"                     round-4   F18                integration  "F18-a stdout not redacted: \$STDO" "F18-a stdout not redacted: \$STDO"
reg "F18-a secret in events.ndjson"                 round-4   F18                integration  "F18-a secret in events.ndjson" "F18-a secret in events.ndjson"
reg "F18-a events.ndjson redacted"                  round-4   F18                integration  "F18-a events.ndjson redacted" "F18-a events.ndjson redacted"
reg "F18-a secret in report.json"                   round-4   F18                integration  "F18-a secret in report.json" "F18-a secret in report.json"
reg "F18-a report.json redacted"                    round-4   F18                integration  "F18-a report.json redacted" "F18-a report.json redacted"
reg "F18-a secrets.declared"                        round-4   F18                core         "F18-a secrets.declared" "F18-a secrets.declared"
reg "F18-a declared"                                round-4   F18                core         "F18-a declared: \$DECL" "F18-a declared: \$DECL"
reg "F18-a redactions_applied>0"                    round-4   F18                integration  "F18-a redactions_applied>0 (\$RA)" "F18-a redactions_applied>0 (\$RA)"
reg "F18-a redactions_applied"                      round-4   F18                integration  "F18-a redactions_applied: \$RA" "F18-a redactions_applied: \$RA"
reg "F18-b undefined secret exit 4"                 round-4   F18                error        "F18-b undefined secret exit 4" "F18-b undefined secret exit 4"
reg "F18-b rc"                                      round-4   F18                core         "F18-b rc: \$RC" "F18-b rc: \$RC"
reg "F18-b error msg"                               round-4   F18                error        "F18-b error msg" "F18-b error msg"
reg "F18-c bare-form run ok"                        round-4   F18                core         "F18-c bare-form run ok" "F18-c bare-form run ok"
reg "F18-c rc"                                      round-4   F18                core         "F18-c rc: \$RC" "F18-c rc: \$RC"
reg "F18-c bare value leaked"                       round-4   F18                integration  "F18-c bare value leaked (redaction missed)" "F18-c bare value leaked (redaction missed)"
reg "F18-c bare value redacted via redaction sink"  round-4   F18                integration  "F18-c bare value redacted via redaction sink" "F18-c bare value redacted via redaction sink"
reg "F18-d invalid secret name exit 4"              round-4   F18                error        "F18-d invalid secret name exit 4" "F18-d invalid secret name exit 4"
reg "F18-d rc not 4"                                round-4   F18                core         "F18-d rc not 4" "F18-d rc not 4"
reg "F18-e duplicate keys exit 4"                   round-4   F18                error        "F18-e duplicate keys exit 4" "F18-e duplicate keys exit 4"
reg "F18-e rc not 4"                                round-4   F18                core         "F18-e rc not 4" "F18-e rc not 4"
reg "F18-f empty secret redactions=0"               round-4   F18                integration  "F18-f empty secret redactions=0" "F18-f empty secret redactions=0"
reg "F18-f"                                         round-4   F18                core         "F18-f: \$RA" "F18-f: \$RA"
reg "F18-g substring-safe redaction"                round-4   F18                integration  "F18-g substring-safe redaction" "F18-g substring-safe redaction"
reg "F18-g redaction wrong"                         round-4   F18                integration  "F18-g redaction wrong: '\$OUT'" "F18-g redaction wrong: '\$OUT'"
reg "F18-h no secrets declared=[]"                  round-4   F18                core         "F18-h no secrets declared=[]" "F18-h no secrets declared=[]"
reg "F18-h declared"                                round-4   F18                core         "F18-h declared: \$DECL" "F18-h declared: \$DECL"
reg "F18-h no secrets redactions=0"                 round-4   F18                integration  "F18-h no secrets redactions=0" "F18-h no secrets redactions=0"
reg "F18-h ra"                                      round-4   F18                core         "F18-h ra: \$RA" "F18-h ra: \$RA"
reg "F18-i unknown secrets key exit 4"              round-4   F18                error        "F18-i unknown secrets key exit 4" "F18-i unknown secrets key exit 4"
reg "F18-i rc"                                      round-4   F18                core         "F18-i rc" "F18-i rc"
reg "F18-j cache stable across secret change"       round-4   F18                integration  "F18-j cache stable across secret change" "F18-j cache stable across secret change"
reg "F18-j not cached"                              round-4   F18                integration  "F18-j not cached (status=\$ST)" "F18-j not cached (status=\$ST)"
reg "F19-a run ok"                                  round-4   F19                core         "F19-a run ok" "F19-a run ok"
reg "F19-a rc"                                      round-4   F19                core         "F19-a rc: \$RC" "F19-a rc: \$RC"
reg "F19-a artifact copied"                         round-4   F19                core         "F19-a artifact copied" "F19-a artifact copied"
reg "F19-a artifact not copied"                     round-4   F19                core         "F19-a artifact not copied" "F19-a artifact not copied"
reg "F19-a present=true"                            round-4   F19                core         "F19-a present=true" "F19-a present=true"
reg "F19-a present"                                 round-4   F19                core         "F19-a present: \$PRES" "F19-a present: \$PRES"
reg "F19-a size=3"                                  round-4   F19                core         "F19-a size=3" "F19-a size=3"
reg "F19-a size"                                    round-4   F19                core         "F19-a size: \$SIZE" "F19-a size: \$SIZE"
reg "F19-a sha256 set"                              round-4   F19                core         "F19-a sha256 set" "F19-a sha256 set"
reg "F19-a sha256"                                  round-4   F19                core         "F19-a sha256: \$SHA" "F19-a sha256: \$SHA"
reg "F19-b step_artifact event"                     round-4   F19                core         "F19-b step_artifact event" "F19-b step_artifact event"
reg "F19-b no event"                                round-4   F19                core         "F19-b no event" "F19-b no event"
reg "F19-b event name"                              round-4   F19                core         "F19-b event name" "F19-b event name"
reg "F19-b name missing"                            round-4   F19                core         "F19-b name missing" "F19-b name missing"
reg "F19-c failed run rc=1"                         round-4   F19                core         "F19-c failed run rc=1" "F19-c failed run rc=1"
reg "F19-c rc"                                      round-4   F19                core         "F19-c rc: \$RC" "F19-c rc: \$RC"
reg "F19-c status=failed"                           round-4   F19                core         "F19-c status=failed" "F19-c status=failed"
reg "F19-c status"                                  round-4   F19                core         "F19-c status: \$ST" "F19-c status: \$ST"
reg "F19-c error=missing_artifact"                  round-4   F19                error        "F19-c error=missing_artifact" "F19-c error=missing_artifact"
reg "F19-c error"                                   round-4   F19                error        "F19-c error: \$ER" "F19-c error: \$ER"
reg "F19-d optional missing rc=0"                   round-4   F19                core         "F19-d optional missing rc=0" "F19-d optional missing rc=0"
reg "F19-d rc"                                      round-4   F19                core         "F19-d rc: \$RC" "F19-d rc: \$RC"
reg "F19-d optional present=false"                  round-4   F19                core         "F19-d optional present=false" "F19-d optional present=false"
reg "F19-d"                                         round-4   F19                core         "F19-d: \$PRES" "F19-d: \$PRES"
reg "F19-d size=0"                                  round-4   F19                core         "F19-d size=0" "F19-d size=0"
reg "F19-d size"                                    round-4   F19                core         "F19-d size: \$SIZE" "F19-d size: \$SIZE"
reg "F19-d sha=null"                                round-4   F19                core         "F19-d sha=null" "F19-d sha=null"
reg "F19-d sha"                                     round-4   F19                core         "F19-d sha: \$SHA" "F19-d sha: \$SHA"
reg "F19-d spurious event"                          round-4   F19                core         "F19-d spurious event" "F19-d spurious event"
reg "F19-d no event for missing optional"           round-4   F19                core         "F19-d no event for missing optional" "F19-d no event for missing optional"
reg "F19-e collected=2"                             round-4   F19                core         "F19-e collected=2" "F19-e collected=2"
reg "F19-e collected"                               round-4   F19                core         "F19-e collected: \$COL" "F19-e collected: \$COL"
reg "F19-e missing_optional=1"                      round-4   F19                core         "F19-e missing_optional=1" "F19-e missing_optional=1"
reg "F19-e mo"                                      round-4   F19                core         "F19-e mo: \$MO" "F19-e mo: \$MO"
reg "F19-e missing_required=0"                      round-4   F19                core         "F19-e missing_required=0" "F19-e missing_required=0"
reg "F19-e mr"                                      round-4   F19                core         "F19-e mr: \$MR" "F19-e mr: \$MR"
reg "F19-f zeros"                                   round-4   F19                core         "F19-f zeros" "F19-f zeros"
reg "F19-f"                                         round-4   F19                core         "F19-f: \$COL/\$MO/\$MR" "F19-f: \$COL/\$MO/\$MR"
reg "F19-g invalid name exit 4"                     round-4   F19                error        "F19-g invalid name exit 4" "F19-g invalid name exit 4"
reg "F19-g rc"                                      round-4   F19                core         "F19-g rc" "F19-g rc"
reg "F19-h absolute path exit 4"                    round-4   F19                error        "F19-h absolute path exit 4" "F19-h absolute path exit 4"
reg "F19-h rc"                                      round-4   F19                core         "F19-h rc" "F19-h rc"
reg "F19-i unknown key exit 4"                      round-4   F19                error        "F19-i unknown key exit 4" "F19-i unknown key exit 4"
reg "F19-i rc"                                      round-4   F19                core         "F19-i rc" "F19-i rc"
reg "F19-j missing required exit 4"                 round-4   F19                error        "F19-j missing required exit 4" "F19-j missing required exit 4"
reg "F19-j rc"                                      round-4   F19                core         "F19-j rc" "F19-j rc"
reg "F19-k duplicate artifact exit 4"               round-4   F19                error        "F19-k duplicate artifact exit 4" "F19-k duplicate artifact exit 4"
reg "F19-k rc"                                      round-4   F19                core         "F19-k rc" "F19-k rc"
reg "F19-l cached step empty artifacts"             round-4   F19                integration  "F19-l cached step empty artifacts" "F19-l cached step empty artifacts"
reg "F19-l"                                         round-4   F19                core         "F19-l: st=\$ST len=\$ALEN" "F19-l: st=\$ST len=\$ALEN"
reg "F20-a dry-run exit 0"                          round-4   F20                core         "F20-a dry-run exit 0" "F20-a dry-run exit 0"
reg "F20-a rc"                                      round-4   F20                core         "F20-a rc: \$RC (err: \$(cat /tmp/dr1.err))" "F20-a rc: \$RC (err: \$(cat /tmp/dr1.err))"
reg "F20-a plan.json exists"                        round-4   F20                core         "F20-a plan.json exists" "F20-a plan.json exists"
reg "F20-a plan.json missing"                       round-4   F20                core         "F20-a plan.json missing" "F20-a plan.json missing"
reg "F20-a snapshot exists"                         round-4   F20                integration  "F20-a snapshot exists" "F20-a snapshot exists"
reg "F20-a snapshot missing"                        round-4   F20                integration  "F20-a snapshot missing" "F20-a snapshot missing"
reg "F20-a no events.ndjson"                        round-4   F20                integration  "F20-a no events.ndjson" "F20-a no events.ndjson"
reg "F20-a events should not exist"                 round-4   F20                integration  "F20-a events should not exist" "F20-a events should not exist"
reg "F20-a no report.json"                          round-4   F20                integration  "F20-a no report.json" "F20-a no report.json"
reg "F20-a report should not exist"                 round-4   F20                integration  "F20-a report should not exist" "F20-a report should not exist"
reg "F20-a no steps/ dir"                           round-4   F20                core         "F20-a no steps/ dir" "F20-a no steps/ dir"
reg "F20-a steps/ should not exist"                 round-4   F20                core         "F20-a steps/ should not exist" "F20-a steps/ should not exist"
reg "F20-a stdout == plan.json bytes"               round-4   F20                core         "F20-a stdout == plan.json bytes" "F20-a stdout == plan.json bytes"
reg "F20-a stdout vs plan.json differ"              round-4   F20                integration  "F20-a stdout vs plan.json differ" "F20-a stdout vs plan.json differ"
reg "F20-a plan.run_id"                             round-4   F20                core         "F20-a plan.run_id" "F20-a plan.run_id"
reg "F20-a run_id"                                  round-4   F20                core         "F20-a run_id: \$RUNID" "F20-a run_id: \$RUNID"
reg "F20-a default max_parallel=4"                  round-4   F20                boundary     "F20-a default max_parallel=4" "F20-a default max_parallel=4"
reg "F20-a mp"                                      round-4   F20                core         "F20-a mp: \$MP" "F20-a mp: \$MP"
reg "F20-a layers"                                  round-4   F20                core         "F20-a layers" "F20-a layers"
reg "F20-a steps[0].name"                           round-4   F20                core         "F20-a steps[0].name" "F20-a steps[0].name"
reg "F20-a steps[0]"                                round-4   F20                core         "F20-a steps[0]: \$N0" "F20-a steps[0]: \$N0"
reg "F20-a cmd interpolated"                        round-4   F20                core         "F20-a cmd interpolated" "F20-a cmd interpolated"
reg "F20-a cmd"                                     round-4   F20                core         "F20-a cmd: \$CMD0" "F20-a cmd: \$CMD0"
reg "F20-a pipe=null when cmd set"                  round-4   F20                core         "F20-a pipe=null when cmd set" "F20-a pipe=null when cmd set"
reg "F20-a pipe"                                    round-4   F20                core         "F20-a pipe: \$PIPE0" "F20-a pipe: \$PIPE0"
reg "F20-a cacheable=false default"                 round-4   F20                core         "F20-a cacheable=false default" "F20-a cacheable=false default"
reg "F20-a cacheable"                               round-4   F20                core         "F20-a cacheable: \$CAC0" "F20-a cacheable: \$CAC0"
reg "F20-a cache_key=null"                          round-4   F20                core         "F20-a cache_key=null" "F20-a cache_key=null"
reg "F20-a ck"                                      round-4   F20                core         "F20-a ck: \$CK0" "F20-a ck: \$CK0"
reg "F20-a default retry_policy"                    round-4   F20                core         "F20-a default retry_policy" "F20-a default retry_policy"
reg "F20-a retry_policy"                            round-4   F20                core         "F20-a retry_policy: \$RP" "F20-a retry_policy: \$RP"
reg "F20-b cacheable=true"                          round-4   F20                core         "F20-b cacheable=true" "F20-b cacheable=true"
reg "F20-b cacheable"                               round-4   F20                core         "F20-b cacheable: \$CAC" "F20-b cacheable: \$CAC"
reg "F20-b cache_hit_projected=true"                round-4   F20                core         "F20-b cache_hit_projected=true" "F20-b cache_hit_projected=true"
reg "F20-b hit"                                     round-4   F20                core         "F20-b hit: \$HIT" "F20-b hit: \$HIT"
reg "F20-c --no-cache projects false"               round-4   F20                core         "F20-c --no-cache projects false" "F20-c --no-cache projects false"
reg "F20-c hit"                                     round-4   F20                core         "F20-c hit: \$HIT" "F20-c hit: \$HIT"
reg "F20-d --only-step ok"                          round-4   F20                core         "F20-d --only-step ok" "F20-d --only-step ok"
reg "F20-d rc"                                      round-4   F20                core         "F20-d rc: \$RC" "F20-d rc: \$RC"
reg "F20-d only closure includes deps"              round-4   F20                core         "F20-d only closure includes deps" "F20-d only closure includes deps"
reg "F20-d len"                                     round-4   F20                core         "F20-d len: \$LEN" "F20-d len: \$LEN"
reg "F20-d b alone narrows"                         round-4   F20                core         "F20-d b alone narrows" "F20-d b alone narrows"
reg "F20-d narrow"                                  round-4   F20                core         "F20-d narrow: \$NAMES" "F20-d narrow: \$NAMES"
reg "F20-d layers narrow"                           round-4   F20                core         "F20-d layers narrow" "F20-d layers narrow"
reg "F20-d layers"                                  round-4   F20                core         "F20-d layers: \$LAY" "F20-d layers: \$LAY"
reg "F20-e cycle exit 2"                            round-4   F20                error        "F20-e cycle exit 2" "F20-e cycle exit 2"
reg "F20-e rc"                                      round-4   F20                core         "F20-e rc" "F20-e rc"
reg "F20-f bad secret exits 4 in dry-run"           round-4   F20                error        "F20-f bad secret exits 4 in dry-run" "F20-f bad secret exits 4 in dry-run"
reg "F20-f rc"                                      round-4   F20                core         "F20-f rc" "F20-f rc"
reg "F20-g on_start.declared=true"                  round-4   F20                core         "F20-g on_start.declared=true" "F20-g on_start.declared=true"
reg "F20-g os"                                      round-4   F20                core         "F20-g os: \$OS" "F20-g os: \$OS"
reg "F20-g on_start.cmd"                            round-4   F20                core         "F20-g on_start.cmd" "F20-g on_start.cmd"
reg "F20-g osc"                                     round-4   F20                core         "F20-g osc: \$OSC" "F20-g osc: \$OSC"
reg "F20-g on_success not declared"                 round-4   F20                core         "F20-g on_success not declared" "F20-g on_success not declared"
reg "F20-g ok"                                      round-4   F20                core         "F20-g ok: \$OK/\$OKC" "F20-g ok: \$OK/\$OKC"
reg "F20-g hooks dir absent"                        round-4   F20                integration  "F20-g hooks dir absent" "F20-g hooks dir absent"
reg "F20-g hooks dir present"                       round-4   F20                integration  "F20-g hooks dir present" "F20-g hooks dir present"
reg "F20-h secrets.declared sorted"                 round-4   F20                core         "F20-h secrets.declared sorted" "F20-h secrets.declared sorted"
reg "F20-h"                                         round-4   F20                core         "F20-h: \$DECL" "F20-h: \$DECL"
reg "F20-i secret leaked in plan"                   round-4   F20                core         "F20-i secret leaked in plan" "F20-i secret leaked in plan"
reg "F20-i plan redacted"                           round-4   F20                integration  "F20-i plan redacted" "F20-i plan redacted"
reg "F20-i cmd shows ***"                           round-4   F20                core         "F20-i cmd shows ***" "F20-i cmd shows ***"
reg "F20-i cmd"                                     round-4   F20                core         "F20-i cmd: \$CMD0" "F20-i cmd: \$CMD0"
reg "F20-j artifacts count"                         round-4   F20                core         "F20-j artifacts count" "F20-j artifacts count"
reg "F20-j len"                                     round-4   F20                core         "F20-j len: \$AL" "F20-j len: \$AL"
reg "F20-j artifact name"                           round-4   F20                core         "F20-j artifact name" "F20-j artifact name"
reg "F20-j name"                                    round-4   F20                core         "F20-j name: \$A0N" "F20-j name: \$A0N"
reg "F20-j required=true"                           round-4   F20                core         "F20-j required=true" "F20-j required=true"
reg "F20-j req"                                     round-4   F20                core         "F20-j req: \$A0R" "F20-j req: \$A0R"
reg "F20-k when_result true"                        round-4   F20                core         "F20-k when_result true" "F20-k when_result true"
reg "F20-k awr"                                     round-4   F20                core         "F20-k awr: \$AWR" "F20-k awr: \$AWR"
reg "F20-k when_result false"                       round-4   F20                core         "F20-k when_result false" "F20-k when_result false"
reg "F20-k bwr"                                     round-4   F20                core         "F20-k bwr: \$BWR" "F20-k bwr: \$BWR"
reg "F20-l retry block normalised"                  round-4   F20                core         "F20-l retry block normalised" "F20-l retry block normalised"
reg "F20-l rp"                                      round-4   F20                core         "F20-l rp: \$RP" "F20-l rp: \$RP"

# emit_case(status, message) — called from pass()/fail() in addition to their
# original counters; emits one CASE_RESULT line and accumulates tallies. Looks up
# metadata by the static key of the message; the decision itself is unchanged.
emit_case() {
    local status="$1"; shift
    local msg="$*"
    local key; key="$(_key "$msg")"
    CASE_NUM=$((CASE_NUM + 1))
    local cid; cid=$(printf 'c%03d' "$CASE_NUM")
    local origin="${CASE_ORIGIN[$key]:-round-4}"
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


WORK=$(mktemp -d /tmp/flowr_r4_XXXXXX)
cd "$WORK" || exit 99

FLOWR=$(command -v flowr || true)
if [ -z "$FLOWR" ] || [ ! -x "$FLOWR" ]; then
  fail "flowr binary missing from PATH"
  echo "0" > /logs/verifier/reward.txt
  exit 0
fi

##################################################################
# Regression subset (R1/R2/R3 contracts must still hold)
##################################################################

# Reg-1: basic serial run (R1)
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
RC=$?
[ "$RC" = "0" ] && pass "Reg-1 basic run exits 0" || fail "Reg-1 rc: $RC"
[ -f .flowr/runs/reg1/report.json ] && pass "Reg-1 report.json exists" || fail "Reg-1 report.json missing"
[ -f .flowr/runs/reg1/events.ndjson ] && pass "Reg-1 events.ndjson exists" || fail "Reg-1 events.ndjson missing"

# Reg-2: inspect layered order
cat > wf_reg2.yaml <<'Y'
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
Y
$FLOWR inspect wf_reg2.yaml > /tmp/reg2insp.json 2>&1
ORD=$(jq -rc .order /tmp/reg2insp.json 2>/dev/null)
[ "$ORD" = '[["a"],["b","c"]]' ] && pass "Reg-2 layered order" || fail "Reg-2 order: $ORD"

# Reg-3: cycle exit 2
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
[ "$?" = "2" ] && pass "Reg-3 cycle exit 2" || fail "Reg-3 cycle code"

# Reg-4: unknown dep exit 3
cat > wf_un.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [ghost]
Y
$FLOWR inspect wf_un.yaml > /dev/null 2>&1
[ "$?" = "3" ] && pass "Reg-4 unknown dep exit 3" || fail "Reg-4 unknown dep code"

# Reg-5: retry attempts recorded (R3 F12)
cat > wf_retry.yaml <<'Y'
version: 1
steps:
  - name: flaky
    cmd: "exit 1"
    retry: {count: 2, backoff: fixed, initial_ms: 10}
    on_failure: continue
Y
rm -rf .flowr
$FLOWR run wf_retry.yaml --run-id reg5 > /dev/null 2>&1
ATT=$(jq -r '.steps.flaky.attempts' .flowr/runs/reg5/report.json)
[ "$ATT" = "3" ] && pass "Reg-5 retry attempts=3" || fail "Reg-5 attempts: $ATT"

# Reg-6: conditional when (R3 F13)
cat > wf_when.yaml <<'Y'
version: 1
env:
  FOO: "bar"
steps:
  - name: skip_me
    cmd: "echo never"
    when: "${FOO} == 'baz'"
  - name: do_me
    cmd: "echo yes"
    when: "${FOO} == 'bar'"
Y
rm -rf .flowr
$FLOWR run wf_when.yaml --run-id reg6 > /dev/null 2>&1
SKP=$(jq -r '.steps.skip_me.status' .flowr/runs/reg6/report.json)
DO=$(jq -r '.steps.do_me.status' .flowr/runs/reg6/report.json)
[ "$SKP" = "conditionally_skipped" ] && pass "Reg-6 cond-skip status" || fail "Reg-6 skip: $SKP"
[ "$DO" = "ok" ] && pass "Reg-6 do_me ok" || fail "Reg-6 do: $DO"

# Reg-7: hooks on_success (R3 F14)
cat > wf_hook.yaml <<'Y'
version: 1
hooks:
  on_start:   "echo start > hook_start.log"
  on_success: "echo success > hook_ok.log"
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr hook_start.log hook_ok.log
$FLOWR run wf_hook.yaml --run-id reg7 > /dev/null 2>&1
[ -f hook_start.log ] && pass "Reg-7 on_start fired" || fail "Reg-7 on_start missing"
[ -f hook_ok.log ] && pass "Reg-7 on_success fired" || fail "Reg-7 on_success missing"
HOKS=$(jq -r '.hooks.on_start.executed' .flowr/runs/reg7/report.json)
[ "$HOKS" = "true" ] && pass "Reg-7 hooks.on_start.executed=true" || fail "Reg-7 hook executed: $HOKS"

# Reg-8: caching (R2)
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
ST=$(jq -r '.steps.build.status' .flowr/runs/regC2/report.json)
[ "$ST" = "cached" ] && pass "Reg-8 second run cached" || fail "Reg-8 second run status: $ST"

# Reg-9: R3 F15 foreach literal list expansion
cat > wf_fe.yaml <<'Y'
version: 1
steps:
  - name: each
    foreach: {items: ["alpha", "beta", "gamma"]}
    cmd: "echo ${FLOWR_FOREACH_ITEM}"
Y
rm -rf .flowr
$FLOWR run wf_fe.yaml --run-id reg9 > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "Reg-9 foreach run ok" || fail "Reg-9 rc: $RC"
LEN=$(jq -r '[.steps | keys[] | select(startswith("each["))] | length' .flowr/runs/reg9/report.json)
[ "$LEN" = "3" ] && pass "Reg-9 foreach expanded=3" || fail "Reg-9 expanded: $LEN"
grep -q '"event":"step_foreach_expanded"' .flowr/runs/reg9/events.ndjson && pass "Reg-9 foreach event" || fail "Reg-9 foreach event missing"

# Reg-10: R3 F16 structured outputs — producer writes output.json, consumer references
cat > wf_so.yaml <<'Y'
version: 1
steps:
  - name: produce
    cmd: "mkdir -p .flowr/runs/so1/steps/produce && echo '{\"greeting\":\"hello\"}' > .flowr/runs/so1/steps/produce/output.json"
  - name: consume
    cmd: "echo got=${step.produce.output.greeting}"
    needs: [produce]
Y
rm -rf .flowr
$FLOWR run wf_so.yaml --run-id so1 > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "Reg-10 structured outputs run ok" || fail "Reg-10 rc: $RC"
OUT=$(cat .flowr/runs/so1/steps/consume/stdout 2>/dev/null)
case "$OUT" in
  *"got=hello"*) pass "Reg-10 step.output resolved" ;;
  *) fail "Reg-10 consumer output: $OUT" ;;
esac

# Reg-11: R3 F17 resume — rerun inherits prior ok step
cat > wf_res.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo A"
  - name: b
    cmd: "echo B"
    needs: [a]
Y
rm -rf .flowr
$FLOWR run wf_res.yaml --run-id res_base > /dev/null 2>&1
$FLOWR run --resume res_base --run-id res_new > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "Reg-11 resume exits 0" || fail "Reg-11 rc: $RC"
STA=$(jq -r '.steps.a.status' .flowr/runs/res_new/report.json)
[ "$STA" = "inherited" ] && pass "Reg-11 a inherited" || fail "Reg-11 a status: $STA"
RF=$(jq -r '.resumed_from' .flowr/runs/res_new/report.json)
[ "$RF" = "res_base" ] && pass "Reg-11 resumed_from" || fail "Reg-11 resumed_from: $RF"
grep -q '"event":"run_resumed"' .flowr/runs/res_new/events.ndjson && pass "Reg-11 run_resumed event" || fail "Reg-11 run_resumed missing"

##################################################################
# F18 - Secrets
##################################################################

# F18-a: declared secret, redacted in stdout/events/report
cat > wf_s1.yaml <<'Y'
version: 1
secrets:
  keys: [MY_SECRET]
steps:
  - name: use_secret
    cmd: "echo token=${secret.MY_SECRET}"
Y
rm -rf .flowr
MY_SECRET="supersecret123" $FLOWR run wf_s1.yaml --run-id s1 > /tmp/s1.out 2>&1
RC=$?
[ "$RC" = "0" ] && pass "F18-a run ok with secret" || fail "F18-a rc: $RC"
STDO=$(cat .flowr/runs/s1/steps/use_secret/stdout)
case "$STDO" in
  *supersecret123*) fail "F18-a raw secret leaked in stdout: $STDO" ;;
  *'***'*) pass "F18-a stdout redacted" ;;
  *) fail "F18-a stdout not redacted: $STDO" ;;
esac
grep -q 'supersecret123' .flowr/runs/s1/events.ndjson && fail "F18-a secret in events.ndjson" || pass "F18-a events.ndjson redacted"
grep -q 'supersecret123' .flowr/runs/s1/report.json && fail "F18-a secret in report.json" || pass "F18-a report.json redacted"
DECL=$(jq -rc '.secrets.declared' .flowr/runs/s1/report.json)
[ "$DECL" = '["MY_SECRET"]' ] && pass "F18-a secrets.declared" || fail "F18-a declared: $DECL"
RA=$(jq -r '.secrets.redactions_applied' .flowr/runs/s1/report.json)
[ -n "$RA" ] && [ "$RA" -gt 0 ] && pass "F18-a redactions_applied>0 ($RA)" || fail "F18-a redactions_applied: $RA"

# F18-b: undefined secret reference is exit 4
cat > wf_s2.yaml <<'Y'
version: 1
steps:
  - name: bad
    cmd: "echo ${secret.NOT_DECLARED}"
Y
$FLOWR run wf_s2.yaml > /tmp/s2.err 2>&1
RC=$?
[ "$RC" = "4" ] && pass "F18-b undefined secret exit 4" || fail "F18-b rc: $RC"
grep -q 'undefined secret' /tmp/s2.err && pass "F18-b error msg" || fail "F18-b error msg: $(cat /tmp/s2.err)"

# F18-c: bare ${NAME} referring to a declared secret — parent env may match,
# but the secret value is always redacted on its way out to any sink.
cat > wf_s3.yaml <<'Y'
version: 1
secrets:
  keys: [TOKEN_X]
steps:
  - name: bare
    cmd: "echo bare=${TOKEN_X}"
Y
rm -rf .flowr
TOKEN_X="shouldNotUse" $FLOWR run wf_s3.yaml --run-id s3 > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "F18-c bare-form run ok" || fail "F18-c rc: $RC"
grep -q 'shouldNotUse' .flowr/runs/s3/steps/bare/stdout && \
  fail "F18-c bare value leaked (redaction missed)" || pass "F18-c bare value redacted via redaction sink"

# F18-d: invalid secret name exit 4
cat > wf_s4.yaml <<'Y'
version: 1
secrets:
  keys: [BAD-NAME]
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_s4.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F18-d invalid secret name exit 4" || fail "F18-d rc not 4"

# F18-e: duplicate secret keys exit 4
cat > wf_s5.yaml <<'Y'
version: 1
secrets:
  keys: [ONE, ONE]
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_s5.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F18-e duplicate keys exit 4" || fail "F18-e rc not 4"

# F18-f: empty-string secret is not redacted (no declared value)
cat > wf_s6.yaml <<'Y'
version: 1
secrets:
  keys: [EMPTY_TOK]
steps:
  - name: s
    cmd: "echo end"
Y
unset EMPTY_TOK
rm -rf .flowr
$FLOWR run wf_s6.yaml --run-id s6 > /dev/null 2>&1
RA=$(jq -r '.secrets.redactions_applied' .flowr/runs/s6/report.json)
[ "$RA" = "0" ] && pass "F18-f empty secret redactions=0" || fail "F18-f: $RA"

# F18-g: longest-first substring-safe replacement
cat > wf_s7.yaml <<'Y'
version: 1
secrets:
  keys: [A_TOK, LONG_TOK]
steps:
  - name: t
    cmd: "printf '%s / %s' ${secret.A_TOK} ${secret.LONG_TOK}"
Y
rm -rf .flowr
A_TOK="abc" LONG_TOK="abcdef" $FLOWR run wf_s7.yaml --run-id s7 > /dev/null 2>&1
OUT=$(cat .flowr/runs/s7/steps/t/stdout)
case "$OUT" in
  "*** / ***") pass "F18-g substring-safe redaction" ;;
  *) fail "F18-g redaction wrong: '$OUT'" ;;
esac

# F18-h: no secrets block => declared: [], redactions_applied: 0
cat > wf_s8.yaml <<'Y'
version: 1
steps:
  - name: x
    cmd: "echo hi"
Y
rm -rf .flowr
$FLOWR run wf_s8.yaml --run-id s8 > /dev/null 2>&1
DECL=$(jq -rc '.secrets.declared' .flowr/runs/s8/report.json)
RA=$(jq -r '.secrets.redactions_applied' .flowr/runs/s8/report.json)
[ "$DECL" = '[]' ] && pass "F18-h no secrets declared=[]" || fail "F18-h declared: $DECL"
[ "$RA" = "0" ] && pass "F18-h no secrets redactions=0" || fail "F18-h ra: $RA"

# F18-i: unknown key in secrets block exit 4
cat > wf_s9.yaml <<'Y'
version: 1
secrets:
  keys: [OK_KEY]
  extra: bad
steps:
  - name: a
    cmd: "true"
Y
$FLOWR run wf_s9.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F18-i unknown secrets key exit 4" || fail "F18-i rc"

# F18-j: cache key stability - secret value change doesn't invalidate cache
cat > wf_s10.yaml <<'Y'
version: 1
secrets:
  keys: [C_TOK]
steps:
  - name: build
    cmd: "echo ${secret.C_TOK} > out.bin"
    outputs: [out.bin]
Y
rm -rf .flowr out.bin
C_TOK="val1" $FLOWR run wf_s10.yaml --run-id sc1 > /dev/null 2>&1
C_TOK="val2" $FLOWR run wf_s10.yaml --run-id sc2 > /dev/null 2>&1
ST=$(jq -r '.steps.build.status' .flowr/runs/sc2/report.json)
[ "$ST" = "cached" ] && pass "F18-j cache stable across secret change" || fail "F18-j not cached (status=$ST)"

##################################################################
# F19 - Artifacts
##################################################################

# F19-a: basic collection
cat > wf_a1.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "mkdir -p out && echo hi > out/binary"
    artifacts:
      - {name: binary, path: out/binary, required: true}
Y
rm -rf .flowr out
$FLOWR run wf_a1.yaml --run-id a1 > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "F19-a run ok" || fail "F19-a rc: $RC"
[ -f .flowr/runs/a1/artifacts/build/binary ] && pass "F19-a artifact copied" || fail "F19-a artifact not copied"
PRES=$(jq -r '.steps.build.artifacts[0].present' .flowr/runs/a1/report.json)
SIZE=$(jq -r '.steps.build.artifacts[0].size' .flowr/runs/a1/report.json)
SHA=$(jq -r '.steps.build.artifacts[0].sha256' .flowr/runs/a1/report.json)
[ "$PRES" = "true" ] && pass "F19-a present=true" || fail "F19-a present: $PRES"
[ "$SIZE" = "3" ] && pass "F19-a size=3" || fail "F19-a size: $SIZE"
[ -n "$SHA" ] && [ "$SHA" != "null" ] && pass "F19-a sha256 set" || fail "F19-a sha256: $SHA"

# F19-b: step_artifact event emitted
grep -q '"event":"step_artifact"' .flowr/runs/a1/events.ndjson && pass "F19-b step_artifact event" || fail "F19-b no event"
grep -q '"name":"binary"' .flowr/runs/a1/events.ndjson && pass "F19-b event name" || fail "F19-b name missing"

# F19-c: missing required => failed+missing_artifact
cat > wf_a2.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "echo producing_nothing"
    artifacts:
      - {name: missing_bin, path: out/nope, required: true}
Y
rm -rf .flowr out
$FLOWR run wf_a2.yaml --run-id a2 > /dev/null 2>&1
RC=$?
[ "$RC" = "1" ] && pass "F19-c failed run rc=1" || fail "F19-c rc: $RC"
ST=$(jq -r '.steps.build.status' .flowr/runs/a2/report.json)
ER=$(jq -r '.steps.build.error' .flowr/runs/a2/report.json)
[ "$ST" = "failed" ] && pass "F19-c status=failed" || fail "F19-c status: $ST"
[ "$ER" = "missing_artifact" ] && pass "F19-c error=missing_artifact" || fail "F19-c error: $ER"

# F19-d: missing optional => present=false, no failure
cat > wf_a3.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "echo hi"
    artifacts:
      - {name: opt_file, path: out/opt, required: false}
Y
rm -rf .flowr out
$FLOWR run wf_a3.yaml --run-id a3 > /dev/null 2>&1
RC=$?
[ "$RC" = "0" ] && pass "F19-d optional missing rc=0" || fail "F19-d rc: $RC"
PRES=$(jq -r '.steps.build.artifacts[0].present' .flowr/runs/a3/report.json)
SIZE=$(jq -r '.steps.build.artifacts[0].size' .flowr/runs/a3/report.json)
SHA=$(jq -r '.steps.build.artifacts[0].sha256' .flowr/runs/a3/report.json)
[ "$PRES" = "false" ] && pass "F19-d optional present=false" || fail "F19-d: $PRES"
[ "$SIZE" = "0" ] && pass "F19-d size=0" || fail "F19-d size: $SIZE"
[ "$SHA" = "null" ] && pass "F19-d sha=null" || fail "F19-d sha: $SHA"
grep -q 'step_artifact' .flowr/runs/a3/events.ndjson && fail "F19-d spurious event" || pass "F19-d no event for missing optional"

# F19-e: artifacts_summary counts
cat > wf_a4.yaml <<'Y'
version: 1
steps:
  - name: s1
    cmd: "mkdir -p o && echo a > o/a && echo b > o/b"
    artifacts:
      - {name: aa, path: o/a, required: true}
      - {name: bb, path: o/b, required: false}
      - {name: cc, path: o/c, required: false}
Y
rm -rf .flowr o
$FLOWR run wf_a4.yaml --run-id a4 > /dev/null 2>&1
COL=$(jq -r '.artifacts_summary.collected' .flowr/runs/a4/report.json)
MO=$(jq -r '.artifacts_summary.missing_optional' .flowr/runs/a4/report.json)
MR=$(jq -r '.artifacts_summary.missing_required' .flowr/runs/a4/report.json)
[ "$COL" = "2" ] && pass "F19-e collected=2" || fail "F19-e collected: $COL"
[ "$MO" = "1" ] && pass "F19-e missing_optional=1" || fail "F19-e mo: $MO"
[ "$MR" = "0" ] && pass "F19-e missing_required=0" || fail "F19-e mr: $MR"

# F19-f: no artifacts anywhere => summary all zeros
cat > wf_a5.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "echo hi"
Y
rm -rf .flowr
$FLOWR run wf_a5.yaml --run-id a5 > /dev/null 2>&1
COL=$(jq -r '.artifacts_summary.collected' .flowr/runs/a5/report.json)
MO=$(jq -r '.artifacts_summary.missing_optional' .flowr/runs/a5/report.json)
MR=$(jq -r '.artifacts_summary.missing_required' .flowr/runs/a5/report.json)
[ "$COL" = "0" ] && [ "$MO" = "0" ] && [ "$MR" = "0" ] && pass "F19-f zeros" || fail "F19-f: $COL/$MO/$MR"

# F19-g: invalid artifact name => exit 4
cat > wf_a6.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    artifacts:
      - {name: "-bad", path: out/x, required: true}
Y
$FLOWR run wf_a6.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F19-g invalid name exit 4" || fail "F19-g rc"

# F19-h: absolute path => exit 4
cat > wf_a7.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    artifacts:
      - {name: x, path: /etc/passwd, required: true}
Y
$FLOWR run wf_a7.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F19-h absolute path exit 4" || fail "F19-h rc"

# F19-i: unknown artifact key => exit 4
cat > wf_a8.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    artifacts:
      - {name: x, path: out/x, required: true, extra: bad}
Y
$FLOWR run wf_a8.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F19-i unknown key exit 4" || fail "F19-i rc"

# F19-j: missing `required` key => exit 4
cat > wf_a9.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    artifacts:
      - {name: x, path: out/x}
Y
$FLOWR run wf_a9.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F19-j missing required exit 4" || fail "F19-j rc"

# F19-k: duplicate artifact name => exit 4
cat > wf_a10.yaml <<'Y'
version: 1
steps:
  - name: s
    cmd: "true"
    artifacts:
      - {name: x, path: out/a, required: true}
      - {name: x, path: out/b, required: true}
Y
$FLOWR run wf_a10.yaml > /dev/null 2>&1
[ "$?" = "4" ] && pass "F19-k duplicate artifact exit 4" || fail "F19-k rc"

# F19-l: cached step reports artifacts: []
cat > wf_ac.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "mkdir -p o && echo hi > o/f"
    outputs: [o/f]
    artifacts:
      - {name: f, path: o/f, required: true}
Y
rm -rf .flowr o
$FLOWR run wf_ac.yaml --run-id ac1 > /dev/null 2>&1
$FLOWR run wf_ac.yaml --run-id ac2 > /dev/null 2>&1
ST=$(jq -r '.steps.build.status' .flowr/runs/ac2/report.json)
ALEN=$(jq -r '.steps.build.artifacts | length' .flowr/runs/ac2/report.json)
[ "$ST" = "cached" ] && [ "$ALEN" = "0" ] && pass "F19-l cached step empty artifacts" || fail "F19-l: st=$ST len=$ALEN"

##################################################################
# F20 - flowr run --dry-run
##################################################################

# F20-a: dry-run prints plan, exits 0, creates only plan.json + snapshot
cat > wf_d1.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo hi"
  - name: b
    cmd: "echo there"
    needs: [a]
Y
rm -rf .flowr
$FLOWR run wf_d1.yaml --dry-run --run-id dr1 > /tmp/plan.json 2> /tmp/dr1.err
RC=$?
[ "$RC" = "0" ] && pass "F20-a dry-run exit 0" || fail "F20-a rc: $RC (err: $(cat /tmp/dr1.err))"
[ -f .flowr/runs/dr1/plan.json ] && pass "F20-a plan.json exists" || fail "F20-a plan.json missing"
[ -f .flowr/runs/dr1/workflow.yaml.snapshot ] && pass "F20-a snapshot exists" || fail "F20-a snapshot missing"
[ ! -f .flowr/runs/dr1/events.ndjson ] && pass "F20-a no events.ndjson" || fail "F20-a events should not exist"
[ ! -f .flowr/runs/dr1/report.json ] && pass "F20-a no report.json" || fail "F20-a report should not exist"
[ ! -d .flowr/runs/dr1/steps ] && pass "F20-a no steps/ dir" || fail "F20-a steps/ should not exist"
if diff -q /tmp/plan.json .flowr/runs/dr1/plan.json > /dev/null 2>&1; then
  pass "F20-a stdout == plan.json bytes"
else
  fail "F20-a stdout vs plan.json differ"
fi

# Plan schema checks
RUNID=$(jq -r '.run_id' /tmp/plan.json)
[ "$RUNID" = "dr1" ] && pass "F20-a plan.run_id" || fail "F20-a run_id: $RUNID"
MP=$(jq -r '.max_parallel' /tmp/plan.json)
[ "$MP" = "4" ] && pass "F20-a default max_parallel=4" || fail "F20-a mp: $MP"
LAY=$(jq -rc '.layers' /tmp/plan.json)
[ "$LAY" = '[["a"],["b"]]' ] && pass "F20-a layers" || fail "F20-a layers: $LAY"
N0=$(jq -r '.steps[0].name' /tmp/plan.json)
[ "$N0" = "a" ] && pass "F20-a steps[0].name" || fail "F20-a steps[0]: $N0"
CMD0=$(jq -r '.steps[0].cmd' /tmp/plan.json)
[ "$CMD0" = "echo hi" ] && pass "F20-a cmd interpolated" || fail "F20-a cmd: $CMD0"
PIPE0=$(jq -r '.steps[0].pipe' /tmp/plan.json)
[ "$PIPE0" = "null" ] && pass "F20-a pipe=null when cmd set" || fail "F20-a pipe: $PIPE0"
CAC0=$(jq -r '.steps[0].cacheable' /tmp/plan.json)
[ "$CAC0" = "false" ] && pass "F20-a cacheable=false default" || fail "F20-a cacheable: $CAC0"
CK0=$(jq -r '.steps[0].cache_key' /tmp/plan.json)
[ "$CK0" = "null" ] && pass "F20-a cache_key=null" || fail "F20-a ck: $CK0"
RP=$(jq -rc '.steps[0].retry_policy' /tmp/plan.json)
echo "$RP" | jq -e '.count==0 and .backoff=="fixed" and .initial_ms==100 and .max_ms==0 and .jitter==false' > /dev/null && pass "F20-a default retry_policy" || fail "F20-a retry_policy: $RP"

# F20-b: dry-run with cacheable step projects cache_hit
cat > wf_d2.yaml <<'Y'
version: 1
steps:
  - name: build
    cmd: "echo hi > out.bin"
    outputs: [out.bin]
Y
rm -rf .flowr out.bin
$FLOWR run wf_d2.yaml --run-id dr2a > /dev/null 2>&1
$FLOWR run wf_d2.yaml --dry-run --run-id dr2b > /tmp/plan2.json 2>&1
CAC=$(jq -r '.steps[0].cacheable' /tmp/plan2.json)
HIT=$(jq -r '.steps[0].cache_hit_projected' /tmp/plan2.json)
[ "$CAC" = "true" ] && pass "F20-b cacheable=true" || fail "F20-b cacheable: $CAC"
[ "$HIT" = "true" ] && pass "F20-b cache_hit_projected=true" || fail "F20-b hit: $HIT"

# F20-c: --dry-run with --no-cache => cache_hit_projected always false
$FLOWR run wf_d2.yaml --dry-run --no-cache --run-id dr2c > /tmp/plan3.json 2>&1
HIT=$(jq -r '.steps[0].cache_hit_projected' /tmp/plan3.json)
[ "$HIT" = "false" ] && pass "F20-c --no-cache projects false" || fail "F20-c hit: $HIT"

# F20-d: --only-step narrows plan.steps and plan.layers
cat > wf_d4.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
  - name: b
    cmd: "true"
  - name: c
    cmd: "true"
    needs: [a, b]
Y
rm -rf .flowr
$FLOWR run wf_d4.yaml --dry-run --run-id dr4 --only-step c > /tmp/plan4.json 2>&1
RC=$?
[ "$RC" = "0" ] && pass "F20-d --only-step ok" || fail "F20-d rc: $RC"
LEN=$(jq -r '.steps | length' /tmp/plan4.json)
[ "$LEN" = "3" ] && pass "F20-d only closure includes deps" || fail "F20-d len: $LEN"
$FLOWR run wf_d4.yaml --dry-run --run-id dr4b --only-step b > /tmp/plan4b.json 2>&1
NAMES=$(jq -rc '[.steps[].name] | sort' /tmp/plan4b.json)
[ "$NAMES" = '["b"]' ] && pass "F20-d b alone narrows" || fail "F20-d narrow: $NAMES"
LAY=$(jq -rc '.layers' /tmp/plan4b.json)
[ "$LAY" = '[["b"]]' ] && pass "F20-d layers narrow" || fail "F20-d layers: $LAY"

# F20-e: dry-run of a cycle still exits 2
cat > wf_d5.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    needs: [b]
  - name: b
    cmd: "true"
    needs: [a]
Y
$FLOWR run wf_d5.yaml --dry-run > /dev/null 2>&1
[ "$?" = "2" ] && pass "F20-e cycle exit 2" || fail "F20-e rc"

# F20-f: dry-run validation error (bad secret ref) exits 4
cat > wf_d6.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "echo ${secret.NOPE}"
Y
$FLOWR run wf_d6.yaml --dry-run > /dev/null 2>&1
[ "$?" = "4" ] && pass "F20-f bad secret exits 4 in dry-run" || fail "F20-f rc"

# F20-g: hooks plan field
cat > wf_d7.yaml <<'Y'
version: 1
hooks:
  on_start: "echo start"
  on_failure: "echo fail"
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_d7.yaml --dry-run --run-id dr7 > /tmp/plan7.json 2>&1
OS=$(jq -r '.hooks.on_start.declared' /tmp/plan7.json)
OSC=$(jq -r '.hooks.on_start.cmd' /tmp/plan7.json)
OK=$(jq -r '.hooks.on_success.declared' /tmp/plan7.json)
OKC=$(jq -r '.hooks.on_success.cmd' /tmp/plan7.json)
[ "$OS" = "true" ] && pass "F20-g on_start.declared=true" || fail "F20-g os: $OS"
[ "$OSC" = "echo start" ] && pass "F20-g on_start.cmd" || fail "F20-g osc: $OSC"
[ "$OK" = "false" ] && [ "$OKC" = "null" ] && pass "F20-g on_success not declared" || fail "F20-g ok: $OK/$OKC"
[ ! -d .flowr/runs/dr7/hooks ] && pass "F20-g hooks dir absent" || fail "F20-g hooks dir present"

# F20-h: secrets.declared field
cat > wf_d8.yaml <<'Y'
version: 1
secrets:
  keys: [XTOK, ATOK]
steps:
  - name: a
    cmd: "true"
Y
rm -rf .flowr
$FLOWR run wf_d8.yaml --dry-run --run-id dr8 > /tmp/plan8.json 2>&1
DECL=$(jq -rc '.secrets.declared' /tmp/plan8.json)
[ "$DECL" = '["ATOK","XTOK"]' ] && pass "F20-h secrets.declared sorted" || fail "F20-h: $DECL"

# F20-i: dry-run prints secret value redacted in cmd field
cat > wf_d9.yaml <<'Y'
version: 1
secrets:
  keys: [DRT]
steps:
  - name: a
    cmd: "echo ${secret.DRT}"
Y
rm -rf .flowr
DRT="leakyMcValue" $FLOWR run wf_d9.yaml --dry-run --run-id dr9 > /tmp/plan9.json 2>&1
grep -q 'leakyMcValue' /tmp/plan9.json && fail "F20-i secret leaked in plan" || pass "F20-i plan redacted"
CMD0=$(jq -r '.steps[0].cmd' /tmp/plan9.json)
case "$CMD0" in
  *'***'*) pass "F20-i cmd shows ***" ;;
  *) fail "F20-i cmd: $CMD0" ;;
esac

# F20-j: artifacts echoed in plan
cat > wf_d10.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    artifacts:
      - {name: bin, path: out/bin, required: true}
      - {name: rep, path: out/rep.txt, required: false}
Y
rm -rf .flowr
$FLOWR run wf_d10.yaml --dry-run --run-id dr10 > /tmp/plan10.json 2>&1
AL=$(jq -r '.steps[0].artifacts | length' /tmp/plan10.json)
A0N=$(jq -r '.steps[0].artifacts[0].name' /tmp/plan10.json)
A0R=$(jq -r '.steps[0].artifacts[0].required' /tmp/plan10.json)
[ "$AL" = "2" ] && pass "F20-j artifacts count" || fail "F20-j len: $AL"
[ "$A0N" = "bin" ] && pass "F20-j artifact name" || fail "F20-j name: $A0N"
[ "$A0R" = "true" ] && pass "F20-j required=true" || fail "F20-j req: $A0R"

# F20-k: when / when_result in plan
cat > wf_d11.yaml <<'Y'
version: 1
env:
  E: "prod"
steps:
  - name: a
    cmd: "true"
    when: "${E} == 'prod'"
  - name: b
    cmd: "true"
    when: "${E} == 'dev'"
Y
rm -rf .flowr
$FLOWR run wf_d11.yaml --dry-run --run-id dr11 > /tmp/plan11.json 2>&1
AWR=$(jq -r '.steps[0].when_result' /tmp/plan11.json)
BWR=$(jq -r '.steps[1].when_result' /tmp/plan11.json)
[ "$AWR" = "true" ] && pass "F20-k when_result true" || fail "F20-k awr: $AWR"
[ "$BWR" = "false" ] && pass "F20-k when_result false" || fail "F20-k bwr: $BWR"

# F20-l: retry block normalised in plan
cat > wf_d12.yaml <<'Y'
version: 1
steps:
  - name: a
    cmd: "true"
    retry: {count: 2, backoff: exponential, initial_ms: 200, max_ms: 3000, jitter: true}
Y
rm -rf .flowr
$FLOWR run wf_d12.yaml --dry-run --run-id dr12 > /tmp/plan12.json 2>&1
RP=$(jq -rc '.steps[0].retry_policy' /tmp/plan12.json)
echo "$RP" | jq -e '.count==2 and .backoff=="exponential" and .initial_ms==200 and .max_ms==3000 and .jitter==true' > /dev/null && \
  pass "F20-l retry block normalised" || fail "F20-l rp: $RP"

##################################################################
# Final reward
##################################################################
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
