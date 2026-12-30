# The player assigns the spells, starting from a recommended setup

Status: accepted
Date: 2026-12-30

## Decision

Steamy Healz is for all four healing classes, and the player decides what each Casting button casts.

- **Each character is asked once whether it heals.** Off until yes, existing priests included. Every setting is saved per character; a new one starts with a copy of the settings the account shared before.
- **Seven buttons can change:** A, X, B, Y, L1, L3 and View. The D-pad and R1 keep picking players, because the Healing display copies them.
- **A button takes a known helpful or self-only spell,** as its highest known rank or as an exact rank, or nothing. No items, macros or attack spells.
- **The Recommended setup is tailored per class and level.** Priests keep today's. A better one is offered, never applied by itself, and accepting it leaves changed buttons alone.

  | | A | X | B | Y | L1 | L3 | View |
  |---|---|---|---|---|---|---|---|
  | Priest | small heal | medium heal | big heal | Renew | Shield | Dispel Magic | Abolish or Cure Disease |
  | Paladin | Flash of Light | medium Holy Light | Holy Light | Holy Shock | Light's Vigil | Cleanse or Purify | Lay on Hands |
  | Shaman | Lesser Healing Wave | medium Healing Wave | Healing Wave | Riptide, else Healing Stream Totem | Chain Heal | Cure Poison | Cure Disease |
  | Druid | Rejuvenation | Regrowth | Healing Touch | Swiftmend | Wild Growth | Remove Curse | Abolish or Cure Poison |

- **The colour is the size, the letter is the button.** Only Sized heals count: health is hidden, so the addon can't tell how many are hurt or let a cooldown change a colour in a fight.
- **Debuff marks follow the buttons:** any type, when a spell that removes it is on one.
- **All four classes come in one version.**

## Considered options

- **One layout for every class.** Easier when switching characters, but it fits a druid's heals over time badly.
- **Updating untouched buttons by themselves.** Fewer presses, but a button would change its spell without the player asking.
- **Colours fixed to buttons.** Matches the pad, but a colour would no longer tell how hurt someone is.
- **A class per version.** Easier to trace problems, but the other healers wait longer.

## Consequences

- The spell lists come from the game's own tables for build 1.60.1.71619, and have to be checked again when Forever changes spells.
- A priest finds the addon off after the update until they answer.
- The Hold button is chosen again only when a character wants a different one.
