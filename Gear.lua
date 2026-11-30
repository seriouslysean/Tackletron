-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- The step the key takes next: equip a pole, apply a lure where fish get away, or cast.
local _, ns = ...

-- Lures, best first: item ID, skill bonus, Fishing needed to use it. No API lists lures; the values
-- are the client's (ItemSparse RequiredSkillRank, SpellItemEnchantment 263 to 266), docs/data.md.
local LURES = {
	{ id = 6533, bonus = 100, req = 100 }, -- Aquadynamic Fish Attractor
	{ id = 7307, bonus = 75, req = 100 }, -- Flesh Eating Worm
	{ id = 6532, bonus = 75, req = 100 }, -- Bright Baubles
	{ id = 6811, bonus = 50, req = 50 }, -- Aquadynamic Fish Lens
	{ id = 6530, bonus = 50, req = 50 }, -- Nightcrawlers
	{ id = 6529, bonus = 25, req = 0 }, -- Shiny Bauble
}

-- Zones where a fish got away since the last lure went on. A lure landing clears them, so a worn-off
-- lure is replaced only after another escape. Kept for the session only.
local needsLure = {}

local function IsPole(itemID)
	if not itemID then
		return false
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	return classID == Enum.ItemClass.Weapon and subclassID == Enum.ItemWeaponSubclass.Fishingpole
end

function ns.PoleEquipped()
	return IsPole(GetInventoryItemID("player", INVSLOT_MAINHAND))
end

-- The pole in the bags with the highest item level; the game marks poles, so no pole list is needed.
local function FindPole()
	local bestBag, bestSlot, bestLevel
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			if IsPole(C_Container.GetContainerItemID(bag, slot)) then
				local level = C_Item.GetCurrentItemLevel(ItemLocation:CreateFromBagAndSlot(bag, slot)) or 0
				if not bestLevel or level > bestLevel then
					bestBag, bestSlot, bestLevel = bag, slot, level
				end
			end
		end
	end
	return bestBag, bestSlot
end

-- Fishing's skill line. GetProfessions returns a different order on Forever (Camelot
-- Blizzard_ProfessionsFrame.lua: prim1, prim2, sec1..sec5), so read the skill line directly.
local FISHING_SKILL_LINE = ns.FISHING_SKILL_LINE

function ns.FishingSkillInfo()
	return C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
end

local function FishingRank()
	local info = ns.FishingSkillInfo()
	return info and info.rank or 0
end

-- The best lure in the bags the character can use.
function ns.FindLure()
	local rank = FishingRank()
	for _, lure in ipairs(LURES) do
		if lure.req <= rank and C_Item.GetItemCount(lure.id) > 0 then
			return lure.id
		end
	end
end

function ns.LureBonus(itemID)
	for _, lure in ipairs(LURES) do
		if lure.id == itemID then
			return lure.bonus
		end
	end
	return 0
end

function ns.LureOn()
	return C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND) ~= nil
end

local function ZoneID()
	return C_Map.GetBestMapForUnit("player")
end

function ns.ZoneNeedsLure()
	local zone = ZoneID()
	return zone ~= nil and needsLure[zone] or false
end

-- Food that raises Fishing, best first. No API says what a food gives, so the list comes from the
-- game's data tables (docs/data.md); bonus is Fishing gained, level the level needed to eat it.
local FOODS = {
	{ id = 13930, bonus = 18, level = 35 }, -- Filet of Redgill
	{ id = 8957, bonus = 18, level = 45 }, -- Spinefin Halibut
	{ id = 4594, bonus = 12, level = 25 }, -- Rockscale Cod
	{ id = 4593, bonus = 8, level = 15 }, -- Bristle Whisker Catfish
	{ id = 5476, bonus = 5, level = 5 }, -- Fillet of Frenzy
	{ id = 6316, bonus = 3, level = 5 }, -- Loch Frenzy Delight
}

-- The one buff every Fishing food gives (see the table above).
ns.WELL_FED = 1249521

-- The best Fishing food in the bags the character can eat.
function ns.FindFood()
	local level = UnitLevel("player")
	for _, food in ipairs(FOODS) do
		if food.level <= level and C_Item.GetItemCount(food.id) > 0 then
			return food.id
		end
	end
end

function ns.FoodMacro(food)
	return ("%s item:%d"):format(SLASH_USE1 or "/use", food)
end

-- Use the lure, then the pole in the main hand, which the lure's spell waits for as its target.
function ns.LureMacro(lure)
	local use = SLASH_USE1 or "/use"
	return ("%s item:%d\n%s %d"):format(use, lure, use, INVSLOT_MAINHAND)
end

function ns.KeyAppliesLure()
	local mode = ns.charDB.lureMode
	return not ns.LureOn() and (mode == ns.LURE_ALWAYS or mode == ns.LURE_NEEDED and ns.ZoneNeedsLure())
end

-- The next press: macro text, plus what it does ("equip", "lure", "cast" or "hook") and the item or
-- spell for its icon. No macro while the line is out: the key hooks then, and a click must not recast.
function ns.NextStep()
	if ns.IsHooking() then
		return nil, "hook"
	end
	if not ns.PoleEquipped() then
		local bag, slot = FindPole()
		if bag then
			local macro = ("%s %d %d %d"):format(SLASH_EQUIP_TO_SLOT1 or "/equipslot", INVSLOT_MAINHAND, bag, slot)
			return macro, "equip", C_Container.GetContainerItemID(bag, slot)
		end
	elseif ns.KeyAppliesLure() then
		local lure = ns.FindLure()
		if lure then
			return ns.LureMacro(lure), "lure", lure
		end
	end
	return ns.CastMacro(), "cast", ns.FISHING_SPELL_ID
end

-- Remember the weapons in hand whenever no pole is, so the leave arrow can put them back however the
-- pole went on.
local function RememberWeapons()
	if ns.charDB and not ns.PoleEquipped() then
		ns.charDB.weapons = {
			main = GetInventoryItemID("player", INVSLOT_MAINHAND),
			off = GetInventoryItemID("player", INVSLOT_OFFHAND),
		}
	end
end

-- A two-handed pole changes both hands, one event each; read once both have landed, so a half-swapped
-- moment (off hand gone, weapon still in the main hand) is never remembered. The hands are logged too,
-- so a log shows whether each swap landed.
local function HandsLanded()
	-- An empty slot returns no value at all, so each call is cut to one value before tostring.
	ns.toolkit:Trace(ns.module, "hands", "main", (GetInventoryItemID("player", INVSLOT_MAINHAND)),
		"off", (GetInventoryItemID("player", INVSLOT_OFFHAND)))
	RememberWeapons()
end

local ReadHands = ns.toolkit:Coalesce(ns.module, HandsLanded, nil, "hands")

local equipmentHandlers = {
	PLAYER_LOGIN = ns.toolkit:Coalesce(ns.module, RememberWeapons, nil, "remember weapons"),
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
			ReadHands()
		end
	end,
}
--@debug@
ns.TimeHandlers(equipmentHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, equipmentHandlers)

-- The remembered weapons while they can still go back: with the pole on, the main hand's weapon must be
-- in the bags, or the leave arrow and the fight's key would do nothing (sold, banked or destroyed).
local function Weapons()
	local weapons = ns.charDB.weapons
	if not (weapons and weapons.main) or ns.PoleEquipped() and C_Item.GetItemCount(weapons.main) == 0 then
		return nil
	end
	return weapons
end

-- Outside lockdown addon code may still equip, so the weapons go back with no press. Not while the
-- line is out, where it would cut the cast. Returns true when it asked for the swap.
function ns.EquipWeapons(why)
	local weapons = Weapons()
	if not (ns.PoleEquipped() and not ns.IsHooking() and weapons and C_Item.EquipItemByName) then
		if ns.PoleEquipped() then
			ns.toolkit:Trace(ns.module, "swap skipped", "why", why, "line_out", ns.IsHooking(), "main", weapons and weapons.main)
		end
		return false
	end
	ns.toolkit:Trace(ns.module, "swap", "why", why, "main", weapons.main, "off", weapons.off)
	C_Item.EquipItemByName("item:" .. weapons.main, INVSLOT_MAINHAND)
	if weapons.off then
		C_Item.EquipItemByName("item:" .. weapons.off, INVSLOT_OFFHAND)
	end
	return true
end

-- Runs before combat lockdown starts; with the line out the fishing key swaps instead.
function ns.AutoSwapWeapons()
	return ns.charDB.swapInCombat and ns.charDB.autoSwapInCombat and ns.EquipWeapons("combat") or false
end

-- Macro text that puts the remembered weapons back, main hand first so a two-handed pole comes off
-- before the off hand goes on.
-- With the line out, the cast stops first, so the swap doesn't land mid-channel.
function ns.WeaponsMacro()
	local weapons = Weapons()
	if not weapons then
		return nil
	end
	local equip = SLASH_EQUIP_TO_SLOT1 or "/equipslot"
	local lines = {}
	if ns.IsHooking() then
		table.insert(lines, SLASH_STOPCASTING1 or "/stopcasting")
	end
	table.insert(lines, ("%s %d item:%d"):format(equip, INVSLOT_MAINHAND, weapons.main))
	if weapons.off then
		table.insert(lines, ("%s %d item:%d"):format(equip, INVSLOT_OFFHAND, weapons.off))
	end
	return table.concat(lines, "\n")
end

-- A lure applied or worn off shows as the pole changing.
local lureWasOn = false

-- The icon of the lure on the pole, as the buff frame shows it: the game gives the enchantment's own
-- icon (C_Item.GetWeaponEnchantInfo, enchantIconID; BuffFrame.lua uses it for temporary enchants).
-- nil when no lure is on or the client lacks the call.
function ns.LureIcon()
	if not (C_Item.GetWeaponEnchantInfo and Enum.WeaponSlot) then
		return nil
	end
	for _, enchant in ipairs(C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand) or {}) do
		if enchant.hasEnchant and enchant.enchantIconID and enchant.enchantIconID ~= 0 then
			return enchant.enchantIconID
		end
	end
end

-- The game's message type for "Your fish got away!" (ERR_FISH_ESCAPED), a UI_INFO_MESSAGE on Forever
-- (docs/data.md).
local FISH_ESCAPED_MESSAGE = 418
-- "Skill not high enough" (SPELL_FAILED_LOW_CASTLEVEL) comes with the game's one type for every failed
-- cast, so it counts only right after a Fishing cast was sent.
local REFUSAL_WINDOW = 1
local fishingSentAt

local messageHandlers = {
	UNIT_INVENTORY_CHANGED = function()
		local lureOn = ns.LureOn()
		if lureOn and not lureWasOn then
			needsLure = {}
		end
		lureWasOn = lureOn
	end,
	UNIT_SPELLCAST_SENT = function(_, _, _, spellID)
		if ns.toolkit.Readable(spellID) and C_Spell.GetSpellName(spellID) == ns.FishingName() then
			fishingSentAt = GetTime()
		end
	end,
	UI_ERROR_MESSAGE = function(_, message)
		if fishingSentAt and GetTime() - fishingSentAt <= REFUSAL_WINDOW and ns.toolkit.Readable(message)
			and message == SPELL_FAILED_LOW_CASTLEVEL then
			fishingSentAt = nil
			ns.RecordRefusal()
		end
	end,
	UI_INFO_MESSAGE = function(messageType)
		if messageType ~= FISH_ESCAPED_MESSAGE then
			return
		end
		ns.RecordHook(false)
		local zone = ZoneID()
		if zone then
			-- Said once, and only where the next press changes: lures set to Auto, one in bags.
			local announce = not needsLure[zone] and ns.charDB.lureMode == ns.LURE_NEEDED and not ns.LureOn()
				and ns.FindLure() ~= nil
			needsLure[zone] = true
			ns.RefreshButton()
			if announce and ns.charDB.chatAlerts then
				ns.toolkit:Say(ns.module, ns.voice.lureNeeded)
			end
		end
	end,
}
--@debug@
ns.TimeHandlers(messageHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, messageHandlers, { unit = { UNIT_INVENTORY_CHANGED = "player", UNIT_SPELLCAST_SENT = "player" } })
--@debug@
ns.MarkLoaded("Gear")
--@end-debug@
