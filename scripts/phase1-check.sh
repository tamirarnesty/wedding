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

source "$ROOT/scripts/lib/check-server.sh"
source "$ROOT/scripts/lib/session.sh"
start_check_server "$SERVER_LOG"
mint_session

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
  markers=$(grep -aoE 'Invitation details coming soon|Welcome|Login stub|Project ready|<title>Wedding</title>|<meta name="robots" content="noindex, nofollow"/>' "$FETCH_BODY" | sort -u)
  shell=0; login=0; placeholder=0; title=0; robots_meta=0
  case "$markers" in *"Invitation details coming soon"*) shell=1 ;; esac
  case "$markers" in *"Welcome"*|*"Login stub"*) login=1 ;; esac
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

probe root "/" 200 shell -H "Cookie: $SESSION_COOKIE"
probe login "/login" 200 login
probe login-trailing-slash "/login/" 200 login -L
probe entry-js "$ENTRY_JS" 200 js
probe login-js "$LOGIN_JS" 200 js
probe css "$CSS_FILE" 200 css
probe robots "/robots.txt" 200 any
probe favicon "/favicon.ico" 200 any
probe shell-spoof "/" 200 shell -H "Cookie: $SESSION_COOKIE" -H 'X-TSS_SHELL: true'
probe login-shell-spoof "/login" 200 login -H 'X-TSS_SHELL: true'


cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
