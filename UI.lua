-- While a pole is equipped, the key's button shows above the player's cast bar, with the next step's
-- icon and the key on it, the way action buttons show theirs (ActionButton.lua UpdateHotkeys). It sits
-- where the cast bar appears, so it follows wherever Edit Mode puts the bar. Its close button puts the remembered weapons back.
-- The button and close button are secure, so showing and hiding waits until combat ends. A first-time
-- tip asks for a key when there is none.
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

-- Clicking a CheckButton checks it; an action button only flashes.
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
	if step == "hook" then
		GameTooltip_SetTitle(GameTooltip, GetBindingName("INTERACTTARGET"))
	elseif step == "cast" then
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
-- Act on release, like any close button. Without useOnKeyDown false, SecureActionButton follows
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
-- With no weapons remembered (the pole was already on), closing just hides the button until the pole
-- comes off.
close:SetScript("PostClick", function()
	if not ns.WeaponsMacro() then
		ns.dismissed = true
		ns.RefreshButton()
	end
end)

-- The first time a pole is in hand: one Blizzard tutorial tip on the button, naming the key that
-- fishes (F by default, so it is never taken over unannounced) or asking for one when there is none.
-- Shown until the player closes it or picks a key. Right-clicking the button picks a key at any time.
-- Plain white sentences, worded like Blizzard's own tips ("Click on this icon to review new filters and
-- bag combining options.", the bags' tip; Forever's Friends, Reputation and Currency tips are the same).
local function KeyTip(key)
	return ("Press %s to fish. Right-click this icon to change the key."):format(key)
end
local NO_KEY_TIP = "Click on this icon, then press a key to fish with."
local LISTEN_TIP = "Press a key to fish with, or Escape to cancel."
local shownTip

local function TipInfo(text, acknowledged)
	return {
		text = text,
		buttonStyle = acknowledged and HelpTip.ButtonStyle.Close or HelpTip.ButtonStyle.None,
		targetPoint = HelpTip.Point.TopEdgeCenter,
		onAcknowledgeCallback = acknowledged,
	}
end

local function UpdateKeyTip()
	local wanted = holder:IsShown() and not ns.db.keyTipDone and not ns.listening
	local text = wanted and (ns.fishingKey and KeyTip(GetBindingText(ns.fishingKey)) or NO_KEY_TIP)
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
				HelpTip:Show(button, TipInfo(text, function()
					ns.db.keyTipDone = true
				end))
			end
		end)
	end
end

-- Click, then a key: binds that key to the button, as another addon's /fok bind does, with Blizzard's
-- own helpers for chords and ignored keys (BindingUtil.lua, used by the Keybindings page).
local listener = CreateFrame("Frame", nil, UIParent)
listener:Hide()
listener:EnableKeyboard(true)
listener:SetPropagateKeyboardInput(false)

local function StopListening()
	listener:Hide()
	ns.listening = nil
	HelpTip:Hide(button, LISTEN_TIP)
	ns.RefreshButton()
end

listener:SetScript("OnKeyDown", function(_, key)
	if IsKeyPressIgnoredForBinding(key) then
		return
	end
	if key == "ESCAPE" or InCombatLockdown() then
		StopListening()
		return
	end
	local chord = CreateKeyChordStringUsingMetaKeyState(key)
	-- Replace Tackletron's key rather than add one, and say which action lost the key, as Blizzard's
	-- Keybindings page does (KEY_UNBOUND_ERROR); another addon clears the old key the same way.
	for _, old in ipairs({ GetBindingKey(ns.BINDING) }) do
		SetBinding(old)
	end
	local taken = GetBindingAction(chord)
	if taken ~= "" and taken ~= ns.BINDING then
		UIErrorsFrame:AddMessage(KEY_UNBOUND_ERROR:format(GetBindingName(taken)), RED_FONT_COLOR:GetRGB())
	end
	SetBindingClick(chord, ns.BUTTON_NAME)
	SaveBindings(GetCurrentBindingSet())
	ns.db.keyTipDone = true
	StopListening()
	ns.ApplyBindings()
	ns.RefreshButton()
end)

function ns.ChooseKey()
	ns.listening = true
	if shownTip then
		HelpTip:Hide(button, shownTip)
		shownTip = nil
	end
	HelpTip:Show(button, TipInfo(LISTEN_TIP))
	listener:Show()
end

-- While the line is out the button shows the Interact Key's icon, as Blizzard's gamepad action buttons
-- do for interact (Blizzard_GamepadActionBars/ActionBarButton.xml SpecialActionIcon).
local INTERACT_ICON = "Interface\\Cursor\\Interact"

local function StepIcon(step, id)
	if step == "hook" then
		return INTERACT_ICON
	end
	if step == "cast" then
		return C_Spell.GetSpellTexture(id)
	end
	return C_Item.GetItemIconByID(id)
end

function ns.RefreshButton()
	local _, step, id = ns.NextStep()
	button.icon:SetTexture(StepIcon(step, id))
	button.HotKey:SetText(ns.fishingKey and GetBindingText(ns.fishingKey, 1) or "")
	if InCombatLockdown() then
		return
	end
	-- Kept filled in, so the close button still works once combat has started, when PreClick can no
	-- longer set it (another addon rebuilds its pole button the same way). Weapons may swap in combat on
	-- classic-era rules; unverified on Forever.
	ns.closeButton:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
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
