-- Troubleshooting. The status command ships in every build, so a player's report carries the key, lure,
-- sound and cast values (toolkit docs/standards.md, "Commands"); the log, timings, probe and taint are for
-- working builds only. Nothing runs until a command does.
local addonName, ns = ...
local L = ns.L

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
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

ns.commands = ns.commands or {}
table.insert(ns.commands, { action = "status", label = L["Fishing Status"], button = L["Show"], description = L["Show your fishing key, cast and sound settings"],
	troubleshooting = true, run = Status })

--@debug@
-- A checkout turns on the toolkit's working-build helpers: Lua error popups and a line naming any
-- action the game blocks (toolkit docs/standards.md, "Working build helpers"). Stripped from releases.
toolkit:Time(ns.module, "load files", ns.loadStarted)

for name, label in pairs({ InitSettings = "settings", RefreshButton = "row refresh", UpdateSound = "sound",
	FindFood = "food search", FishingEstimate = "zone estimate", WatchFights = "fight driver" }) do
	ns[name] = ns.Timed(label, ns[name])
end

-- What the client reports for each usable consumable in the bags, to find game data that marks a lure
-- or Fishing food. Remove once detection is settled.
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

table.insert(ns.commands, { action = "probe", label = L["Fishing Food and Lure Data"], button = L["List"], description = L["List what the game reports for your fishing food and lures"],
	troubleshooting = true, run = Probe })

-- The toolkit's working-build log (toolkit docs/standards.md, "Working build helpers"): /boltgrip watch
-- on|off and /boltgrip log [all|clear], for every toolkit addon at once. While watching, each fishing moment is written with what it was decided
-- from: zone and subzone, effective skill, lure, pole, combat (owner 2026-11-25: "we have a lot of
-- passive logging ... share calls"). Stripped from releases.

local function Place()
	local zone = C_Map.GetBestMapForUnit("player")
	local info = ns.FishingSkillInfo()
	return ("map %s area %s, skill %s+%s temp %s, lure %s, pole %s, combat %s"):format(tostring(zone),
		tostring(ns.AreaID(zone)), tostring(info and info.rank), tostring(info and info.modifier),
		tostring(info and info.tempPoints),
		tostring(ns.LureOn()), tostring(ns.PoleEquipped()), tostring(InCombatLockdown()))
end

local function Note(what)
	toolkit:Log(ns.module, what .. " | " .. Place())
end

-- The controller facts that decide whether the pad's X can be borrowed, written to the log so they need
-- no typing on a Steam Deck.
local GAMEPAD_CONTEXT = 9
local function PadState()
	local function Keys(action, context)
		return table.concat({ tostringall(GetBindingKey(action, false, context)) }, " ")
	end
	-- Interact's keys with Tackletron's overrides on, asked each way: whether GetBindingKey can skip
	-- overrides decides if the keys can be read without clearing them first.
	return ("pad: style %s, ConsolePort %s, X %s / %s, left mod %s, right mod %s, emulate shift %s ctrl %s, "
		.. "soft interact %s, object icon %s, interact keys %s / checkOverride true %s / false %s"):format(tostring(C_InputInterfaceStyle and
		C_InputInterfaceStyle.GetCurrentStyle()), tostring(C_AddOns.IsAddOnLoaded("ConsolePort")),
		Keys("GAMEPADACTIONBUTTON5"), Keys("GAMEPADACTIONBUTTON5", GAMEPAD_CONTEXT),
		Keys("GAMEPADLEFTMOD", GAMEPAD_CONTEXT), Keys("GAMEPADRIGHTMOD", GAMEPAD_CONTEXT),
		tostring(GetCVar("GamePadEmulateShift")), tostring(GetCVar("GamePadEmulateCtrl")),
		tostring(GetCVar("SoftTargetInteract")), tostring(GetCVar("SoftTargetIconGameObject")),
		table.concat({ tostringall(GetBindingKey("INTERACTTARGET")) }, " "),
		table.concat({ tostringall(GetBindingKey("INTERACTTARGET", true)) }, " "), Keys("INTERACTTARGET"))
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
		Note(IsFishingLoot and (IsFishingLoot() and "fishing loot" or "other loot") or "loot")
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
			Note("main hand " .. tostring((GetInventoryItemID("player", INVSLOT_MAINHAND))))
			-- A frame later, once Tackletron has set or removed its own values for the new hand.
			RunNextFrame(function() toolkit:Log(ns.module, PadState()) end)
		end
	end,
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		RunNextFrame(function() toolkit:Log(ns.module, PadState()) end)
	end,
	PLAYER_ENTERING_WORLD = function()
		toolkit:Log(ns.module, PadState())
	end,
}

-- Started by Settings.lua once the saved data is ready.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
end
ns.StartWorkingLog = ns.Timed("working log start", ns.StartWorkingLog)

-- Chasing a blocked action in Blizzard's action bar code blamed on Tackletron (2026-11-25:
-- "ADDON_ACTION_BLOCKED Tackletron, OverrideActionBarButton3:SetAttribute()", from
-- ActionBarButtonEventsFrameMixin:OnEvent). Lists every value in the tables that code walks which an
-- addon wrote (issecurevariable), with the addon named, into the log. Remove once found.
local function Taint()
	local lines = {}
	local function Scan(label, t)
		if type(t) ~= "table" then
			return
		end
		for key in pairs(t) do
			local secure, owner = issecurevariable(t, key)
			if not secure then
				table.insert(lines, ("%s[%s] written by %s"):format(label, tostring(key), tostring(owner)))
			end
		end
	end
	for _, name in ipairs({ "ActionBarButtonEventsFrame", "ActionBarActionEventsFrame", "ActionBarButtonUpdateFrame",
		"OverrideActionBar", "PlayerCastingBarFrame", "HelpTip" }) do
		local secure, owner = issecurevariable(name)
		if not secure then
			table.insert(lines, ("global %s written by %s"):format(name, tostring(owner)))
		end
		local frame = _G[name]
		Scan(name, frame)
		Scan(name .. ".frames", type(frame) == "table" and frame.frames)
	end
	local found = #lines
	if found == 0 then
		lines[1] = "nothing written by an addon in those tables"
	end
	for _, line in ipairs(lines) do
		toolkit:Log(ns.module, "taint " .. line)
	end
	toolkit:Debug(("Taint scan: %d finding(s), in the log."):format(found))
end
table.insert(ns.commands, { action = "taint", label = "Action Bar Changes", button = "List", description = "List what changed the action bars",
	troubleshooting = true, run = Taint })

-- Once-only lines and tips are said once ever; a test of them needs them back.
local function ResetLines()
	for _, key in ipairs({ "padKeyTold", "soundTold", "keyTipDone", "combatTipDone" }) do
		ns.db[key] = nil
	end
	ns.ResetZoneAlerts()
	toolkit:Debug("Once-only lines, tips and zone alerts will show again.")
end
table.insert(ns.commands, { action = "resetlines", label = "Once-Only Lines and Tips", button = "Reset",
	description = "Show the once-only chat lines, tips and zone alerts again", troubleshooting = true, run = ResetLines })
--@end-debug@
