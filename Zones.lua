-- GPL-3.0 with additional terms under section 7: README.md, "License".

local _, ns = ...

-- What Tackletron has seen of each zone's fishing level; the client has no table of them (docs/data.md).
-- A catch or escape bounds the level, and is kept under the zone's uiMapID and the subzone's area ID,
-- since the game checks a subzone's own level first.
local BUCKET = 5
-- Loot that opens this soon after the line comes in counts as a catch when the client can't say so itself.
local CATCH_WINDOW = 1

-- Rank plus the client's own bonus figure (food shows there; whether the pole and lure do is still to
-- be measured in game).
function ns.EffectiveSkill()
	local info = ns.FishingSkillInfo()
	if not info then
		return nil
	end
	return (info.rank or 0) + (info.modifier or 0)
end

-- The subzone's area ID at the player's spot, or nil (inside an instance, or no position).
function ns.AreaID(zone)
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
	-- A landed cast at or below a refused skill proves that refusal wrong, and the newer fact stands.
	if seen.maxRefused and skill <= seen.maxRefused then
		seen.maxRefused = nil
	end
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
	ns.toolkit:Trace(ns.module, "refused", "map", zone, "skill", skill)
	Refused("zoneFishing", zone, skill)
	local area = ns.AreaID(zone)
	if area then
		Refused("areaFishing", area, skill)
	end
end

local function Record(caught)
	local zone, skill = C_Map.GetBestMapForUnit("player"), ns.EffectiveSkill()
	if not (zone and skill) then
		return
	end
	if caught then
		ns.toolkit:Trace(ns.module, "catch", "map", zone, "skill", skill)
	else
		ns.toolkit:Trace(ns.module, "escape", "map", zone, "skill", skill)
	end
	Note("zoneFishing", zone, skill, caught)
	local area = ns.AreaID(zone)
	if area then
		Note("areaFishing", area, skill, caught)
	end
end
ns.RecordHook = Record

-- What is known where the player stands, for the fishing button's tooltip: the subzone's own record
-- when there is one, else the zone's.
function ns.ZoneFishing()
	local zone = C_Map.GetBestMapForUnit("player")
	local area = ns.AreaID(zone)
	return area and ns.db.areaFishing and ns.db.areaFishing[area]
		or zone and ns.db.zoneFishing and ns.db.zoneFishing[zone]
end

local lineInAt
local catchHandlers = {
	UNIT_SPELLCAST_CHANNEL_STOP = function()
		lineInAt = GetTime()
	end,
	-- A catch when the client says this is fishing loot (IsFishingLoot, as Blizzard's LootFrame.lua asks),
	-- or, without that call, when it follows the line coming in.
	LOOT_OPENED = function()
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
	end,
}
--@debug@
ns.TimeHandlers(catchHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, catchHandlers, { unit = { UNIT_SPELLCAST_CHANNEL_STOP = "player" } })

-- The Classic tiers, sourced in docs/data.md; every zone's base is one of these.
local TIERS = { -70, -20, 55, 130, 205, 330 }
local NO_ESCAPE_GAP = 95
-- Casts land from base - 4, the first skill with any catch chance (docs/data.md).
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

-- Catch chance is skill - base + 5 percent, so many escapes put the skill near the minimum. Only a
-- bucket with both catches and escapes gives a rate inside that line; all catches or all escapes only
-- bound the base, which Fits already uses.
local function BaseFromRate(seen)
	local hooks, sum = 0, 0
	for bucket, counts in pairs(seen and seen.hooks or {}) do
		local n = counts[1] + counts[2]
		if counts[1] > 0 and counts[2] > 0 then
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
	local area = ns.AreaID(zone)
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
	local expected = CommunityBase(zone)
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
	return { base = pick, minimum = CastFrom(pick), noEscape = pick + NO_ESCAPE_GAP, seen = confirmed }
end
-- How the zone's fish fare against a skill: "impossible" below the cast minimum, "easy" when none get
-- away, else "possible"; nil while nothing known settles it. With no level to pick, every tier that fits
-- what was seen must agree.
local function StateAt(skill, base)
	if skill < CastFrom(base) then
		return "impossible"
	end
	return skill >= base + NO_ESCAPE_GAP and "easy" or "possible"
end

function ns.FishingState(skill)
	local estimate = ns.FishingEstimate()
	if estimate then
		return StateAt(skill, estimate.base)
	end
	local seen = ns.ZoneFishing()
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

-- Fishing's rank spells, steps 1 to 4: SpellEffect rows with Effect 118 (SKILL_STEP) and skill line 356
-- (wago.tools, build 71091). The rank's name (Journeyman) is the spell's subtext, in the player's language.
local RANK_SPELLS = { 7620, 7731, 7732, 18248 }
local function RankSpell()
	for step = #RANK_SPELLS, 1, -1 do
		if C_SpellBook.IsSpellKnown(RANK_SPELLS[step], Enum.SpellBookSpellBank.Player) then
			return RANK_SPELLS[step]
		end
	end
end

-- With the pole on in a zone, once per zone each login, one line says how its fish fare, and whether the
-- best lure in the bags would help. Easy water is not worth a line.
local told = {}
local RANK = { impossible = 1, possible = 2, easy = 3 }
local function Announce()
	local zone, skill = C_Map.GetBestMapForUnit("player"), ns.EffectiveSkill()
	if not (zone and skill and ns.PoleEquipped()) or told[zone] then
		return
	end
	-- Just after login the player's map can still be the continent; wait for the zone's own map, which
	-- comes with the next ZONE_CHANGED_NEW_AREA.
	local info = C_Map.GetMapInfo(zone)
	if not (info and info.mapType and info.mapType >= Enum.UIMapType.Zone) then
		ns.toolkit:Trace(ns.module, "zone alert wait", "map", zone)
		return
	end
	told[zone] = true
	local name = info.name
	local state = ns.FishingState(skill)
	local lure = not ns.LureOn() and ns.FindLure()
	local better = lure and ns.FishingState(skill + ns.LureBonus(lure))
	local helps = better and state and RANK[better] > RANK[state]
	local rank = RankSpell()
	ns.toolkit:Trace(ns.module, "zone alert", "map", zone, "skill", skill, "state", state, "rank", rank,
		"lure", helps and lure or nil)
	if state == "easy" or not ns.charDB.chatAlerts then
		return
	end
	local voice = ns.voice.zone
	if not state then
		ns.toolkit:Say(ns.module, voice.unknown, name)
		return
	end
	-- Whether Forever counts the rank spells as known is not proven in game; without one the line has no
	-- rank to name, and the trace above shows rank=-.
	if not rank then
		return
	end
	-- A spell's subtext can still be loading, so the line waits for it, as Blizzard's spellbook does
	-- (Blizzard_SpellBookItem.lua); already loaded, it runs at once.
	local spell = Spell:CreateFromSpellID(rank)
	spell:ContinueOnSpellLoad(function()
		if helps then
			ns.toolkit:Say(ns.module, voice[state .. "Lure"], name, spell:GetSpellSubtext(), ns.toolkit.ItemText(lure))
		else
			ns.toolkit:Say(ns.module, voice[state], name, spell:GetSpellSubtext())
		end
	end)
end
ns.AnnounceZone = Announce

local zoneHandlers = {
	PLAYER_ENTERING_WORLD = function() RunNextFrame(Announce) end,
	ZONE_CHANGED_NEW_AREA = function() RunNextFrame(Announce) end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			RunNextFrame(Announce)
		end
	end,
}
--@debug@
ns.TimeHandlers(zoneHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, zoneHandlers)
--@debug@
ns.MarkLoaded("Zones")
--@end-debug@
