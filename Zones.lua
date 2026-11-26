local _, ns = ...
local L = LibStub("AceLocale-3.0"):GetLocale("Tackletron")

-- What Tackletron has seen of each zone's fishing level, learned from hooks (owner 2026-11-25: "Learn
-- first, share later"). The game keeps zone levels on the server; the client has no table of them.
-- On Classic-era rules as rebuilt by the emulators (vmangos GameObject.cpp, case
-- GAMEOBJECT_TYPE_FISHINGNODE), a catch at effective skill s means the zone's minimum is at most s, and
-- an escape means its no-escape level is above s. Kept as facts, never guessed into a level:
-- TackletronDB.zoneFishing[uiMapID] = { minCatch, minLanded, maxEscape, maxRefused, hooks = { [bucket] = { catches, escapes } } },
-- skill in 5-point buckets so the counts can later be pooled between players. The server looks a
-- subzone's own level up first, then the zone's (same emulator code), so each hook is kept twice: under
-- the zone's uiMapID and under the subzone's area ID, read by position as Recipe Vacuum does
-- (C_MapExplorationInfo.GetExploredAreaIDsAtPosition), in TackletronDB.areaFishing.
local FISHING_SKILL_LINE = 356
local BUCKET = 5
-- Loot that opens this soon after the line comes in counts as a catch when the client can't say so itself.
local CATCH_WINDOW = 1

-- Rank plus the client's own bonus figure (food shows there; whether the pole and lure do is still to
-- be measured in game).
function ns.EffectiveSkill()
	local info = C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
	if not info then
		return nil
	end
	return (info.rank or 0) + (info.modifier or 0)
end

-- The subzone's area ID at the player's spot, or nil (inside an instance, or no position).
local function AreaID(zone)
	local position = zone and C_Map.GetPlayerMapPosition(zone, "player")
	local areas = position and C_MapExplorationInfo.GetExploredAreaIDsAtPosition(zone, position)
	return areas and areas[1]
end

local function Note(store, id, skill, caught)
	ns.db[store] = ns.db[store] or {}
	local seen = ns.db[store][id] or { hooks = {} }
	ns.db[store][id] = seen
	local bucket = math.floor(skill / BUCKET) * BUCKET
	local counts = seen.hooks[bucket] or { 0, 0 }
	seen.hooks[bucket] = counts
	-- On Forever a cast below the minimum is refused, so any hook, catch or escape, means the minimum is
	-- at or below this skill.
	seen.minLanded = math.min(seen.minLanded or skill, skill)
	if caught then
		counts[1] = counts[1] + 1
		seen.minCatch = math.min(seen.minCatch or skill, skill)
	else
		counts[2] = counts[2] + 1
		seen.maxEscape = math.max(seen.maxEscape or skill, skill)
	end
end

-- A cast refused for low skill: the zone's minimum is above this skill.
local function Refused(store, id, skill)
	ns.db[store] = ns.db[store] or {}
	local seen = ns.db[store][id] or { hooks = {} }
	ns.db[store][id] = seen
	seen.maxRefused = math.max(seen.maxRefused or skill, skill)
end

function ns.RecordRefusal()
	local zone, skill = C_Map.GetBestMapForUnit("player"), ns.EffectiveSkill()
	if not (zone and skill) then
		return
	end
	ns.Trace(("refused at %d in map %d"):format(skill, zone))
	Refused("zoneFishing", zone, skill)
	local area = AreaID(zone)
	if area then
		Refused("areaFishing", area, skill)
	end
end

local function Record(caught)
	local zone, skill = C_Map.GetBestMapForUnit("player"), ns.EffectiveSkill()
	if not (zone and skill) then
		return
	end
	ns.Trace(("%s at %d in map %d"):format(caught and "catch" or "escape", skill, zone))
	Note("zoneFishing", zone, skill, caught)
	local area = AreaID(zone)
	if area then
		Note("areaFishing", area, skill, caught)
	end
end
ns.RecordHook = Record

-- What is known where the player stands, for the fishing button's tooltip: the subzone's own record
-- when there is one, else the zone's.
function ns.ZoneFishing()
	local zone = C_Map.GetBestMapForUnit("player")
	local area = AreaID(zone)
	return area and ns.db.areaFishing and ns.db.areaFishing[area]
		or zone and ns.db.zoneFishing and ns.db.zoneFishing[zone]
end

local lineInAt
local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:RegisterEvent("LOOT_OPENED")
events:SetScript("OnEvent", function(_, event)
	if event == "UNIT_SPELLCAST_CHANNEL_STOP" then
		lineInAt = GetTime()
		return
	end
	-- LOOT_OPENED: a catch when the client says this is fishing loot (IsFishingLoot, as Blizzard's
	-- LootFrame.lua asks), or, without that call, when it follows the line coming in.
	local fishing
	if IsFishingLoot then
		fishing = IsFishingLoot()
	else
		fishing = ns.IsHooking() or (lineInAt and GetTime() - lineInAt <= CATCH_WINDOW)
	end
	if fishing then
		lineInAt = nil
		Record(true)
	end
end)

-- The fishing levels the player sees, by the "Fishing Sources" cards (owner 2026-11-25: "One setting,
-- like Recipe Vacuum", default "Include Community Data"): only what this player has seen, or that plus
-- the community's table (Data/FishingLevels.lua, generated), always marked as expected and replaced by
-- what is seen. Shared data from other players is the next step and will sit between the two.
-- The toolkit's source levels and cards (lib.SOURCE_LEVEL, lib:SourceCards), shared with Recipe Vacuum's
-- "Recipe Sources" (owner 2026-11-25: "We need to follow the card style and how vacuum does it"). Friends
-- (shared fishing levels) has no text until sharing is built, so its card is left out. Worded as
-- Recipe Vacuum's cards are (its Core.lua ns.levelText): "Tracks only what you see for yourself.",
-- "Also tracks ...".
local SOURCE_LEVEL = LibStub("JigBoltgripToolkit-1.0").SOURCE_LEVEL
ns.LEVELS_OWN, ns.LEVELS_COMMUNITY = SOURCE_LEVEL.SELF, SOURCE_LEVEL.PUBLIC
ns.LEVEL_CARDS = {
	what = L["the zone Fishing levels"],
	public = L["each zone's known Fishing level"],
	openings = false, -- owner 2026-11-25: "Game terms, no range opening"
}

-- The Classic tiers (cmangos skill_fishing_base_level); every zone's base is one of these.
local TIERS = { -70, -20, 55, 130, 205, 330 }
local NO_ESCAPE_GAP = 95
-- Forever refuses the cast below base - 4, the first skill with a catch chance above zero (WCLBox's
-- Forever fishing page lists "From 51 / 126 / 201 / 326"; it fits every refusal and landed cast seen
-- 2026-11-25). Unverified at the edge.
local CAST_MARGIN = 4
-- Hooks needed before the escape rate is trusted to place the base.
local RATE_HOOKS = 10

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

-- Where the base sits by the escape rate: catch chance is skill - base + 5 percent (emulator rule), so
-- many escapes mean the skill is close to the minimum (owner 2026-11-25: "If fish get away, it's also a
-- good signal we're close to the lower bound").
local function BaseFromRate(seen)
	local hooks, sum = 0, 0
	for bucket, counts in pairs(seen and seen.hooks or {}) do
		local n = counts[1] + counts[2]
		if n > 0 then
			local skill = bucket + 2.5
			sum = sum + n * (skill + 5 - 100 * counts[1] / n)
			hooks = hooks + n
		end
	end
	return hooks >= RATE_HOOKS and sum / hooks or nil
end

-- The community's base where the player stands: the subzone's own value for the five subzones that
-- differ from their zone, else the zone's.
local function CommunityBase(zone)
	local levels = ns.FISHING_LEVELS
	if not levels then
		return nil
	end
	local area = AreaID(zone)
	if area and levels.areas[area] then
		return levels.areas[area]
	end
	-- Unexplored spots give no area ID; the subzone's name, compared with each override's own name from
	-- game data (both localized by the client), finds it instead.
	local subzone = GetSubZoneText()
	for id, base in pairs(levels.areas) do
		if subzone ~= "" and C_Map.GetAreaInfo(id) == subzone then
			return base
		end
	end
	return levels.zones[zone]
end

-- The fishing level where the player stands: { minimum, noEscape, seen } where seen is true when the
-- player's own hooks confirm or placed it, or nil when nothing is known.
function ns.FishingEstimate()
	local zone = C_Map.GetBestMapForUnit("player")
	if not zone then
		return nil
	end
	local seen = ns.ZoneFishing()
	local expected = ns.db.fishingLevels == ns.LEVELS_COMMUNITY and CommunityBase(zone) or nil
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
	local confirmed = seen and (seen.maxRefused or seen.minLanded or seen.maxEscape) ~= nil
	return { minimum = CastFrom(pick), noEscape = pick + NO_ESCAPE_GAP, seen = confirmed }
end
