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

-- Zones (uiMapID) where a fish got away this session. A lure goes on there and stays on; skill alone
-- wasn't enough. Kept for the session only.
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

local function FishingRank()
	local fishing = select(4, GetProfessions())
	if fishing then
		local _, _, rank = GetProfessionInfo(fishing)
		return rank or 0
	end
	return 0
end

-- The best lure in the bags the character can use.
local function FindLure()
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

-- Macro text for the next press.
function ns.NextStep()
	if not ns.PoleEquipped() then
		local bag, slot = FindPole()
		if bag then
			return ("%s %d %d %d"):format(SLASH_EQUIP_TO_SLOT1 or "/equipslot", INVSLOT_MAINHAND, bag, slot)
		end
	elseif ns.ZoneNeedsLure() and not ns.LureOn() then
		local lure = FindLure()
		if lure then
			-- Use the lure, then the pole in the main hand (another addon Gear.lua, another addon).
			local use = SLASH_USE1 or "/use"
			return ("%s item:%d\n%s %d"):format(use, lure, use, INVSLOT_MAINHAND)
		end
	end
	return ns.CastMacro()
end

-- "Your fish got away!" arrives as an error or an info message depending on the client (another addon
-- Stats.lua).
local events = CreateFrame("Frame")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("UI_INFO_MESSAGE")
events:SetScript("OnEvent", function(_, _, _, message)
	if issecretvalue and issecretvalue(message) then
		return
	end
	if ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED then
		local zone = ZoneID()
		if zone then
			needsLure[zone] = true
		end
	end
end)
