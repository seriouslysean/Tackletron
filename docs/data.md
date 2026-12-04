# Data

What Tackletron saves. It sends nothing: no addon messages, no sharing.

## Account, `TackletronDB`

- `zoneFishing[uiMapID]` and `areaFishing[areaID]`: what the account's characters saw, by effective skill.
  - `hooks[bucket]`: catches and escapes for each 5 points of skill.
  - `minLanded`: lowest skill with a hook.
  - `minCatch`: lowest skill with a catch.
  - `maxEscape`: highest skill with an escape.
  - `maxRefused`: highest refused skill.
- `newCharacter`: the options a new character starts from.
- `firstCastTold`, `soundTold`, `soundPanelTold`: lines said once; `onceKeys` lists them.
- `characters`: how many characters were numbered.
- `heldCVars`: soft-target values Tackletron held at a reload, taken back by the next load; empty otherwise.
- `devLog`, `devLogRun`, `devLogKind`, `watch`: the log.
- `schema`: steps in `Settings.lua`.

## Character, `TackletronCharDB`

- `character`: the character's number.
- `lureMode`, `chatAlerts`, `swapInCombat`, `autoSwapInCombat`, `quietWhileFishing`: options.
- `weapons`: the item IDs last held with no pole on.
- `castBarSpot`: where the cast bar shows.
- `schema`.

## Privacy

- Zone and weapon records hold IDs and numbers, no names.
- A beta or release numbers the player's characters in the log and writes no character ID.
- A message or error's own text can still hold another player's name.
- A tester build lists no line that carries the game's message text. A Lua error's text stays in.
