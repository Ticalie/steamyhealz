# Steamy Healz: Claude Code guide

A WoW Forever addon for priests, paladins, shamans and druids who heal dungeons on a gamepad. Words: `CONTEXT.md`. Decisions: `docs/adr/`. Releasing: `docs/release.md`.

## Layout

The repo root is the addon folder; `.pkgmeta` leaves out what players don't need.

| File | What |
|------|------|
| `SteamyHealz.lua` | The game side: spells, secure buttons, the Hold button's snippet, events |
| `SteamyHealz_Rules.lua`, `_Sim.lua` | Pure: heal sizes, colour limits, who tanks; Practice |
| `SteamyHealz_Spells.lua` | Pure: each class's spells, the Recommended setup, what each button casts |
| `SteamyHealz_Display.lua` | The Healing display, and moving it |
| `SteamyHealz_Windows.lua`, `_Settings.lua`, `_Buttons.lua`, `_Report.lua` | Practice, the first question, the Hold button box and minimap icon; Settings; Buttons; Copy report |
| `SteamyHealz_Takeover.lua` | Going Graceful still on: wait, copy its settings, turn it off |
| `SteamyHealz_Style.lua` | The look. `Style.Window` makes every window |
| `tests/` | `sh tests/run.sh` (needs `luajit`) |
| `docs/brand/` | The logo's source and `make-tga.cjs`, which draws `Media/*.tga` |

## Rules

- **Every window works with only a gamepad:** make it with `Style.Window`, and need no right-click, mouse wheel or typing. The one exception is copying the report.
- **Bindings and secure attributes change outside a fight only.** In one, only the Hold button's snippet may.
- **Health, buffs and range can be hidden (secret) values.** They go straight into widgets; never compare or calculate with one.
- **The addon never picks a player or casts by itself.**
- **Nothing is sent anywhere**, and no player's name goes into the log or the report. The repo is public: no personal details in it either.
- Game data comes from Forever sources, never Classic tables: `wago.tools/db2/<table>/csv?build=<Forever build>` has the game's own.
- A change to the addon raises `## Version:` in `SteamyHealz.toc`, with a line in `CHANGELOG.md`.
- Ask before pushing a version tag: it publishes to CurseForge.
