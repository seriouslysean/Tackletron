local _, ns = ...

-- What Tackletron has seen of each zone's fishing level, learned from hooks (owner 2026-11-25: "Learn
-- first, share later"). The game keeps zone levels on the server; the client has no table of them.
-- On Classic-era rules as rebuilt by the emulators (vmangos GameObject.cpp, case
-- GAMEOBJECT_TYPE_FISHINGNODE), a catch at effective skill s means the zone's minimum is at most s, and
-- an escape means its no-escape level is above s. Kept as facts, never guessed into a level:
-- TackletronDB.zoneFishing[uiMapID] = { minCatch, maxEscape, hooks = { [bucket] = { catches, escapes } } },
-- skill in 5-point buckets so the counts can later be pooled between players.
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

local function Record(caught)
	local zone, skill = C_Map.GetBestMapForUnit("player"), ns.EffectiveSkill()
	if not (zone and skill) then
		return
	end
	ns.db.zoneFishing = ns.db.zoneFishing or {}
	local seen = ns.db.zoneFishing[zone] or { hooks = {} }
	ns.db.zoneFishing[zone] = seen
	local bucket = math.floor(skill / BUCKET) * BUCKET
	local counts = seen.hooks[bucket] or { 0, 0 }
	seen.hooks[bucket] = counts
	if caught then
		counts[1] = counts[1] + 1
		seen.minCatch = math.min(seen.minCatch or skill, skill)
	else
		counts[2] = counts[2] + 1
		seen.maxEscape = math.max(seen.maxEscape or skill, skill)
	end
end
ns.RecordHook = Record

-- What is known of the zone the player is in, for the fishing button's tooltip.
function ns.ZoneFishing()
	local zone = C_Map.GetBestMapForUnit("player")
	return zone and ns.db.zoneFishing and ns.db.zoneFishing[zone]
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
