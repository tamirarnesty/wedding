#!/usr/bin/env bash
# Phase 2 local gate. Usage: bash scripts/phase2-check.sh [port]
# Proves cookie-first EN/HE, Accept-Language, RTL, and no locale URL.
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
    if [ "$(ps -o pgid= -p "$SERVER_PID" 2>/dev/null | tr -d ' ')" = "$SERVER_PID" ]; then
      kill -TERM -- "-$SERVER_PID" 2>/dev/null || kill "$SERVER_PID" 2>/dev/null
    else
      kill "$SERVER_PID" 2>/dev/null
    fi
    wait "$SERVER_PID" 2>/dev/null
    for pid in $descendants; do
      kill "$pid" 2>/dev/null
    done
    SERVER_PID=""
  fi
}

if curl -s --max-time 5 -o /dev/null "$BASE/robots.txt" 2>/dev/null; then
  echo "FAIL port $PORT already in use"
  exit 1
fi

setsid pnpm exec wrangler dev --config wrangler.deploy.jsonc --port "$PORT" --ip "$HOST" >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!
trap cleanup EXIT

for _ in $(seq 1 300); do
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then
    echo "FAIL wrangler exited before ready"
    cat "$SERVER_LOG"
    exit 1
  fi
  if curl -s --max-time 5 -o /dev/null "$BASE/robots.txt"; then
    break
  fi
  sleep 0.2
done

BODY=$(mktemp)
HEADERS=$(mktemp)
curl -s --max-time 15 -D "$HEADERS" -o "$BODY" -H 'Accept-Language: he' "$BASE/"
if ! grep -q 'lang="he"' "$BODY" || ! grep -q 'dir="rtl"' "$BODY" || ! grep -q 'אנחנו מתחתנים' "$BODY"; then
  echo "FAIL hebrew Accept-Language did not render HE RTL"
  FAILURES=$((FAILURES + 1))
fi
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
if ! grep -q 'lang="he"' "$BODY" || ! grep -q 'dir="rtl"' "$BODY" || ! grep -q 'אנחנו מתחתנים' "$BODY"; then
  echo "FAIL hebrew cookie did not beat Accept-Language"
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
