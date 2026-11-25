-- The step the key takes next: equip a pole, apply a lure where fish get away, or cast.
local _, ns = ...

-- Lures, best first: item ID, skill bonus, fishing skill needed to use it. No API lists lures.
-- Copied from another addon Data.lua (MIT, another addon);
-- its license is in THIRD-PARTY-NOTICES.md.
local LURES = {
	{ id = 6533, bonus = 100, req = 100 }, -- Aquadynamic Fish Attractor
	{ id = 7307, bonus = 75, req = 100 }, -- Flesh Eating Worm
	{ id = 6532, bonus = 75, req = 100 }, -- Bright Baubles
	{ id = 6811, bonus = 50, req = 50 }, -- Aquadynamic Fish Lens
	{ id = 6530, bonus = 50, req = 50 }, -- Nightcrawlers
	{ id = 6529, bonus = 25, req = 1 }, -- Shiny Bauble
}

-- Zones (uiMapID) where a fish got away since the last lure went on. One lure answers it: the mark is
-- cleared when a lure lands on the pole, so after it wears off nothing is suggested until a fish gets
-- away again (owner 2026-11-23: "add one once when we see the error and wait for the trigger again").
-- A fish that gets away with a lure on marks the zone again, so the next lure is suggested when this
-- one wears off. Kept for the session only.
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
-- Blizzard_ProfessionsFrame.lua: prim1, prim2, sec1..sec5), so read the skill line directly, as
-- another addon does first (Core.lua ReadSkill).
local FISHING_SKILL_LINE = 356

local function FishingRank()
	local info = C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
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

-- Food that raises Fishing, best first: bonus = Fishing gained, level = level needed to eat it. No API
-- says what a food's buff gives, and its use text can't be matched across languages (owner 2026-11-23:
-- "That doesn't work for locales, we need to use game data"), so the list comes from Blizzard's data
-- tables for build 1.60.1.71037 (wago.tools DB2): SpellEffect rows with the skill aura (30) on Fishing
-- (356) give the Well Fed buff 1249521; the use spells that trigger it, through ItemEffect and
-- ItemXItemEffect, give the items; levels from ItemSparse. Amounts are the ones the owner's client
-- printed for the same six items.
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

-- Use the lure, then the pole in the main hand (another addon Gear.lua, another addon).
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
-- pole went on, by the key or by hand (another addon re-equips either way; owner: "open a frame and
-- on close will the gear again").
local function RememberWeapons()
	if ns.charDB and not ns.PoleEquipped() then
		ns.charDB.weapons = {
			main = GetInventoryItemID("player", INVSLOT_MAINHAND),
			off = GetInventoryItemID("player", INVSLOT_OFFHAND),
		}
	end
end

local equipment = CreateFrame("Frame")
equipment:RegisterEvent("PLAYER_LOGIN")
equipment:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
equipment:SetScript("OnEvent", function(_, event, slot)
	-- A two-handed pole changes both hands, one event each; read once both have landed, so a half-swapped
	-- moment (off hand gone, weapon still in the main hand) is never remembered.
	if event == "PLAYER_LOGIN" or slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND then
		RunNextFrame(RememberWeapons)
	end
end)

-- Combat with the pole on: put the weapons back with no key press, in the moment before combat lockdown
-- starts, when the game still allows an addon to equip weapons ("Combat lockdown begins after the
-- PLAYER_REGEN_DISABLED event fires", warcraft.wiki.gg API_InCombatLockdown). Classic Fishing
-- Companion, another addon Utilities and fishingkit-reworked do the same; the "item:ID" form is the
-- one fishingkit-reworked found to work in combat. Not while the line is out, where the swap would cut
-- the cast; the fishing key still swaps then (Core.lua). Owner 2026-11-25: "Auto swap, key as fallback".
-- Returns true when it asked for the swap.
function ns.AutoSwapWeapons()
	local weapons = ns.charDB.weapons
	if not (ns.db.swapInCombat and ns.db.autoSwapInCombat and ns.PoleEquipped() and not ns.IsHooking()
		and weapons and weapons.main and C_Item.EquipItemByName) then
		if ns.PoleEquipped() then
			ns.Trace(("combat: no automatic swap (setting %s, line out %s, weapons %s)"):format(
				tostring(ns.db.autoSwapInCombat), tostring(ns.IsHooking()), tostring(weapons and weapons.main)))
		end
		return false
	end
	ns.Trace(("combat: automatic swap to %s %s"):format(tostring(weapons.main), tostring(weapons.off)))
	C_Item.EquipItemByName("item:" .. weapons.main, INVSLOT_MAINHAND)
	if weapons.off then
		C_Item.EquipItemByName("item:" .. weapons.off, INVSLOT_OFFHAND)
	end
	return true
end

-- Macro text that puts the remembered weapons back, main hand first so a two-handed pole comes off
-- before the off hand goes on (another addon Gear.lua).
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

-- "Your fish got away!" arrives as an error or an info message depending on the client (another addon
-- Stats.lua).
local events = CreateFrame("Frame")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("UI_INFO_MESSAGE")
-- A lure applied or worn off shows as the pole changing.
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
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

events:SetScript("OnEvent", function(_, event, _, message)
	if event == "UNIT_INVENTORY_CHANGED" then
		local lureOn = ns.LureOn()
		if lureOn and not lureWasOn then
			needsLure = {}
		end
		lureWasOn = lureOn
		return
	end
	if issecretvalue and issecretvalue(message) then
		return
	end
	-- Forever refuses the cast below a zone's minimum with the game's "Skill not high enough"
	-- (SPELL_FAILED_LOW_CASTLEVEL, no number in it; seen 2026-11-25 at Theramore Isle, skill 28+25),
	-- where the emulators let the cast land. With the pole on, that is the fishing cast.
	if SPELL_FAILED_LOW_CASTLEVEL and message == SPELL_FAILED_LOW_CASTLEVEL and ns.PoleEquipped() then
		ns.RecordRefusal()
		return
	end
	if ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED then
		ns.RecordHook(false)
		local zone = ZoneID()
		if zone then
			-- Said once, when the mark is new, and only where the next press changes: the setting is
			-- When a Fish Gets Away and a lure is in the bags (owner 2026-11-25).
			local announce = not needsLure[zone] and ns.db.lureMode == ns.LURE_NEEDED and not ns.LureOn()
				and ns.FindLure() ~= nil
			needsLure[zone] = true
			ns.RefreshButton()
			if announce then
				ns.Say(ns.voice.lureNeeded)
			end
		end
	end
end)
