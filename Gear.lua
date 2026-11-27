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
	local mode = ns.db.lureMode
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

local function OnEquipmentEvent(event, slot)
	-- A two-handed pole changes both hands, one event each; read once both have landed, so a half-swapped
	-- moment (off hand gone, weapon still in the main hand) is never remembered.
	if event == "PLAYER_LOGIN" or slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
		RunNextFrame(RememberWeapons)
	end
end
local OnEquipmentEventHandlers = {}
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED" }) do
	OnEquipmentEventHandlers[event] = function(...) OnEquipmentEvent(event, ...) end
end
--@debug@
ns.TimeHandlers(OnEquipmentEventHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, OnEquipmentEventHandlers)

-- Outside lockdown addon code may still equip, so the weapons go back with no press. Not while the
-- line is out, where it would cut the cast. Returns true when it asked for the swap.
function ns.EquipWeapons(why)
	local weapons = ns.charDB.weapons
	if not (ns.PoleEquipped() and not ns.IsHooking() and weapons and weapons.main and C_Item.EquipItemByName) then
		if ns.PoleEquipped() then
			ns.toolkit:Trace(ns.module, ("%s: no automatic swap (line out %s, weapons %s)"):format(
				why, tostring(ns.IsHooking()), tostring(weapons and weapons.main)))
		end
		return false
	end
	ns.toolkit:Trace(ns.module, ("%s: automatic swap to %s %s"):format(why, tostring(weapons.main), tostring(weapons.off)))
	C_Item.EquipItemByName("item:" .. weapons.main, INVSLOT_MAINHAND)
	if weapons.off then
		C_Item.EquipItemByName("item:" .. weapons.off, INVSLOT_OFFHAND)
	end
	return true
end

-- Runs before combat lockdown starts; with the line out the fishing key swaps instead.
function ns.AutoSwapWeapons()
	return ns.db.swapInCombat and ns.db.autoSwapInCombat and ns.EquipWeapons("combat") or false
end

-- Macro text that puts the remembered weapons back, main hand first so a two-handed pole comes off
-- before the off hand goes on.
-- With the line out, the cast stops first, so the swap doesn't land mid-channel.
function ns.WeaponsMacro()
	local weapons = ns.charDB.weapons
	if not (weapons and weapons.main) then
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

-- Which message event carries "Your fish got away!" (ERR_FISH_ESCAPED) isn't confirmed on Forever,
-- so both are watched.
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

local function OnMessageEvent(event, _, message)
	if event == "UNIT_INVENTORY_CHANGED" then
		local lureOn = ns.LureOn()
		if lureOn and not lureWasOn then
			needsLure = {}
		end
		lureWasOn = lureOn
		return
	end
	if not ns.toolkit.Readable(message) then
		return
	end
	-- Below a zone's minimum the game refuses the cast with "Skill not high enough"; with the pole on,
	-- that is the fishing cast.
	if SPELL_FAILED_LOW_CASTLEVEL and message == SPELL_FAILED_LOW_CASTLEVEL and ns.PoleEquipped() then
		ns.RecordRefusal()
		return
	end
	if ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED then
		ns.RecordHook(false)
		local zone = ZoneID()
		if zone then
			-- Said once, and only where the next press changes: lures set to When a Fish Gets Away, one in bags.
			local announce = not needsLure[zone] and ns.db.lureMode == ns.LURE_NEEDED and not ns.LureOn()
				and ns.FindLure() ~= nil
			needsLure[zone] = true
			ns.RefreshButton()
			if announce then
				ns.toolkit:Say(ns.module, ns.voice.lureNeeded)
			end
		end
	end
end
local OnMessageEventHandlers = {}
for _, event in ipairs({ "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "UNIT_INVENTORY_CHANGED" }) do
	OnMessageEventHandlers[event] = function(...) OnMessageEvent(event, ...) end
end
--@debug@
ns.TimeHandlers(OnMessageEventHandlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, OnMessageEventHandlers, { unit = { UNIT_INVENTORY_CHANGED = "player" } })
--@debug@
ns.MarkLoaded("Gear")
--@end-debug@
