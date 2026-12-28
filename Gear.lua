-- The step the key takes next: equip a pole, apply a lure where fish get away, or cast.
local _, ns = ...

-- The game's slash words, in the player's language; the English command if the client lacks one.
local USE, EQUIP_TO_SLOT = SLASH_USE1 or "/use", SLASH_EQUIP_TO_SLOT1 or "/equipslot"

-- The lowest lure, whose icon the row shows when none is in the bags.
ns.SHINY_BAUBLE = 6529

-- Best first: skill bonus, then the Fishing needed to use it. No API lists lures (docs/design.md,
-- "Lures").
local LURES = {
	{ id = 6533, bonus = 100, skill = 100 }, -- Aquadynamic Fish Attractor
	{ id = 7307, bonus = 75, skill = 100 }, -- Flesh Eating Worm
	{ id = 6532, bonus = 75, skill = 100 }, -- Bright Baubles
	{ id = 291005, bonus = 60, skill = 50 }, -- Camper's Lure
	{ id = 6811, bonus = 50, skill = 50 }, -- Aquadynamic Fish Lens
	{ id = 6530, bonus = 50, skill = 50 }, -- Nightcrawlers
	{ id = ns.SHINY_BAUBLE, bonus = 25, skill = 0 }, -- Shiny Bauble
	{ id = 268880, bonus = 25, skill = 0 }, -- "Secret" Bait
}

-- Zones where a fish got away since the last lure went on. A lure landing clears them, so a worn-off
-- lure is replaced only after another escape. Kept for the session only. A dungeon has no map, so all share one mark.
local needsLure = {}
local NO_MAP = 0

local function LureSpot()
	return C_Map.GetBestMapForUnit("player") or NO_MAP
end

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

-- GetProfessions returns its professions in a different order on Forever, so read the skill line.
local FISHING_SKILL_LINE = 356

function ns.FishingSkillInfo()
	return C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
end

local function FishingRank()
	local info = ns.FishingSkillInfo()
	return info and info.rank or 0
end

-- Whether the character can use an item: the level and the Fishing it needs. The game refuses a lure, a food
-- or a pole short of either.
local function CanUse(needs)
	return (needs.level or 0) <= UnitLevel("player") and (needs.skill or 0) <= FishingRank()
end

-- The first item of a best-first list the character can use and has in the bags.
local function FirstOwned(list)
	for _, item in ipairs(list) do
		if C_Item.GetItemCount(item.id) > 0 and CanUse(item) then
			return item
		end
	end
end

-- The Fishing each pole adds and what it needs. No API says either, and item level does not follow the bonus
-- (docs/design.md, "Poles").
local POLES = {
	[6256] = { bonus = 0 }, -- Fishing Pole
	[6365] = { bonus = 5, level = 5, skill = 10 }, -- Strong Fishing Pole
	[6367] = { bonus = 20, level = 25, skill = 100 }, -- Big Iron Fishing Pole
	[12225] = { bonus = 3, skill = 1 }, -- Blump Family Fishing Pole
	[19022] = { bonus = 25, skill = 100 }, -- Nat Pagle's Extreme Angler FC-5000
	[19970] = { bonus = 35, skill = 300 }, -- Arcanite Fishing Pole
}
local UNLISTED_POLE = { bonus = 0 }

-- The pole in the bags with the highest Fishing bonus that the character can use; the game marks poles, so a
-- pole missing from POLES still counts.
local function FindPole()
	local bestBag, bestSlot, bestBonus
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			local pole = IsPole(itemID) and (POLES[itemID] or UNLISTED_POLE)
			if pole and CanUse(pole) and (not bestBonus or pole.bonus > bestBonus) then
				bestBag, bestSlot, bestBonus = bag, slot, pole.bonus
			end
		end
	end
	return bestBag, bestSlot
end

-- The pole the key would put on, for Gamepad Quick Equip (UI.lua). Read once per bag, hand, skill or level change, since
-- the row refreshes far more often than the bags change.
local poleInBags
function ns.PoleInBags()
	if poleInBags == nil then
		local bag, slot = FindPole()
		poleInBags = bag and C_Container.GetContainerItemID(bag, slot) or false
	end
	return poleInBags or nil
end

function ns.FindLure()
	local lure = FirstOwned(LURES)
	if lure then
		return lure.id, lure.bonus
	end
end

-- Only a pole's temporary enchantment is a lure: a poison or stone on another weapon is not.
function ns.LureOn()
	return ns.PoleEquipped() and C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND) ~= nil
end

-- Whether the best lure is known to make a refused cast land.
local function LureLandsCast(skill)
	local _, bonus = ns.FindLure()
	local state = bonus and not ns.LureOn() and ns.FishingState(skill + bonus)
	return state == "possible" or state == "easy"
end

-- Whether a lure helps here at this skill. A refused cast lets no fish get away, so there it is the lure's to land. An
-- escape says nothing of water on the same map, or a skill since, where none can.
function ns.ZoneNeedsLure()
	local skill = ns.EffectiveSkill()
	local state = skill and ns.FishingState(skill)
	if state == "impossible" then
		return LureLandsCast(skill)
	end
	return state ~= "easy" and needsLure[LureSpot()] or false
end

-- Best first, by the Fishing gained (+18 to +3), with the level needed to eat it. No API says what a food gives
-- (docs/design.md, "Fishing food").
local FOODS = {
	{ id = 13930, level = 35 }, -- Filet of Redgill
	{ id = 8957, level = 45 }, -- Spinefin Halibut
	{ id = 4594, level = 25 }, -- Rockscale Cod
	{ id = 4593, level = 15 }, -- Bristle Whisker Catfish
	{ id = 5476, level = 5 }, -- Fillet of Frenzy
	{ id = 6316, level = 5 }, -- Loch Frenzy Delight
}

-- The one buff every Fishing food gives.
ns.WELL_FED = 1249521

function ns.FindFood()
	local food = FirstOwned(FOODS)
	return food and food.id
end

function ns.FoodMacro(food)
	return ("%s item:%d"):format(USE, food)
end

-- Use the lure, then the pole in the main hand, which the lure's spell waits for as its target.
function ns.LureMacro(lure)
	return ("%s item:%d\n%s %d"):format(USE, lure, USE, INVSLOT_MAINHAND)
end

local function KeyAppliesLure()
	local mode = ns.options.lureMode
	return not ns.LureOn() and (mode == ns.LURE_ALWAYS or mode == ns.LURE_NEEDED and ns.ZoneNeedsLure())
end

-- The next press: macro text, plus what it does ("equip", "lure", "cast" or "hook") and the item or
-- spell, for the log. No macro while the line is out: the key hooks then, and a click must not recast.
function ns.NextStep()
	if ns.IsHooking() then
		return nil, "hook"
	end
	if not ns.PoleEquipped() then
		local bag, slot = FindPole()
		if bag then
			local macro = ("%s %d %d %d"):format(EQUIP_TO_SLOT, INVSLOT_MAINHAND, bag, slot)
			return macro, "equip", C_Container.GetContainerItemID(bag, slot)
		end
	elseif KeyAppliesLure() then
		local lure = ns.FindLure()
		if lure then
			return ns.LureMacro(lure), "lure", lure
		end
	end
	return ns.CastMacro(), "cast", ns.FISHING_SPELL_ID
end

-- Tackletron asked for the weapons; the hands have not changed since. For the log alone.
local swapAsked

-- Remember the weapons in hand whenever no pole is, so the dismiss square can put them back however the
-- pole went on.
local function RememberWeapons()
	if swapAsked then
		swapAsked = nil
		ns.module.log.beta("swap landed", "main", GetInventoryItemID("player", INVSLOT_MAINHAND) or 0,
			"off", GetInventoryItemID("player", INVSLOT_OFFHAND) or 0)
	end
	if not ns.PoleEquipped() then
		ns.charDB.weapons = {
			main = GetInventoryItemID("player", INVSLOT_MAINHAND),
			off = GetInventoryItemID("player", INVSLOT_OFFHAND),
		}
	end
end

-- A two-handed pole changes both hands, one event each; read once both have landed, so a half-swapped
-- moment (off hand gone, weapon still in the main hand) is never remembered.
local ReadHands = ns.toolkit:Coalesce(ns.module, RememberWeapons, nil, "hands")

local equipmentHandlers = {
	PLAYER_LOGIN = ReadHands,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
			poleInBags = nil
			ReadHands()
		end
	end,
	BAG_UPDATE_DELAYED = function()
		poleInBags = nil
	end,
	-- A skill-up or a new level can make a better pole usable.
	SKILL_LINES_CHANGED = function()
		poleInBags = nil
	end,
	PLAYER_LEVEL_UP = function()
		poleInBags = nil
	end,
}
ns.toolkit:EventFrame(ns.module, equipmentHandlers)

-- With the pole on, the main hand's weapon must be in the bags, or the dismiss square and the fight's key
-- would do nothing (sold, banked or destroyed).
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
			ns.module.log.beta("swap skipped", "why", why, "line_out", ns.IsHooking(), "main", weapons and weapons.main)
		end
		return false
	end
	ns.module.log.beta("swap", "why", why, "main", weapons.main, "off", weapons.off)
	swapAsked = ns.module.log.BETA
	C_Item.EquipItemByName("item:" .. weapons.main, INVSLOT_MAINHAND)
	if weapons.off then
		C_Item.EquipItemByName("item:" .. weapons.off, INVSLOT_OFFHAND)
	end
	return true
end

-- Runs before combat lockdown starts; with the line out the fishing key swaps instead.
function ns.AutoSwapWeapons()
	return ns.options.swapInCombat and ns.options.autoSwapInCombat and ns.EquipWeapons("combat") or false
end

function ns.WeaponToPutBack()
	local weapons = Weapons()
	return weapons and weapons.main
end

-- Main hand first, so a two-handed pole comes off before the off hand goes on. With the line out, the
-- cast stops first, so the swap doesn't land mid-channel.
function ns.WeaponsMacro()
	local weapons = Weapons()
	if not weapons then
		return nil
	end
	local lines = {}
	if ns.IsHooking() then
		table.insert(lines, SLASH_STOPCASTING1 or "/stopcasting")
	end
	table.insert(lines, ("%s %d item:%d"):format(EQUIP_TO_SLOT, INVSLOT_MAINHAND, weapons.main))
	if weapons.off then
		table.insert(lines, ("%s %d item:%d"):format(EQUIP_TO_SLOT, INVSLOT_OFFHAND, weapons.off))
	end
	return table.concat(lines, "\n")
end

local lureWasOn = false

-- The enchantment's own icon, as the buff frame shows it, or nil when no lure is on or the client lacks
-- the call.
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

-- The message's own string ID, since its type is an index a new build can move.
local FISH_ESCAPED_MESSAGE = "ERR_FISH_ESCAPED"

-- A lure applied or worn off shows as the pole changing, which redraws the row (UI.lua). With the pole off its lure
-- can't be read, and the same one is still on when the pole is back.
function ns.NoteLure()
	if not ns.PoleEquipped() then
		return
	end
	local lureOn = ns.LureOn()
	if lureOn and not lureWasOn then
		needsLure = {}
	end
	lureWasOn = lureOn
end

local messageHandlers = {
	UI_INFO_MESSAGE = function(messageType)
		if GetGameMessageInfo(messageType) ~= FISH_ESCAPED_MESSAGE then
			return
		end
		ns.RecordHook(false)
		local spot = LureSpot()
		-- Said once, and only where the next press changes: lures set to Auto, one in bags.
		local announce = not needsLure[spot] and ns.options.lureMode == ns.LURE_NEEDED and not ns.LureOn()
			and ns.FindLure() ~= nil
		needsLure[spot] = true
		ns.RefreshButton()
		if announce and ns.options.chatAlerts then
			ns.toolkit:Say(ns.module, ns.voice.lureNeeded)
		end
	end,
}
ns.toolkit:EventFrame(ns.module, messageHandlers)
