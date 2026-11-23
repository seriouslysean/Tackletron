-- While a pole is equipped, the key's button shows above the player's cast bar, with the next step's
-- icon and the key on it, the way action buttons show theirs (ActionButton.lua UpdateHotkeys). Anchored to PlayerCastingBarFrame, so it
-- follows wherever Edit Mode puts the cast bar. Its close button puts the remembered weapons back.
-- The button and close button are secure, so showing and hiding waits until combat ends.
local _, ns = ...

-- Gap between the cast bar and the button.
local CAST_BAR_GAP = 12

local holder, button = ns.holder, ns.button
holder:SetSize(button:GetSize())
holder:SetPoint("BOTTOM", PlayerCastingBarFrame, "TOP", 0, CAST_BAR_GAP)
holder:Hide()
button:SetAllPoints(holder)

-- Clicking a CheckButton checks it; an action button only flashes.
button:SetScript("PostClick", function(self)
	self:SetChecked(false)
end)

local function ShowStepTooltip(self)
	local _, step, id = ns.NextStep()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if step == "cast" then
		GameTooltip:SetSpellByID(id)
	else
		GameTooltip:SetItemByID(id)
	end
	GameTooltip:Show()
end
button:SetScript("OnEnter", ShowStepTooltip)
button:SetScript("OnLeave", GameTooltip_Hide)

-- Blizzard's close button, made secure so its click can equip.
local close = CreateFrame("Button", "TackletronPutBackButton", holder, "SecureActionButtonTemplate, UIPanelCloseButtonNoScripts")
close:SetPoint("CENTER", button, "TOPRIGHT", -2, -2)
close:SetSize(24, 24)
close:RegisterForClicks("AnyUp")
close:SetAttribute("type", "macro")
close:SetScript("PreClick", function(self)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	end
end)
-- With no weapons remembered (the pole was already on), closing just hides the button until the pole
-- comes off.
close:SetScript("PostClick", function()
	if not ns.WeaponsMacro() then
		ns.dismissed = true
		ns.RefreshButton()
	end
end)
close:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.WeaponsMacro() and "Put weapons back" or CLOSE)
	GameTooltip:Show()
end)
close:SetScript("OnLeave", GameTooltip_Hide)

local function StepIcon(step, id)
	if step == "cast" then
		return C_Spell.GetSpellTexture(id)
	end
	return C_Item.GetItemIconByID(id)
end

function ns.RefreshButton()
	local _, step, id = ns.NextStep()
	button.icon:SetTexture(StepIcon(step, id))
	local key = GetBindingKey(ns.BINDING)
	button.HotKey:SetText(key and GetBindingText(key, 1) or "")
	if InCombatLockdown() then
		return
	end
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
	holder:SetShown(ns.PoleEquipped() and not ns.dismissed)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "UPDATE_BINDINGS",
	"ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
-- A lure applied or worn off shows as the pole changing.
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
events:SetScript("OnEvent", ns.RefreshButton)
