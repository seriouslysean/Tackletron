-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- The debug block is kept in every beta and release, whose log keeps only listed lines and which has
-- none of these commands (toolkit docs/rules.md, "Tester build").
local addonName, ns = ...

local toolkit = ns.toolkit

--@debug@
-- What a report needs of Tackletron; the kit writes it as one state line.
ns.module.state = function()
	local skill = ns.FishingSkillInfo()
	local _, step = ns.NextStep()
	return "key", table.concat({ GetBindingKey(ns.BINDING) }, ","), "fishing_key", ns.fishingKey, "pole", ns.PoleEquipped(),
		"lure", ns.LureOn(), "lure_wanted", ns.ZoneNeedsLure(), "next", step, "line_out", ns.IsHooking(),
		"bobber", ns.BobberTargeted(), "sound_lowered", ns.SoundLowered(), "casts", ns.casts.total,
		"casts_far", ns.casts.outOfRange, "skill", skill and skill.rank, "mod", skill and skill.modifier
end
ns.module.stateCVars = { "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc", "ActionButtonUseKeyDown",
	"Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
-- A wrong fishing level is found from these lines with the zone; a weapon left off, from the swap lines.
ns.module.testerFacts = { place = true }
ns.module.testerKeep = { catch = true, escape = true, refused = true, ["zone alert"] = true, swap = true, ["swap skipped"] = true }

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
	for _, cvar in ipairs(ns.module.stateCVars) do
		table.insert(lines, ("%s: %s (default %s)"):format(cvar, tostring(GetCVar(cvar)),
			tostring(GetCVarDefault(cvar))))
	end
	toolkit:ShowText(addonName .. " status: select all, then copy", table.concat(lines, "\n"))
end

table.insert(ns.commands, { action = "status", label = "Fishing Status", button = SHOW, description = "Show your fishing key, cast and sound settings",
	troubleshooting = true, run = Status })

toolkit:Time(ns.module, "load files", ns.loadStarted)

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

table.insert(ns.commands, { action = "probe", label = "Fishing Food and Lure Data", button = "List", description = "List what the game reports for your fishing food and lures",
	troubleshooting = true, run = Probe })

-- What each fishing moment was decided from, as the log's pairs.
local function Facts()
	local info = ns.FishingSkillInfo()
	return "skill", info and info.rank, "mod", info and info.modifier, "temp", info and info.tempPoints, "lure", ns.LureOn(),
		"pole", ns.PoleEquipped(), "combat", InCombatLockdown(), toolkit:Place(ns.module)
end

-- question pad choice: does a direction pressed while the choice key is held use its square, and is either release lost?
-- question pad bind: is a key rebound while it is held, or left to the game when it should be ours?
-- question bobber reach: is the bobber the soft target on every cast with the controller's reach on mouse and keyboard?
-- question pad: can GetBindingKey skip Tackletron's own overrides, so Interact's keys are read without clearing them?
local GAMEPAD_CONTEXT = 9
local function PadState()
	local function Keys(action, context)
		return table.concat({ tostringall(GetBindingKey(action, false, context)) }, ",")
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
	toolkit:Trace(ns.module, "pad", unpack(PadState(), 1, 26))
end
local LogPadNextFrame = toolkit:Coalesce(ns.module, LogPad, nil, "log pad")

local handlers = {
	UNIT_SPELLCAST_CHANNEL_START = function(unit)
		if unit == "player" then
			toolkit:Trace(ns.module, "line out", Facts())
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = function(unit)
		if unit == "player" then
			toolkit:Trace(ns.module, "line in", "casts", ns.casts.total, "casts_far", ns.casts.outOfRange, Facts())
		end
	end,
	LOOT_OPENED = function()
		toolkit:Trace(ns.module, "loot", "fishing", IsFishingLoot(), Facts())
	end,
	UI_ERROR_MESSAGE = function(id, message)
		toolkit:Trace(ns.module, "ui error", "id", id, "message", message, Facts())
	end,
	UI_INFO_MESSAGE = function(id, message)
		toolkit:Trace(ns.module, "ui info", "id", id, "message", message, Facts())
	end,
	PLAYER_SOFT_INTERACT_CHANGED = function()
		if ns.IsHooking() then
			toolkit:Trace(ns.module, "bobber reach", "targeted", ns.BobberTargeted(), "range", GetCVar("SoftTargetInteractRange"),
				"arc", GetCVar("SoftTargetInteractArc"), "casts", ns.casts.total, "casts_far", ns.casts.outOfRange)
		end
	end,
	PLAYER_REGEN_DISABLED = function()
		toolkit:Trace(ns.module, "combat start", Facts())
	end,
	PLAYER_REGEN_ENABLED = function()
		toolkit:Trace(ns.module, "combat end", Facts())
	end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			toolkit:Trace(ns.module, "main hand", "id", (GetInventoryItemID("player", INVSLOT_MAINHAND)), Facts())
			-- A frame later, once Tackletron has set or removed its own values for the new hand.
			LogPadNextFrame()
		end
	end,
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		LogPadNextFrame()
	end,
	PLAYER_ENTERING_WORLD = function()
		LogPad()
	end,
}

-- Core.lua starts it at login, once the saved data is ready.
function ns.StartWorkingLog()
	toolkit:StartLog(ns.module, ns.db, handlers)
end

-- question taint: which addon wrote a value Blizzard's action bar dispatch reads (PingableType.lua, ActionButton.lua)?
-- question taint scan: did a scan of those tables find any such value?
-- A blocked OverrideActionBarButton3:SetAttribute() was blamed on Tackletron, which touches no action bar.
local function Taint()
	local found = 0
	local function Scan(label, t)
		if type(t) ~= "table" then
			return
		end
		for key in pairs(t) do
			local secure, owner = issecurevariable(t, key)
			if not secure then
				found = found + 1
				toolkit:Trace(ns.module, "taint", "table", label, "key", tostring(key), "owner", owner)
			end
		end
	end
	for _, name in ipairs({ "ActionBarButtonEventsFrame", "ActionBarActionEventsFrame", "ActionBarButtonUpdateFrame",
		"OverrideActionBar", "PlayerCastingBarFrame" }) do
		local secure, owner = issecurevariable(name)
		if not secure then
			found = found + 1
			toolkit:Trace(ns.module, "taint", "global", name, "owner", owner)
		end
		local frame = _G[name]
		Scan(name, frame)
		Scan(name .. ".frames", type(frame) == "table" and frame.frames)
	end
	toolkit:Trace(ns.module, "taint scan", "found", found)
	toolkit:Debug(("Taint scan: %d finding(s), in the log."):format(found))
end
table.insert(ns.commands, { action = "taint", label = "Action Bar Changes", button = "List", description = "List what changed the action bars",
	troubleshooting = true, run = Taint })

-- Candidate icons for the weapon square, each from the game itself, and what Blizzard's own bars show for
-- leaving or dismissing. Each run puts the next one on the square. Remove once the icon is settled.
local DISMISS_PET_SPELL = 2641 -- Dismiss Pet, the hunter's
local FISHING_POLE_ITEM = 6256 -- Fishing Pole
local function IconCandidates()
	local leave = MainMenuBarVehicleLeaveButton
	local possess = GetPossessInfo and POSSESS_CANCEL_SLOT and GetPossessInfo(POSSESS_CANCEL_SLOT)
	return {
		{ name = "Your weapon (now)" },
		{ name = "Pet bar Dismiss (PET_DISMISS_TEXTURE)", texture = PET_DISMISS_TEXTURE },
		{ name = "Hunter's Dismiss Pet spell", texture = C_Spell.GetSpellTexture(DISMISS_PET_SPELL) },
		{ name = "Fishing Pole item", texture = C_Item.GetItemIconByID(FISHING_POLE_ITEM) },
		{ name = "Pad Back slot (red exit)", atlas = ns.EXIT_ICON },
		{ name = "Vehicle leave arrow (MainMenuBarVehicleLeaveButton)",
			texture = leave and leave:GetNormalTexture() and leave:GetNormalTexture():GetTexture() },
		possess and { name = "Possess bar cancel (GetPossessInfo)", texture = possess } or nil,
	}
end

local iconPick = 1
local function Icons()
	local candidates = IconCandidates()
	iconPick = iconPick % #candidates + 1
	local pick = candidates[iconPick]
	ns.iconPreview = (pick.texture or pick.atlas) and pick or nil
	ns.RefreshButton()
	local lines = { addonName .. " icons: run again for the next one on the weapon square", "" }
	for index, candidate in ipairs(candidates) do
		table.insert(lines, ("%s %d. %s: %s"):format(index == iconPick and ">" or " ", index, candidate.name,
			tostring(candidate.atlas or candidate.texture or "-")))
	end
	toolkit:Trace(ns.module, "icon preview", "pick", iconPick, "texture", pick.atlas or pick.texture)
	toolkit:ShowText(addonName .. " icons: select all, then copy", table.concat(lines, "\n"))
end
table.insert(ns.commands, { action = "icons", label = "Weapon Square Icons", button = "Next",
	description = "Try the next weapon square icon, list Blizzard's", troubleshooting = true, run = Icons })
--@end-debug@
