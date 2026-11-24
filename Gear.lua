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

-- Food that raises Fishing, read from the game: a consumable whose use spell says how much Fishing it
-- gives ("... gain 8 Fishing Skill for 15 min", Bristle Whisker Catfish's Nutritious Food, owner's
-- screenshots 2026-11-23). No food list is kept; no fishing addon checked has one. Lures say Fishing
-- too, so the lure table is left out. Item ID -> skill gained, or false; kept once the text is loaded.
local foodBonus = {}
local lureIDs = {}
for _, lure in ipairs(LURES) do
	lureIDs[lure.id] = true
end
local loading = {}

local function FoodBonus(itemID)
	if foodBonus[itemID] ~= nil then
		return foodBonus[itemID]
	end
	local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
	local _, spellID = C_Item.GetItemSpell(itemID)
	if classID ~= Enum.ItemClass.Consumable or lureIDs[itemID] or not spellID or not ns.FishingName() then
		foodBonus[itemID] = false
		return false
	end
	local text = C_Spell.GetSpellDescription(spellID)
	if not text or text == "" then
		-- Not loaded yet: look again when it is (Blizzard's SpellMixin).
		if not loading[spellID] then
			loading[spellID] = true
			Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
				ns.RefreshButton()
			end)
		end
		return false
	end
	foodBonus[itemID] = tonumber(text:match("(%d+) " .. ns.FishingName())) or false
	return foodBonus[itemID]
end

-- The food in the bags that gives the most Fishing.
function ns.FindFood()
	local best, bestBonus
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local itemID = C_Container.GetContainerItemID(bag, slot)
			local bonus = itemID and FoodBonus(itemID)
			if bonus and (not bestBonus or bonus > bestBonus) then
				best, bestBonus = itemID, bonus
			end
		end
	end
	return best
end

function ns.FoodMacro(food)
	return ("%s item:%d"):format(SLASH_USE1 or "/use", food)
end

-- Use the lure, then the pole in the main hand (another addon Gear.lua, another addon).
function ns.LureMacro(lure)
	local use = SLASH_USE1 or "/use"
	return ("%s item:%d\n%s %d"):format(use, lure, use, INVSLOT_MAINHAND)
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
	elseif ns.db.useLures and ns.ZoneNeedsLure() and not ns.LureOn() then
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
	if ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED then
		local zone = ZoneID()
		if zone then
			needsLure[zone] = true
			ns.RefreshButton()
		end
	end
end)
