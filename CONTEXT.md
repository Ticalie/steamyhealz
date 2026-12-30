# Steamy Healz

A World of Warcraft: Forever addon for priests, paladins, shamans and druids who heal 5-player dungeons on a gamepad.

## Language

**Steamy Healz**:
The addon. The player picks who to heal and which size of heal; the game hides health from addons, so it shows what fits but never chooses or casts by itself. Until 0.11.0 it was Going Graceful, a part of Going Goblin.
_Avoid_: Heal bot, auto-heal

**Healing display**:
What Steamy Healz shows in a group: the players in a cross laid out like the D-pad, and beside it the heals in a diamond laid out like the face buttons. A player's bar takes the colour of the Sized heal that fits and the letter of the button it is on, and is grey when none is needed. A player too far away to heal goes dark, with **FAR** in place of the letter. A debuff (Magic, Disease, Poison or Curse) puts a mark on the player with the button that removes it; one that no Casting button removes is not marked. The heals are faded until the Hold button is down.
_Avoid_: Heal frames, unit frames, HUD

**Hold button**:
The button that turns the D-pad and face buttons into healing buttons while it is down, a fight included. The player chooses it by pressing it; a Steam Deck grip counts once Steam gives it a keyboard key. With **Auto in dungeons** on it works the other way round there: healing by itself, the normal buttons while held.
_Avoid_: Modifier, trigger, layer key

**Casting button**:
One of the seven buttons that cast while healing: A, X, B, Y, L1, L3 and View. Each holds one spell, as its highest known rank or an exact rank, or is empty and stays the game's. The D-pad and R1 pick players and are not Casting buttons.
_Avoid_: Slot, keybind, action button

**Recommended setup**:
The spells the addon suggests for the Casting buttons, for a character's class and level. When a better one is ready the addon offers it; accepting it leaves the buttons the player changed alone.
_Avoid_: Default, preset, profile, loadout

**Sized heal**:
A direct heal on one player, without a cooldown, that is on a Casting button. The addon sorts them into small, medium and big. Group heals, heals over time and heals with a cooldown are never Sized heals, so a bar never asks for them.
_Avoid_: Main heal, nuke

**Ready check**:
The line above the Healing display between fights that says what is missing before the next pull: the class's main buffs, such as Power Word: Fortitude on someone, or mana worth drinking for. It only tells; nothing is cast.
_Avoid_: Buff check; not the game's own ready check a leader starts

**Practice**:
A run in Steamy Healz with a made-up group taking made-up damage, at Easy, Normal or Hard. It uses the player's own Hold button, buttons and heal sizes, casts nothing real, and ends with a score and one tip. A real fight ends it at once.
_Avoid_: Simulation, sim, training mode

**Report**:
The text a player copies by hand into a bug report: what the addon noticed and the end of its log. Holds no player's name, and is never sent by the addon.
_Avoid_: Telemetry, upload, debug log (that is the part kept in the saved file)

**Takeover**:
What happens when Going Graceful is still on: Steamy Healz stays off, copies its settings once, and offers to turn it off.
_Avoid_: Migration, import
