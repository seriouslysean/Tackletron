local _, ns = ...

-- What Tackletron has seen of each zone's fishing level; the client has no table of them (docs/design.md,
-- "Zone levels"). A catch or escape bounds the level, and is kept under the zone's uiMapID and
-- the subzone's area ID, since the game checks a subzone's own level first. A subzone with a base of its
-- own keeps its facts to itself: they say nothing of its zone.
local BUCKET = 5

-- The modifier holds what food and a lure add. A pole's own bonus is unmeasured.
function ns.EffectiveSkill()
	local info = ns.FishingSkillInfo()
	if not info then
		return nil
	end
	return (info.rank or 0) + (info.modifier or 0)
end

-- The player's map, and the subzone's area ID at their spot (nil inside an instance or with no position).
local function Where()
	local zone = C_Map.GetBestMapForUnit("player")
	local position = zone and C_Map.GetPlayerMapPosition(zone, "player")
	local areas = position and C_MapExplorationInfo.GetExploredAreaIDsAtPosition(zone, position)
	return zone, areas and areas[1]
end
ns.FishingSpot = Where

-- A subzone with a base of its own is told apart from its zone.
local function OwnBase(area)
	return area and ns.FISHING_LEVELS.areas[area] and true or false
end

local function Seen(store, id)
	local seen = ns.db[store][id] or {}
	seen.hooks = seen.hooks or {}
	ns.db[store][id] = seen
	return seen
end

-- On Forever a cast below the minimum is refused, so a bobber in the water means the minimum is at or
-- below this skill.
local function Landed(seen, skill)
	seen.minLanded = math.min(seen.minLanded or skill, skill)
	-- A landed cast at or below a refused skill proves that refusal wrong, and the newer fact stands.
	if seen.maxRefused and skill <= seen.maxRefused then
		seen.maxRefused = nil
	end
end

local function Note(seen, skill, caught)
	local bucket = math.floor(skill / BUCKET) * BUCKET
	local counts = seen.hooks[bucket] or { 0, 0 }
	seen.hooks[bucket] = counts
	Landed(seen, skill)
	if caught then
		counts[1] = counts[1] + 1
		seen.minCatch = math.min(seen.minCatch or skill, skill)
	else
		counts[2] = counts[2] + 1
		seen.maxEscape = math.max(seen.maxEscape or skill, skill)
	end
end

-- A cast refused for low skill: the zone's minimum is above this skill.
local function Refused(seen, skill)
	seen.maxRefused = math.max(seen.maxRefused or skill, skill)
end

-- Only a zone's own map or a smaller one names a place; a continent just after login is no zone.
local function IsZoneMap(map)
	local info = C_Map.GetMapInfo(map)
	return info and info.mapType and info.mapType >= Enum.UIMapType.Zone
end

-- Each fact goes to the zone's record and, where the spot has one, the subzone's; a subzone with its own
-- base takes it alone. Returns the skill, or nil when there is no map or skill to file it under.
local function Learn(fact, ...)
	local zone, area = Where()
	local skill = ns.EffectiveSkill()
	if not (zone and skill and IsZoneMap(zone)) then
		return nil
	end
	if not OwnBase(area) then
		fact(Seen("zoneFishing", zone), skill, ...)
	end
	if area then
		fact(Seen("areaFishing", area), skill, ...)
	end
	return skill
end

function ns.RecordHook(caught)
	local skill = Learn(Note, caught)
	if skill and caught then
		ns.toolkit:Trace(ns.module, "catch", "skill", skill, ns.toolkit:Place(ns.module))
	elseif skill then
		ns.toolkit:Trace(ns.module, "escape", "skill", skill, ns.toolkit:Place(ns.module))
	end
end

-- Probes for a fishing level the client might give: read once per zone each session, in a log that keeps
-- the line (docs/design.md, "Not seen or measured").
local probed = {}
local function Probe(spellID)
	local zone = C_Map.GetBestMapForUnit("player")
	if not zone or probed[zone] or not ns.toolkit:Keeps(ns.module, "fishing probe") then
		return
	end
	probed[zone] = true
	local line = ns.FishingSkillInfo() or {}
	-- Fishing is no recipe: the call may refuse the spell, which says no as well.
	local ok, gathering = pcall(C_TradeSkillUI and C_TradeSkillUI.GetGatheringOperationInfo or error, spellID)
	gathering = ok and gathering or {}
	ns.toolkit:Trace(ns.module, "fishing probe", "spell", spellID, "min_level", line.minLevel, "step_cost",
		line.stepCost, "rank_cost", line.rankCost, "max_rank", line.maxRank, "max_difficulty", gathering.maxDifficulty,
		"base_skill", gathering.baseSkill, "bonus_skill", gathering.bonusSkill, ns.toolkit:Place(ns.module))
end

-- Clues the game shows before a cast, logged to measure against the zone's fishing level (docs/design.md,
-- "Not seen or measured"): the map's level range, the hostile creatures and world objects looked at in the last two
-- minutes, and the quest log's levels.
-- UnitLevel gives -1 for a creature shown as "??", 10 or more levels above the player.
local CLUE_SECONDS = 120
local creatures = {}
local function SeeCreature(unit)
	if not ns.toolkit:Keeps(ns.module, "fishing clues") or not UnitExists(unit) or UnitIsPlayer(unit)
		or not UnitCanAttack("player", unit) then
		return
	end
	local level, guid = UnitLevel(unit), UnitGUID(unit)
	if ns.toolkit.Readable(level) and ns.toolkit.Readable(guid) and guid then
		creatures[guid] = { level = level, at = GetTime() }
	end
end

local function CreatureClues()
	local now, count, unknown, low, high = GetTime(), 0, 0, nil, nil
	for guid, seen in pairs(creatures) do
		if now - seen.at > CLUE_SECONDS then
			creatures[guid] = nil
		elseif seen.level < 0 then
			count, unknown = count + 1, unknown + 1
		else
			count = count + 1
			low, high = math.min(low or seen.level, seen.level), math.max(high or seen.level, seen.level)
		end
	end
	return count, unknown, low, high
end

-- World objects under the cursor (herbs, veins, pools, chests), by game object ID from the GUID's sixth field.
-- A gathering node's skill is in Blizzard's Lock table, read against the ID offline.
local objects, objectSeen = {}, {}
local function SeeObject()
	if not ns.toolkit:Keeps(ns.module, "fishing clues") or not (C_TooltipInfo and C_TooltipInfo.GetWorldCursor) then
		return
	end
	local data = C_TooltipInfo.GetWorldCursor()
	if not data or data.type ~= Enum.TooltipDataType.Object or not ns.toolkit.Readable(data.guid) then
		return
	end
	local id = data.guid and tonumber((select(6, strsplit("-", data.guid)))) or data.id
	if not ns.toolkit.Readable(id) or not id then
		return
	end
	objects[id] = GetTime()
	local zone, area = Where()
	local key = tostring(zone) .. ":" .. tostring(area) .. ":" .. id
	if objectSeen[key] then
		return
	end
	objectSeen[key] = true
	local text = {}
	for i, line in ipairs(data.lines or {}) do
		if i > 4 then
			break
		end
		if ns.toolkit.Readable(line.leftText) and line.leftText then
			text[#text + 1] = line.leftText
		end
	end
	ns.toolkit:Trace(ns.module, "object seen", "id", id, "text", table.concat(text, " / "), ns.toolkit:Place(ns.module))
end

local function ObjectClues()
	local now, ids = GetTime(), {}
	for id, at in pairs(objects) do
		if now - at > CLUE_SECONDS then
			objects[id] = nil
		else
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	return #ids > 0 and table.concat(ids, "/") or nil
end

-- Levels of the quests in the log, all of them and those under the zone's own header.
local function QuestClues()
	if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries) then
		return
	end
	local zoneName, header = GetZoneText(), nil
	local count, low, high, zoneCount, zoneLow, zoneHigh = 0, nil, nil, 0, nil, nil
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info and info.isHeader then
			header = info.title
		elseif info and ns.toolkit.Readable(info.level) and info.level then
			count, low, high = count + 1, math.min(low or info.level, info.level), math.max(high or info.level, info.level)
			if header and header == zoneName then
				zoneCount = zoneCount + 1
				zoneLow, zoneHigh = math.min(zoneLow or info.level, info.level), math.max(zoneHigh or info.level, info.level)
			end
		end
	end
	return count, low, high, zoneCount, zoneLow, zoneHigh
end

local clued = {}
local function Clues()
	local zone, area = Where()
	local key = tostring(zone) .. ":" .. tostring(area)
	if not zone or clued[key] or not ns.toolkit:Keeps(ns.module, "fishing clues") then
		return
	end
	clued[key] = true
	local mapMin, mapMax = C_Map.GetMapLevels(zone)
	local count, unknown, low, high = CreatureClues()
	local quests, questMin, questMax, zoneQuests, zoneQuestMin, zoneQuestMax = QuestClues()
	ns.toolkit:Trace(ns.module, "fishing clues", "level", UnitLevel("player"), "skill", ns.EffectiveSkill(), "map_min",
		mapMin, "map_max", mapMax, "creatures", count, "creature_min", low, "creature_max", high, "creature_unknown",
		unknown, "objects", ObjectClues(), "quests", quests, "quest_min", questMin, "quest_max", questMax,
		"zone_quests", zoneQuests, "zone_quest_min", zoneQuestMin, "zone_quest_max", zoneQuestMax,
		ns.toolkit:Place(ns.module))
end

-- The Fishing channel starts only once the bobber is in the water.
function ns.RecordLanded(spellID)
	Learn(Landed)
	Probe(spellID)
end

function ns.ZoneFishing(zone, area)
	if OwnBase(area) then
		return ns.db.areaFishing[area]
	end
	return area and ns.db.areaFishing[area] or zone and ns.db.zoneFishing[zone]
end

-- "Skill not high enough" (SPELL_FAILED_LOW_CASTLEVEL) comes with the game's one type for every failed
-- cast, so it counts only right after a Fishing cast was sent.
local REFUSAL_WINDOW = 1
local fishingSentAt

-- Auto loot can raise LOOT_READY and no LOOT_OPENED, and a window that raises both is one catch
-- (toolkit docs/game.md, "Names, loot and places"). Each catch follows a cast, so the cast clears the count.
local counted
local function CountCatch()
	if not counted and IsFishingLoot() then
		counted = true
		ns.RecordHook(true)
	end
end

local catchHandlers = {
	LOOT_READY = CountCatch,
	LOOT_OPENED = CountCatch,
	UNIT_SPELLCAST_SENT = function(_, _, _, spellID)
		fishingSentAt = ns.IsFishingSpell(spellID) and GetTime() or nil
		if fishingSentAt then
			counted = false
			Clues()
		end
	end,
	UPDATE_MOUSEOVER_UNIT = function()
		SeeCreature("mouseover")
	end,
	PLAYER_TARGET_CHANGED = function()
		SeeCreature("target")
	end,
	NAME_PLATE_UNIT_ADDED = SeeCreature,
	CURSOR_CHANGED = SeeObject,
	UI_ERROR_MESSAGE = function(errorType, message)
		local afterCast = fishingSentAt and GetTime() - fishingSentAt <= REFUSAL_WINDOW
			and ns.toolkit.Readable(message)
		-- Whether the game ever names the level ("Requires Fishing %d") is unseen: keep the whole text.
		if afterCast and ns.toolkit:Keeps(ns.module, "cast error") then
			ns.toolkit:Trace(ns.module, "cast error", "type", errorType, "text", message)
		end
		if afterCast and message == SPELL_FAILED_LOW_CASTLEVEL then
			fishingSentAt = nil
			local skill = Learn(Refused)
			if skill then
				ns.toolkit:Trace(ns.module, "refused", "skill", skill, ns.toolkit:Place(ns.module))
				ns.RefreshButton()
			end
		end
	end,
}
ns.toolkit:EventFrame(ns.module, catchHandlers, { unit = { UNIT_SPELLCAST_SENT = "player" } })

-- The Classic tiers: every zone's base is one of these (docs/design.md, "The estimate").
local TIERS = { -70, -20, 55, 130, 205, 330 }
local NO_ESCAPE_GAP = 95
-- Casts land from base - 4, the first skill with any catch chance.
local CAST_MARGIN = 4
-- Hooks needed before the escape rate is trusted to place the base.
local RATE_HOOKS = 10
local CATCH_BONUS, PERCENT = 5, 100

local function CastFrom(base)
	return math.max(base - CAST_MARGIN, 1)
end

local function Fits(base, seen)
	if not seen then
		return true
	end
	local minimum = CastFrom(base)
	return (not seen.maxRefused or minimum > seen.maxRefused)
		and (not seen.minLanded or minimum <= seen.minLanded)
		and (not seen.maxEscape or base + NO_ESCAPE_GAP > seen.maxEscape)
end

-- Catch chance is skill - base + 5 percent, so many escapes put the skill near the minimum. Only a
-- bucket with both catches and escapes gives a rate inside that line; all catches or all escapes only
-- bound the base, which Fits already uses.
local function BaseFromRate(seen)
	local hooks, sum = 0, 0
	for bucket, counts in pairs(seen and seen.hooks or {}) do
		local n = counts[1] + counts[2]
		if counts[1] > 0 and counts[2] > 0 then
			local skill = bucket + BUCKET / 2
			sum = sum + n * (skill + CATCH_BONUS - PERCENT * counts[1] / n)
			hooks = hooks + n
		end
	end
	return hooks >= RATE_HOOKS and sum / hooks or nil
end

local function CommunityBase(zone, area)
	local levels = ns.FISHING_LEVELS
	if area and levels.areas[area] then
		return levels.areas[area]
	end
	return levels.zones[zone]
end

-- Nil when nothing is known.
function ns.FishingEstimate()
	local zone, area = Where()
	if not zone then
		return nil
	end
	local seen = ns.ZoneFishing(zone, area)
	local expected = CommunityBase(zone, area)
	local byRate = BaseFromRate(seen)
	local fitting = {}
	for _, base in ipairs(TIERS) do
		if Fits(base, seen) then
			table.insert(fitting, base)
		end
	end
	local target = byRate or expected
	local pick
	if target then
		local distance
		for _, base in ipairs(fitting) do
			local d = math.abs(base - target)
			if not distance or d < distance then
				pick, distance = base, d
			end
		end
	elseif #fitting == 1 and seen then
		pick = fitting[1]
	end
	if not pick then
		return nil
	end
	return { base = pick, minimum = CastFrom(pick), noEscape = pick + NO_ESCAPE_GAP }
end

local function StateAt(skill, base)
	if skill < CastFrom(base) then
		return "impossible"
	end
	return skill >= base + NO_ESCAPE_GAP and "easy" or "possible"
end

-- How the zone's fish fare against a skill: "impossible" below the cast minimum, "easy" when none get
-- away, else "possible"; nil while nothing known settles it. With no level to pick, every tier that fits
-- what was seen must agree.
local function FishingState(skill)
	local estimate = ns.FishingEstimate()
	if estimate then
		return StateAt(skill, estimate.base)
	end
	local seen = ns.ZoneFishing(Where())
	if not seen then
		return nil
	end
	local state
	for _, base in ipairs(TIERS) do
		if Fits(base, seen) then
			local here = StateAt(skill, base)
			if state and here ~= state then
				return nil
			end
			state = here
		end
	end
	return state
end
ns.FishingState = FishingState

-- Steps 1 to 4 (docs/design.md, "Fishing skill and messages"). The rank's name (Journeyman) is the spell's subtext, in
-- the player's language.
function ns.RankSpell()
	local ranks = ns.FISHING_RANKS
	for step = #ranks, 1, -1 do
		if C_SpellBook.IsSpellKnown(ranks[step], Enum.SpellBookSpellBank.Player) then
			return ranks[step]
		end
	end
end

-- With the pole on in a zone, once per zone each login, one line says how its fish fare, and whether the
-- best lure in the bags would help. Easy water is not worth a line.
local told = {}

-- The place a line is about: a subzone with a base of its own, else the zone. The key is text for an area, so
-- it never equals a map's.
local function Spot(zone, area)
	if OwnBase(area) then
		return "area" .. area, C_Map.GetAreaInfo(area)
	end
	return zone, C_Map.GetMapInfo(zone).name
end

local RANK = { impossible = 1, possible = 2, easy = 3 }
local function Announce()
	local zone, area = Where()
	local skill = ns.EffectiveSkill()
	local rank = ns.RankSpell()
	-- A character can wear a pole before learning Fishing, and then has no rank.
	if not (zone and skill and rank and ns.PoleEquipped()) then
		return
	end
	-- Just after login the player's map can still be the continent; wait for the zone's own map, which
	-- comes with the next ZONE_CHANGED_NEW_AREA.
	if not IsZoneMap(zone) then
		return
	end
	local place, name = Spot(zone, area)
	if told[place] then
		return
	end
	local state = FishingState(skill)
	local lure, bonus
	if not ns.LureOn() then
		lure, bonus = ns.FindLure()
	end
	local better = lure and FishingState(skill + bonus)
	local helps = better and state and RANK[better] > RANK[state]
	ns.toolkit:Trace(ns.module, "zone alert", "skill", skill, "state", state, "rank", rank,
		"lure", helps and lure or nil, ns.toolkit:Place(ns.module))
	if state == "easy" or not ns.charDB.chatAlerts then
		told[place] = true
		return
	end
	local voice = ns.voice.zone
	if not state then
		told[place] = true
		ns.toolkit:Say(ns.module, voice.unknown, name)
		return
	end
	-- A spell's subtext or an item's link can still be loading, so the line waits for what it names;
	-- already loaded, it runs at once.
	-- The player can turn alerts off, take the pole off or leave while it loads. The place counts as told
	-- only once the line is said, so it is still said on the way back.
	local function Wanted()
		local zoneNow, areaNow = Where()
		return not told[place] and ns.charDB.chatAlerts and ns.PoleEquipped() and zoneNow and Spot(zoneNow, areaNow) == place
	end
	local spell = Spell:CreateFromSpellID(rank)
	spell:ContinueOnSpellLoad(function()
		if not Wanted() then
			return
		elseif not helps then
			told[place] = true
			ns.toolkit:Say(ns.module, voice[state], name, spell:GetSpellSubtext())
			return
		end
		Item:CreateFromItemID(lure):ContinueOnItemLoad(function()
			if not Wanted() then
				return
			end
			told[place] = true
			ns.toolkit:Say(ns.module, voice[state .. "Lure"], name, spell:GetSpellSubtext(), ns.toolkit.ItemText(lure))
		end)
	end)
end

local AnnounceNextFrame = ns.toolkit:Coalesce(ns.module, Announce, nil, "zone alert")

local zoneHandlers = {
	PLAYER_ENTERING_WORLD = AnnounceNextFrame,
	ZONE_CHANGED_NEW_AREA = AnnounceNextFrame,
	-- A subzone with a base of its own is told apart from its zone.
	ZONE_CHANGED = AnnounceNextFrame,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			AnnounceNextFrame()
		end
	end,
}
ns.toolkit:EventFrame(ns.module, zoneHandlers)
