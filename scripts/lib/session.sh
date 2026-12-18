# Mint a __Host-session cookie against $BASE. Callers set SITE_PASSWORD
# (from .dev.vars) before sourcing. Sets SESSION_COOKIE.

load_site_password() {
  if [ -n "${SITE_PASSWORD:-}" ]; then
    return 0
  fi
  if [ -f "$ROOT/.dev.vars" ]; then
    SITE_PASSWORD=$(grep -E '^SITE_PASSWORD=' "$ROOT/.dev.vars" | head -1 | cut -d= -f2-)
  fi
  if [ -z "${SITE_PASSWORD:-}" ]; then
    echo "FAIL SITE_PASSWORD is required after the gate; copy .dev.vars.example to .dev.vars"
    exit 1
  fi
}

mint_session() {
  load_site_password
  local hdr body status
  hdr=$(mktemp)
  body=$(mktemp)
  status=$(curl -s --max-time 15 -o "$body" -D "$hdr" -w '%{http_code}' \
    -X POST \
    -H "Origin: $BASE" \
    -H "Content-Type: application/json" \
    -H "CF-Connecting-IP: 10.0.0.1" \
    --data '{"password":"'"$SITE_PASSWORD"'","token":"XXXX.DUMMY.TOKEN.XXXX"}' \
    "$BASE/login")
  SESSION_COOKIE=$(grep -i '^set-cookie:' "$hdr" | grep -oE '__Host-session=[^;]+' | head -1)
  if [ "$status" != "200" ] || [ -z "$SESSION_COOKIE" ]; then
    echo "FAIL could not mint session status=$status"
    rm -f "$hdr" "$body"
    exit 1
  fi
  if ! grep -qiE '^set-cookie:.*Secure' "$hdr" \
    || ! grep -qiE '^set-cookie:.*HttpOnly' "$hdr" \
    || ! grep -qiE '^set-cookie:.*Path=/' "$hdr" \
    || ! grep -qiE '^set-cookie:.*SameSite=Lax' "$hdr"; then
    echo "FAIL session cookie missing Secure/HttpOnly/Path=/ /SameSite=Lax"
    rm -f "$hdr" "$body"
    exit 1
  fi
  if grep -qiE '^set-cookie:.*Domain=' "$hdr"; then
    echo "FAIL session cookie must not set Domain"
    rm -f "$hdr" "$body"
    exit 1
  fi
  rm -f "$hdr" "$body"
  echo "session PASS cookie=__Host-session"
}
