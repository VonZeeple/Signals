#!/usr/bin/env bash
# Ensure the client and/or server installs for the game version declared in
# signals.csproj are downloaded and extracted (see vs-common.sh), so that the
# debug launchers in .vscode/launch.json can use the stable paths
# _build/vs-client and _build/vs-server.
#
# Usage: scripts/vs-prepare.sh [client|server|all]   (default: all)

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/vs-common.sh"

kind="${1:-all}"
case "$kind" in
  client|server|all) ;;
  *) log "ERROR: usage: vs-prepare.sh [client|server|all]"; exit 1 ;;
esac

if [ "$kind" = "all" ] || [ "$kind" = "client" ]; then
  log "client install: $(vs_ensure_install client)"
  vs_seed_client_data
fi

if [ "$kind" = "all" ] || [ "$kind" = "server" ]; then
  server_dir="$(vs_ensure_install server)"
  log "server install: $server_dir"
  # vs-server-test.sh installs the packaged mod zip into Mods/ on each run.
  # Remove it here so the debug launcher (which loads the mod via --addModPath)
  # never loads the same mod twice.
  rm -f "$server_dir"/Mods/signals_v*.zip
  # Stage the Release build as a single mod entry for --addModPath. Pointing
  # --addModPath directly at bin/Release/net10.0 makes the server scan its
  # assets/ subfolder and log a spurious "Missing modinfo.json" error.
  mod_stage="$VS_BUILD_DIR/server-mod"
  mkdir -p "$mod_stage"
  ln -sfn "../../bin/Release/net10.0" "$mod_stage/signals"
fi
