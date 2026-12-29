# Data

What Tackletron saves. It sends nothing.

## Account, `TackletronDB`

- `zoneFishing[uiMapID]` and `areaFishing[areaID]`: what the account's characters saw, by effective skill.
  - `hooks[bucket]`: catches and escapes for each 5 points of skill.
  - `minLanded`: lowest skill a cast landed at.
  - `maxEscape`: highest skill with an escape.
  - `maxRefused`: highest refused skill.
- `lureMode`, `timeLeftStyle`, `chatAlerts`, `padQuickEquip`, `openClams`, `swapInCombat`, `autoSwapInCombat`, `quietWhileFishing`: options.
- `testIcon`: a working build's Test Icon.
- `firstCastTold`, `soundTold`, `soundPanelTold`: lines said once; `onceKeys` lists them.
- `characters`: how many characters were numbered.
- `heldCVars`: which soft-target settings the toolkit could not release at a logout or reload, because of a fight or the gamepad interface. The next load clears the list, and takes the settings again only after a reload.
- `log`, `logLevel`: the log, one text a session.
- `schema`: steps in `Settings.lua`.

## Character, `TackletronCharDB`

- `character`: the character's number.
- `weapons`: the item IDs last held with no pole on.
- `castBarSpot`: where the cast bar shows.
- `rowSpots`: the row as the player set it in Edit Mode, `mouse` and `pad` apart. `x` and `y` are its center from the screen's, as shares of the screen's width and height, absent until dragged. `size` is its icon size in percent, absent at 100.
- `characterSettings`: whether this character uses its own options.
- `settings`: its own options, under the account's names; kept while off, absent until first turned on.
- `schema`.

## Privacy

- Zone and weapon records hold IDs and numbers, no names.
- A beta or release numbers the player's characters in the log and writes no character ID.
- A message or error's own text can still hold another player's name.
- A beta's log names a fishing key pressed with the line out, and no other key.
- A beta or release line never carries the game's message text. A Lua error's text stays in.
