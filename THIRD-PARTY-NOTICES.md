# Third-party notices

`Libs/AceLocale-3.0` is AceLocale-3.0 (MINOR 6) from Ace3 at commit 075bafb (github.com/WoWUIDev/Ace3; no release tag carries it yet), unchanged, under the Ace3 license in `Libs/Ace3-LICENSE.txt`.

`Data/FishingLevels.lua` holds the zone and subzone fishing levels of table `skill_fishing_base_level` in cmangos classic-db (github.com/cmangos/classic-db, commit 13e9337, file `Full_DB/ClassicDB_1_12_1_z2815.sql.gz`), licensed GPL-3.0 (`LICENSE.md` there; the same license as this addon, in `LICENSE`). Changed: `tools/fishing_levels.py` re-keys the values from area IDs to the Forever client's map and area IDs and writes them as a Lua table. Three zones are not from that table: Zephras Isle's level is drawn from the catches in github.com/JIVESCORP/eg-link-output-wowf, licensed CC BY 4.0, and Riverglades' and Mount Hyjal's are from warcrafttavern.com/forever/guides/fishing-leveling.
