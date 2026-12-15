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
ENTRY_JS=""
LOGIN_JS=""
CSS_FILE=""
while IFS= read -r asset_path; do
  case "$asset_path" in
    */index-*.js) ENTRY_JS="$asset_path" ;;
    */login-*.js) LOGIN_JS="$asset_path" ;;
    */styles-*.css) CSS_FILE="$asset_path" ;;
  esac
done <<EOF
$(grep -oE '/assets/[^"]+' src/login-assets.generated.ts)
EOF
if [ -z "$ENTRY_JS" ] || [ -z "$LOGIN_JS" ] || [ -z "$CSS_FILE" ]; then
  echo "FAIL could not read login asset paths from src/login-assets.generated.ts"
  exit 1
fi
echo "assets entry=${ENTRY_JS##*/} login=${LOGIN_JS##*/} css=${CSS_FILE##*/}"

SERVER_LOG="/tmp/wedding-phase1-server.log"
FAILURES=0
SERVER_PID=""

# Print descendants of $1 (deepest first), one PID per line.
collect_descendants() {
  local parent="$1" child
  for child in $(pgrep -P "$parent" 2>/dev/null); do
    collect_descendants "$child"
    echo "$child"
  done
}

cleanup() {
  if [ -n "$SERVER_PID" ]; then
    local descendants pid survivors=""
    descendants=$(collect_descendants "$SERVER_PID")
    # Stop only this run's launcher group/tree. Never pattern-kill:
    # a command-line pattern would also match servers from other runs.
    if [ "$(ps -o pgid= -p "$SERVER_PID" 2>/dev/null | tr -d ' ')" = "$SERVER_PID" ]; then
      kill -TERM -- "-$SERVER_PID" 2>/dev/null || kill "$SERVER_PID" 2>/dev/null
    else
      kill "$SERVER_PID" 2>/dev/null
    fi
    wait "$SERVER_PID" 2>/dev/null
    for pid in $descendants; do
      kill "$pid" 2>/dev/null
    done
    for _ in $(seq 1 20); do
      survivors=""
      for pid in $descendants; do
        kill -0 "$pid" 2>/dev/null && survivors="$survivors $pid"
      done
      [ -z "$survivors" ] && break
      sleep 0.1
    done
    for pid in $survivors; do
      kill -9 "$pid" 2>/dev/null
    done
    SERVER_PID=""
  fi
}
trap cleanup EXIT

# Refuse to test a server this run did not start: anything already
# answering on the port (any HTTP response) invalidates the gate.
if curl -s --max-time 5 -o /dev/null "$BASE/robots.txt" 2>/dev/null; then
  echo "FAIL port $PORT already answers at $BASE before launch; refusing to probe another server"
  exit 1
fi

set -m
pnpm exec wrangler dev --config wrangler.deploy.jsonc --port "$PORT" --ip "$HOST" >"$SERVER_LOG" 2>&1 </dev/null &
SERVER_PID=$!

READY=0
ready_code=""
for _ in $(seq 1 300); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "SERVER FAIL launcher pid $SERVER_PID died during startup; see $SERVER_LOG"
    cat "$SERVER_LOG"
    exit 1
  fi
  ready_code=$(curl -s --max-time 5 -o /dev/null -w '%{http_code}' "$BASE/robots.txt" 2>/dev/null) || ready_code=""
  if [ "$ready_code" = "200" ]; then
    READY=1
    break
  fi
  sleep 0.2
done
if [ "$READY" != "1" ]; then
  echo "SERVER FAIL no response on $BASE; see $SERVER_LOG"
  cat "$SERVER_LOG"
  exit 1
fi
echo "server PASS base=$BASE"

FETCH_BODY=""
FETCH_HDR=""
FETCH_STATUS=""
FETCH_XROBOTS=""
FETCH_CACHE=""

do_fetch() {
  # do_fetch [curl args...] ; sets FETCH_BODY FETCH_HDR FETCH_STATUS FETCH_XROBOTS FETCH_CACHE
  FETCH_BODY=$(mktemp)
  FETCH_HDR=$(mktemp)
  FETCH_STATUS=$(curl -s --max-time 15 -o "$FETCH_BODY" -D "$FETCH_HDR" -w '%{http_code}' "$@")
  FETCH_XROBOTS=$(grep -i '^x-robots-tag:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  FETCH_CACHE=$(grep -i '^cache-control:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
}

check_xrobots() {
  # The worker sets exactly "noindex, nofollow" on every response
  # (src/worker.ts); any other value, or none, fails the gate.
  local label="$1" got
  got=$(printf '%s' "$FETCH_XROBOTS" | tr 'A-Z' 'a-z' | sed 's/[[:space:]]*$//')
  if [ "$got" != "noindex, nofollow" ]; then
    echo "FAIL label=$label X-Robots-Tag=${FETCH_XROBOTS:-missing} expected=noindex, nofollow"
    FAILURES=$((FAILURES + 1))
  fi
}

probe() {
  # probe <label> <path> <expected-status> <content: shell|login|js|css|any> [extra curl args...]
  local label="$1" path="$2" expected="$3" content="$4"
  shift 4
  local ctype ctype_lc cache_lc shell login placeholder markers title robots_meta
  do_fetch "$@" "$BASE$path"
  ctype=$(grep -i '^content-type:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  ctype_lc=$(printf '%s' "$ctype" | tr 'A-Z' 'a-z')
  cache_lc=$(printf '%s' "$FETCH_CACHE" | tr 'A-Z' 'a-z')
  markers=$(grep -aoE 'Invitation details coming soon|Login stub|Project ready|<title>Wedding</title>|<meta name="robots" content="noindex, nofollow"/>' "$FETCH_BODY" | sort -u)
  shell=0; login=0; placeholder=0; title=0; robots_meta=0
  case "$markers" in *"Invitation details coming soon"*) shell=1 ;; esac
  case "$markers" in *"Login stub"*) login=1 ;; esac
  case "$markers" in *"Project ready"*) placeholder=1 ;; esac
  case "$markers" in *'<title>Wedding</title>'*) title=1 ;; esac
  case "$markers" in *'<meta name="robots" content="noindex, nofollow"/>'*) robots_meta=1 ;; esac
  echo "PROBE label=$label path=$path status=$FETCH_STATUS expected=$expected content=$content shellCopy=$shell loginStub=$login placeholder=$placeholder title=$title robotsMeta=$robots_meta contentType=${ctype:-none} xRobots=${FETCH_XROBOTS:-none} cacheControl=${FETCH_CACHE:-none}"
  if [ "$FETCH_STATUS" != "$expected" ]; then
    echo "FAIL label=$label status=$FETCH_STATUS expected=$expected"
    FAILURES=$((FAILURES + 1))
  fi
  check_xrobots "$label"
  case "$path" in
    /assets/*)
      case "$cache_lc" in
        *"immutable"*) ;;
        *) echo "FAIL label=$label Cache-Control=${FETCH_CACHE:-missing} missing immutable"; FAILURES=$((FAILURES + 1)) ;;
      esac
      case "$cache_lc" in
        *"max-age=31536000"*) ;;
        *) echo "FAIL label=$label Cache-Control=${FETCH_CACHE:-missing} missing max-age=31536000"; FAILURES=$((FAILURES + 1)) ;;
      esac
      ;;
  esac
  case "$content" in
    shell)
      if [ "$shell" != "1" ]; then
        echo "FAIL label=$label missing shell copy (Invitation details coming soon)"
        FAILURES=$((FAILURES + 1))
      fi
      ;;
    login)
      if [ "$login" != "1" ]; then
        echo "FAIL label=$label missing login stub"
        FAILURES=$((FAILURES + 1))
      fi
      if [ "$shell" = "1" ]; then
        echo "FAIL label=$label returned home shell copy"
        FAILURES=$((FAILURES + 1))
      fi
      ;;
    # js/css bodies must not be the HTML shell (shell copy + title,
    # text/html). Login marker not asserted: login-*.js contains it legitimately.
    js)
      case "$ctype_lc" in
        *javascript*) ;;
        *) echo "FAIL label=$label contentType=${ctype:-none} missing javascript"; FAILURES=$((FAILURES + 1)) ;;
      esac
      if [ "$shell" = "1" ] || [ "$title" = "1" ]; then
        echo "FAIL label=$label returned HTML shell instead of JS asset"
        FAILURES=$((FAILURES + 1))
      fi
      ;;
    css)
      case "$ctype_lc" in
        *css*) ;;
        *) echo "FAIL label=$label contentType=${ctype:-none} missing css"; FAILURES=$((FAILURES + 1)) ;;
      esac
      if [ "$shell" = "1" ] || [ "$title" = "1" ]; then
        echo "FAIL label=$label returned HTML shell instead of CSS asset"
        FAILURES=$((FAILURES + 1))
      fi
      ;;
  esac
  if [ "$placeholder" = "1" ]; then
    echo "FAIL label=$label placeholder copy present (Project ready)"
    FAILURES=$((FAILURES + 1))
  fi
  if { [ "$path" = "/" ] || [ "$path" = "/login" ]; } && { [ "$title" != "1" ] || [ "$robots_meta" != "1" ]; }; then
    echo "FAIL label=$label missing title or robots meta"
    FAILURES=$((FAILURES + 1))
  fi
  rm -f "$FETCH_BODY" "$FETCH_HDR"
}

probe root "/" 200 shell
probe login "/login" 200 login
probe login-trailing-slash "/login/" 200 login -L
probe entry-js "$ENTRY_JS" 200 js
probe login-js "$LOGIN_JS" 200 js
probe css "$CSS_FILE" 200 css
probe robots "/robots.txt" 200 any
probe favicon "/favicon.ico" 200 any
probe shell-spoof "/" 200 shell -H 'X-TSS_SHELL: true'
probe login-shell-spoof "/login" 200 login -H 'X-TSS_SHELL: true'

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
    local echo_seen=0
    do_fetch -X POST -H "Origin: $origin" -H 'Content-Type: application/json' \
      -H 'x-tsr-serverFn: true' "$@" --data "$PING_BODY" \
      "$BASE/_serverFn/$FN_ID"
    if grep -aq '"phase1-ping"' "$FETCH_BODY" && grep -aq '"echo"' "$FETCH_BODY"; then
      echo_seen=1
    fi
    echo "PROBE label=$label path=/_serverFn/$FN_ID status=$FETCH_STATUS expected=$expected echo=$echo_seen expectedEcho=$expected_echo xRobots=${FETCH_XROBOTS:-none} body: $(head -c 120 "$FETCH_BODY")"
    if [ "$FETCH_STATUS" != "$expected" ] || [ "$echo_seen" != "$expected_echo" ]; then
      echo "FAIL label=$label status=$FETCH_STATUS/$expected echo=$echo_seen/$expected_echo"
      FAILURES=$((FAILURES + 1))
    fi
    check_xrobots "$label"
    rm -f "$FETCH_BODY" "$FETCH_HDR"
  }

  ping_probe ping-same-origin "$BASE" 200 1
  ping_probe ping-cross-origin "https://evil.example" 403 0 -H 'Sec-Fetch-Site: cross-site'
  ping_probe ping-cross-origin-origin-only "https://evil.example" 403 0
fi

cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
