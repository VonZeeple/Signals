#!/usr/bin/env bash
# Common helpers for the Signals mod test automation.
# Sourced by vs-server-test.sh and vs-client-test.sh — not meant to be run directly.

set -euo pipefail

VS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VS_BUILD_DIR="$VS_ROOT/_build"
VS_DOWNLOAD_DIR="$VS_BUILD_DIR/Download"
VS_TESTDATA_DIR="$VS_ROOT/testdata"
VS_CLIENT_DATA="$VS_BUILD_DIR/client-data"

log() { echo "[vs] $*" >&2; }

# Print the game version declared in signals.csproj (<GameVersion>).
vs_game_version() {
  local v
  v="$(sed -nE 's#.*<GameVersion>([^<]+)</GameVersion>.*#\1#p' "$VS_ROOT/signals.csproj" | head -n 1)"
  if [ -z "$v" ]; then
    log "ERROR: <GameVersion> not found in signals.csproj"
    return 1
  fi
  printf '%s\n' "$v"
}

vs_archive_name() { # <client|server> <version>
  printf 'vs_%s_linux-x64_%s.tar.gz' "$1" "$2"
}

vs_archive_url() { # <client|server> <version>
  printf 'https://cdn.vintagestory.at/gamefiles/stable/%s' "$(vs_archive_name "$1" "$2")"
}

# Print the path of the <client|server> archive in _build/Download,
# downloading it from the Vintage Story CDN if it is missing or empty.
vs_ensure_archive() { # <client|server>
  local kind="$1" version name url path expected actual
  version="$(vs_game_version)"
  name="$(vs_archive_name "$kind" "$version")"
  url="$(vs_archive_url "$kind" "$version")"
  path="$VS_DOWNLOAD_DIR/$name"

  mkdir -p "$VS_DOWNLOAD_DIR"

  if [ -s "$path" ]; then
    log "$kind archive already in cache: $path"
  else
    log "downloading $url"
    expected="$(curl -sI --max-time 30 "$url" | tr -d '\r' | awk 'tolower($1)=="content-length:"{print $2}')"
    curl -fL --retry 3 -o "$path.part" "$url"
    actual="$(stat -c%s "$path.part")"
    if [ -n "$expected" ] && [ "$actual" != "$expected" ]; then
      rm -f "$path.part"
      log "ERROR: $name is $actual bytes after download, CDN announced $expected"
      return 1
    fi
    mv "$path.part" "$path"
    log "saved $path ($actual bytes)"
  fi

  printf '%s\n' "$path"
}

# Print the path of the extracted <client|server> install for the current game
# version, downloading the archive and extracting it into _build if needed.
vs_ensure_install() { # <client|server>
  local kind="$1" version archive dir marker
  version="$(vs_game_version)"
  archive="$(vs_ensure_archive "$kind")"
  dir="$VS_BUILD_DIR/vs-$kind-$version"
  marker="$dir/.extracted-$version"

  if [ -d "$dir" ] && [ -f "$marker" ]; then
    log "$kind install already extracted: $dir"
  else
    log "extracting $archive -> $dir"
    rm -rf "$dir"
    mkdir -p "$dir"
    tar -xzf "$archive" -C "$dir"
    touch "$marker"
  fi

  # The server archive extracts flat, the client archive wraps everything in a
  # single top-level folder — normalize to the directory holding the binary.
  if [ ! -e "$dir/Vintagestory" ] && [ ! -e "$dir/VintagestoryServer" ]; then
    local wrappers
    wrappers="$(find "$dir" -mindepth 1 -maxdepth 1 -type d)"
    if [ "$(printf '%s\n' "$wrappers" | wc -l)" -eq 1 ] \
       && { [ -e "$wrappers/Vintagestory" ] || [ -e "$wrappers/VintagestoryServer" ]; }; then
      dir="$wrappers"
    fi
  fi

  # Stable, version-independent symlink used by .vscode/launch.json
  ln -sfn "${dir#"$VS_BUILD_DIR"/}" "$VS_BUILD_DIR/vs-$kind"

  printf '%s\n' "$dir"
}

# Reset the client test data path from the repo (testdata/): the world save(s)
# from testdata/saves/ and the clientsettings.json (windowed mode, see below), so
# every client test starts from the same save in a window, not fullscreen.
# gameWindowMode: 0 = windowed, 1 = fullscreen (the game default).
vs_seed_client_data() {
  local saves_src="$VS_TESTDATA_DIR/saves" saves_dst="$VS_CLIENT_DATA/Saves"
  if [ ! -d "$saves_src" ] && [ ! -f "$VS_TESTDATA_DIR/clientsettings.json" ]; then
    log "nothing to seed in $VS_TESTDATA_DIR, client data left untouched"
    return 0
  fi
  log "seeding client test data: $VS_TESTDATA_DIR -> $VS_CLIENT_DATA"
  rm -rf "$VS_CLIENT_DATA"
  mkdir -p "$saves_dst"
  if [ -d "$saves_src" ]; then
    cp "$saves_src"/* "$saves_dst/"
  fi
  if [ -f "$VS_TESTDATA_DIR/clientsettings.json" ]; then
    cp "$VS_TESTDATA_DIR/clientsettings.json" "$VS_CLIENT_DATA/clientsettings.json"
  fi

  # The seeded clientsettings.json has no credentials (nothing sensitive is
  # committed to the repo), so copy the login session from the user's real data
  # folder to avoid the login dialog on every client test run.
  local user_settings="$HOME/.config/VintagestoryData/clientsettings.json"
  if [ -f "$VS_CLIENT_DATA/clientsettings.json" ] && [ -f "$user_settings" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$VS_CLIENT_DATA/clientsettings.json" "$user_settings" <<'PY'
import json, sys
dst, src = sys.argv[1], sys.argv[2]
with open(dst) as f: d = json.load(f)
with open(src) as f: s = json.load(f)
ss = s.get("stringSettings", {})
for k in ("mptoken", "sessionkey", "sessionsignature", "useremail", "playeruid", "entitlements"):
    if ss.get(k) is not None:
        d.setdefault("stringSettings", {})[k] = ss[k]
with open(dst, "w") as f: json.dump(d, f, indent=2)
PY
  fi
}
