-- Open Clams: after a catch, one clam from the bags is opened with no key press (docs/design.md, "Clams").
local _, ns = ...

-- Each takes a slot of its own, and what is in it stacks.
local CLAMS = { [5523] = true, [5524] = true, [7973] = true } -- Small Barnacled, Thick-shelled, Big-mouth
-- Room for a clam's meat and a pearl.
local FREE_SLOTS = 2
-- With one of these windows open, using an item sells, sends, trades or stores it.
local TAKES_ITEMS = { "TradePartner", "Merchant", "Vendor", "Banker", "CharacterBanker", "AccountBanker", "GuildBanker",
	"MailInfo", "Auctioneer" }

-- A catch no clam was opened for yet.
local caught = false

local function FindClam()
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local item = C_Container.GetContainerItemID(bag, slot)
			if CLAMS[item or 0] then
				return bag, slot, item
			end
		end
	end
end

-- A quiver or a soul bag, any bag of another type than 0, takes no meat.
local function HasRoom()
	local free = 0
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		local slots, bagType = C_Container.GetContainerNumFreeSlots(bag)
		if bagType == 0 then
			free = free + slots
		end
	end
	return free >= FREE_SLOTS
end

local function WindowTakesItems()
	for _, name in ipairs(TAKES_ITEMS) do
		if C_PlayerInteractionManager.IsInteractingWithNpcOfType(Enum.PlayerInteractionType[name]) then
			return true
		end
	end
	return false
end

-- A cast can be hidden in a dungeon, so it is tested against nil only.
local function Busy()
	return InCombatLockdown() or not ns.PoleEquipped() or UnitCastingInfo("player") ~= nil
		or UnitChannelInfo("player") ~= nil or SpellIsTargeting() or GetCursorInfo() ~= nil
end

-- The fish can reach the bags after its window closes, so a catch with no clam in the bags waits for them to change.
local OpenClam = ns.toolkit:Coalesce(ns.module, function()
	if GetNumLootItems() > 0 then
		return
	end
	local bag, slot, item = FindClam()
	if not bag then
		return
	end
	caught = false
	if not Busy() and HasRoom() and not WindowTakesItems() then
		ns.module.log.working("clam open", "item", item)
		C_Container.UseContainerItem(bag, slot)
	end
end, nil, "clam open")

local function AfterCatch()
	if caught and ns.options.openClams then
		OpenClam()
	end
end

-- A clam's own loot is not fishing loot, so one clam does not lead to the next (docs/design.md, "Clams").
local function Caught()
	caught = caught or IsFishingLoot()
end

ns.toolkit:EventFrame(ns.module, {
	LOOT_READY = Caught,
	LOOT_OPENED = Caught,
	LOOT_CLOSED = AfterCatch,
	BAG_UPDATE_DELAYED = AfterCatch,
})
