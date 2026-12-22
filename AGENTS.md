
# AGENTS

## Useful references

- JSON patching for Vintage Story: https://wiki.vintagestory.at/Modding:JSON_Patching
- Remapper documentation: https://wiki.vintagestory.at/Modding%3AThe_Remapper/en

## Remapping (block/item ID remaps)

Verified on Vintage Story 1.22.0; live entries in `assets/signals/config/remaps.json`.

- **Argument order is new code first**: `/bir remapq <new_code> <old_code> force`.
  The remapper searches the save's mapping table for the *old* code (argument 1).
  Old-first entries fail with `Failed remaps entry (<new code> not found)`
  because an old save cannot contain the new code.
- Mod-domain `assets/<modid>/config/remaps.json` is supported since game 1.22.0
  and merged with the vanilla remappings. Never ship `assets/game/config/remaps.json`
  (game domain) — it overwrites the vanilla file.
- Remap set keys are `<domain>:<version>` (e.g. `signals:v0.3.5`); the domain
  prefix is required or schematic remapping breaks. A key with no parseable
  version is applied unconditionally.
- The remapper runs *after* mod blocks are registered, so mod-block remapping works.
- Block entities are keyed by position, not block ID, so BE data survives remapping.
- Verify via `~/.config/VintagestoryData/Logs/`: `server-debug.log` should show
  `Found 0 missing blocks` after `BlockID Remapper: Begin` and no
  `Failed remaps entry` warnings; `server-main.log` reports
  `Applied N remapping sets with a total of M remappings`.

Pending: in-game check that remapped blocks have the correct variant and that
signal networks / BE data work through remapped connectors (logs cannot prove this).

## Debugging workflow

When looking for errors, check both build-time and runtime issues:

- Inspect compiler and editor diagnostics first to catch broken code or stale warnings.
- Also review runtime errors from the game/server logs, especially JSON patch failures or mod-load exceptions.
- Use the exact exception, file path, and operation details from the log to trace the mismatch before changing code.