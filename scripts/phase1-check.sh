#!/usr/bin/env bash
# Phase 1 local gate. Usage: bash scripts/phase1-check.sh [port]
# Serves the built bundle through `wrangler dev` (the same generated
# Worker + assets shape as wrangler.deploy.jsonc) and probes the
# unauthenticated request matrix. Exits nonzero on any failed probe.
# Assumes `pnpm build` has just run. Never deploys.
set -u

PORT="${1:-8797}"
HOST="127.0.0.1"
BASE="http://${HOST}:${PORT}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

ASSETS_DIR=".cloudflare/output/v1/workers/default/assets/assets"
ENTRY_JS=$(basename "$(ls "$ASSETS_DIR"/index-*.js | head -1)")
LOGIN_JS=$(basename "$(ls "$ASSETS_DIR"/login-*.js | head -1)")
CSS_FILE=$(basename "$(ls "$ASSETS_DIR"/styles-*.css | head -1)")
echo "assets entry=$ENTRY_JS login=$LOGIN_JS css=$CSS_FILE"

SERVER_LOG="/tmp/wedding-phase1-server.log"
FAILURES=0

cleanup() {
  if [ -n "${SERVER_PID:-}" ]; then
    kill "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
    SERVER_PID=""
  fi
  pkill -f "wrangler dev.*--port $PORT" 2>/dev/null
}
trap cleanup EXIT

pnpm exec wrangler dev --config wrangler.deploy.jsonc --port "$PORT" --ip "$HOST" >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!

READY=0
for _ in $(seq 1 60); do
  if curl -s -o /dev/null "$BASE/robots.txt" 2>/dev/null; then
    READY=1
    break
  fi
  sleep 1
done
if [ "$READY" != "1" ]; then
  echo "SERVER FAIL no response on $BASE; see $SERVER_LOG"
  cat "$SERVER_LOG"
  exit 1
fi
echo "server PASS base=$BASE"

probe() {
  # probe <label> <path> <expected-status> [extra curl args...]
  local label="$1" path="$2" expected="$3"
  shift 3
  local body hdr status ctype xrobots shell login placeholder
  body=$(mktemp)
  hdr=$(mktemp)
  status=$(curl -s -o "$body" -D "$hdr" -w '%{http_code}' "$@" "$BASE$path")
  ctype=$(grep -i '^content-type:' "$hdr" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  xrobots=$(grep -i '^x-robots-tag:' "$hdr" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  shell=0; login=0; placeholder=0
  grep -aq 'Invitation details coming soon' "$body" && shell=1
  grep -aq 'Login stub' "$body" && login=1
  grep -aq 'Project ready' "$body" && placeholder=1
  echo "PROBE label=$label path=$path status=$status expected=$expected shellCopy=$shell loginStub=$login placeholder=$placeholder contentType=${ctype:-none} xRobots=${xrobots:-none}"
  if [ "$status" != "$expected" ]; then
    echo "FAIL label=$label status=$status expected=$expected"
    FAILURES=$((FAILURES + 1))
  fi
  if [ -z "$xrobots" ]; then
    echo "FAIL label=$label missing X-Robots-Tag"
    FAILURES=$((FAILURES + 1))
  fi
  rm -f "$body" "$hdr"
}

probe root "/" 200
probe login "/login" 200
probe entry-js "/assets/$ENTRY_JS" 200
probe login-js "/assets/$LOGIN_JS" 200
probe css "/assets/$CSS_FILE" 200
probe robots "/robots.txt" 200
probe favicon "/favicon.ico" 200
probe shell-spoof "/" 200 -H 'X-TSS_SHELL: true'

FN_ID=$(grep -rhoE '`[0-9a-f]{64}`' "$ASSETS_DIR"/*.js | sort -u | head -1 | tr -d '`')
if [ -z "$FN_ID" ]; then
  echo "FAIL could not extract serverFn id from built assets"
  FAILURES=$((FAILURES + 1))
else
  echo "serverFn id=$FN_ID"
  PING_BODY='{"t":{"t":10,"i":0,"p":{"k":["data"],"v":[{"t":10,"i":1,"p":{"k":["message"],"v":[{"t":1,"s":"phase1-ping"}]},"o":0}]},"o":0},"f":127,"m":[]}'

  ping_probe() {
    # ping_probe <label> <origin> <expected-status> <expected-echo: 0|1> [extra curl args...]
    local label="$1" origin="$2" expected="$3" expected_echo="$4"
    shift 4
    local body hdr status echo_seen xrobots
    body=$(mktemp)
    hdr=$(mktemp)
    status=$(curl -s -o "$body" -D "$hdr" -w '%{http_code}' -X POST \
      -H "Origin: $origin" -H 'Content-Type: application/json' \
      -H 'x-tsr-serverFn: true' "$@" --data "$PING_BODY" \
      "$BASE/_serverFn/$FN_ID")
    echo_seen=0
    if grep -aq '"phase1-ping"' "$body" && grep -aq '"echo"' "$body"; then
      echo_seen=1
    fi
    xrobots=$(grep -i '^x-robots-tag:' "$hdr" | head -1 | tr -d '\r' | cut -d' ' -f2-)
    echo "PROBE label=$label path=/_serverFn/$FN_ID status=$status expected=$expected echo=$echo_seen expectedEcho=$expected_echo xRobots=${xrobots:-none} body: $(head -c 120 "$body")"
    if [ "$status" != "$expected" ] || [ "$echo_seen" != "$expected_echo" ]; then
      echo "FAIL label=$label status=$status/$expected echo=$echo_seen/$expected_echo"
      FAILURES=$((FAILURES + 1))
    fi
    rm -f "$body" "$hdr"
  }

  ping_probe ping-same-origin "$BASE" 200 1
  ping_probe ping-cross-origin "https://evil.example" 403 0 -H 'Sec-Fetch-Site: cross-site'
  ping_probe ping-cross-origin-origin-only "https://evil.example" 403 0
fi

for META_PATH in "/" "/login"; do
  META_BODY=$(mktemp)
  curl -s -o "$META_BODY" "$BASE$META_PATH"
  META_OK=1
  grep -aq '<title>Wedding</title>' "$META_BODY" || META_OK=0
  grep -aq '<meta name="robots" content="noindex, nofollow"/>' "$META_BODY" || META_OK=0
  echo "PROBE label=meta path=$META_PATH title+robotsMeta=$META_OK"
  if [ "$META_OK" != "1" ]; then
    echo "FAIL label=meta path=$META_PATH missing title or robots meta"
    FAILURES=$((FAILURES + 1))
  fi
  rm -f "$META_BODY"
done

cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
