-- Troubleshooting commands. Shipped in every build and listed in the chat help, not on the settings page
-- (as other addons list theirs). Nothing runs until a command does.
local _, ns = ...

local toolkit = LibStub("JigBoltgripToolkit-1.0")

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
table.insert(ns.commands, { action = "status", description = "Show the key, fishing and interact settings Tackletron uses",
	troubleshooting = true, run = Status })
table.insert(ns.commands, { action = "probe", description = "Research: what the client reports for the consumables in your bags",
	troubleshooting = true, run = Probe })

-- Temporary: sample chat lines with the NPC speech color's hue turned by a few degrees, on the whole
-- line and on the name alone, so the owner can judge a per-addon tint in the real chat window
-- (owner 2026-11-24: "each bot should work from a base and move slightly away by degrees"). Remove once
-- the tint is decided.
local TINT_DEGREES = { -30, -20, -10, 0, 10, 20, 30 }

local function TurnHue(r, g, b, degrees)
	local high, low = math.max(r, g, b), math.min(r, g, b)
	local span = high - low
	if span == 0 then
		return r, g, b
	end
	local hue
	if high == r then
		hue = ((g - b) / span) % 6
	elseif high == g then
		hue = (b - r) / span + 2
	else
		hue = (r - g) / span + 4
	end
	hue = (hue * 60 + degrees) % 360 / 60
	local x = span * (1 - math.abs(hue % 2 - 1))
	local sector = math.floor(hue)
	local parts = ({ { span, x, 0 }, { x, span, 0 }, { 0, span, x }, { 0, x, span }, { x, 0, span }, { span, 0, x } })[sector + 1]
	return parts[1] + low, parts[2] + low, parts[3] + low
end
ns.TurnHue = TurnHue

local function Tint()
	local base = ChatTypeInfo.MONSTER_SAY
	local sample = ns.voice.lureMode[ns.LURE_NEEDED]
	for _, degrees in ipairs(TINT_DEGREES) do
		local r, g, b = TurnHue(base.r, base.g, base.b, degrees)
		DEFAULT_CHAT_FRAME:AddMessage(("%s: %s (whole line, %+d)"):format(ns.module.title, sample, degrees), r, g, b)
		DEFAULT_CHAT_FRAME:AddMessage(("%s: %s (name only, %+d)"):format(
			CreateColor(r, g, b):WrapTextInColorCode(ns.module.title), sample, degrees), base.r, base.g, base.b)
	end
end

table.insert(ns.commands, { action = "tint", description = "Research: sample chat lines in shifted shades of the NPC speech color",
	troubleshooting = true, run = Tint })
