-- A working build's own commands, probes and lines; no player's build loads this file (toolkit docs/rules.md, "Development code").
local addonName, ns = ...

local toolkit = ns.toolkit

-- The values that decide whether one key can cast and hook, in a copyable window.
local function Status()
	local keys = { GetBindingKey(ns.BINDING) }
	local lines = {
		addonName .. " " .. (C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Fishing spell name: " .. tostring(ns.FishingName()),
		"Key: " .. (#keys > 0 and table.concat(keys, ", ") or "not bound"),
		"Pole equipped: " .. tostring(ns.PoleEquipped()),
		"Lure on pole: " .. tostring(ns.LureOn()),
		"Lure wanted (a fish got away since the last lure, or a lure makes a refused cast land): " .. tostring(ns.ZoneNeedsLure()),
		"Next press: " .. tostring(ns.NextStep()):gsub("\n", " / "),
		"Line out (key hooks): " .. tostring(ns.IsHooking()),
		"Bobber soft-targeted: " .. tostring(ns.BobberTargeted()),
		"Sound lowered: " .. tostring(ns.SoundLowered()),
		"Channel: " .. tostring((UnitChannelInfo("player"))),
	}
	for _, cvar in ipairs(ns.module.stateCVars) do
		table.insert(lines, ("%s: %s (default %s)"):format(cvar, tostring(GetCVar(cvar)),
			tostring(GetCVarDefault(cvar))))
	end
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

table.insert(ns.commands, { action = "status", label = "Fishing Status", button = SHOW, description = "Show your fishing key, cast and sound settings",
	troubleshooting = true, run = Status })

-- What the client reports for each usable consumable in the bags: finds game data that marks a lure
-- or Fishing food.
local function Fields(value)
	local parts = {}
	for key, field in pairs(value) do
		if type(field) == "table" then
			-- Colors say nothing here.
			if not tostring(key):find("Color$") then
				table.insert(parts, ("%s={%s}"):format(tostring(key), Fields(field)))
			end
		else
			table.insert(parts, ("%s=%s"):format(tostring(key), tostring(field)))
		end
	end
	table.sort(parts)
	return table.concat(parts, " ")
end

local function Probe()
	local skill = ns.FishingSkillInfo()
	local fed = C_UnitAuras.GetPlayerAuraBySpellID(ns.WELL_FED)
	local lines = {
		addonName .. " probe, client " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Pole equipped: " .. tostring(ns.PoleEquipped()),
		"Fishing skill line: " .. (skill and Fields(skill) or "nil"),
		"Lure on the pole: " .. (C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND) and
			Fields(C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)) or "none"),
		"Well Fed aura: " .. (fed and Fields(fed) or "not on"),
	}
	local seen = {}
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID or 0)
			local _, spellID = C_Item.GetItemSpell(itemID or 0)
			if itemID and spellID and classID == Enum.ItemClass.Consumable and not seen[itemID] then
				seen[itemID] = true
				table.insert(lines, "")
				table.insert(lines, ("item %d %s: subclass %s, use spell %d, item usable %s, spell usable %s, helpful %s, triggered spell %s")
					:format(itemID, tostring(C_Item.GetItemNameByID(itemID)), tostring(subclassID), spellID,
						tostring(C_Item.IsUsableItem(itemID)), tostring(C_Spell.IsSpellUsable(spellID)),
						tostring(C_Item.IsHelpfulItem(itemID)),
						tostring(C_Item.GetFirstTriggeredSpellForItem(itemID, C_Item.GetItemQualityByID(itemID) or 1))))
				local tooltip = C_TooltipInfo.GetBagItem(bag, slot)
				for index, line in ipairs(tooltip and tooltip.lines or {}) do
					table.insert(lines, ("  line %d: %s"):format(index, Fields(line)))
				end
			end
		end
	end
	toolkit:ShowText(addonName .. " probe: select all, then copy", table.concat(lines, "\n"))
end

table.insert(ns.commands, { action = "probe", label = "Fishing Food and Lure Data", button = "List", description = "List what the game reports for your fishing food and lures",
	troubleshooting = true, run = Probe })

-- question pad bind: is a key rebound while it is held, or left to the game when it should be Tackletron's?
-- question sound: does each lower, restore and options open and close leave the player's own volumes as set?
-- question catch: does a zone's level fit the skills fish are caught at?
-- question escape: does a zone's level fit the skills fish get away at?
-- question test icon: was a mark in the log forced by Test Icon?
-- question hidden values: in a dungeon, does the client hide the bobber or the channel, and does the key still hook?
-- question cast pick: with an NPC selected, does the bobber take the pick, and does the key hook it?
-- question zone record: does a lure that runs out with the line out leave the lowest skill a cast landed at alone?

-- What the client hides of a cast, never the values: read as each soft target comes, since the bobber is gone when the
-- line comes in. The first game object's answers stand. Not limited to Fishing, whose spell ID may be what is hidden.
local cast
local function Hidden(value)
	return toolkit.Readable(value) and "readable" or value ~= nil and "secret" or "none"
end

-- What holds the pick while the line is out: its kind and ID, never a name.
local function LogPick()
	if cast then
		local kind, id = toolkit.GUID(UnitGUID("softinteract"))
		local selected = UnitIsUnit("softinteract", "target")
		if not toolkit.Readable(selected) then
			selected = Hidden(selected)
		end
		ns.module.log.working("cast pick", "kind", kind or Hidden(UnitGUID("softinteract")), "id", id, "is_target",
			selected, "has_target", UnitExists("target"),
			"in_reach", UnitIsInInteractRange("softinteract"), "match_locked", (GetCVar("SoftTargetMatchLocked")))
	end
end

local function ReadCast()
	LogPick()
	if cast and not cast.object then
		cast.guid, cast.object = Hidden(UnitGUID("softinteract")), UnitIsGameObject("softinteract")
		cast.hooking, cast.bobber = ns.IsHooking(), ns.BobberTargeted()
	end
end

-- The zone's record once the catch or escape is counted.
local RECORD_SECONDS = 2
local LogRecord = toolkit:Coalesce(ns.module, function()
	local seen = ns.db.zoneFishing[C_Map.GetBestMapForUnit("player")] or {}
	ns.module.log.working("zone record", "skill_now", ns.EffectiveSkill(), "min_landed", seen.minLanded, "max_refused",
		seen.maxRefused, "max_escape", seen.maxEscape, toolkit:Place(ns.module))
end, RECORD_SECONDS, "zone record")

-- Core.lua starts the log with these.
ns.workingEvents = {
	PLAYER_SOFT_INTERACT_CHANGED = ReadCast,
	UNIT_SPELLCAST_CHANNEL_START = function(unit)
		if unit == "player" and ns.PoleEquipped() then
			cast = { channel = Hidden((select(8, UnitChannelInfo("player")))) }
			ReadCast()
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = function(unit)
		if unit == "player" and cast then
			ns.module.log.working("hidden values", "guid", cast.guid, "channel", cast.channel, "object", cast.object,
				"line_out", cast.hooking, "bobber", cast.bobber, toolkit:Place(ns.module))
			cast = nil
			LogRecord()
		end
	end,
}

-- Test Icon forces the button's zone answer, so "Low" and the refused shade can be judged in any water.
ns.testIconSection = { heading = "Working Build", place = "working", rows = {
	{ kind = "choice", key = "testIcon", label = "Test Icon", default = "off",
		tooltip = "Show the button's zone mark in any water.",
		onChange = function(value)
			ns.RefreshButton()
			ns.module.log.working("test icon", "state", value)
		end,
		values = {
			{ value = "off", label = "Off" },
			{ value = "possible", label = "Warning" },
			{ value = "impossible", label = "Refused" },
		} },
} }
