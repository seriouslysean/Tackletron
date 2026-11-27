-- While a pole is equipped, the key's button shows above the player's cast bar, with Fishing's
-- icon and its key, as action buttons show theirs. It sits where the cast bar appears; the leave arrow
-- beside it puts the weapons back. Secure frames, so showing and hiding waits for combat to end.
local addonName, ns = ...
local L = ns.L

-- Gap between the cast bar and the button.
local CAST_BAR_GAP = 12

local holder, button = ns.holder, ns.button
holder:SetSize(button:GetSize())
holder:Hide()
button:SetAllPoints(holder)

-- The hidden cast bar has no position, so the row sits where it appears: saved per character, on the
-- bar's container until the first cast. In controller mode that is mid-screen, so the row sits above
-- the gamepad bars' page markers instead (Blizzard_GamepadActionBars ActionBarTemplates.xml).
local function Place()
	local spot = ns.charDB and ns.charDB.castBarSpot
	local bar = PlayerCastingBarFrame
	local pad = ns.toolkit.IsGamepadUI() and GamepadMainActionBarFrame
	if InCombatLockdown() then
		return
	end
	holder:ClearAllPoints()
	if pad then
		holder:SetPoint("BOTTOM", pad.PageUnit.PageTracker, "TOP", 0, CAST_BAR_GAP)
	elseif spot then
		holder:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", spot.x, spot.y + CAST_BAR_GAP)
	elseif bar:GetNumPoints() > 0 then
		holder:SetPoint("BOTTOM", bar, "TOP", 0, CAST_BAR_GAP)
	else
		holder:SetPoint("BOTTOM", bar.layoutParent or BottomManagedFrameContainer, "TOP", 0, CAST_BAR_GAP)
	end
end
--@debug@
Place = ns.Timed("row place", Place)
--@end-debug@

PlayerCastingBarFrame:HookScript("OnShow", function(bar)
	local x, top = bar:GetCenter(), bar:GetTop()
	if not (x and top) or InCombatLockdown() then
		return
	end
	local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local spot = ns.charDB.castBarSpot or {}
	if spot.x ~= x * scale or spot.y ~= top * scale then
		spot.x, spot.y = x * scale, top * scale
		ns.charDB.castBarSpot = spot
		Place()
	end
end)

-- After the player moves the cast bar in Edit Mode, the row follows it at once instead of after the
-- next cast: the saved spot is dropped and the row anchors to the bar (Blizzard_EditMode
-- EditModeManager.lua fires EventRegistry "EditMode.Exit").
EventRegistry:RegisterCallback("EditMode.Exit", function()
	if ns.charDB and not InCombatLockdown() then
		ns.charDB.castBarSpot = nil
		Place()
	end
end, holder)

-- Clicking a CheckButton checks it; this button never stays checked.
-- After each press the macro is emptied, so a press in combat, where PreClick can't pick the step,
-- does nothing instead of repeating a stale equip or lure.
button:SetScript("PostClick", function(self)
	self:SetChecked(false)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", "")
	end
end)

-- The button shows only while a pole is equipped, so it is always Fishing's.
-- Under Fishing's own tooltip: the player's effective skill and what Tackletron has seen in this zone
-- (Zones.lua). Facts only; no zone level is guessed.
local ZONE_SKILL = L["Your Fishing skill is %d."]
local ZONE_EXPECTED = L["This zone needs Fishing %d to cast and %d to keep every fish. Not yet tested here."]
local ZONE_LEARNED = L["This zone needs Fishing %d to cast and %d to keep every fish."]
local ZONE_CAUGHT = L["You caught a fish here at %d."]
local ZONE_ESCAPED = L["A fish got away from you here at %d."]
local ZONE_REFUSED = L["Skill not high enough here at %d."]

button:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetSpellByID(ns.FISHING_SPELL_ID)
	local skill, seen = ns.EffectiveSkill(), ns.ZoneFishing()
	if skill then
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		GameTooltip_AddHighlightLine(GameTooltip, ZONE_SKILL:format(skill))
		local estimate = ns.FishingEstimate()
		if estimate then
			local color = skill < estimate.minimum and RED_FONT_COLOR or skill < estimate.noEscape and NORMAL_FONT_COLOR
				or GREEN_FONT_COLOR
			GameTooltip_AddColoredLine(GameTooltip, (estimate.seen and ZONE_LEARNED or ZONE_EXPECTED):format(estimate.minimum,
				estimate.noEscape), color)
		end
		if seen and seen.minCatch then
			GameTooltip_AddNormalLine(GameTooltip, ZONE_CAUGHT:format(seen.minCatch))
		end
		if seen and seen.maxEscape then
			GameTooltip_AddNormalLine(GameTooltip, ZONE_ESCAPED:format(seen.maxEscape))
		end
		if seen and seen.maxRefused then
			GameTooltip_AddErrorLine(GameTooltip, ZONE_REFUSED:format(seen.maxRefused))
		end
	end
	GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- Blizzard's leave-vehicle arrow, secure so its click can equip: its texture's inset and the size and
-- gap it is drawn at.
local TEX = { 0.140625, 0.859375, 0.140625, 0.859375 }
local ARROW_SIZE, ARROW_GAP = 32, 6
local close = CreateFrame("Button", addonName .. "PutBackButton", holder, "SecureActionButtonTemplate")
-- Centered on the button, anchored to the frame: a protected frame can't anchor to a texture.
close:SetPoint("LEFT", button, "RIGHT", ARROW_GAP, 0)
close:SetSize(ARROW_SIZE, ARROW_SIZE)
close:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
close:GetNormalTexture():SetTexCoord(unpack(TEX))
close:SetPushedTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
close:GetPushedTexture():SetTexCoord(unpack(TEX))
close:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
-- A title only, as the leave button's own tooltip (VehicleLeaveButton.lua, LEAVE_VEHICLE).
close:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.WeaponsMacro() and L["Put Weapons Back"] or CLOSE)
	GameTooltip:Show()
end)
close:SetScript("OnLeave", GameTooltip_Hide)
-- Act on release, like Blizzard's buttons. Without useOnKeyDown false, SecureActionButton follows
-- Cast on Key Down (on by default) and waits for a down click this button never gets (SecureTemplates.lua
-- SecureActionButton_OnClick).
close:RegisterForClicks("AnyUp")
close:SetAttribute("useOnKeyDown", false)
close:SetAttribute("type", "macro")
ns.closeButton = close
-- Insecure code can't hide the row in combat, so the arrow's click hides it through secure code.
SecureHandlerWrapScript(close, "OnClick", ns.secureOwner, [[
	if PlayerInCombat() then
		return nil, "hide"
	end
]], [[
	owner:GetFrameRef("holder"):Hide()
]])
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

-- Dimmed as an action button shows what can't be used (ActionButton.lua, 0.4).
local UNUSABLE_SHADE = 0.4

-- Squares for the best lure and Fishing food in the bags, with their counts. A click uses the item;
-- the key never eats, since eating means sitting.
local SQUARE_SCALE = 0.7
local SQUARE_GAP = 8

local function ItemSquare()
	local square = CreateFrame("CheckButton", nil, holder, "ActionButtonTemplate, SecureActionButtonTemplate")
	square:SetScale(SQUARE_SCALE)
	square:RegisterForClicks("AnyUp")
	square:SetAttribute("useOnKeyDown", false)
	square:SetAttribute("type", "macro")
	square:SetScript("PostClick", function(self)
		self:SetChecked(false)
	end)
	square:SetScript("OnEnter", function(self)
		if self.item then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.item)
			GameTooltip:Show()
		end
	end)
	square:SetScript("OnLeave", GameTooltip_Hide)
	square:Hide()
	return square
end

local lureSquare, foodSquare = ItemSquare(), ItemSquare()
ns.lureSquare, ns.foodSquare = lureSquare, foodSquare

-- Right-click steps through when the key uses the lure, shown as the pet bar shows autocast: corner
-- marks while it may, circling lights for always. Left-click uses the lure.
local LURE_CHANGE_HINT = L["Right-click to change."]
local LURE_ON_POLE = L["Lure on your fishing pole"]

lureSquare:SetAttribute("type", nil)
lureSquare:SetAttribute("type1", "macro")
lureSquare:SetScript("PostClick", function(self, mouseButton)
	self:SetChecked(false)
	if mouseButton == "RightButton" then
		ns.db.lureMode = ns.db.lureMode % #ns.LURE_MODES + 1
		ns.RefreshButton()
		ns.toolkit:Say(ns.module, ns.voice.lureMode[ns.db.lureMode])
		if GameTooltip:IsOwned(self) then
			self:GetScript("OnEnter")(self)
		end
	end
end)
lureSquare:HookScript("OnEnter", function(self)
	if not self.item then
		-- A stand-in: the lure on the pole, none left in the bags.
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(LURE_ON_POLE, HIGHLIGHT_FONT_COLOR:GetRGB())
	end
	do
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		GameTooltip_AddHighlightLine(GameTooltip, ns.LURE_MODE_LABEL:format(ns.LURE_MODES[ns.db.lureMode]))
		GameTooltip_AddInstructionLine(GameTooltip, LURE_CHANGE_HINT)
		GameTooltip:Show()
	end
end)

-- Out of combat only, since the squares are secure. The lure square also stays while a lure is on the
-- pole and none is in the bags, dimmed at 0 like an action button out of items, with the buff's icon.
local PLACEHOLDER_LURE = 6529 -- Shiny Bauble: its icon only

local function LureForSquare()
	local lure = ns.FindLure()
	if lure then
		return lure, true
	end
	if ns.LureOn() then
		return PLACEHOLDER_LURE, false
	end
end

local function UpdateSquares()
	local anchor = button
	local lure, lureInBags = LureForSquare()
	local food = ns.FindFood()
	for _, entry in ipairs({
		{ lureSquare, lure, lureInBags, ns.LureMacro },
		{ foodSquare, food, food ~= nil, ns.FoodMacro },
	}) do
		local square, item, inBags, macro = unpack(entry)
		-- A stand-in has no item of its own: no item tooltip, and a click uses nothing.
		square.item = inBags and item or nil
		if item then
			local shade = inBags and 1 or UNUSABLE_SHADE
			square.icon:SetTexture(not inBags and ns.LureIcon() or C_Item.GetItemIconByID(item))
			square.icon:SetVertexColor(shade, shade, shade)
			square.Count:SetText(inBags and C_Item.GetItemCount(item) or 0)
			square:SetAttribute("macrotext", inBags and macro(item) or "")
			square:ClearAllPoints()
			square:SetPoint("RIGHT", anchor, "LEFT", -SQUARE_GAP, 0)
			anchor = square
		end
		square:SetShown(item ~= nil)
	end
end
--@debug@
UpdateSquares = ns.Timed("row squares", UpdateSquares)
--@end-debug@

-- Time left on a lure or Well Fed, as the action button's own sweep. The client gives a lure's time
-- left but not its length, so the sweep starts when the lure is first seen.
local lureStart, lureLength, lureEnd

local function UpdateActive()
	-- The current call; GetWeaponEnchantInfo is a deprecated shim over it (Blizzard_Deprecated
	-- Deprecated_12_1_0.lua).
	local lure = C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)
	local msLeft = lure and lure.remainingTimeMs
	if lure and ns.PoleEquipped() and msLeft then
		local ends = GetTime() + msLeft / 1000
		-- A new or refreshed lure ends at a different time.
		if not lureEnd or math.abs(ends - lureEnd) > 2 then
			lureStart, lureLength, lureEnd = GetTime(), msLeft / 1000, ends
		end
		CooldownFrame_Set(lureSquare.cooldown, lureStart, lureLength, true)
	else
		lureEnd = nil
		CooldownFrame_Clear(lureSquare.cooldown)
	end
	local fed = C_UnitAuras.GetPlayerAuraBySpellID(ns.WELL_FED)
	-- Aura numbers can be secret in restricted areas; then the time isn't shown.
	if fed and ns.toolkit.Readable(fed.duration) and fed.duration > 0 then
		CooldownFrame_Set(foodSquare.cooldown, fed.expirationTime - fed.duration, fed.duration, true)
	else
		CooldownFrame_Clear(foodSquare.cooldown)
	end
end

-- Tips from HelpTipTemplate frames of our own: HelpTip:Show lends a frame from Blizzard's pool, which the
-- action bars walk in combat, and our write there blocks them (docs/client-notes.md). Controller mode
-- shows no tips at all, as Blizzard's own.
local function NewTip()
	return CreateFrame("Frame", nil, nil, "HelpTipTemplate")
end

local function TipShowing(tip)
	return tip.info ~= nil and tip:IsShown()
end

local function ShowTip(tip, parent, info)
	-- Blizzard's own tips skip a pad and the player's hidden-tips setting (HelpTip.lua AreHelpTipsEnabled).
	if ns.toolkit.IsGamepadUI() or GetCVarBool("hideHelptips") or TipShowing(tip) then
		return
	end
	-- What HelpTip:Show and the pool's reset do for a lent frame.
	tip:Reset()
	tip.width = HelpTip.width
	tip:SetWidth(tip.width)
	tip:Init(parent, info, parent)
	tip:Show()
end

local function HideTip(tip)
	if TipShowing(tip) then
		tip:Close()
	end
end

-- The first time a pole is in hand, one tutorial tip names the key that fishes, so F is never taken
-- over unannounced.
local KEY_TIP = L["Press %s to fish. Right-click this icon to change the key."]
local keyTip = NewTip()
local shownTip

-- Fishing with the key is what the tip asks, so the first press ends it, as Blizzard's tutorials end.
function ns.AcknowledgeKeyTip()
	if TipShowing(keyTip) then
		keyTip:Acknowledge()
	end
end

local function UpdateKeyTip()
	local text = holder:IsShown() and not ns.db.keyTipDone and ns.fishingKey
		and KEY_TIP:format(GetBindingText(ns.fishingKey))
	if shownTip and shownTip ~= text then
		HideTip(keyTip)
		shownTip = nil
	end
	if text and not shownTip then
		shownTip = text
		-- A frame later, so the tip measures its text after the font is ready.
		RunNextFrame(function()
			if shownTip == text then
				ShowTip(keyTip, button, {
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

-- In a fight with the pole on, a tip on the leave arrow, which works in combat. Tip frames aren't
-- protected, so it may show and hide in combat.
local COMBAT_TIP = L["Your fishing pole is equipped. Click here to put your weapons back."]
local COMBAT_TIP_KEY = L["Your fishing pole is equipped. Press %s or click here to put your weapons back."]
local inCombat, combatTipShown, combatSaid, autoSwapped = false, false, false, false
local combatTip = NewTip()

-- The key that swaps back in combat, as the button shows it; nil when the setting is off or no key is set.
local function CombatKeyText()
	return ns.db.swapInCombat and ns.fishingKey and GetBindingText(ns.fishingKey, 1) or nil
end

local function UpdateCombatTip()
	local poleInFight = inCombat and not ns.dismissed and ns.PoleEquipped() and ns.WeaponsMacro() ~= nil
	-- Once the weapons have gone back mid-fight, the player knows how; the tip stops for good.
	if inCombat and combatTipShown and not autoSwapped and not ns.PoleEquipped() then
		ns.db.combatTipDone = true
	end
	-- Said once per fight; the tip may come back if the pole goes on again.
	if poleInFight and not combatSaid then
		combatSaid = true
		if ns.db.chatAlerts then
			ns.toolkit:Say(ns.module, ns.db.swapInCombat and ns.voice.combatSwap or ns.voice.combat)
		end
	end
	-- No tip while the automatic swap is on its way; it shows if the pole is still on afterwards.
	local want = poleInFight and not ns.db.combatTipDone and not autoSwapped
	if want and not combatTipShown then
		local key = CombatKeyText()
		ShowTip(combatTip, close, {
			text = key and COMBAT_TIP_KEY:format(key) or COMBAT_TIP,
			buttonStyle = HelpTip.ButtonStyle.None,
			targetPoint = HelpTip.Point.TopEdgeCenter,
		})
	elseif combatTipShown and not want then
		HideTip(combatTip)
	end
	combatTipShown = want
end

function ns.RefreshButton()
	-- No pole and nothing of the row showing: nothing to update, so ordinary play costs next to nothing.
	if not ns.PoleEquipped() and not holder:IsShown() and not combatTipShown and not shownTip then
		if not InCombatLockdown() then
			ns.dismissed = nil
		end
		return
	end
	-- Always Fishing's icon; the cast bar shows the line is out.
	button.icon:SetTexture(C_Spell.GetSpellTexture(ns.FISHING_SPELL_ID))
	-- Dimmed when the player's skill is below this zone's fishing level, or no higher than a skill the
	-- game refused here.
	local estimate, skill, seen = ns.FishingEstimate(), ns.EffectiveSkill(), ns.ZoneFishing()
	local below = skill and (estimate and skill < estimate.minimum or seen and seen.maxRefused and skill <= seen.maxRefused)
	local shade = below and UNUSABLE_SHADE or 1
	button.icon:SetVertexColor(shade, shade, shade)
	-- A needed lure gets the template's steady "new" frame, not the animated alert. Marked whether or not
	-- the key applies lures; the setting only decides that.
	lureSquare.NewActionTexture:SetShown(not ns.LureOn() and (ns.ZoneNeedsLure() or ns.db.lureMode == ns.LURE_ALWAYS))
	lureSquare.AutoCastOverlay:SetShown(ns.db.lureMode ~= ns.LURE_NEVER)
	lureSquare.AutoCastOverlay:ShowAutoCastEnabled(ns.db.lureMode == ns.LURE_ALWAYS)
	-- Blizzard's gamepad bars show no key text; a pad button's place says which it is.
	local keyText = not ns.toolkit.IsGamepadUI() and ns.fishingKey and GetBindingText(ns.fishingKey, 1) or ""
	button.HotKey:SetText(keyText)
	UpdateActive()
	UpdateCombatTip()
	if InCombatLockdown() then
		return
	end
	-- Kept filled in, so the leave arrow still works once combat has started, when PreClick can no
	-- longer set it. Weapons swapping in combat on classic-era rules is unverified on Forever.
	ns.closeButton:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
	UpdateSquares()
	-- An automatic swap lands after lockdown starts, when the row can't be hidden; hide it now. It
	-- comes back after the fight if the pole is still on.
	local show = ns.PoleEquipped() and not ns.dismissed and not autoSwapped
	if show ~= holder:IsShown() and ns.toolkit:IsLogging(ns.module) then
		local point, anchor = holder:GetPoint(1)
		ns.toolkit:Trace(ns.module, "row %s: pole %s, dismissed %s, swapped %s, at %s on %s", show and "shown" or "hidden",
			tostring(ns.PoleEquipped()), tostring(ns.dismissed), tostring(autoSwapped), tostring(point),
			anchor and (anchor:GetDebugName() or "?") or "nothing")
	end
	holder:SetShown(show)
	UpdateKeyTip()
end

-- Core.lua refreshes after equipment changes and key changes, once the fishing key is known.
-- A lure applied or worn off shows as the pole changing.
local function Refresh()
	ns.RefreshButton()
end

local handlers = {
	PLAYER_LOGIN = function()
		Place()
		ns.RefreshButton()
	end,
	-- The gamepad bars lay themselves out on entering the world, after login; place the row again then.
	PLAYER_ENTERING_WORLD = function()
		RunNextFrame(function()
			Place()
			ns.RefreshButton()
			if ns.toolkit:IsLogging(ns.module) then
				ns.toolkit:Trace(ns.module, "row after entering: shown %s, visible %s, bottom %s", tostring(holder:IsShown()),
					tostring(holder:IsVisible()), tostring(holder:GetBottom()))
			end
		end)
	end,
	BAG_UPDATE_DELAYED = Refresh,
	ZONE_CHANGED_NEW_AREA = Refresh,
	ZONE_CHANGED = Refresh,
	SKILL_LINES_CHANGED = Refresh,
	UNIT_INVENTORY_CHANGED = Refresh,
	-- Mounting up ends the fishing, and a pad has no press for the leave arrow.
	PLAYER_MOUNT_DISPLAY_CHANGED = function()
		if IsMounted() and not InCombatLockdown() then
			ns.EquipWeapons("mount")
		end
		ns.RefreshButton()
	end,
	PLAYER_REGEN_DISABLED = function()
		-- Lockdown starts after this event, so InCombatLockdown can't be asked yet.
		inCombat = true
		autoSwapped = ns.AutoSwapWeapons()
		-- The pole is on its way off, and sound can still change before lockdown (Sound.lua).
		if autoSwapped then
			ns.RestoreSound()
		end
		ns.RefreshButton()
	end,
	-- The interface style switches without a reload; the row moves with it, after combat if in one.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		Place()
		ns.RefreshButton()
	end,
	PLAYER_REGEN_ENABLED = function()
		Place()
		inCombat = false
		autoSwapped = false
		combatSaid = false
		ns.RefreshButton()
	end,
	-- Well Fed coming or going. Auras change constantly in combat, so only the sweeps are updated, and
	-- only while the row shows them.
	UNIT_AURA = function()
		if holder:IsShown() then
			UpdateActive()
		end
	end,
}
--@debug@
ns.TimeHandlers(handlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_INVENTORY_CHANGED = "player", UNIT_AURA = "player" } })
--@debug@
ns.MarkLoaded("UI")
--@end-debug@
