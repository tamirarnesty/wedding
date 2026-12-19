# Shared server lifecycle for the Phase 1, Phase 2, and Phase 3 gates.
# Callers set PORT, HOST, BASE, and SERVER_PID="" before sourcing.
# Stop only this run's launcher group/tree. Never pattern-kill:
# a command-line pattern would also match servers from other runs.
# Each run uses a throwaway --persist-to dir so LoginCounter lockout
# cannot leak into the next gate.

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
  if [ -n "${PERSIST_DIR:-}" ]; then
    rm -rf "$PERSIST_DIR"
    PERSIST_DIR=""
  fi
}

start_check_server() {
  local server_log="$1"
  trap cleanup EXIT

  # Refuse to test a server this run did not start: anything already
  # answering on the port (any HTTP response) invalidates the gate.
  if curl -s --max-time 5 -o /dev/null "$BASE/robots.txt" 2>/dev/null; then
    echo "FAIL port $PORT already answers at $BASE before launch; refusing to probe another server"
    exit 1
  fi

  PERSIST_DIR=$(mktemp -d /tmp/wedding-wrangler-XXXX)
  set -m
  pnpm exec wrangler dev --config wrangler.deploy.jsonc --port "$PORT" --ip "$HOST" --persist-to "$PERSIST_DIR" >"$server_log" 2>&1 </dev/null &
  SERVER_PID=$!

  local ready=0
  local ready_code=""
  for _ in $(seq 1 300); do
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
      echo "SERVER FAIL launcher pid $SERVER_PID died during startup; see $server_log"
      cat "$server_log"
      exit 1
    fi
    ready_code=$(curl -s --max-time 5 -o /dev/null -w '%{http_code}' "$BASE/robots.txt" 2>/dev/null) || ready_code=""
    if [ "$ready_code" = "200" ]; then
      ready=1
      break
    fi
    sleep 0.2
  done
  if [ "$ready" != "1" ]; then
    echo "SERVER FAIL no response on $BASE; see $server_log"
    cat "$server_log"
    exit 1
  fi
  echo "server PASS base=$BASE"
}
