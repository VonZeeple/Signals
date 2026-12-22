#!/usr/bin/env bash
# Server test: build the mod in Release, install it into a headless Vintage
# Story server (downloaded for the <GameVersion> of signals.csproj), start the
# server, verify the signals mod loads without errors, then stop it cleanly.
#
# Usage: scripts/vs-server-test.sh
# Env:   VS_SERVER_TEST_PORT  port to bind the test server to (default 42499)

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/vs-common.sh"

VERSION="$(vs_game_version)"
log "Game version: $VERSION"

SERVER_DIR="$(vs_ensure_install server)"
export VINTAGE_STORY="$SERVER_DIR"

log "Building mod (Release)..."
dotnet build "$VS_ROOT/signals.csproj" -c Release

MOD_ZIP="$(ls -t "$VS_ROOT"/bin/signals_v*.zip | head -n 1)"
log "Installing $MOD_ZIP into $SERVER_DIR/Mods"
cp "$MOD_ZIP" "$SERVER_DIR/Mods/"

DATA_DIR="$VS_BUILD_DIR/server-data"
LOG="$VS_BUILD_DIR/server-test.log"
PORT="${VS_SERVER_TEST_PORT:-42499}"
rm -rf "$DATA_DIR"
rm -f "$LOG"

FIFO="$(mktemp -u "$VS_BUILD_DIR/vs-fifo.XXXXXX")"
mkfifo "$FIFO"
trap 'exec 3>&- 2>/dev/null; rm -f "$FIFO"' EXIT

log "Starting headless server on port $PORT (log: $LOG)..."
cd "$SERVER_DIR"
./VintagestoryServer --dataPath "$DATA_DIR" --port "$PORT" < "$FIFO" > "$LOG" 2>&1 &
SERVER_PID=$!
exec 3>"$FIFO"

stop_server() {
  echo "/stop" >&3 2>/dev/null || kill -TERM "$SERVER_PID" 2>/dev/null || true
}

# Wait until the server is fully started (world generated, listening)
READY=0
for i in $(seq 1 180); do
  if grep -q "Dedicated Server now running on Port" "$LOG" 2>/dev/null; then READY=1; break; fi
  if ! kill -0 "$SERVER_PID" 2>/dev/null; then break; fi
  sleep 1
done

if [ "$READY" != "1" ]; then
  log "ERROR: server did not reach running state within 180s (process alive: $(kill -0 "$SERVER_PID" 2>/dev/null && echo yes || echo no))"
  kill -TERM "$SERVER_PID" 2>/dev/null || true
  wait "$SERVER_PID" 2>/dev/null || true
  tail -n 40 "$LOG" >&2
  exit 1
fi
log "Server is running after ${i}s"

# The mod must be listed among the loaded mods
if ! grep -qE "Mods, sorted by dependency:.*\bsignals\b" "$LOG"; then
  log "ERROR: signals mod is not in the loaded mods list:"
  grep "sorted by dependency" "$LOG" >&2 || true
  stop_server
  wait "$SERVER_PID" 2>/dev/null || true
  exit 1
fi
log "Loaded mods: $(grep 'sorted by dependency' "$LOG" | tail -n 1 | sed 's/.*dependency: //')"

# No server-side error may have occurred
if grep -q "\[Server Error\]" "$LOG"; then
  log "ERROR: server logged errors:"
  grep "\[Server Error\]" "$LOG" | head -n 10 >&2
  stop_server
  wait "$SERVER_PID" 2>/dev/null || true
  exit 1
fi

log "Sending /stop for a clean shutdown..."
stop_server
RC=0
wait "$SERVER_PID" || RC=$?
if [ "$RC" -ne 0 ]; then
  log "ERROR: server exited with code $RC"
  tail -n 40 "$LOG" >&2
  exit 1
fi

log "Server test PASSED (server started, signals loaded, clean shutdown, exit 0)"
