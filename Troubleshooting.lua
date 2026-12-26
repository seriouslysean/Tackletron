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
-- question back hold: why does a held Back sometimes show no pole?
-- question back watch: was Back being read at all when a hold showed nothing?
-- question line press: with an NPC selected, was the bobber picked as the fishing key was pressed?
-- question zone record: does a lure that runs out with the line out leave the lowest skill a cast landed at alone?
-- question clam open: does the game let a clam be opened with no key press?
-- question clam skipped: why was no clam opened after a catch?
-- question clam loot: how does the clam's loot come, and does the game take it for a catch?
-- question clam cast: does a cast go through while a clam's loot is on its way or open?
-- question clam message: what does the game say while a clam is opened?
-- question clam done: was the clam opened, and how long did its loot window stay?
-- question test clams: which blocked action turned Test Clams off?

-- A held Back that shows no pole, with what stopped it: at_press is the frame before the press, during the first thing in
-- the way after it, and still whether the player stood as Back was let go. Written then, for a hold long enough to have
-- shown the pole. One that works writes its line as up takes over, the pole on the screen.
local function InBacksWay()
	return UnitExists("target") and "target"
		or (UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil) and "cast"
		or SpellIsTargeting() and "targeting" or UnitOnTaxi("player") and "taxi"
		or ns.PadBlocked() and (ns.GamepadMenuOpen() and "menu" or "trigger") or IsPlayerMoving() and "moving" or IsMounted() and "mounted"
		or IsSwimming() and "swimming" or nil
end
local hold, lastInWay
-- Back is read only while this is on, and offWhy is what last kept it off. A hold that ends as it goes off is not a miss: the
-- pole went on, or a fight began.
local watching, offWhy
function ns.LogBackHold(began, down, elapsed, shown)
	local inWay = InBacksWay()
	if down and not hold then
		hold = { seconds = 0, atPress = not began and (offWhy or "watch_off") or lastInWay }
	elseif hold and down then
		hold.seconds = hold.seconds + elapsed
	end
	local function Write(worked)
		ns.module.log.working("back hold", "shown", worked, "at_press", hold.atPress, "during", hold.during, "still",
			not IsPlayerMoving(), "held_s", hold.seconds)
	end
	if hold and down then
		hold.during, hold.shown = hold.during or inWay, hold.shown or shown
		if ns.offeringPole and not hold.offered then
			hold.offered = true
			Write(true)
		end
	elseif hold then
		-- The hold that put the weapons back, still down.
		if not hold.shown and hold.atPress ~= "pole_on" and hold.seconds >= CVarCallbackRegistry:GetCVarNumberOrDefault("GamepadTargetingModifierVisualDelay") then
			Write(false)
		end
		hold = nil
	end
	lastInWay = inWay
end

function ns.LogBackWatch(on)
	-- Bag events can arrive before the saved settings load.
	if on == watching or not ns.options then
		return
	end
	watching, hold = on, nil
	local why = not on and (not ns.options.padQuickEquip and "option_off" or not ns.BackKey() and "no_back_key"
		or not (ns.padKeys and ns.padKeys.up) and "no_up_key" or ns.PoleEquipped() and "pole_on"
		or not ns.PoleInBags() and "no_pole" or "fight") or nil
	offWhy = why or offWhy
	ns.module.log.working("back watch", "on", on, "why", why)
end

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
local lureGone = false -- the lure came off with the line out
local LogRecord = toolkit:Coalesce(ns.module, function()
	local seen = ns.db.zoneFishing[C_Map.GetBestMapForUnit("player")] or {}
	ns.module.log.working("zone record", "skill_now", ns.EffectiveSkill(), "min_landed", seen.minLanded, "max_refused",
		seen.maxRefused, "max_escape", seen.maxEscape, "lure_gone", lureGone, toolkit:Place(ns.module))
	lureGone = false
end, RECORD_SECONDS, "zone record")

-- Test Clams opens one clam after each catch, with no key press, to see what the game allows. Off at each login and reload,
-- and at the first blocked action, since one can take the gamepad bars down until a reload.
local CLAMS = { [5523] = true, [5524] = true, [7973] = true } -- Small Barnacled, Thick-shelled, Big-mouth
local FREE_SLOTS, CLAM_SECONDS = 2, 3
-- With one of these windows open, using an item sells, sends, trades or stores it.
local TAKES_ITEMS = { "TradePartner", "Merchant", "Vendor", "Banker", "CharacterBanker", "AccountBanker", "GuildBanker",
	"VoidStorageBanker", "MailInfo", "Auctioneer", "ItemInteraction", "ScrappingMachine", "ItemUpgrade" }

-- A catch whose loot is still open; the clam being opened.
local caught, clam = false, nil

local function FreeSlots()
	local free = 0
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		free = free + C_Container.GetContainerNumFreeSlots(bag)
	end
	return free
end

local function FindClam()
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			if CLAMS[itemID or 0] then
				return bag, slot, itemID
			end
		end
	end
end

local function WhyNoClam()
	if InCombatLockdown() then
		return "fight"
	elseif not ns.PoleEquipped() then
		return "no_pole"
	elseif clam then
		return "last_clam"
	elseif UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil then
		return "casting"
	elseif GetNumLootItems() > 0 then
		return "loot_open"
	elseif SpellIsTargeting() or GetCursorInfo() ~= nil then
		return "cursor"
	elseif FreeSlots() < FREE_SLOTS then
		return "bags_full"
	end
	for _, name in ipairs(TAKES_ITEMS) do
		local kind = Enum.PlayerInteractionType[name]
		if kind and C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind) then
			return name
		end
	end
	return not FindClam() and "no_clam" or nil
end

local function EndClam()
	-- Its loot window is still up.
	if not clam or clam.loot and not clam.closed then
		return
	end
	ns.module.log.working("clam done", "opened", C_Item.GetItemCount(clam.item) < clam.had, "blocked", clam.blocked,
		"loot_s", clam.loot and clam.loot - clam.at, "shown_s", clam.loot and clam.closed - clam.loot)
	clam = nil
end
local EndClamSoon, StopEndClam = toolkit:Coalesce(ns.module, EndClam, CLAM_SECONDS, "clam result")

-- A frame after the loot closes, so no key press is behind it.
local OpenClam = toolkit:Coalesce(ns.module, function()
	if not ns.options.testClams then
		return
	end
	local why = WhyNoClam()
	if why then
		ns.module.log.working("clam skipped", "reason", why)
		return
	end
	local bag, slot, item = FindClam()
	local mine = { item = item, had = C_Item.GetItemCount(item), at = GetTime(), blocked = false }
	clam = mine
	C_Container.UseContainerItem(bag, slot)
	-- The game announces a block inside the call.
	ns.module.log.working("clam open", "item", item, "blocked", mine.blocked, "auto_loot", GetCVarBool("autoLootDefault"),
		"pad", toolkit.IsGamepadUI(), "had", mine.had, "free", (FreeSlots()))
	EndClamSoon()
end, nil, "clam open")

-- The game may call a clam's loot fishing loot too, so loot while a clam is being opened is the clam's.
local function ClamLoot(auto, fromItem)
	if not ns.options.testClams then
		return
	end
	if clam and not clam.closed then
		clam.loot = clam.loot or GetTime()
		if fromItem ~= nil then
			ns.module.log.working("clam loot", "auto", auto, "from_item", fromItem, "fishing", IsFishingLoot(), "items",
				(GetNumLootItems()))
		end
	elseif IsFishingLoot() then
		caught = true
	end
end

local function ClamLootClosed()
	if clam then
		if clam.loot and not clam.closed then
			clam.closed = GetTime()
			-- The bags change a moment after the window closes.
			StopEndClam()
			EndClamSoon()
		end
	elseif caught then
		caught = false
		OpenClam()
	end
end

local function ClamCast(result, unit, spellID)
	if clam and unit == "player" and ns.IsFishingSpell(spellID) then
		ns.module.log.working("clam cast", "result", result, "loot",
			clam.closed and "closed" or clam.loot and "open" or "waiting", "after_s", GetTime() - clam.at)
	end
end

local function ClamBlocked(addon, call)
	if not ns.options.testClams or addon ~= addonName then
		return
	end
	ns.options.testClams = false
	if clam then
		clam.blocked = true
	end
	ns.module.log.working("test clams", "state", "off", "call", call)
	toolkit:Debug("Test Clams is off: the game blocked " .. tostring(call))
end

-- Core.lua starts the log with these.
ns.workingEvents = {
	PLAYER_ENTERING_WORLD = function(login, reload)
		if login or reload then
			ns.options.testClams = false
		end
	end,
	ADDON_ACTION_BLOCKED = ClamBlocked,
	ADDON_ACTION_FORBIDDEN = ClamBlocked,
	LOOT_READY = function(auto) ClamLoot(auto) end,
	LOOT_OPENED = ClamLoot,
	LOOT_CLOSED = ClamLootClosed,
	UI_ERROR_MESSAGE = function(messageType)
		if clam then
			ns.module.log.working("clam message", "id", (GetGameMessageInfo(messageType)))
		end
	end,
	UNIT_SPELLCAST_SENT = function(unit, _, _, spellID) ClamCast("sent", unit, spellID) end,
	UNIT_SPELLCAST_FAILED = function(unit, _, spellID) ClamCast("refused", unit, spellID) end,
	UNIT_SPELLCAST_FAILED_QUIET = function(unit, _, spellID) ClamCast("refused", unit, spellID) end,
	UNIT_SPELLCAST_INTERRUPTED = function(unit, _, spellID) ClamCast("interrupted", unit, spellID) end,
	PLAYER_SOFT_INTERACT_CHANGED = ReadCast,
	UNIT_SPELLCAST_CHANNEL_START = function(unit, _, spellID)
		ClamCast("line_out", unit, spellID)
		if unit == "player" and ns.PoleEquipped() then
			cast = { channel = Hidden((select(8, UnitChannelInfo("player")))), lure = ns.LureOn() }
			ReadCast()
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = function(unit)
		if unit == "player" and cast then
			ns.module.log.working("hidden values", "guid", cast.guid, "channel", cast.channel, "object", cast.object,
				"line_out", cast.hooking, "bobber", cast.bobber, toolkit:Place(ns.module))
			lureGone = lureGone or cast.lure and ns.PoleEquipped() and not ns.LureOn()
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
	{ kind = "checkbox", key = "testClams", label = "Test Clams", default = false,
		tooltip = "Open one clam after each catch while your fishing pole is equipped. Turns off when you log in or reload, or when the game blocks an action." },
} }

-- The moment that shows each open test step. A row goes once its step has passed.
toolkit:PictureWhen(ns.module, {
	{ "tt-quick2-lost", "back hold", shown = false, still = true },
	{ "tt-lure-ends", "zone record", lure_gone = true },
	{ "tt-clam-open", "clam loot", auto = true },
	{ "tt-clam-open-lost", "clam done", opened = false },
	{ "tt-clam-cast", "clam cast", result = "line_out" },
	{ "tt-clam-cast-lost", "clam cast", result = "refused" },
	{ "tt-clam-loot", "clam loot", auto = false },
	{ "tt-dock", "line press", has_target = true, bobber = true },
	{ "tt-dock-lost", "line press", has_target = true, bobber = false },
})
