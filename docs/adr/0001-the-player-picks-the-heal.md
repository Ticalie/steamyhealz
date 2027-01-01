# The player picks the heal, a held button makes the pad heal

Status: accepted
Date: 2026-12-25, as Going Graceful in Going Goblin (its ADR 0032)

## Decision

Steamy Healz helps priests heal 5-player dungeons on a gamepad, first of all a Steam Deck.

- **The player picks the size of heal; the addon only shows which fits.** The game hides health from addons and locks secure buttons in a fight, so one "smart heal" button can't exist. Health goes straight into widgets through colour curves, so a bar can take the colour and letter of the heal without the addon knowing the number.
- **Healing buttons live behind a Hold button.** A secure button's snippet, run by the game, puts them on the D-pad and face buttons while it is down and clears them after, in a fight too. The normal buttons are never lost. Auto in dungeons turns it round.
- **The picked player becomes the focus**, so the enemy target stays.
- **A heal for a player who is dead or can't be healed is held back.** The game can cast it on the healer instead, which the player didn't pick. A secure snippet on each Casting button drops the press, in a fight too; the game's Self Cast setting stays as it is.
- **The Healing display copies the controller:** players in a cross, heals in a diamond.
- **Renew and Shield timers run on our own clock** from the player's casts, corrected from the real buff outside fights, because buffs are hidden in one.
- **Debuff marks are the game's own aura buttons** (`CustomAuraContainerTemplate`, one slot per debuff type). Reading debuffs fails in a fight, even only whether there is one. The game shows our mark by itself and never tells the addon, so nothing can count or announce them. Only the types the priest has a spell for.

## Considered options

- **The Hold button as an Alt modifier** (`GamePadEmulateAlt`, up to 0.3.0). No press ever reached the addon on a Steam Deck.
- **The game's own party targeting on the D-pad.** Works without an addon, but changes the target and shows nothing about which heal fits.
- **Healing buttons always on the pad.** Takes movement of menus and the action bar away outside healing.

## Consequences

- A Renew removed early or another priest's shield isn't noticed until the fight ends.
- L2 and R2 can't be the Hold button: the game turns them into Shift and Ctrl. A Steam Deck grip needs a keyboard key from Steam.
