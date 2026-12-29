local _, ns = ...

-- What Tackletron has seen of each zone's fishing level; the client has no table of them (docs/design.md,
-- "Zone levels"). A landed cast, a catch or an escape bounds the level, and is kept under the zone's uiMapID and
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
-- below the skill the cast was sent with: a lure or food can run out while the line is out.
local castSkill
local function Landed(seen, skill)
	skill = castSkill or skill
	seen.minLanded = math.min(seen.minLanded or skill, skill)
	-- A cast that worked at or below a refused skill proves that refusal wrong, and the newer fact stands.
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
	else
		counts[2] = counts[2] + 1
		seen.maxEscape = math.max(seen.maxEscape or skill, skill)
	end
end

-- A cast refused for low skill: the zone's minimum is above this skill.
local function Refused(seen, skill)
	seen.maxRefused = math.max(seen.maxRefused or skill, skill)
	-- A cast that worked at or below it was no measure of this water, and the newer fact stands.
	if seen.minLanded and skill >= seen.minLanded then
		seen.minLanded = nil
	end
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
	-- A cast that worked starts no record by itself for a subzone without its own base: it would hide the zone's, which
	-- says more.
	if area and (fact ~= Landed or OwnBase(area) or ns.db.areaFishing[area]) then
		fact(Seen("areaFishing", area), skill, ...)
	end
	return skill
end

function ns.RecordHook(caught)
	local skill = Learn(Note, caught)
	if not (skill and ns.module.log.WORKING) then
		return
	end
	if caught then
		ns.module.log.working("catch", "skill", skill, ns.toolkit:Place(ns.module))
	else
		ns.module.log.working("escape", "skill", skill, ns.toolkit:Place(ns.module))
	end
end

-- The Fishing channel starts only once the bobber is in the water (docs/design.md, "Zone levels").
function ns.RecordLanded()
	local skill = ns.EffectiveSkill()
	local before = skill and ns.FishingState(skill)
	Learn(Landed)
	if skill and ns.FishingState(skill) ~= before then
		ns.RefreshButton()
	end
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
			castSkill = ns.EffectiveSkill()
		end
	end,
	UI_ERROR_MESSAGE = function(_, message)
		if fishingSentAt and GetTime() - fishingSentAt <= REFUSAL_WINDOW and ns.toolkit.Readable(message)
			and message == SPELL_FAILED_LOW_CASTLEVEL then
			fishingSentAt = nil
			local skill = Learn(Refused)
			if skill then
				if ns.module.log.BETA then
					ns.module.log.beta("refused", "skill", skill, ns.toolkit:Place(ns.module))
				end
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

-- The base that best fits a record, or nil when nothing known picks one.
local function PickBase(seen, expected)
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
	return pick
end

local function LandsAt(skill, base)
	return skill >= CastFrom(base)
end

local function StateAt(skill, base)
	if not LandsAt(skill, base) then
		return "impossible"
	end
	return skill >= base + NO_ESCAPE_GAP and "easy" or "possible"
end

-- Ask, StateAt or LandsAt, of the level picked. With none to pick, every tier that fits what was seen must agree.
local function AnswerFrom(seen, expected, Ask, skill)
	local pick = PickBase(seen, expected)
	if pick then
		return Ask(skill, pick)
	elseif not seen then
		return nil
	end
	local answer
	for _, base in ipairs(TIERS) do
		if Fits(base, seen) then
			local here = Ask(skill, base)
			if answer ~= nil and here ~= answer then
				return nil
			end
			answer = here
		end
	end
	return answer
end

-- A subzone's own record comes first, and the zone's answers while that settles nothing, except for a subzone with a
-- base of its own.
local function AnswerHere(Ask, skill)
	local zone, area = Where()
	if not zone then
		return nil
	end
	local expected = CommunityBase(zone, area)
	local answer = AnswerFrom(ns.ZoneFishing(zone, area), expected, Ask, skill)
	if answer == nil and not OwnBase(area) then
		answer = AnswerFrom(ns.db.zoneFishing[zone], expected, Ask, skill)
	end
	return answer
end

-- How the zone's fish fare against a skill: "impossible" below the cast minimum, "easy" when none get
-- away, else "possible"; nil while nothing known settles it.
local function FishingState(skill)
	return AnswerHere(StateAt, skill)
end
ns.FishingState = FishingState

-- Whether a cast lands here at a skill; nil while nothing known settles it. It can be settled where the state isn't.
function ns.CastLands(skill)
	return AnswerHere(LandsAt, skill)
end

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
	-- Where the cast is refused, a lure that lands it helps, though not all known of the water says what gets away then.
	local helps = better and state and RANK[better] > RANK[state] or lure and state == "impossible" and ns.CastLands(skill + bonus)
	if ns.module.log.BETA then
		ns.module.log.beta("zone alert", "skill", skill, "state", state, "rank", rank,
			"lure", helps and lure or nil, ns.toolkit:Place(ns.module))
	end
	if state == "easy" or not ns.options.chatAlerts then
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
		return not told[place] and ns.options.chatAlerts and ns.PoleEquipped() and zoneNow and Spot(zoneNow, areaNow) == place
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
