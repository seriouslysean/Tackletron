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

-- Temporary: sample chat lines for a shared toolkit format, so the owner can judge it in the real chat
-- window: "Boltgrip's" and the text in the NPC speech color, the device's name in its own color mixed
-- into that base (owner 2026-11-24: "Boltgrip prefix shared, and colored device text makes sense";
-- "Recipe vacuum brown, tackle blue, sparkle pink, the buff one ... Violet"). The last two devices are
-- stand-ins. Remove once the format is decided and the library prints it.
local TINT_PREFIX = "Boltgrip's"
local TINT_MIXES = { 40, 60, 80 }
local TINT_DEVICES = {
	{ "Recipe Vacuum", 150, 90, 40, "vacuums up 3 new recipe sources from Stormwind City!" },
	{ "Tackletron", 60, 140, 255, "deploys a bobber!" },
	{ "Sparkle tool", 255, 90, 190, "does its sparkle thing!" },
	{ "Buff tool", 160, 90, 255, "does its buff thing!" },
}

-- A share (0 to 1) of a device's color mixed into the base.
local function MixColor(base, r, g, b, share)
	return base.r + (r - base.r) * share, base.g + (g - base.g) * share, base.b + (b - base.b) * share
end
ns.MixColor = MixColor

-- Marks to try in front of a line: icons, as the game's own chat lines carry (CHAT_VOICE_TEXT_GET,
-- BN_INLINE_TOAST_FRIEND_ONLINE), and plain characters, to see which the chat font can draw. An icon
-- the client lacks shows as a green square.
local TINT_MARKS = {
	{ "|TInterface\\Icons\\INV_Misc_Gear_01:0|t", "gear 1" },
	{ "|TInterface\\Icons\\INV_Misc_Gear_02:0|t", "gear 2" },
	{ "|TInterface\\Icons\\INV_Misc_Gear_08:0|t", "gear 8" },
	{ "|TInterface\\Icons\\Trade_Engineering:0|t", "Engineering" },
	{ "|TInterface\\Icons\\INV_Misc_Wrench_01:0|t", "wrench" },
	{ "|TInterface\\Icons\\INV_Gizmo_02:0|t", "gizmo" },
	{ "|TInterface\\Icons\\Trade_Fishing:0|t", "the device's own icon" },
	{ "\194\187", "double angle" },
	{ "\226\128\186", "single angle" },
	{ "\226\128\162", "bullet" },
	{ "\194\183", "middle dot" },
	{ "*", "asterisk" },
	{ "~", "tilde" },
	{ "\226\152\133", "star" },
	{ "\226\154\153", "gear character" },
	{ "\226\151\134", "diamond" },
	{ "\240\159\142\163", "emoji, fishing pole" },
}

local function Tint()
	local base = ChatTypeInfo.MONSTER_SAY
	local sample = CreateColor(MixColor(base, 60 / 255, 140 / 255, 1, 0.6)):WrapTextInColorCode("Tackletron")
	for _, mark in ipairs(TINT_MARKS) do
		DEFAULT_CHAT_FRAME:AddMessage(("%s %s %s deploys a bobber! (%s)"):format(mark[1], TINT_PREFIX, sample, mark[2]),
			base.r, base.g, base.b)
	end
	for _, percent in ipairs(TINT_MIXES) do
		for _, device in ipairs(TINT_DEVICES) do
			local name, r, g, b, text = unpack(device)
			local color = CreateColor(MixColor(base, r / 255, g / 255, b / 255, percent / 100))
			DEFAULT_CHAT_FRAME:AddMessage(("%s %s %s (%d%%)"):format(TINT_PREFIX, color:WrapTextInColorCode(name), text, percent),
				base.r, base.g, base.b)
		end
	end
end

table.insert(ns.commands, { action = "tint", description = "Research: sample chat lines in the shared toolkit format",
	troubleshooting = true, run = Tint })

-- Temporary: cut-out shapes (not square item icons) as candidates for the mark in front of every
-- toolkit line, each printed on a sample line with its name (owner 2026-11-24: "None of those because
-- they're all square and don't have interesting die cut shapes"). From the textures and atlases the
-- client's own UI names (Gethe/wow-ui-source, forever); one this client lacks shows as a green square
-- or as nothing. Remove once one is chosen.
local function Texture(path)
	return ("|T%s:0|t"):format(path)
end
local function Atlas(name)
	return ("|A:%s:0:0|a"):format(name)
end
local MARKS = {
	-- The mouse cursors.
	{ Texture("Interface\\Cursor\\Interact"), "cursor: interact, a gear" },
	{ Texture("Interface\\Cursor\\Repair"), "cursor: repair" },
	{ Texture("Interface\\Cursor\\RepairNPC"), "cursor: repairer" },
	{ Texture("Interface\\Cursor\\Mine"), "cursor: mine" },
	{ Texture("Interface\\Cursor\\PickLock"), "cursor: pick lock" },
	{ Texture("Interface\\Cursor\\Trainer"), "cursor: trainer" },
	{ Texture("Interface\\Cursor\\Pickup"), "cursor: pick up" },
	{ Texture("Interface\\Cursor\\Item"), "cursor: item" },
	{ Texture("Interface\\Cursor\\Inspect"), "cursor: inspect" },
	{ Texture("Interface\\Cursor\\Cast"), "cursor: cast" },
	{ Texture("Interface\\Cursor\\Driver"), "cursor: driver" },
	{ Texture("Interface\\Cursor\\Gunner"), "cursor: gunner" },
	{ Texture("Interface\\Cursor\\Buy"), "cursor: buy" },
	{ Texture("Interface\\Cursor\\Mail"), "cursor: mail" },
	{ Texture("Interface\\Cursor\\Taxi"), "cursor: flight" },
	{ Texture("Interface\\Cursor\\Speak"), "cursor: speak" },
	-- Map and minimap.
	{ Texture("Interface\\WorldMap\\GEAR_64GREY"), "world map gear" },
	{ Texture("Interface\\Minimap\\Tracking\\Repair"), "minimap: repair" },
	{ Texture("Interface\\Minimap\\Tracking\\Profession"), "minimap: profession trainer" },
	{ Texture("Interface\\Minimap\\Tracking\\Reagents"), "minimap: reagents" },
	{ Texture("Interface\\Minimap\\Tracking\\None"), "minimap: tracking" },
	-- Gossip and quest marks.
	{ Texture("Interface\\GossipFrame\\AvailableQuestIcon"), "quest: available" },
	{ Texture("Interface\\GossipFrame\\ActiveQuestIcon"), "quest: active" },
	{ Texture("Interface\\GossipFrame\\TrainerGossipIcon"), "gossip: trainer" },
	{ Texture("Interface\\GossipFrame\\VendorGossipIcon"), "gossip: vendor" },
	{ Texture("Interface\\GossipFrame\\BinderGossipIcon"), "gossip: innkeeper" },
	-- Target markers.
	{ Texture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"), "marker: star" },
	{ Texture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_3"), "marker: diamond" },
	{ Texture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_6"), "marker: square" },
	-- Atlases.
	{ Atlas("Professions-Icon-Crafter"), "atlas: crafter" },
	{ Atlas("gamepad-repairhammercursor-vendor"), "atlas: repair hammer" },
	{ Atlas("Forge-Lock"), "atlas: forge lock" },
	{ Atlas("ChallengeMode-SpikeyStar"), "atlas: spiky star" },
	{ Atlas("Waypoint-MapPin-ChatIcon"), "atlas: map pin, as the game's chat links use" },
	{ Atlas("voicechat-channellist-icon-headphone-on"), "atlas: headphone, as voice chat lines use" },
}

local function Marks()
	local base = ChatTypeInfo.MONSTER_SAY
	local sample = CreateColor(MixColor(base, 60 / 255, 140 / 255, 1, 0.6)):WrapTextInColorCode("Tackletron")
	for _, mark in ipairs(MARKS) do
		DEFAULT_CHAT_FRAME:AddMessage(("%s %s %s deploys a bobber! (%s)"):format(mark[1], TINT_PREFIX, sample, mark[2]),
			base.r, base.g, base.b)
	end
end

table.insert(ns.commands, { action = "marks", description = "Research: cut-out shapes as a mark in front of chat lines",
	troubleshooting = true, run = Marks })
