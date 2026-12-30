# Steamy Healz is a standalone addon on CurseForge

Status: accepted
Date: 2026-12-28

## Decision

Going Graceful leaves Going Goblin and becomes Steamy Healz, an addon that needs no other.

- **Its own public repo, under MIT.** No website, server or syncer: CurseForge delivers the addon and GitHub takes the bug reports.
- **Priests only at first** (replaced by ADR 0003). Other healing classes may come later; the addon is not built around that yet.
- **Its own look** (steam, brass and copper) and its own Settings window, in place of the Core's. The colours of the heal sizes stay.
- **The log stays on the player's computer.** A problem reaches us only when the player copies the report into an issue, so no names of players go into the log.
- **A version tag releases it:** GitHub Actions runs the tests and uploads to CurseForge. The first is a beta; 1.0.0 comes when it has held up in real dungeons.
- **It never runs beside Going Graceful.** Both would bind the same pad buttons. Steamy Healz waits, takes the settings along once, and offers to turn the old one off.

## Considered options

- **A standalone addon inside the Going Goblin repo.** Less to set up, but it would keep sharing tests, tooling and history.
- **Sending the log somewhere.** Needs a server and a yes from every player, for an addon that otherwise needs neither.

## Consequences

- Going Graceful stays in Going Goblin until Steamy Healz is on CurseForge and works in game, then comes out. New work happens only here.
- We see far less of what goes wrong for other players than with a synced log.
- The addon can't put text on the clipboard, so copying the report takes a keyboard. Without one, the log is in the saved file.
