-- Troubleshooting commands. Shipped in every build and listed in the chat help, not on the settings page
-- (as other addons list theirs). Nothing runs until a command does.
local addonName, ns = ...

local toolkit = LibStub("JigBoltgripToolkit-1.0")

--@debug@
-- A checkout turns on the toolkit's working-build helpers: Lua error popups and a line naming any
-- action the game blocks (toolkit docs/standards.md, "Working build helpers"). Stripped from releases.
toolkit:EnableWorkingBuild()
--@end-debug@

-- The values that decide whether one key can cast and hook, in a copyable window.
local function Status()
	local keys = { GetBindingKey(ns.BINDING) }
	local lines = {
		"Tackletron " .. (C_AddOns.GetAddOnMetadata("Tackletron", "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Fishing spell name: " .. tostring(ns.FishingName()),
		"Key: " .. (#keys > 0 and table.concat(keys, ", ") or "not bound"),
		"Pole equipped: " .. tostring(ns.PoleEquipped()),
		"Lure on pole: " .. tostring(ns.LureOn()),
		"Lure wanted (a fish got away here since the last lure): " .. tostring(ns.ZoneNeedsLure()),
		"Next press: " .. tostring(ns.NextStep()):gsub("\n", " / "),
		"Line out (key hooks): " .. tostring(ns.IsHooking()),
		"Bobber soft-targeted: " .. tostring(ns.BobberTargeted()),
		"Sound lowered: " .. tostring(ns.SoundLowered()),
		("Casts this session: %d, bobber never in Interact Key range: %d"):format(ns.casts.total, ns.casts.outOfRange),
		"Channel: " .. tostring((UnitChannelInfo("player"))),
	}
	for _, cvar in ipairs({ "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc",
		"ActionButtonUseKeyDown", "Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume",
		"Sound_DialogVolume" }) do
		table.insert(lines, ("%s: %s (default %s)"):format(cvar, tostring(GetCVar(cvar)),
			tostring(GetCVarDefault(cvar))))
	end
	toolkit:ShowText("Tackletron status: select all, then copy", table.concat(lines, "\n"))
end

-- Temporary research aid (owner 2026-11-23: "we need to research a way to get it"): what the client
-- reports for each usable consumable in the bags, to find game data that marks a lure or a Fishing
-- food without a list. Remove once detection is settled.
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
	local skill = C_SkillInfo.GetSkillLineInfoByID(356)
	local fed = C_UnitAuras.GetPlayerAuraBySpellID(ns.WELL_FED)
	local lines = {
		"Tackletron probe, client " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Pole equipped: " .. tostring(ns.PoleEquipped()),
		"Fishing skill line: " .. (skill and Fields(skill) or "nil"),
		"Weapon enchant info: " .. table.concat({ tostringall(GetWeaponEnchantInfo()) }, ", "),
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
	toolkit:ShowText("Tackletron probe: select all, then copy", table.concat(lines, "\n"))
end

ns.commands = ns.commands or {}
table.insert(ns.commands, { action = "status", description = "Show the settings fishing depends on",
	troubleshooting = true, run = Status })
table.insert(ns.commands, { action = "probe", description = "Research: what the game reports for food and lures",
	troubleshooting = true, run = Probe })

--@debug@
-- The toolkit's working-build log (toolkit docs/standards.md, "Working build helpers"): /tackletron watch
-- on|off and log [all|clear]. While watching, each fishing moment is written with what it was decided
-- from: zone and subzone, effective skill, lure, pole, combat (owner 2026-11-25: "we have a lot of
-- passive logging ... share calls"). Stripped from releases.
local device = { addon = addonName, title = addonName, command = "tackletron" }

local function Place()
	local zone = C_Map.GetBestMapForUnit("player")
	local position = zone and C_Map.GetPlayerMapPosition(zone, "player")
	local areas = position and C_MapExplorationInfo.GetExploredAreaIDsAtPosition(zone, position)
	local info = C_SkillInfo.GetSkillLineInfoByID(356)
	return ("map %s area %s, skill %s+%s, lure %s, pole %s, combat %s"):format(tostring(zone),
		tostring(areas and areas[1]), tostring(info and info.rank), tostring(info and info.modifier),
		tostring(ns.LureOn()), tostring(ns.PoleEquipped()), tostring(InCombatLockdown()))
end

local function Note(what)
	toolkit:Log(device, what .. " | " .. Place())
end

local handlers = {
	UNIT_SPELLCAST_CHANNEL_START = function(unit)
		if unit == "player" then
			Note("line out")
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = function(unit)
		if unit == "player" then
			Note("line in")
		end
	end,
	LOOT_OPENED = function()
		Note(IsFishingLoot() and "fishing loot" or "other loot")
	end,
	UI_ERROR_MESSAGE = function(id, message)
		Note(("error %s: %s"):format(tostring(id), tostring(message)))
	end,
	UI_INFO_MESSAGE = function(id, message)
		Note(("info %s: %s"):format(tostring(id), tostring(message)))
	end,
	PLAYER_REGEN_DISABLED = function()
		Note("combat starts")
	end,
	PLAYER_REGEN_ENABLED = function()
		Note("combat ends")
	end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			Note("main hand " .. tostring(GetInventoryItemID("player", INVSLOT_MAINHAND)))
		end
	end,
}

for _, entry in ipairs(toolkit:WorkingBuildCommands(device)) do
	table.insert(ns.commands, entry)
end
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	toolkit:StartLog(device, TackletronDB, handlers)
end)
--@end-debug@
