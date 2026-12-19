#!/usr/bin/env bash
# Phase 3 local gate. Usage: bash scripts/phase3-check.sh [port]
# Serves the built bundle through `wrangler dev` (wrangler.deploy.jsonc)
# and probes the unauthenticated then authenticated request matrix.
# Assumes `pnpm build` has just run. Never deploys.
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
for asset_file in "$ASSETS_DIR"/*; do
  case "$asset_file" in
    */routes-*.js) ROUTES_JS="/assets/${asset_file##*/}" ;;
  esac
done
if [ -z "$ROUTES_JS" ]; then
  echo "FAIL could not find routes-*.js under $ASSETS_DIR"
  exit 1
fi
echo "assets entry=${ENTRY_JS##*/} login=${LOGIN_JS##*/} css=${CSS_FILE##*/} routes=${ROUTES_JS##*/}"

SERVER_LOG="/tmp/wedding-phase3-server.log"
FAILURES=0
SERVER_PID=""

source "$ROOT/scripts/lib/check-server.sh"
source "$ROOT/scripts/lib/session.sh"

echo "=== helper contracts ==="
HYPHEN_BODY=$(login_json "-invitation" "XXXX.DUMMY.TOKEN.XXXX")
echo "PROBE label=login-json-hyphen body=$HYPHEN_BODY"
if [ "$HYPHEN_BODY" != '{"password":"-invitation","token":"XXXX.DUMMY.TOKEN.XXXX"}' ]; then
  echo "FAIL label=login-json-hyphen"
  FAILURES=$((FAILURES + 1))
fi
QUOTED_COMMENT=$(unquote_dotenv_value '"secret" # note')
echo "PROBE label=unquote-quoted-comment got=$QUOTED_COMMENT"
if [ "$QUOTED_COMMENT" != "secret" ]; then
  echo "FAIL label=unquote-quoted-comment expected=secret"
  FAILURES=$((FAILURES + 1))
fi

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
  grep -aqE 'Welcome|ברוכים הבאים' "$FETCH_BODY"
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

do_fetch "$BASE$LOGIN_JS"
echo "PROBE label=login-js path=$LOGIN_JS status=$FETCH_STATUS cache=${FETCH_CACHE:-none}"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=login-js status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_CACHE" != "public, max-age=31536000, immutable" ]; then
  echo "FAIL label=login-js Cache-Control=${FETCH_CACHE:-missing} expected=public, max-age=31536000, immutable"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "login-js"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch "$BASE$ROUTES_JS"
echo "PROBE label=routes-js path=$ROUTES_JS status=$FETCH_STATUS expected=401 cache=${FETCH_CACHE:-none}"
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=routes-js status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_CACHE" != "no-store" ]; then
  echo "FAIL label=routes-js Cache-Control=${FETCH_CACHE:-missing} expected=no-store"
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

echo "=== authenticated matrix ==="
load_site_password
mint_session

do_fetch -H "Cookie: $SESSION_COOKIE" "$BASE/"
echo "PROBE label=authed-root status=$FETCH_STATUS invitationCopy=$(has_invitation_copy && echo 1 || echo 0)"
if [ "$FETCH_STATUS" != "200" ] || ! has_invitation_copy; then
  echo "FAIL label=authed-root status=$FETCH_STATUS missing invitation copy"
  FAILURES=$((FAILURES + 1))
fi
check_xrobots "authed-root"
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -H "Cookie: $SESSION_COOKIE" "$BASE$ROUTES_JS"
echo "PROBE label=authed-routes-js status=$FETCH_STATUS cache=${FETCH_CACHE:-none}"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=authed-routes-js status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_CACHE" != "no-store" ]; then
  echo "FAIL label=authed-routes-js Cache-Control=${FETCH_CACHE:-missing} expected=no-store"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -H "Cookie: $SESSION_COOKIE" "$BASE/photos/story.svg"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=authed-photo status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -H "Cookie: __Host-session=tampered" "$BASE/"
if [ "$FETCH_STATUS" != "302" ] || [ "$FETCH_LOCATION" != "/login" ]; then
  echo "FAIL label=tampered-cookie status=$FETCH_STATUS location=${FETCH_LOCATION:-none}"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.1" \
  --data "$(login_json "$SITE_PASSWORD" "XXXX.DUMMY.TOKEN.XXXX" nul)" \
  "$BASE/login"
echo "PROBE label=trailing-nul status=$FETCH_STATUS"
if grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=trailing-nul set a session cookie"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=trailing-nul status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.1" \
  --data "$(login_json "$SITE_PASSWORD" "")" \
  "$BASE/login"
echo "PROBE label=empty-turnstile status=$FETCH_STATUS"
if grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=empty-turnstile set a session cookie"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=empty-turnstile status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.1" \
  --data "$(login_json "" "XXXX.DUMMY.TOKEN.XXXX")" \
  "$BASE/login"
echo "PROBE label=empty-password status=$FETCH_STATUS"
if grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=empty-password set a session cookie"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=empty-password status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

WRONG=0
while [ "$WRONG" -lt 5 ]; do
  do_fetch -X POST \
    -H "Origin: $BASE" \
    -H "Content-Type: application/json" \
    -H "CF-Connecting-IP: 10.0.0.2" \
    --data "$(login_json "wrong-password" "XXXX.DUMMY.TOKEN.XXXX")" \
    "$BASE/login"
  WRONG=$((WRONG + 1))
  echo "PROBE label=lockout-wrong-$WRONG status=$FETCH_STATUS"
  if [ "$FETCH_STATUS" != "401" ]; then
    echo "FAIL label=lockout-wrong-$WRONG status=$FETCH_STATUS expected=401"
    FAILURES=$((FAILURES + 1))
  fi
  if [ "$WRONG" -eq 5 ] && ! grep -q '"locked":true' "$FETCH_BODY"; then
    echo "FAIL label=lockout-wrong-5 missing locked:true"
    FAILURES=$((FAILURES + 1))
  fi
  rm -f "$FETCH_BODY" "$FETCH_HDR"
done
do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.2" \
  --data "$(login_json "$SITE_PASSWORD" "XXXX.DUMMY.TOKEN.XXXX")" \
  "$BASE/login"
echo "PROBE label=lockout-correct status=$FETCH_STATUS"
if grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=lockout-correct set a session cookie while locked"
  FAILURES=$((FAILURES + 1))
fi
if [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=lockout-correct status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
fi
if ! grep -q '"locked":true' "$FETCH_BODY"; then
  echo "FAIL label=lockout-correct missing locked:true"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.3" \
  --data "$(login_json "$SITE_PASSWORD" "XXXX.DUMMY.TOKEN.XXXX")" \
  "$BASE/login"
echo "PROBE label=isolation-correct status=$FETCH_STATUS"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=isolation-correct status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if ! grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=isolation-correct missing session cookie"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  --data "$(login_json "$SITE_PASSWORD" "XXXX.DUMMY.TOKEN.XXXX")" \
  "$BASE/login"
echo "PROBE label=missing-ip status=$FETCH_STATUS"
if grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR" && [ "$FETCH_STATUS" = "200" ]; then
  echo "UNTESTED label=missing-ip wrangler injected CF-Connecting-IP; the 401 guard is not exercised here"
elif [ "$FETCH_STATUS" != "401" ]; then
  echo "FAIL label=missing-ip status=$FETCH_STATUS expected=401"
  FAILURES=$((FAILURES + 1))
elif grep -qi '^set-cookie:.*__Host-session=' "$FETCH_HDR"; then
  echo "FAIL label=missing-ip set a session cookie"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

COOKIE_JAR=$(mktemp)
do_fetch -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  -X POST \
  -H "Origin: $BASE" \
  -H "Content-Type: application/json" \
  -H "CF-Connecting-IP: 10.0.0.1" \
  --data "$(login_json "$SITE_PASSWORD" "XXXX.DUMMY.TOKEN.XXXX")" \
  "$BASE/login"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=logout-login status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
  -X POST \
  -H "Origin: $BASE" \
  "$BASE/logout"
echo "PROBE label=logout status=$FETCH_STATUS"
if [ "$FETCH_STATUS" != "200" ]; then
  echo "FAIL label=logout status=$FETCH_STATUS expected=200"
  FAILURES=$((FAILURES + 1))
fi
if ! grep -qiE '^set-cookie:.*__Host-session=.*Max-Age=0' "$FETCH_HDR" \
  || ! grep -qiE '^set-cookie:.*Path=/' "$FETCH_HDR"; then
  echo "FAIL label=logout missing Max-Age=0 Path=/ cookie clear"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR"

do_fetch -b "$COOKIE_JAR" "$BASE/"
echo "PROBE label=after-logout status=$FETCH_STATUS location=${FETCH_LOCATION:-none}"
if [ "$FETCH_STATUS" != "302" ] || [ "$FETCH_LOCATION" != "/login" ]; then
  echo "FAIL label=after-logout status=$FETCH_STATUS location=${FETCH_LOCATION:-none} expected=302 /login"
  FAILURES=$((FAILURES + 1))
fi
rm -f "$FETCH_BODY" "$FETCH_HDR" "$COOKIE_JAR"

cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
