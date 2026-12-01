# Data

Tackletron ships two small ID tables in `Gear.lua`, lures and Fishing food. Both are stopgaps: the aim is to recognize a lure or a Fishing food in the bags from what the client reports, with no list (2026-11-23). Matching is by ID only, never by words in item text.

## Source

Blizzard's data tables for build 1.60.1.71037, as CSV from wago.tools (product `wowf`): `https://wago.tools/db2/<Table>/csv?build=1.60.1.71037`. The food and zone-level tables were compared with build 1.60.1.71139 and are unchanged.

## Fishing food

Query:

1. `SpellEffect` rows with `EffectAura` 30 (skill) and `EffectMiscValue_0` 356 (Fishing) are the buffs.
2. Spells whose `EffectTriggerSpell` is one of those buffs are the use spells.
3. `ItemEffect.SpellID` and `ItemXItemEffect` give the items; `ItemSparse` gives the name and `RequiredLevel`.

Result: six items, all triggering one buff, Well Fed 1249521.

| Item | ID | Fishing | Level |
|---|---|---|---|
| Filet of Redgill | 13930 | 18 | 35 |
| Spinefin Halibut | 8957 | 18 | 45 |
| Rockscale Cod | 4594 | 12 | 25 |
| Bristle Whisker Catfish | 4593 | 8 | 15 |
| Fillet of Frenzy | 5476 | 5 | 5 |
| Loch Frenzy Delight | 6316 | 3 | 5 |

The amounts were printed by the client for the same six items. Item 286732 (use spell 1321320, buff 1321323, +30) has no `ItemSparse` row in this build and is left out.

## Lures

The table (ID, bonus, skill needed) is read from the client's tables, build 1.60.1.71139: `ItemSparse` gives each item `RequiredSkill` 356 (Fishing) and `RequiredSkillRank` (50 or 100; none for Shiny Bauble and "Secret" Bait), and each use spell's enchant gives the bonus. The same tables show what defines a lure:

- its use spell (8087, 8088, 8089, 8090, 8532, 9092, 1331725) has a `SpellEquippedItems` row for item class 2 (Weapon), subclass mask 1048576 (bit 20, Fishing Pole);
- the spell's effect 54 (temporary item enchant) applies enchant 263 to 266, "Fishing Lure +25" to "+100", or 8773.

"Secret" Bait (268880) shares Shiny Bauble's use spell 8087 and enchant 263: +25 for 10 minutes. Camper's Lure (291005) has its own: use spell 1331725 applies enchant 8773 ("Fishing Lure +$k1", `EffectPointsMin` 60) with buff 1331727 (`EffectAura` 30, skill 356, 60): +60 for 5 minutes. Wide-Brimmed Fishing Hat (259846) shares enchant 263 but is a worn hat, not a lure, and is left out.

Item class and subclass do not separate lures or Fishing food from other consumables.

## Recognizing them without a list

Open. Leads, to be checked with `/tackletron probe` in the working build:

- `C_TooltipInfo` line types `UsageRequirement` (requirement types include `EquippedItem` and `Skill`) and `ItemSpellTriggerOnUse`, and the fields they carry for a lure or a food;
- `C_Item.IsUsableItem` and `C_Spell.IsSpellUsable` for a lure with and without a pole equipped.

Fallback if none works: learn from the game. After the player uses a bag item, a rise in Fishing's `modifier` gives the amount for that item ID.

## Rank spells

The four Fishing ranks in `Zones.lua`, steps 1 to 4 (7620, 7731, 7732, 18248), are the `SpellEffect` rows with `Effect` 118 (SKILL_STEP) and skill line 356, build 1.60.1.71091 (wago.tools).

## Zone fishing levels

Zone levels are server-side; the client has no table of them. Tackletron keeps what it sees in `TackletronDB.zoneFishing[uiMapID]`, and again per subzone in `TackletronDB.areaFishing[areaID]` (the area ID at the player's spot, `C_MapExplorationInfo.GetExploredAreaIDsAtPosition`), since the server checks a subzone's own level before the zone's: the lowest effective skill with a catch, the highest with an escape, and catch and escape counts per 5-point skill bucket. On Classic-era rules as rebuilt by the emulators (vmangos `GameObject.cpp`, case `GAMEOBJECT_TYPE_FISHINGNODE`: catch chance = skill - zone base + 5 percent), a catch bounds the zone's minimum from above and an escape bounds its no-escape level from below. Measured on Forever 2026-11-25 (working-build log, level 6 character):
- A lure shows in the skill line's `modifier`: 27+0 before, 27+25 after a Shiny Bauble. The basic Fishing Pole adds nothing there; a pole with a bonus is not measured yet.
- Below a zone's minimum, Forever refuses the cast with "Skill not high enough" (`SPELL_FAILED_LOW_CASTLEVEL`, UI error 57, no number in it): Dustwallow Marsh (uiMapID 1445) at 28+25. The emulators instead let the cast land and every fish escape. Kept as `maxRefused`: the zone's minimum is above it.
- Escapes: Darkshore (1439) at 27, Wetlands (1437) at 28+25.
- The area ID at the player's spot is often nil at the shore or on a dock (explored areas only), so many hooks are kept under the zone alone. Sharing between players is the planned second step.

### What the saved files hold

| File | Holds |
|---|---|
| `TackletronDB` (account) | Zone and subzone records by ID, the skills seen there, the options a new character starts from (`newCharacter`), lines said once, how many characters were numbered (`characters`), and the log (`devLog`). A beta or release numbers the player's characters in it and writes no character ID; a Lua error's text can still hold another player's name |
| `TackletronCharDB` (character) | The character's number (`character`), options, remembered weapons and the cast bar's spot |

A message or error's own text can still hold another player's name, so no line that carries the game's message text is listed for a tester build.

### The estimate on the tooltip

`ns.FishingEstimate` (Zones.lua) picks one of the Classic tiers (base -70, -20, 55, 130, 205, 330). Casts land from base - 4: our own casts on 2026-11-25 fit it, every refusal below it and every landed cast at or above it, the Wetlands cast at 53 against base 55 among them; not yet cast at the edge itself (toolkit decision 0061). No escapes from base + 95. The expectation is always the base in `Data/FishingLevels.lua`, built in for everyone (toolkit decision 0063), the subzone's own for the five subzones that differ from their zone (found by area ID, or by matching the subzone's name against `C_Map.GetAreaInfo` where the spot is unexplored). Only tiers that fit what was seen are kept: a refused cast puts the minimum above that skill, any hook puts it at or below, an escape puts the no-escape level above. With 10 or more hooks in skill buckets that hold both catches and escapes, the escape rate places the base (catch chance = skill - base + 5 percent) and the nearest fitting tier wins. A bucket of only catches or only escapes gives a bound, not a rate: ten catches at 300 in a base -70 zone would otherwise read as base 207. A landed cast at or below a refused skill drops that refusal as wrong. `ns.FishingState` turns that into easy, possible or impossible for a skill; where no base is known, every tier that fits what was seen must agree, else the state is unknown. The zone alert (`Zones.lua`, `Announce`) uses it once per zone each login with the pole on, and asks again at the skill plus the best lure in the bags.

`Data/FishingLevels.lua` is generated by `tools/fishing_levels.py` from cmangos classic-db (`skill_fishing_base_level`, commit 13e9337) and the Forever client's `AreaTable` and `UiMapAssignment` (wago.tools, wowf 1.60.1.71037). Instances have no uiMap and are skipped. Forever's new zones (Riverglades, Zephras Isle) have no data anywhere and are learned from play only.
