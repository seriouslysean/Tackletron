-- While a pole is equipped, the key's button shows above the player's cast bar, with the next step's
-- icon and the key on it, the way action buttons show theirs (ActionButton.lua UpdateHotkeys). It sits
-- where the cast bar appears, so it follows wherever Edit Mode puts the bar. The leave arrow beside it puts the remembered weapons back.
-- The button and leave arrow are secure, so showing and hiding waits until combat ends. A first-time
-- tip names the key.
local _, ns = ...

-- Gap between the cast bar and the button.
local CAST_BAR_GAP = 12

local holder, button = ns.holder, ns.button
holder:SetSize(button:GetSize())
holder:Hide()
button:SetAllPoints(holder)

-- In its default spot the cast bar is one of Blizzard's bottom managed frames: the container places it
-- only while it shows and lets it go when it hides (ManagedFrameSystem.lua AddManagedFrame and
-- RemoveManagedFrame), so anchoring to it made the button jump after every cast. Instead the button is
-- pinned where the bar appears: read each time the bar shows, after Blizzard's layout (HookScript runs
-- after the bar's own OnShow), and saved so the next login starts there. Until the first cast ever,
-- it sits on top of the container the bar shows in (its layoutParent): a hidden managed bar has no
-- points, so anything anchored to it isn't drawn (owner: "On reload with the pole equipped the frame
-- is gone").
local function Place()
	local spot = ns.db and ns.db.castBarSpot
	local bar = PlayerCastingBarFrame
	holder:ClearAllPoints()
	if spot then
		holder:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", spot.x, spot.y + CAST_BAR_GAP)
	elseif bar:GetNumPoints() > 0 then
		holder:SetPoint("BOTTOM", bar, "TOP", 0, CAST_BAR_GAP)
	else
		holder:SetPoint("BOTTOM", bar.layoutParent or BottomManagedFrameContainer, "TOP", 0, CAST_BAR_GAP)
	end
end

PlayerCastingBarFrame:HookScript("OnShow", function(bar)
	local x, top = bar:GetCenter(), bar:GetTop()
	if not (x and top) or InCombatLockdown() then
		return
	end
	local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local spot = ns.db.castBarSpot or {}
	if spot.x ~= x * scale or spot.y ~= top * scale then
		spot.x, spot.y = x * scale, top * scale
		ns.db.castBarSpot = spot
		Place()
	end
end)

-- Clicking a CheckButton checks it; this button never stays checked.
-- After each press the macro is emptied, so a press in combat, where PreClick can't pick the step,
-- does nothing instead of repeating a stale equip or lure.
button:SetScript("PostClick", function(self)
	self:SetChecked(false)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", "")
	end
end)

local function ShowStepTooltip(self)
	local _, step, id = ns.NextStep()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if step == "hook" or step == "cast" then
		GameTooltip:SetSpellByID(ns.FISHING_SPELL_ID)
	else
		GameTooltip:SetItemByID(id)
	end
	GameTooltip:Show()
end
button:SetScript("OnEnter", ShowStepTooltip)
button:SetScript("OnLeave", GameTooltip_Hide)

-- Blizzard's leave button, the red arrow that leaves a vehicle or taxi (VehicleLeaveButton.xml: same
-- size, textures and highlight), beside the fishing button; secure so its click can equip (owner
-- 2026-11-23: "The x is weird in the icon", chose "Leave-vehicle arrow").
local TEX = { 0.140625, 0.859375, 0.140625, 0.859375 }
local close = CreateFrame("Button", "TackletronPutBackButton", holder, "SecureActionButtonTemplate")
-- Centered on the button: lining up the bottoms left the smaller arrow sitting low (owner's
-- screenshot, "It's not aligned"). Anchored to the button itself, a frame: a protected frame cannot
-- anchor to a texture such as the button's icon ("Cannot anchor protected frames to regions").
close:SetPoint("LEFT", button, "RIGHT", 6, 0)
close:SetSize(32, 32)
close:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
close:GetNormalTexture():SetTexCoord(unpack(TEX))
close:SetPushedTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
close:GetPushedTexture():SetTexCoord(unpack(TEX))
close:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
-- A title only, as the leave button's own tooltip (VehicleLeaveButton.lua, LEAVE_VEHICLE).
close:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.WeaponsMacro() and "Put Weapons Back" or CLOSE)
	GameTooltip:Show()
end)
close:SetScript("OnLeave", GameTooltip_Hide)
-- Act on release, like Blizzard's buttons. Without useOnKeyDown false, SecureActionButton follows
-- Cast on Key Down (on by default) and waits for a down click this button never gets (SecureTemplates.lua
-- SecureActionButton_OnClick; another addon sets its secure buttons up the same way).
close:RegisterForClicks("AnyUp")
close:SetAttribute("useOnKeyDown", false)
close:SetAttribute("type", "macro")
ns.closeButton = close
close:SetScript("PreClick", function(self)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	end
end)
-- With no weapons remembered (the pole was already on), the arrow just hides the button until the pole
-- comes off.
close:SetScript("PostClick", function()
	if not ns.WeaponsMacro() then
		ns.dismissed = true
		ns.RefreshButton()
	end
end)

-- A small action button left of the fishing button showing the best lure in the bags, with its count,
-- when there is one (owner 2026-11-23: "show the highest bait in s square if you have some"). Clicking
-- it puts the lure on the pole, whether or not one was suggested. Anchored frame to frame: a protected
-- frame cannot anchor to a texture.
local SQUARE_SCALE = 0.7
local lureSquare = CreateFrame("CheckButton", nil, holder, "ActionButtonTemplate, SecureActionButtonTemplate")
lureSquare:SetScale(SQUARE_SCALE)
lureSquare:SetPoint("RIGHT", button, "LEFT", -8, 0)
lureSquare:RegisterForClicks("AnyUp")
lureSquare:SetAttribute("useOnKeyDown", false)
lureSquare:SetAttribute("type", "macro")
lureSquare:SetScript("PostClick", function(self)
	self:SetChecked(false)
end)
lureSquare:SetScript("OnEnter", function(self)
	if self.item then
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetItemByID(self.item)
		GameTooltip:Show()
	end
end)
lureSquare:SetScript("OnLeave", GameTooltip_Hide)
lureSquare:Hide()
ns.lureSquare = lureSquare

-- Out of combat only: the square is secure. Its macro is kept filled in, so it still works in combat.
local function UpdateLureSquare()
	local lure = ns.FindLure()
	lureSquare.item = lure
	if lure then
		lureSquare.icon:SetTexture(C_Item.GetItemIconByID(lure))
		lureSquare.Count:SetText(C_Item.GetItemCount(lure))
		lureSquare:SetAttribute("macrotext", ns.LureMacro(lure))
	end
	lureSquare:SetShown(lure ~= nil)
end

-- The first time a pole is in hand: one Blizzard tutorial tip on the button, naming the key that
-- fishes, so F is never taken over unannounced. Shown until the player closes it or opens the options
-- by right-clicking. A plain white sentence, worded like Blizzard's own tips ("Right-click to favorite a
-- toy. Favorite toys are pinned to the first page.", the Toy Box's).
local KEY_TIP = "Press %s to fish. Right-click this icon to change the key."
local shownTip

local function UpdateKeyTip()
	local text = holder:IsShown() and not ns.db.keyTipDone and ns.fishingKey
		and KEY_TIP:format(GetBindingText(ns.fishingKey))
	if shownTip and shownTip ~= text then
		HelpTip:Hide(button, shownTip)
		shownTip = nil
	end
	if text and not shownTip then
		shownTip = text
		-- A frame later: shown during login, the tip measured its text before the font was ready and
		-- cut off the last line (owner's screenshot).
		RunNextFrame(function()
			if shownTip == text then
				HelpTip:Show(button, {
					text = text,
					buttonStyle = HelpTip.ButtonStyle.Close,
					targetPoint = HelpTip.Point.TopEdgeCenter,
					onAcknowledgeCallback = function()
						ns.db.keyTipDone = true
					end,
				})
			end
		end)
	end
end

local function StepIcon(step, id)
	if step == "hook" or step == "cast" then
		return C_Spell.GetSpellTexture(ns.FISHING_SPELL_ID)
	end
	return C_Item.GetItemIconByID(id)
end

function ns.RefreshButton()
	local _, step, id = ns.NextStep()
	button.icon:SetTexture(StepIcon(step, id))
	-- A lure is suggested by the button showing the lure with Blizzard's soft highlight: the template's
	-- SpellHighlightTexture, the mouse-over frame at 40% (ActionButtonTemplate.xml). Steady and faint
	-- (owner 2026-11-23: "The glow is pretty annoying", "The glow is intense"). The line being out shows
	-- only on the cast bar below; the icon stays Fishing's, unmarked (owner chose "Nothing").
	button.SpellHighlightTexture:SetShown(step == "lure")
	button.HotKey:SetText(ns.fishingKey and GetBindingText(ns.fishingKey, 1) or "")
	if InCombatLockdown() then
		return
	end
	-- Kept filled in, so the leave arrow still works once combat has started, when PreClick can no
	-- longer set it (another addon rebuilds its pole button the same way). Weapons may swap in combat on
	-- classic-era rules; unverified on Forever.
	ns.closeButton:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
	UpdateLureSquare()
	holder:SetShown(ns.PoleEquipped() and not ns.dismissed)
	UpdateKeyTip()
end

local events = CreateFrame("Frame")
-- Core.lua refreshes after equipment changes, once the fishing key is known.
for _, event in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "UPDATE_BINDINGS",
	"ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
-- A lure applied or worn off shows as the pole changing.
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		Place()
	end
	ns.RefreshButton()
end)
