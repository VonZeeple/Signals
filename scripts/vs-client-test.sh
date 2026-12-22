#!/usr/bin/env bash
# Client test: run the mod in a local client instance of Vintage Story whose
# version matches <GameVersion> in signals.csproj. The client archive is
# expected in _build/Download (downloaded there if missing) and is extracted
# once into _build/vs-client-<version>/.
#
# Usage: scripts/vs-client-test.sh
# Env:   VS_DRY_RUN=1  only print the client command line, do not launch

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/vs-common.sh"

VERSION="$(vs_game_version)"
log "Game version: $VERSION"

CLIENT_DIR="$(vs_ensure_install client)"
export VINTAGE_STORY="$CLIENT_DIR"

log "Building mod (Debug)..."
dotnet build "$VS_ROOT/signals.csproj" -c Debug

# Isolated data path: without --dataPath the client would use
# ~/.config/VintagestoryData and share saves/mods with any other install.
# The data path is re-seeded from testdata/ on every run, so the test always
# starts from the same world save (testdata/saves) with windowed mode
# (testdata/clientsettings.json).
vs_seed_client_data

ARGS=(
  --dataPath "$VS_CLIENT_DATA"
  --playStyle preset-surviveandbuild
  --openWorld signals-testland
  --addModPath "$VS_ROOT/bin/Debug/net10.0"
  --addOrigin "$VS_ROOT/assets"
)

if [ "${VS_DRY_RUN:-0}" = "1" ]; then
  log "DRY RUN: $CLIENT_DIR/Vintagestory ${ARGS[*]}"
  exit 0
fi

log "Launching client from $CLIENT_DIR"
cd "$CLIENT_DIR"
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null 2>&1; then
  log "No DISPLAY set, running headless through xvfb-run"
  exec xvfb-run -a ./Vintagestory "${ARGS[@]}"
else
  exec ./Vintagestory "${ARGS[@]}"
fi
