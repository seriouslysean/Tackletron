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
		("Casts this session: %d, bobber never soft-targeted: %d"):format(ns.casts.total, ns.casts.neverTargeted),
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

-- question pad choice: does a direction pressed while the choice key is held use its square, and is either release lost?
-- question pad bind: is a key rebound while it is held, or left to the game when it should be Tackletron's?
-- question bobber reach: is the bobber the soft target on every cast with the controller's reach on mouse and keyboard?
-- question back hold: does holding B come back as soon as a fight, menu or bar trigger ends?
-- question sound: does each lower, restore and options open and close leave the player's own volumes as set?
-- question catch: does a zone's level fit the skills fish are caught at?
-- question escape: does a zone's level fit the skills fish get away at?
-- question back press: does Back held past the ring equip the pole every time, and a shorter press never?
-- question test icon: was a mark in the log forced by Test Icon?
-- question fishing probe: does the client give a fishing level that changes with the zone?
-- question fishing clues: does what a zone shows before a cast predict its fishing tier?
-- question object seen: do gathering skills near the water line up with the zone's fishing tier?
-- question cast error: does the game ever name the fishing level a cast needs?
-- question pad: can GetBindingKey skip Tackletron's own overrides, so Interact's keys are read without clearing them?
local GAMEPAD_CONTEXT = Enum.BindingContext and Enum.BindingContext.GamepadModeInGameCore
local function PadState()
	local function Keys(action, context)
		return table.concat({ tostringall(GetBindingKey(action, nil, context)) }, ",")
	end
	return { "style", C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle(),
		"consoleport", C_AddOns.IsAddOnLoaded("ConsolePort"), "x", Keys("GAMEPADACTIONBUTTON5"),
		"x_pad", Keys("GAMEPADACTIONBUTTON5", GAMEPAD_CONTEXT), "left_mod", Keys("GAMEPADLEFTMOD", GAMEPAD_CONTEXT),
		"right_mod", Keys("GAMEPADRIGHTMOD", GAMEPAD_CONTEXT), "emulate_shift", GetCVar("GamePadEmulateShift"),
		"emulate_ctrl", GetCVar("GamePadEmulateCtrl"), "soft_interact", GetCVar("SoftTargetInteract"),
		"object_icon", GetCVar("SoftTargetIconGameObject"),
		"interact_keys", table.concat({ tostringall(GetBindingKey("INTERACTTARGET")) }, ","),
		"interact_keys_override", table.concat({ tostringall(GetBindingKey("INTERACTTARGET", true)) }, ","),
		"interact_keys_plain", Keys("INTERACTTARGET") }
end

local function LogPad()
	ns.module.log.working("pad", unpack(PadState(), 1, 26))
end
local LogPadNextFrame = toolkit:Coalesce(ns.module, LogPad, nil, "log pad")

-- Probes for a fishing level the client might give: read once per zone each session
-- (docs/design.md, "Not seen or measured").
local probed = {}
local function ProbeLevel(spellID)
	local zone = C_Map.GetBestMapForUnit("player")
	if not zone or probed[zone] then
		return
	end
	probed[zone] = true
	local line = ns.FishingSkillInfo() or {}
	-- Fishing is no recipe: the call may refuse the spell, which says no as well.
	local ok, gathering = pcall(C_TradeSkillUI and C_TradeSkillUI.GetGatheringOperationInfo or error, spellID)
	gathering = ok and gathering or {}
	ns.module.log.working("fishing probe", "spell", spellID, "min_level", line.minLevel, "step_cost",
		line.stepCost, "rank_cost", line.rankCost, "max_rank", line.maxRank, "max_difficulty", gathering.maxDifficulty,
		"base_skill", gathering.baseSkill, "bonus_skill", gathering.bonusSkill, toolkit:Place(ns.module))
end

-- Clues the game shows before a cast, logged to measure against the zone's fishing level (docs/design.md,
-- "Not seen or measured"): the map's level range, the hostile creatures and world objects looked at in the last two
-- minutes, and the quest log's levels.
-- UnitLevel gives -1 for a creature shown as "??", 10 or more levels above the player.
local CLUE_SECONDS = 120
local creatures = {}
local function SeeCreature(unit)
	if not UnitExists(unit) or UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then
		return
	end
	local level, guid = UnitLevel(unit), UnitGUID(unit)
	if toolkit.Readable(level) and toolkit.Readable(guid) and guid then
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
	if not (C_TooltipInfo and C_TooltipInfo.GetWorldCursor) then
		return
	end
	local data = C_TooltipInfo.GetWorldCursor()
	if not data or data.type ~= Enum.TooltipDataType.Object or not toolkit.Readable(data.guid) then
		return
	end
	local id = data.guid and tonumber((select(6, strsplit("-", data.guid)))) or data.id
	if not toolkit.Readable(id) or not id then
		return
	end
	objects[id] = GetTime()
	local zone, area = ns.Where()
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
		if toolkit.Readable(line.leftText) and line.leftText then
			text[#text + 1] = line.leftText
		end
	end
	ns.module.log.working("object seen", "id", id, "text", table.concat(text, " / "), toolkit:Place(ns.module))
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
		elseif info and toolkit.Readable(info.level) and info.level then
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
	local zone, area = ns.Where()
	local key = tostring(zone) .. ":" .. tostring(area)
	if not zone or clued[key] then
		return
	end
	clued[key] = true
	local mapMin, mapMax = C_Map.GetMapLevels(zone)
	local count, unknown, low, high = CreatureClues()
	local quests, questMin, questMax, zoneQuests, zoneQuestMin, zoneQuestMax = QuestClues()
	ns.module.log.working("fishing clues", "level", UnitLevel("player"), "skill", ns.EffectiveSkill(), "map_min",
		mapMin, "map_max", mapMax, "creatures", count, "creature_min", low, "creature_max", high, "creature_unknown",
		unknown, "objects", ObjectClues(), "quests", quests, "quest_min", questMin, "quest_max", questMax,
		"zone_quests", zoneQuests, "zone_quest_min", zoneQuestMin, "zone_quest_max", zoneQuestMax,
		toolkit:Place(ns.module))
end

-- A refusal comes with the game's one type for every failed cast, so only one right after a Fishing cast counts.
local CAST_SECONDS = 1
local castAt

-- Core.lua starts the log with these.
ns.workingEvents = {
	PLAYER_SOFT_INTERACT_CHANGED = function()
		if ns.IsHooking() then
			ns.module.log.working("bobber reach", "targeted", ns.BobberTargeted(), "range", GetCVar("SoftTargetInteractRange"),
				"arc", GetCVar("SoftTargetInteractArc"), "casts", ns.casts.total, "casts_untargeted", ns.casts.neverTargeted)
		end
	end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			-- A frame later, once Tackletron has set or removed its own values for the new hand.
			LogPadNextFrame()
		end
	end,
	INPUT_DEVICE_INTERFACE_TRANSITION = LogPadNextFrame,
	UNIT_SPELLCAST_SENT = function(unit, _, _, spellID)
		if unit == "player" then
			castAt = ns.IsFishingSpell(spellID) and GetTime() or nil
			if castAt then
				Clues()
			end
		end
	end,
	UNIT_SPELLCAST_CHANNEL_START = function(unit)
		local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
		if unit == "player" and ns.IsFishingSpell(spellID) then
			ProbeLevel(spellID)
		end
	end,
	UI_ERROR_MESSAGE = function(errorType, message)
		if castAt and GetTime() - castAt <= CAST_SECONDS and toolkit.Readable(message) then
			ns.module.log.working("cast error", "type", errorType, "text", message)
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
	PLAYER_ENTERING_WORLD = LogPad,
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
