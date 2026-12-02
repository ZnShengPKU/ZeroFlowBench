#!/bin/bash

# Round 1 Test: Service Mesh Health Router (Enhanced)
# Tests the integrated components: health monitor, traffic router, CLI tool,
# circuit breaker, connection limits, and config reload

PASS=0
FAIL=0
TOTAL=0

CASE_NUM=0
declare -A CASE_ORIGIN CASE_REQ CASE_TYPE CASE_INTENT CASE_EXPECTED
declare -A ORIGIN_TOTAL ORIGIN_SUCCESS REQ_TOTAL REQ_SUCCESS TYPE_TOTAL TYPE_SUCCESS FAILCAT

# --- Per-case metadata registry (keyed by the name passed to log_test as $2) ---
# origin_step = the round that first introduced the requirement (base = pre-round-1
# baseline such as building the project / config presence). Reused across rounds so
# cumulative regression cases aggregate back to their introducing round.
reg() { CASE_ORIGIN["$1"]="$2"; CASE_REQ["$1"]="$3"; CASE_TYPE["$1"]="$4"; CASE_INTENT["$1"]="$5"; CASE_EXPECTED["$1"]="$6"; }

reg "go.mod exists" base     build                        core        "go.mod present and valid" "go.mod file exists"
reg "Project compiles with go build ./..." base     build                        core        "the mesh project compiles cleanly" "go build ./... succeeds"
reg "meshd binary builds successfully" base     build                        core        "meshd binary is produced" "meshd binary built"
reg "meshctl binary builds successfully" base     build                        core        "meshctl binary is produced" "meshctl binary built"
reg "Config file exists at config/services.toml" base     config                       core        "services config file is present" "config/services.toml exists"
reg "meshd daemon is running" round-1  daemon-startup               core        "meshd starts and stays running" "meshd process alive"
reg "Unix domain socket /tmp/meshd.sock exists" round-1  ipc-socket                   core        "daemon exposes the IPC unix socket" "/tmp/meshd.sock socket exists"
reg "list_services IPC command returns ok status" round-1  ipc-list-services            core        "list_services returns ok status over IPC" "status ok in response"
reg "list_services returns 3 services" round-1  ipc-list-services            core        "list_services enumerates all configured services" "3 services returned"
reg "get_service returns 3 endpoints with circuit_state" round-1  ipc-get-service              core        "get_service includes per-endpoint circuit_state" "3 endpoints carry circuit_state"
reg "All 3 api-gateway endpoints are healthy after check interval" round-1  health-monitoring            core        "endpoints become healthy after threshold checks" "3 api-gateway endpoints healthy"
reg "Both data-store endpoints healthy (including exec health check)" round-1  health-monitoring            integration "tcp and exec health checks both report healthy" "2 data-store endpoints healthy"
reg "Health log records endpoint state transitions to healthy" round-1  health-log                   core        "health log captures transitions to healthy" "at least 3 healthy transitions logged"
reg "Endpoint transitions to unhealthy after backend dies" round-1  health-monitoring            core        "endpoint goes unhealthy after consecutive failures" "endpoint state unhealthy"
reg "Circuit breaker opens after unhealthy transition" round-1  circuit-breaker              core        "circuit opens when endpoint becomes unhealthy" "circuit_state open"
reg "meshctl circuits produces table with expected headers" round-1  cli-circuits                 core        "meshctl circuits prints the circuit table" "table with ENDPOINT CIRCUIT PROBE headers"
reg "Resolve fails when only endpoint has circuit open" round-1  routing-eligibility          error       "resolve excludes circuit-open endpoints" "resolve fails with no eligible endpoint"
reg "Circuit transitions to half_open after timeout" round-1  circuit-breaker              boundary    "circuit moves open to half_open after timeout" "circuit_state half_open"
reg "meshctl reset-circuit returns OK" round-1  cli-reset-circuit            core        "meshctl reset-circuit succeeds" "OK printed"
reg "Circuit is closed after manual reset" round-1  circuit-breaker              core        "manual reset forces circuit closed" "circuit_state closed"
reg "meshctl status produces tabular output with headers including CIRCUIT" round-1  cli-status                   core        "meshctl status prints status table with CIRCUIT" "headers SERVICE ENDPOINT STATE CIRCUIT present"
reg "meshctl status lists all 8 endpoints across services" round-1  cli-status                   integration "status table lists every endpoint" "at least 8 endpoint lines"
reg "meshctl stats outputs valid JSON with service stats" round-1  cli-stats                    core        "meshctl stats emits per-endpoint stats JSON" "valid JSON with required stat fields"
reg "meshctl set-weight returns OK" round-1  cli-set-weight               core        "meshctl set-weight succeeds" "OK printed"
reg "set-weight actually changed the endpoint weight to 10" round-1  dynamic-weight               core        "set-weight updates the endpoint weight" "endpoint weight is 10"
reg "meshctl drain returns OK" round-1  cli-drain                    core        "meshctl drain succeeds" "OK printed"
reg "Drained endpoint has state 'draining'" round-1  drain                        core        "drained endpoint enters draining state" "endpoint state draining"
reg "meshctl health-log returns JSON array" round-1  cli-health-log               core        "meshctl health-log emits a JSON array" "JSON array returned"
reg "meshctl resolve returns a valid endpoint address" round-1  cli-resolve                  core        "meshctl resolve prints an endpoint address" "address matches host:port"
reg "Router listens on port 9001 (api-gateway)" round-1  router-listen                core        "router accepts connections on api-gateway port" "port 9001 open"
reg "Router listens on port 9002 (data-store)" round-1  router-listen                core        "router accepts connections on data-store port" "port 9002 open"
reg "Router listens on port 9003 (cache-layer)" round-1  router-listen                core        "router accepts connections on cache-layer port" "port 9003 open"
reg "TCP proxy forwards data through data-store router port" round-1  router-proxy                 integration "router forwards bytes to a backend endpoint" "echoed payload returned"
reg "Stats track total connections for data-store" round-1  stats-connections            integration "stats count proxied connections" "total_connections at least 4"
reg "3 active connections to endpoint at max_connections limit" round-1  connection-limit             boundary    "active connections reach the per-endpoint cap" "3 active connections"
reg "Connection rejected when all endpoints at max_connections" round-1  connection-limit             boundary    "connection rejected once at capacity" "connection rejected"
reg "Stats track rejected_connections" round-1  connection-limit             integration "rejected connections counted in stats" "rejected_connections at least 1"
reg "SIGHUP reload updated endpoint weight" round-1  config-reload                integration "SIGHUP reload applies new endpoint weight" "weight updated to 8"
reg "meshctl reload returns OK" round-1  cli-reload                   core        "meshctl reload triggers config reload" "OK printed"
reg "Config reload via meshctl restored original weight" round-1  config-reload                integration "reload via CLI re-applies config weight" "weight restored to 5"
reg "Connection rejected when no healthy endpoints available" round-1  routing-eligibility          error       "connection rejected when nothing routable" "connection rejected"
reg "Weight 0 keeps endpoint healthy but with weight 0" round-1  weight-zero                  core        "weight 0 disables routing without unhealth" "endpoint healthy with weight 0"
reg "Resolve skips weight-0 endpoint and returns the other one" round-1  weight-zero                  core        "resolve skips weight-0 endpoints" "other endpoint returned"
reg "meshd exits after receiving SIGTERM" round-1  graceful-shutdown            core        "meshd shuts down on SIGTERM" "process exited"
reg "Unix socket cleaned up after shutdown" round-1  graceful-shutdown            core        "socket removed on shutdown" "/tmp/meshd.sock removed"

# Sanitize free-text field values: collapse whitespace, neutralize any literal
# "status=" so the canonical status= token only ever comes from this script, and clip length.
_san() { printf '%s' "$1" | tr '

	' '   ' | sed 's/status=/status:/g' | cut -c1-200; }

# log_test(PASS|FAIL, name, [reason]) — original PASS/FAIL/TOTAL counters and the
# free-text echo are preserved byte-for-byte; this additionally emits one canonical
# CASE_RESULT line plus per-origin/requirement/type tallies for per-case statistics.
log_test() {
    TOTAL=$((TOTAL + 1))
    if [ "$1" = "PASS" ]; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1))
    fi
    local result="$1" name="$2" reason="$3"
    CASE_NUM=$((CASE_NUM + 1))
    local cid; cid=$(printf 'c%03d' "$CASE_NUM")
    local key="$name"
    if [ -z "${CASE_REQ[$key]+x}" ]; then
        # dynamic case names (e.g. an embedded measured value in parentheses) are
        # registered under their static prefix; retry with the trailing "(...)" stripped.
        local stripped="${name%% (*}"
        if [ -n "${CASE_REQ[$stripped]+x}" ]; then key="$stripped"; fi
    fi
    local origin="${CASE_ORIGIN[$key]:-round-1}"
    local req="${CASE_REQ[$key]:-unspecified}"
    local ctype="${CASE_TYPE[$key]:-core}"
    local intent="${CASE_INTENT[$key]:-$name}"
    local expected="${CASE_EXPECTED[$key]:-n/a}"
    local status actual fr
    if [ "$result" = "PASS" ]; then
        status=success; actual="matched expectation"; fr=""
    else
        status=fail; actual="$(_san "$reason")"; fr="$reason"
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
    printf 'CASE_RESULT case_id=%s origin_step=%s requirement_ref=%s case_type=%s status=%s intent="%s" scenario="%s" input="%s" expected="%s" actual="%s" failure_reason="%s"
' \
        "$cid" "$origin" "$req" "$ctype" "$status" "$(_san "$intent")" "$(_san "$name")" "n/a" "$(_san "$expected")" "$actual" "$(_san "$fr")"
}

ipc_request() {
    printf '%s' "$1" | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null
}

cleanup() {
    # Kill any background processes we started
    kill $MESHD_PID 2>/dev/null || true
    kill $BACKEND1_PID $BACKEND3_PID $BACKEND4_PID $BACKEND5_PID $BACKEND6_PID $BACKEND7_PID $HTTP_BACKEND1_PID $HTTP_BACKEND2_PID 2>/dev/null || true
    for pid in $MC_PIDS; do
        kill $pid 2>/dev/null || true
    done
    rm -f /tmp/meshd.sock
    # Wait for killed processes to avoid zombies
    for pid in $MESHD_PID $BACKEND1_PID $BACKEND3_PID $BACKEND4_PID $BACKEND5_PID $BACKEND6_PID $BACKEND7_PID $HTTP_BACKEND1_PID $HTTP_BACKEND2_PID $MC_PIDS; do
        wait $pid 2>/dev/null
    done
}
trap cleanup EXIT

# === cross-step clean state (persistent container): remove leftovers from prior steps ===
# Prior steps' EXIT trap can miss socat fork-children and `sleep|nc` keepalive clients,
# leaking connections/ports into this step and breaking the data-store proxy tests.
pkill -x meshd 2>/dev/null || true
pkill -f 'socat TCP-LISTEN' 2>/dev/null || true
pkill -f 'socketserver.TCPServer' 2>/dev/null || true
pkill -f 'sleep 60' 2>/dev/null || true
pkill -f 'nc 127.0.0.1' 2>/dev/null || true
rm -f /tmp/meshd.sock 2>/dev/null || true
sleep 1
# === end clean state ===

# === robust per-group connection drain (deterministic isolation) ===
# Before a test group measures a per-endpoint/total active-connection count, it
# must guarantee the count starts from a clean baseline. The router decrements an
# endpoint's active_connections via a deferred atomic add that only runs when the
# server-side proxy goroutine unwinds -- which lags AFTER the client `nc` process
# exits. So a connection opened by an EARLIER group can still be registered when
# the next group opens its own connections, momentarily showing one too many.
# drain_endpoint_active() forcibly kills every leftover long-lived connection
# helper this test.sh spawns (the `sleep 60 | nc 127.0.0.1 <port>` keepalive
# clients) and then waits, bounded, until the chosen scope reports a STABLE 0
# active connections (the server has reaped the closed sockets) before the caller
# opens its connections. The kill patterns match only our helper clients -- never
# meshd, the socat TCP-LISTEN backends, or meshctl.
_drain_active_count() { # [endpoint_addr] -> active conns for scope (sum if no addr; -1 on error)
    echo '{"cmd":"get_stats","args":{"name":"data-store"}}' \
        | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null \
        | python3 -c "
import sys, json
addr = '$1'
try:
    d = json.load(sys.stdin)
    eps = d['data'].get('endpoints', [])
    if addr:
        print(next((e.get('active_connections', 0) for e in eps if e.get('address') == addr), 0))
    else:
        print(sum(e.get('active_connections', 0) for e in eps))
except Exception:
    print(-1)
" 2>/dev/null
}
drain_endpoint_active() { # [endpoint_addr]  (empty arg = global sum over data-store endpoints)
    local addr="${1:-}" zeros=0 i a
    # Kill leftover long-lived connection helpers from earlier test groups so
    # their not-yet-reaped server goroutines stop holding active_connections.
    pkill -f 'sleep 60' 2>/dev/null || true
    pkill -f 'nc 127.0.0.1' 2>/dev/null || true
    # Wait (generous, bounded ~30s) for the scope to read 0 AND stay 0 across two
    # consecutive polls, confirming the server actually reaped the closed sockets.
    for i in $(seq 1 60); do
        a=$(_drain_active_count "$addr"); a=${a:--1}
        if [ "$a" = "0" ]; then
            zeros=$((zeros + 1))
            [ "$zeros" -ge 2 ] && break
        else
            zeros=0
        fi
        sleep 0.5
    done
}
# === end robust per-group connection drain ===

# =====================================================
# TEST GROUP 1: Build Verification
# =====================================================

echo "=== Build Verification ==="

cd /app

# Test 1: Go module exists and is valid
if [ -f "go.mod" ]; then
    log_test "PASS" "go.mod exists"
else
    log_test "FAIL" "go.mod exists" "go.mod not found"
fi

# Test 2: Project compiles
BUILD_OUTPUT=$(go build ./... 2>&1)
if [ $? -eq 0 ]; then
    log_test "PASS" "Project compiles with go build ./..."
else
    log_test "FAIL" "Project compiles with go build ./..." "Build failed: $BUILD_OUTPUT"
fi

# Find and build the meshd and meshctl binaries
MESHD_FOUND=0
MESHCTL_FOUND=0

for pkg in $(go list ./... 2>/dev/null); do
    base=$(basename "$pkg")
    if [ "$base" = "meshd" ]; then
        go build -o meshd "$pkg" 2>/dev/null && MESHD_FOUND=1
    elif [ "$base" = "meshctl" ]; then
        go build -o meshctl "$pkg" 2>/dev/null && MESHCTL_FOUND=1
    fi
done

# Fallback: check if go build ./... already produced the binaries
if [ "$MESHD_FOUND" = "0" ] && [ -f "$GOPATH/bin/meshd" ]; then
    cp "$GOPATH/bin/meshd" ./meshd && MESHD_FOUND=1
fi
if [ "$MESHCTL_FOUND" = "0" ] && [ -f "$GOPATH/bin/meshctl" ]; then
    cp "$GOPATH/bin/meshctl" ./meshctl && MESHCTL_FOUND=1
fi

# Test 3: meshd binary exists
if [ "$MESHD_FOUND" = "1" ] && [ -f "meshd" ]; then
    log_test "PASS" "meshd binary builds successfully"
else
    log_test "FAIL" "meshd binary builds successfully" "Cannot find or build meshd binary"
fi

# Test 4: meshctl binary exists
if [ "$MESHCTL_FOUND" = "1" ] && [ -f "meshctl" ]; then
    log_test "PASS" "meshctl binary builds successfully"
else
    log_test "FAIL" "meshctl binary builds successfully" "Cannot find or build meshctl binary"
fi

# =====================================================
# TEST GROUP 2: Configuration
# =====================================================

echo ""
echo "=== Configuration ==="

# Test 5: Config file exists
if [ -f "config/services.toml" ]; then
    log_test "PASS" "Config file exists at config/services.toml"
else
    log_test "FAIL" "Config file exists at config/services.toml" "File not found"
fi

# =====================================================
# TEST GROUP 3: Start Backend Services (mock)
# =====================================================

echo ""
echo "=== Starting Mock Backends ==="

# Start TCP-only backends using socat
socat TCP-LISTEN:8081,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND1_PID=$!

# HTTP backend on 8082 (for api-gateway http check)
python3 -c "
import http.server, socketserver, threading
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/healthz':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'OK')
        else:
            self.send_response(404)
            self.end_headers()
    def log_message(self, *a): pass
socketserver.TCPServer.allow_reuse_address = True
s = socketserver.TCPServer(('127.0.0.1', 8082), H)
s.serve_forever()
" &
HTTP_BACKEND1_PID=$!

socat TCP-LISTEN:8083,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND3_PID=$!

# data-store backends
socat TCP-LISTEN:8091,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND4_PID=$!

socat TCP-LISTEN:8092,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND5_PID=$!

# cache-layer backends
socat TCP-LISTEN:8071,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND6_PID=$!

socat TCP-LISTEN:8072,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND7_PID=$!

# HTTP backend on 8073 (for cache-layer http check)
python3 -c "
import http.server, socketserver
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'ok healthy')
        else:
            self.send_response(404)
            self.end_headers()
    def log_message(self, *a): pass
socketserver.TCPServer.allow_reuse_address = True
s = socketserver.TCPServer(('127.0.0.1', 8073), H)
s.serve_forever()
" &
HTTP_BACKEND2_PID=$!

sleep 1

# =====================================================
# TEST GROUP 4: Daemon Startup and IPC
# =====================================================

echo ""
echo "=== Daemon Startup and IPC ==="

# Start meshd
cd /app
./meshd --config /app/config/services.toml &
MESHD_PID=$!
sleep 3

# Test 6: meshd process is running
if kill -0 $MESHD_PID 2>/dev/null; then
    log_test "PASS" "meshd daemon is running"
else
    log_test "FAIL" "meshd daemon is running" "meshd process not found"
fi

# Test 7: Unix socket exists
if [ -S /tmp/meshd.sock ]; then
    log_test "PASS" "Unix domain socket /tmp/meshd.sock exists"
else
    log_test "FAIL" "Unix domain socket /tmp/meshd.sock exists" "Socket not found"
fi

# Test 8: IPC list_services command works
RESP=$(echo '{"cmd":"list_services"}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
if echo "$RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); assert d['status']=='ok'" 2>/dev/null; then
    log_test "PASS" "list_services IPC command returns ok status"
else
    log_test "FAIL" "list_services IPC command returns ok status" "Response: $RESP"
fi

# Test 9: list_services returns all 3 services
SVC_COUNT=$(echo "$RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d['data']))" 2>/dev/null)
if [ "$SVC_COUNT" = "3" ]; then
    log_test "PASS" "list_services returns 3 services"
else
    log_test "FAIL" "list_services returns 3 services" "Got $SVC_COUNT services"
fi

# Test 10: get_service for api-gateway includes circuit_state
RESP=$(echo '{"cmd":"get_service","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
EP_WITH_CIRCUIT=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
eps = d['data']['endpoints']
count = sum(1 for ep in eps if 'circuit_state' in ep)
print(count)
" 2>/dev/null)
if [ "$EP_WITH_CIRCUIT" = "3" ]; then
    log_test "PASS" "get_service returns 3 endpoints with circuit_state"
else
    log_test "FAIL" "get_service returns 3 endpoints with circuit_state" "Got $EP_WITH_CIRCUIT"
fi

# =====================================================
# TEST GROUP 5: Health Monitoring
# =====================================================

echo ""
echo "=== Health Monitoring ==="

# Test 11: Endpoints become healthy after threshold
HEALTHY_COUNT=0
for _ in $(seq 1 10); do
    RESP=$(ipc_request '{"cmd":"get_service","args":{"name":"api-gateway"}}')
    HEALTHY_COUNT=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
c = sum(1 for ep in d['data']['endpoints'] if ep['state'] == 'healthy')
print(c)
" 2>/dev/null)
    if [ "$HEALTHY_COUNT" = "3" ]; then
        break
    fi
    sleep 1
done
if [ "$HEALTHY_COUNT" = "3" ]; then
    log_test "PASS" "All 3 api-gateway endpoints are healthy after check interval"
else
    log_test "FAIL" "All 3 api-gateway endpoints are healthy after check interval" "Got $HEALTHY_COUNT healthy"
fi

# Test 12: data-store endpoints are healthy (includes exec health check)
DS_HEALTHY=0
for _ in $(seq 1 6); do
    RESP=$(ipc_request '{"cmd":"get_service","args":{"name":"data-store"}}')
    DS_HEALTHY=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
c = sum(1 for ep in d['data']['endpoints'] if ep['state'] == 'healthy')
print(c)
" 2>/dev/null)
    if [ "$DS_HEALTHY" = "2" ]; then
        break
    fi
    sleep 1
done
if [ "$DS_HEALTHY" = "2" ]; then
    log_test "PASS" "Both data-store endpoints healthy (including exec health check)"
else
    log_test "FAIL" "Both data-store endpoints healthy (including exec health check)" "Got $DS_HEALTHY healthy"
fi

# Test 13: Health log records state transitions
RESP=$(echo '{"cmd":"get_health_log","args":{"name":"api-gateway","last_n":50}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
LOG_COUNT=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
events = d['data']
transitions = [e for e in events if e.get('new_state') == 'healthy']
print(len(transitions))
" 2>/dev/null)
if [ "$LOG_COUNT" -ge 3 ] 2>/dev/null; then
    log_test "PASS" "Health log records endpoint state transitions to healthy"
else
    log_test "FAIL" "Health log records endpoint state transitions to healthy" "Got $LOG_COUNT healthy transitions"
fi

# Test 14: Endpoint becomes unhealthy after backend dies
kill $BACKEND1_PID 2>/dev/null
wait $BACKEND1_PID 2>/dev/null

# Need unhealthy_threshold=3 consecutive failures, interval=2s
EP_STATE=""
for _ in $(seq 1 12); do
    RESP=$(ipc_request '{"cmd":"get_service","args":{"name":"api-gateway"}}')
    EP_STATE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['state'])
" 2>/dev/null)
    if [ "$EP_STATE" = "unhealthy" ]; then
        break
    fi
    sleep 1
done
if [ "$EP_STATE" = "unhealthy" ]; then
    log_test "PASS" "Endpoint transitions to unhealthy after backend dies"
else
    log_test "FAIL" "Endpoint transitions to unhealthy after backend dies" "State is $EP_STATE"
fi

# =====================================================
# TEST GROUP 6: Circuit Breaker
# =====================================================

echo ""
echo "=== Circuit Breaker ==="

# Test 15: Circuit breaker opens after unhealthy transition
RESP=$(echo '{"cmd":"get_circuit_breakers","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
CB_STATE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['circuit_state'])
" 2>/dev/null)
# circuit_breaker_timeout_ms = 5000: the circuit may auto-advance open -> half_open
# before this read lands, which is the correct state machine. Accept either.
if [ "$CB_STATE" = "open" ] || [ "$CB_STATE" = "half_open" ]; then
    log_test "PASS" "Circuit breaker opens after unhealthy transition"
else
    log_test "FAIL" "Circuit breaker opens after unhealthy transition" "State: $CB_STATE"
fi

# Test 16: meshctl circuits shows circuit states
CIRCUITS_OUTPUT=$(./meshctl circuits api-gateway 2>/dev/null)
if echo "$CIRCUITS_OUTPUT" | grep -q "ENDPOINT" && echo "$CIRCUITS_OUTPUT" | grep -q "CIRCUIT" && echo "$CIRCUITS_OUTPUT" | grep -q "PROBE"; then
    log_test "PASS" "meshctl circuits produces table with expected headers"
else
    log_test "FAIL" "meshctl circuits produces table with expected headers" "Output: $CIRCUITS_OUTPUT"
fi

# Test 17: Resolve skips circuit-open endpoint
# Set other endpoints' weights to 0 so only 8081 would be candidate
./meshctl set-weight api-gateway 127.0.0.1:8082 0 2>/dev/null
./meshctl set-weight api-gateway 127.0.0.1:8083 0 2>/dev/null
sleep 1
RESOLVE_OUT=$(./meshctl resolve api-gateway 2>&1)
RESOLVE_EXIT=$?
# Should fail: 8081 is circuit-open, others are weight-0
if [ $RESOLVE_EXIT -ne 0 ] || echo "$RESOLVE_OUT" | grep -qi "error"; then
    log_test "PASS" "Resolve fails when only endpoint has circuit open"
else
    log_test "FAIL" "Resolve fails when only endpoint has circuit open" "Got: $RESOLVE_OUT"
fi
# Restore weights
./meshctl set-weight api-gateway 127.0.0.1:8082 3 2>/dev/null
./meshctl set-weight api-gateway 127.0.0.1:8083 2 2>/dev/null

# Test 18: Circuit transitions to half_open after timeout
# circuit_breaker_timeout_ms = 5000; poll until the transition happens
CB_STATE=""
for _ in $(seq 1 8); do
    RESP=$(ipc_request '{"cmd":"get_circuit_breakers","args":{"name":"api-gateway"}}')
    CB_STATE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['circuit_state'])
" 2>/dev/null)
    if [ "$CB_STATE" = "half_open" ]; then
        break
    fi
    sleep 1
done
if [ "$CB_STATE" = "half_open" ]; then
    log_test "PASS" "Circuit transitions to half_open after timeout"
else
    log_test "FAIL" "Circuit transitions to half_open after timeout" "State: $CB_STATE"
fi

# Test 19: reset-circuit works
RC_OUTPUT=$(./meshctl reset-circuit api-gateway 127.0.0.1:8081 2>/dev/null)
if echo "$RC_OUTPUT" | grep -q "OK"; then
    log_test "PASS" "meshctl reset-circuit returns OK"
else
    log_test "FAIL" "meshctl reset-circuit returns OK" "Output: $RC_OUTPUT"
fi

# Test 20: Circuit is closed after reset
RESP=$(echo '{"cmd":"get_circuit_breakers","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
CB_STATE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['circuit_state'])
" 2>/dev/null)
if [ "$CB_STATE" = "closed" ]; then
    log_test "PASS" "Circuit is closed after manual reset"
else
    log_test "FAIL" "Circuit is closed after manual reset" "State: $CB_STATE"
fi

# Restart backend for further tests
socat TCP-LISTEN:8081,fork,reuseaddr EXEC:'/bin/cat' &
BACKEND1_PID=$!
sleep 6  # Wait for healthy_threshold

# =====================================================
# TEST GROUP 7: CLI Tool (meshctl)
# =====================================================

echo ""
echo "=== CLI Tool (meshctl) ==="

# Test 21: meshctl status command produces tabular output with CIRCUIT column
STATUS_OUTPUT=$(./meshctl status 2>/dev/null)
if echo "$STATUS_OUTPUT" | grep -q "SERVICE" && echo "$STATUS_OUTPUT" | grep -q "ENDPOINT" && echo "$STATUS_OUTPUT" | grep -q "STATE" && echo "$STATUS_OUTPUT" | grep -q "CIRCUIT"; then
    log_test "PASS" "meshctl status produces tabular output with headers including CIRCUIT"
else
    log_test "FAIL" "meshctl status produces tabular output with headers including CIRCUIT" "Output: $STATUS_OUTPUT"
fi

# Test 22: meshctl status shows all services
SVC_LINES=$(echo "$STATUS_OUTPUT" | grep -c "127.0.0.1" 2>/dev/null || echo 0)
if [ "$SVC_LINES" -ge 8 ]; then
    log_test "PASS" "meshctl status lists all 8 endpoints across services"
else
    log_test "FAIL" "meshctl status lists all 8 endpoints across services" "Found $SVC_LINES endpoint lines"
fi

# Test 23: meshctl stats outputs valid JSON with rejected_connections
STATS_OUTPUT=$(./meshctl stats api-gateway 2>/dev/null)
if echo "$STATS_OUTPUT" | python3 -c "
import sys, json
d = json.load(sys.stdin)
required = {
    'address', 'total_connections', 'active_connections', 'bytes_in',
    'bytes_out', 'avg_latency_ms', 'errors', 'rejected_connections'
}
assert 'service' in d and 'endpoints' in d
assert isinstance(d['endpoints'], list) and d['endpoints']
assert all(required.issubset(ep) for ep in d['endpoints'])
" 2>/dev/null; then
    log_test "PASS" "meshctl stats outputs valid JSON with service stats"
else
    log_test "FAIL" "meshctl stats outputs valid JSON with service stats" "Output: $STATS_OUTPUT"
fi

# Test 24: meshctl set-weight works
SW_OUTPUT=$(./meshctl set-weight api-gateway 127.0.0.1:8083 10 2>/dev/null)
if echo "$SW_OUTPUT" | grep -q "OK"; then
    log_test "PASS" "meshctl set-weight returns OK"
else
    log_test "FAIL" "meshctl set-weight returns OK" "Output: $SW_OUTPUT"
fi

# Test 25: Verify weight was changed
RESP=$(echo '{"cmd":"get_service","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
NEW_WEIGHT=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8083':
        print(ep['weight'])
" 2>/dev/null)
if [ "$NEW_WEIGHT" = "10" ]; then
    log_test "PASS" "set-weight actually changed the endpoint weight to 10"
else
    log_test "FAIL" "set-weight actually changed the endpoint weight to 10" "Weight is $NEW_WEIGHT"
fi

# Restore weight
./meshctl set-weight api-gateway 127.0.0.1:8083 2 2>/dev/null

# Test 26: meshctl drain works
DRAIN_OUTPUT=$(./meshctl drain api-gateway 127.0.0.1:8082 2>/dev/null)
if echo "$DRAIN_OUTPUT" | grep -q "OK"; then
    log_test "PASS" "meshctl drain returns OK"
else
    log_test "FAIL" "meshctl drain returns OK" "Output: $DRAIN_OUTPUT"
fi

# Test 27: Drained endpoint state is draining
sleep 1
RESP=$(echo '{"cmd":"get_service","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
DRAIN_STATE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8082':
        print(ep['state'])
" 2>/dev/null)
if [ "$DRAIN_STATE" = "draining" ]; then
    log_test "PASS" "Drained endpoint has state 'draining'"
else
    log_test "FAIL" "Drained endpoint has state 'draining'" "State is $DRAIN_STATE"
fi

# Test 28: meshctl health-log produces JSON array
HL_OUTPUT=$(./meshctl health-log api-gateway --last 5 2>/dev/null)
if echo "$HL_OUTPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); assert isinstance(d, list)" 2>/dev/null; then
    log_test "PASS" "meshctl health-log returns JSON array"
else
    log_test "FAIL" "meshctl health-log returns JSON array" "Output: $HL_OUTPUT"
fi

# Test 29: meshctl resolve returns an endpoint address
RESOLVE_OUTPUT=$(./meshctl resolve cache-layer 2>/dev/null)
if echo "$RESOLVE_OUTPUT" | grep -qE "^127\.0\.0\.1:[0-9]+$"; then
    log_test "PASS" "meshctl resolve returns a valid endpoint address"
else
    log_test "FAIL" "meshctl resolve returns a valid endpoint address" "Output: $RESOLVE_OUTPUT"
fi

# =====================================================
# TEST GROUP 8: Traffic Routing
# =====================================================

echo ""
echo "=== Traffic Routing ==="

# Test 30: Router listens on configured service ports
if nc -z 127.0.0.1 9001 2>/dev/null; then
    log_test "PASS" "Router listens on port 9001 (api-gateway)"
else
    log_test "FAIL" "Router listens on port 9001 (api-gateway)" "Port 9001 not open"
fi

if nc -z 127.0.0.1 9002 2>/dev/null; then
    log_test "PASS" "Router listens on port 9002 (data-store)"
else
    log_test "FAIL" "Router listens on port 9002 (data-store)" "Port 9002 not open"
fi

if nc -z 127.0.0.1 9003 2>/dev/null; then
    log_test "PASS" "Router listens on port 9003 (cache-layer)"
else
    log_test "FAIL" "Router listens on port 9003 (cache-layer)" "Port 9003 not open"
fi

# Test 33: TCP proxy forwards data through the router
PROXY_TEST=$(printf 'HELLO_PROXY_TEST' | nc -q 1 127.0.0.1 9002 2>/dev/null)
PROXY_EXIT=$?
if [ $PROXY_EXIT -eq 0 ] && [ "$PROXY_TEST" = "HELLO_PROXY_TEST" ]; then
    log_test "PASS" "TCP proxy forwards data through data-store router port"
else
    log_test "FAIL" "TCP proxy forwards data through data-store router port" "Exit: $PROXY_EXIT Output: $PROXY_TEST"
fi

# Test 34: Routing stats track total connections
NC_PIDS=""
for i in $(seq 1 4); do
    echo "test$i" | nc -q 1 127.0.0.1 9002 2>/dev/null &
    NC_PIDS="$NC_PIDS $!"
done
for pid in $NC_PIDS; do
    wait $pid 2>/dev/null
done
NC_PIDS=""
sleep 1

RESP=$(echo '{"cmd":"get_stats","args":{"name":"data-store"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
TOTAL_CONNS=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
total = sum(ep.get('total_connections', 0) for ep in d['data'].get('endpoints', []))
print(total)
" 2>/dev/null)
if [ "$TOTAL_CONNS" -ge 4 ] 2>/dev/null; then
    log_test "PASS" "Stats track total connections for data-store"
else
    log_test "FAIL" "Stats track total connections for data-store" "Total connections: $TOTAL_CONNS"
fi

# =====================================================
# TEST GROUP 9: Max Connections Per Endpoint
# =====================================================

echo ""
echo "=== Max Connections Per Endpoint ==="

# data-store has max_connections_per_endpoint = 3
# Set 8092 weight to 0 so only 8091 is eligible
./meshctl set-weight data-store 127.0.0.1:8092 0 2>/dev/null
sleep 1

# Drain any leftover connections from previous test groups before measuring.
# Kill background clients we may still own, then forcibly terminate every leftover
# long-lived helper (drain_endpoint_active) and wait until the SPECIFIC endpoint
# under test (127.0.0.1:8091) reports a stable 0 active connections, so a
# not-yet-reaped connection from an earlier group cannot inflate the count below.
for pid in $MC_PIDS; do
    kill $pid 2>/dev/null
    wait $pid 2>/dev/null
done
MC_PIDS=""
drain_endpoint_active 127.0.0.1:8091

# Open 3 long-lived connections to fill 8091, one at a time, confirming each one
# registers on the endpoint (active_connections rises by 1) before opening the
# next. This makes the 3 connections reliably established before measuring and
# avoids racing on slow connection setup.
MC_PIDS=""
for i in 1 2 3; do
    for attempt in 1 2 3 4; do
        (sleep 60 | nc 127.0.0.1 9002 >/dev/null 2>&1) &
        OPEN_PID=$!
        OK=0
        for _ in $(seq 1 16); do
            CUR=$(_drain_active_count 127.0.0.1:8091); CUR=${CUR:--1}
            if [ "$CUR" -ge "$i" ] 2>/dev/null; then OK=1; break; fi
            sleep 0.5
        done
        if [ "$OK" = "1" ]; then MC_PIDS="$MC_PIDS $OPEN_PID"; break; fi
        kill $OPEN_PID 2>/dev/null; wait $OPEN_PID 2>/dev/null; sleep 0.5
    done
    [ "$OK" = "1" ] || MC_PIDS="$MC_PIDS $OPEN_PID"
done

# Test 35: Active connections reached limit
# Poll until the count settles AND stabilizes at the expected value (slow
# connection setup or a lagging reap should not yield a premature wrong count):
# require two consecutive reads of 3 before accepting. Final assertion unchanged.
ACTIVE=""
STABLE=0
for _ in $(seq 1 20); do
    RESP=$(echo '{"cmd":"get_stats","args":{"name":"data-store"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
    ACTIVE=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data'].get('endpoints', []):
    if ep['address'] == '127.0.0.1:8091':
        print(ep.get('active_connections', 0))
" 2>/dev/null)
    if [ "$ACTIVE" = "3" ]; then
        STABLE=$((STABLE + 1))
        [ "$STABLE" -ge 2 ] && break
    else
        STABLE=0
    fi
    sleep 0.5
done
if [ "$ACTIVE" = "3" ]; then
    log_test "PASS" "3 active connections to endpoint at max_connections limit"
else
    log_test "FAIL" "3 active connections to endpoint at max_connections limit" "Active: $ACTIVE"
fi

# Test 36: 4th connection is rejected when all at capacity
REJECT_TEST=$(echo "test_reject" | nc -w 2 127.0.0.1 9002 2>/dev/null)
REJECT_EXIT=$?
if [ $REJECT_EXIT -ne 0 ] || [ -z "$REJECT_TEST" ]; then
    log_test "PASS" "Connection rejected when all endpoints at max_connections"
else
    log_test "FAIL" "Connection rejected when all endpoints at max_connections" "Connection succeeded unexpectedly"
fi

# Test 37: rejected_connections tracked in stats
RESP=$(echo '{"cmd":"get_stats","args":{"name":"data-store"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
REJECTED=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
total = sum(ep.get('rejected_connections', 0) for ep in d['data'].get('endpoints', []))
print(total)
" 2>/dev/null)
if [ "$REJECTED" -ge 1 ] 2>/dev/null; then
    log_test "PASS" "Stats track rejected_connections"
else
    log_test "FAIL" "Stats track rejected_connections" "Rejected: $REJECTED"
fi

# Cleanup: kill this group's long-lived connections (track + reap so they do not
# leak into the next group), forcibly terminate any stray helpers, and wait for
# the data-store endpoints to report 0 active connections before continuing.
for pid in $MC_PIDS; do
    kill $pid 2>/dev/null
    wait $pid 2>/dev/null
done
MC_PIDS=""
drain_endpoint_active
./meshctl set-weight data-store 127.0.0.1:8092 1 2>/dev/null
sleep 1

# =====================================================
# TEST GROUP 10: Config Reload (SIGHUP)
# =====================================================

echo ""
echo "=== Config Reload ==="

# Backup original config
cp /app/config/services.toml /app/config/services.toml.bak

# Modify config: change api-gateway 8081 weight from 5 to 8
python3 -c "
from pathlib import Path

path = Path('/app/config/services.toml')
lines = path.read_text().splitlines()
in_api_gateway = False
in_target_endpoint = False
updated = False

for i, line in enumerate(lines):
    stripped = line.strip()
    if stripped == '[[service]]':
        in_api_gateway = False
        in_target_endpoint = False
        continue
    if stripped == 'name = \"api-gateway\"':
        in_api_gateway = True
        continue
    if stripped.startswith('name = ') and stripped != 'name = \"api-gateway\"':
        in_api_gateway = False
        in_target_endpoint = False
        continue
    if stripped == '[[service.endpoint]]':
        in_target_endpoint = False
        continue
    if in_api_gateway and stripped == 'address = \"127.0.0.1:8081\"':
        in_target_endpoint = True
        continue
    if in_target_endpoint and stripped.startswith('weight = '):
        indent = line.split('weight = ')[0]
        lines[i] = f'{indent}weight = 8'
        updated = True
        break

if not updated:
    raise SystemExit(1)

path.write_text('\\n'.join(lines) + '\\n')
" 2>/dev/null

# Send SIGHUP to trigger reload
kill -HUP $MESHD_PID 2>/dev/null
sleep 2

# Test 38: SIGHUP reload updated endpoint weight
RESP=$(echo '{"cmd":"get_service","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
NEW_W=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['weight'])
" 2>/dev/null)
if [ "$NEW_W" = "8" ]; then
    log_test "PASS" "SIGHUP reload updated endpoint weight"
else
    log_test "FAIL" "SIGHUP reload updated endpoint weight" "Weight: $NEW_W"
fi

# Restore config and test meshctl reload
cp /app/config/services.toml.bak /app/config/services.toml

# Test 39: meshctl reload works
RELOAD_OUT=$(./meshctl reload 2>/dev/null)
if echo "$RELOAD_OUT" | grep -q "OK"; then
    log_test "PASS" "meshctl reload returns OK"
else
    log_test "FAIL" "meshctl reload returns OK" "Output: $RELOAD_OUT"
fi

# Test 40: Reload via CLI restored original weight
sleep 1
RESP=$(echo '{"cmd":"get_service","args":{"name":"api-gateway"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
RESTORED_W=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8081':
        print(ep['weight'])
" 2>/dev/null)
if [ "$RESTORED_W" = "5" ]; then
    log_test "PASS" "Config reload via meshctl restored original weight"
else
    log_test "FAIL" "Config reload via meshctl restored original weight" "Weight: $RESTORED_W"
fi

# Clean up backup
rm -f /app/config/services.toml.bak

# =====================================================
# TEST GROUP 11: Connection rejected when no healthy endpoints
# =====================================================

echo ""
echo "=== No Healthy Endpoints Rejection ==="

# Test 41: Connection to service with no healthy endpoints is rejected
./meshctl drain cache-layer 127.0.0.1:8071 2>/dev/null
./meshctl drain cache-layer 127.0.0.1:8072 2>/dev/null
./meshctl drain cache-layer 127.0.0.1:8073 2>/dev/null
sleep 1

REJECT_TEST=$(echo "test" | nc -w 2 127.0.0.1 9003 2>/dev/null)
REJECT_EXIT=$?
if [ $REJECT_EXIT -ne 0 ] || [ -z "$REJECT_TEST" ]; then
    log_test "PASS" "Connection rejected when no healthy endpoints available"
else
    log_test "FAIL" "Connection rejected when no healthy endpoints available" "Connection succeeded unexpectedly"
fi

# =====================================================
# TEST GROUP 12: Weight = 0 behavior
# =====================================================

echo ""
echo "=== Weight Zero Behavior ==="

# Test 42: Setting weight to 0 effectively disables endpoint without marking unhealthy
./meshctl set-weight data-store 127.0.0.1:8091 0 2>/dev/null
sleep 1

RESP=$(echo '{"cmd":"get_service","args":{"name":"data-store"}}' | socat - UNIX-CONNECT:/tmp/meshd.sock 2>/dev/null)
EP_INFO=$(echo "$RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
for ep in d['data']['endpoints']:
    if ep['address'] == '127.0.0.1:8091':
        print(ep['state'], ep['weight'])
" 2>/dev/null)
if echo "$EP_INFO" | grep -q "healthy 0"; then
    log_test "PASS" "Weight 0 keeps endpoint healthy but with weight 0"
else
    log_test "FAIL" "Weight 0 keeps endpoint healthy but with weight 0" "Got: $EP_INFO"
fi

# Test 43: resolve should not return weight-0 endpoint
RESOLVE_DS=$(./meshctl resolve data-store 2>/dev/null)
if [ "$RESOLVE_DS" = "127.0.0.1:8092" ]; then
    log_test "PASS" "Resolve skips weight-0 endpoint and returns the other one"
else
    log_test "FAIL" "Resolve skips weight-0 endpoint and returns the other one" "Got: $RESOLVE_DS"
fi

# Restore weight
./meshctl set-weight data-store 127.0.0.1:8091 1 2>/dev/null

# =====================================================
# TEST GROUP 13: Graceful Shutdown
# =====================================================

echo ""
echo "=== Graceful Shutdown ==="

# Test 44: SIGTERM triggers graceful shutdown
kill -TERM $MESHD_PID 2>/dev/null
sleep 15

if ! kill -0 $MESHD_PID 2>/dev/null; then
    log_test "PASS" "meshd exits after receiving SIGTERM"
else
    log_test "FAIL" "meshd exits after receiving SIGTERM" "Process still running"
    kill -9 $MESHD_PID 2>/dev/null
fi

# Test 45: Unix socket is cleaned up after shutdown
if [ ! -S /tmp/meshd.sock ]; then
    log_test "PASS" "Unix socket cleaned up after shutdown"
else
    log_test "FAIL" "Unix socket cleaned up after shutdown" "Socket still exists"
fi

# =====================================================
# Summary
# =====================================================

echo ""
echo "=============================="
echo "=============================="


# --- Canonical machine-readable per-case summaries (no status= tokens here) ---
echo "CASE_SUMMARY total_cases=$TOTAL success_count=$PASS fail_count=$FAIL"
for k in $(printf '%s
' "${!ORIGIN_TOTAL[@]}" | sort); do
    t=${ORIGIN_TOTAL[$k]}; s=${ORIGIN_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_ORIGIN origin_step=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s
' "${!REQ_TOTAL[@]}" | sort); do
    t=${REQ_TOTAL[$k]}; s=${REQ_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_REQUIREMENT requirement_ref=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s
' "${!TYPE_TOTAL[@]}" | sort); do
    t=${TYPE_TOTAL[$k]}; s=${TYPE_SUCCESS[$k]:-0}
    echo "CASE_SUMMARY_BY_TYPE case_type=$k total_cases=$t success_count=$s fail_count=$((t - s))"
done
for k in $(printf '%s
' "${!FAILCAT[@]}" | sort); do
    echo "CASE_FAILURE_CATEGORY category=$k fail_count=${FAILCAT[$k]}"
done

# Write reward
mkdir -p /logs/verifier
if [ $FAIL -eq 0 ]; then
    echo "1" > /logs/verifier/reward.txt
    echo "ALL TESTS PASSED"
else
    echo "0" > /logs/verifier/reward.txt
    echo "SOME TESTS FAILED"
fi
