#!/usr/bin/env bash
# Phase 2 local gate. Usage: bash scripts/phase2-check.sh [port]
# Proves cookie-first EN/HE, Accept-Language, RTL, and no locale URL,
# then drives the toggle and draft in a real browser via Playwright.
# Assumes `pnpm build` has just run. Never deploys.
set -u

PORT="${1:-8796}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2

bash "$ROOT/scripts/phase1-check.sh" "$PORT"
PHASE1=$?
if [ "$PHASE1" != "0" ]; then
  echo "RESULT: FAIL phase1 gate"
  exit "$PHASE1"
fi

HOST="127.0.0.1"
BASE="http://${HOST}:${PORT}"
FAILURES=0
SERVER_PID=""
SERVER_LOG="/tmp/wedding-phase2-server.log"
BODY=$(mktemp)
HEADERS=$(mktemp)

source "$ROOT/scripts/lib/check-server.sh"
start_check_server "$SERVER_LOG"

assert_hebrew_page() {
  if ! grep -q 'lang="he"' "$BODY" || ! grep -q 'dir="rtl"' "$BODY" || ! grep -q 'אנחנו מתחתנים' "$BODY"; then
    echo "FAIL $1 did not render HE RTL"
    FAILURES=$((FAILURES + 1))
  fi
}

curl -s --max-time 15 -D "$HEADERS" -o "$BODY" -H 'Accept-Language: he' "$BASE/"
assert_hebrew_page "hebrew Accept-Language"
if ! grep -qiE '^set-cookie:.*PARAGLIDE_LOCALE=he' "$HEADERS"; then
  echo "FAIL hebrew Accept-Language did not persist PARAGLIDE_LOCALE cookie"
  FAILURES=$((FAILURES + 1))
fi
if grep -qE 'href="/(en|he)/' "$BODY"; then
  echo "FAIL locale-prefixed URL in HTML"
  FAILURES=$((FAILURES + 1))
fi

curl -s --max-time 15 -o "$BODY" -H 'Accept-Language: xx-YY,xx;q=0.9' "$BASE/"
if ! grep -q 'lang="en"' "$BODY" || ! grep -q 'Invitation details coming soon' "$BODY"; then
  echo "FAIL unsupported Accept-Language did not fall back to English"
  FAILURES=$((FAILURES + 1))
fi

curl -s --max-time 15 -o "$BODY" -H 'Cookie: PARAGLIDE_LOCALE=he' -H 'Accept-Language: en' "$BASE/"
assert_hebrew_page "hebrew cookie"

if ! PW_BASE_URL="$BASE" pnpm exec playwright test; then
  echo "FAIL browser interaction probes"
  FAILURES=$((FAILURES + 1))
fi

rm -f "$BODY" "$HEADERS"
cleanup
trap - EXIT

if [ "$FAILURES" != "0" ]; then
  echo "RESULT: FAIL failures=$FAILURES"
  exit 1
fi
echo "RESULT: PASS"
