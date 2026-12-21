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
