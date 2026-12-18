#!/usr/bin/env bash
# Phase 3 local gate. Usage: bash scripts/phase3-check.sh [port]
# Serves the built bundle through `wrangler dev` (wrangler.deploy.jsonc)
# and probes the unauthenticated request matrix. Assumes `pnpm build`
# has just run. Never deploys.
set -u

PORT="${1:-8798}"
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

ROUTES_JS=""
WOFF2=""
for asset_file in "$ASSETS_DIR"/*; do
  case "$asset_file" in
    */routes-*.js) ROUTES_JS="/assets/${asset_file##*/}" ;;
    *.woff2) [ -z "$WOFF2" ] && WOFF2="/assets/${asset_file##*/}" ;;
  esac
done
if [ -z "$ROUTES_JS" ] || [ -z "$WOFF2" ]; then
  echo "FAIL could not find routes-*.js or *.woff2 under $ASSETS_DIR"
  exit 1
fi
echo "assets entry=${ENTRY_JS##*/} login=${LOGIN_JS##*/} css=${CSS_FILE##*/} routes=${ROUTES_JS##*/} woff2=${WOFF2##*/}"

SERVER_LOG="/tmp/wedding-phase3-server.log"
FAILURES=0
SERVER_PID=""

source "$ROOT/scripts/lib/check-server.sh"
start_check_server "$SERVER_LOG"

FETCH_BODY=""
FETCH_HDR=""
FETCH_STATUS=""
FETCH_XROBOTS=""
FETCH_CACHE=""
FETCH_LOCATION=""

do_fetch() {
  FETCH_BODY=$(mktemp)
  FETCH_HDR=$(mktemp)
  FETCH_STATUS=$(curl -s --max-time 15 -o "$FETCH_BODY" -D "$FETCH_HDR" -w '%{http_code}' "$@")
  FETCH_XROBOTS=$(grep -i '^x-robots-tag:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  FETCH_CACHE=$(grep -i '^cache-control:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  FETCH_LOCATION=$(grep -i '^location:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
}

check_xrobots() {
  local label="$1" got
  got=$(printf '%s' "$FETCH_XROBOTS" | tr 'A-Z' 'a-z' | sed 's/[[:space:]]*$//')
  if [ "$got" != "noindex, nofollow" ]; then
    echo "FAIL label=$label X-Robots-Tag=${FETCH_XROBOTS:-missing} expected=noindex, nofollow"
    FAILURES=$((FAILURES + 1))
  fi
}

has_invitation_copy() {
  grep -aqE "We're getting married|Invitation details coming soon|אנחנו מתחתנים" "$FETCH_BODY"
}

has_login_copy() {
  grep -aqE 'Login stub|Welcome|כניסה זמנית|ברוכים הבאים' "$FETCH_BODY"
}

has_routes_request() {
  grep -aqE '/assets/routes-[^"]+\.js' "$FETCH_BODY"
}

echo "=== unauthenticated matrix ==="

do_fetch "$BASE/"
echo "PROBE label=root-redirect path=/ status=$FETCH_STATUS expected=302 location=${FETCH_LOCATION:-none} xRobots=${FETCH_XROBOTS:-none}"
if [ "$FETCH_STATUS" != "302" ]; then
  echo "FAIL label=root-redirect status=$FETCH_STATUS expected=302"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_LOCATION" != "/login" ]; then
  echo "FAIL label=root-redirect Location=${FETCH_LOCATION:-missing} expected=/login"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "root-redirect"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -L "$BASE/"
echo "PROBE label=root-followed path=/ status=$FETCH_STATUS loginCopy=$(has_login_copy && echo 1 || echo 0) invitationCopy=$(has_invitation_copy && echo 1 || echo 0) routesRef=$(has_routes_request && echo 1 || echo 0)"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=root-followed status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if ! has_login_copy; then
  echo "FAIL label=root-followed missing login copy"
  FAILURES=$((FAILURES + 1))
fi
if has_invitation_copy; then
  echo "FAIL label=root-followed leaked invitation copy"
  FAILURES=$((FAILURES + 1))
fi
if has_routes_request; then
  echo "FAIL label=root-followed HTML referenced routes-*.js"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "root-followed"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch "$BASE/login"
echo "PROBE label=login path=/login status=$FETCH_STATUS loginCopy=$(has_login_copy && echo 1 || echo 0) invitationCopy=$(has_invitation_copy && echo 1 || echo 0)"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=login status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if ! has_login_copy; then
  echo "FAIL label=login missing login copy"
  FAILURES=$((FAILURES + 1))
fi
if has_invitation_copy; then
  echo "FAIL label=login leaked invitation copy"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "login"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -L "$BASE/login/"
if [ "$FETCH_STATUS" != "200" ] || ! has_login_copy; then
  echo "FAIL label=login-trailing-slash status=$FETCH_STATUS"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "login-trailing-slash"
rm -f "$FETCH_BODY" "$FETCH_HDR"

probe_public_asset() {
  local label="$1" path="$2" expected_ctype="$3"
  local ctype ctype_lc cache_lc
  do_fetch "$BASE$path"
  ctype=$(grep -i '^content-type:' "$FETCH_HDR" | head -1 | tr -d '\r' | cut -d' ' -f2-)
  ctype_lc=$(printf '%s' "$ctype" | tr 'A-Z' 'a-z')
  cache_lc=$(printf '%s' "$FETCH_CACHE" | tr 'A-Z' 'a-z')
  echo "PROBE label=$label path=$path status=$FETCH_STATUS expected=200 contentType=${ctype:-none} cacheControl=${FETCH_CACHE:-none}"
  if [ "$FETCH_STATUS" != "200" ]; then
    echo "FAIL label=$label status=$FETCH_STATUS expected=200"
    FAILURES=$((FAILURES + 1))
  fi
  case "$ctype_lc" in
    *"$expected_ctype"*) ;;
    *) echo "FAIL label=$label contentType=${ctype:-none} missing $expected_ctype"; FAILURES=$((FAILURES + 1)) ;;
  esac
  case "$cache_lc" in
    *"immutable"* | *"max-age=31536000"*) ;;
    *) echo "FAIL label=$label Cache-Control=${FETCH_CACHE:-missing} expected immutable max-age=31536000"; FAILURES=$((FAILURES + 1)) ;;
  esac
  check_xrobots "$label"
  rm -f "$FETCH_BODY" "$FETCH_HDR"
}

probe_public_asset "entry-js" "$ENTRY_JS" "javascript"
probe_public_asset "login-js" "$LOGIN_JS" "javascript"
probe_public_asset "css" "$CSS_FILE" "css"
probe_public_asset "woff2" "$WOFF2" "font"

do_fetch "$BASE$ROUTES_JS"
echo "PROBE label=routes-js path=$ROUTES_JS status=$FETCH_STATUS expected=401"
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=routes-js status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "routes-js"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch "$BASE/photos/story.svg"
echo "PROBE label=photo path=/photos/story.svg status=$FETCH_STATUS expected=401"
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=photo status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "photo"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch "$BASE/robots.txt"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=robots status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "robots"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch "$BASE/favicon.ico"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=favicon status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "favicon"
rm -f "$FETCH_BODY" "$FETCH_HDR"

cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
