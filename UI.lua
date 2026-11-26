-- While a pole is equipped, the key's button shows above the player's cast bar, with Fishing's
local L = LibStub("AceLocale-3.0"):GetLocale("Tackletron")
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
	local spot = ns.charDB and ns.charDB.castBarSpot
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
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(ZONE_SKILL:format(skill), HIGHLIGHT_FONT_COLOR:GetRGB())
		local estimate = ns.FishingEstimate()
		if estimate then
			local color = skill < estimate.minimum and RED_FONT_COLOR or skill < estimate.noEscape and NORMAL_FONT_COLOR
				or GREEN_FONT_COLOR
			GameTooltip:AddLine((estimate.seen and ZONE_LEARNED or ZONE_EXPECTED):format(estimate.minimum,
				estimate.noEscape), color:GetRGB())
		end
		if seen and seen.minCatch then
			GameTooltip:AddLine(ZONE_CAUGHT:format(seen.minCatch), NORMAL_FONT_COLOR:GetRGB())
		end
		if seen and seen.maxEscape then
			GameTooltip:AddLine(ZONE_ESCAPED:format(seen.maxEscape), NORMAL_FONT_COLOR:GetRGB())
		end
		if seen and seen.maxRefused then
			GameTooltip:AddLine(ZONE_REFUSED:format(seen.maxRefused), RED_FONT_COLOR:GetRGB())
		end
	end
	GameTooltip:Show()
end)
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
	GameTooltip_SetTitle(GameTooltip, ns.WeaponsMacro() and L["Put Weapons Back"] or CLOSE)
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
-- In combat the row is hidden by the secure owner once the arrow is clicked (Core.lua), as insecure code
-- can't hide it until the fight ends.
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

-- Small action buttons left of the fishing button for the best lure and the best Fishing food in the
-- bags, each with its count, shown when there is one (owner 2026-11-23: "show the highest bait in s
-- square if you have some, snd the food"). Clicking uses the item, whether or not it is needed; the
-- key never eats, since eating means sitting for ten seconds. Anchored frame to frame: a protected
-- frame cannot anchor to a texture.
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

-- Right-click the lure steps through when the key uses it: always, when fish get away, never. Shown
-- the way the pet bar shows autocast (PetActionBar.lua, the template's own AutoCastOverlay): corner
-- marks while the key may use it, circling lights for always. The change is said in chat (Voice.lua).
-- Left-click still uses the lure.
local LURE_CHANGE_HINT = L["Right-click to change."]
local LURE_ON_POLE = L["Lure on your fishing pole"]

lureSquare:SetAttribute("type", nil)
lureSquare:SetAttribute("type1", "macro")
lureSquare:SetScript("PostClick", function(self, mouseButton)
	self:SetChecked(false)
	if mouseButton == "RightButton" then
		ns.db.lureMode = ns.db.lureMode % #ns.LURE_MODES + 1
		ns.RefreshButton()
		ns.Say(ns.voice.lureMode[ns.db.lureMode])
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
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(ns.LURE_MODE_LABEL:format(ns.LURE_MODES[ns.db.lureMode]), HIGHLIGHT_FONT_COLOR:GetRGB())
		GameTooltip:AddLine(LURE_CHANGE_HINT, GREEN_FONT_COLOR:GetRGB())
		GameTooltip:Show()
	end
end)

-- Out of combat only: the squares are secure. Macros are kept filled in, so they still work in combat.
-- Each shown square sits left of the one before it, the lure nearest the fishing button.
-- The lure square also stays while a lure is on the pole and none is left in the bags, so its time left
-- and the lure setting stay in reach (owner 2026-11-25: "The bauble used my last one, so I don't see a
-- timeout"). It is then dimmed with a count of 0, as an action button shows an item you have run out of
-- (ActionButton.lua, icon vertex color 0.4). Its icon is the enchantment's own, as the buff frame shows
-- it (owner 2026-11-25: "the icon shows as a buff, and can be matched to the pole"); a stand-in lure's
-- icon if the client gives none.
local UNUSABLE_SHADE = 0.4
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

-- A lure on the pole or Well Fed from Fishing food shows on its square as the time left: the action
-- button's own cooldown sweep and countdown (owner 2026-11-23: "We should probably show the buff is
-- applied somehow? Same with the lure"). The client gives a lure's time left but not its length, so the
-- sweep starts from when the lure is first seen.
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
	if fed and fed.duration and not (issecretvalue and issecretvalue(fed.duration)) and fed.duration > 0 then
		CooldownFrame_Set(foodSquare.cooldown, fed.expirationTime - fed.duration, fed.duration, true)
	else
		CooldownFrame_Clear(foodSquare.cooldown)
	end
end

-- The first time a pole is in hand: one Blizzard tutorial tip on the button, naming the key that
-- fishes, so F is never taken over unannounced. Shown until the player closes it or opens the options
-- by right-clicking. A plain white sentence, worded like Blizzard's own tips ("Right-click to favorite a
-- toy. Favorite toys are pinned to the first page.", the Toy Box's).
local KEY_TIP = L["Press %s to fish. Right-click this icon to change the key."]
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

-- Combat with the pole still in hand: one tip on the leave arrow, which still works in combat (owner
-- 2026-11-23, in game: "Swapping in combat works, we need to notify though, maybe with the tip on
-- exit?"). Shown while combat lasts and the pole is on; gone when either ends. HelpTip frames are not
-- protected, so they may show and hide in combat.
local COMBAT_TIP = L["Your fishing pole is equipped. Click here to put your weapons back."]
local COMBAT_TIP_KEY = L["Your fishing pole is equipped. Press %s or click here to put your weapons back."]
local inCombat, combatTipShown, combatSaid, autoSwapped = false, false, false, false
local combatTipText

-- The key that swaps back in combat, as the button shows it; nil when the setting is off or no key is set.
local function CombatKeyText()
	return ns.db.swapInCombat and ns.fishingKey and GetBindingText(ns.fishingKey, 1) or nil
end

local function UpdateCombatTip()
	local poleInFight = inCombat and not ns.dismissed and ns.PoleEquipped() and ns.WeaponsMacro() ~= nil
	-- Once the weapons have gone back mid-fight, by key or arrow, the player knows how; the tip stops
	-- for good, as the game's tutorial tips do (owner 2026-11-25: "Until you've used it").
	if inCombat and combatTipShown and not autoSwapped and not ns.PoleEquipped() then
		ns.db.combatTipDone = true
	end
	-- Said once per combat; the tip can come back in the same fight if the pole goes on again (owner
	-- 2026-11-25: "should we also have the bot alert in chat ... only once per combat").
	if poleInFight and not combatSaid then
		combatSaid = true
		ns.Say(ns.db.swapInCombat and ns.voice.combatSwap or ns.voice.combat)
	end
	-- No tip while the automatic swap is on its way; it shows if the pole is still on afterwards.
	local want = poleInFight and not ns.db.combatTipDone and not autoSwapped
	if want and not combatTipShown then
		local key = CombatKeyText()
		combatTipText = key and COMBAT_TIP_KEY:format(key) or COMBAT_TIP
		HelpTip:Show(close, {
			text = combatTipText,
			buttonStyle = HelpTip.ButtonStyle.None,
			targetPoint = HelpTip.Point.TopEdgeCenter,
		})
	elseif combatTipShown and not want then
		HelpTip:Hide(close, combatTipText)
	end
	combatTipShown = want
end

function ns.RefreshButton()
	-- Always Fishing's icon, unmarked: the line being out shows only on the cast bar below (owner chose
	-- "Nothing").
	button.icon:SetTexture(C_Spell.GetSpellTexture(ns.FISHING_SPELL_ID))
	-- Dimmed as an action button shows what can't be used (ActionButton.lua, 0.4), when the player's
	-- skill is below this zone's fishing level, expected or seen.
	local estimate, skill = ns.FishingEstimate(), ns.EffectiveSkill()
	local shade = estimate and skill and skill < estimate.minimum and 0.4 or 1
	button.icon:SetVertexColor(shade, shade, shade)
	-- A needed lure is marked on its own square, with the template's steady NewActionTexture frame, which
	-- Blizzard shows on a newly added action (ActionButton.lua UpdateHighlightMark); not the animated
	-- spell alert (owner 2026-11-23: "The glow is pretty annoying though, can it just be highlighted",
	-- then "we need the bauble to glow when it's needed, and then auto apply based on the setting").
	-- Marked whether or not the key applies lures; the setting only decides that.
	lureSquare.NewActionTexture:SetShown(not ns.LureOn() and (ns.ZoneNeedsLure() or ns.db.lureMode == ns.LURE_ALWAYS))
	lureSquare.AutoCastOverlay:SetShown(ns.db.lureMode ~= ns.LURE_NEVER)
	lureSquare.AutoCastOverlay:ShowAutoCastEnabled(ns.db.lureMode == ns.LURE_ALWAYS)
	button.HotKey:SetText(ns.fishingKey and GetBindingText(ns.fishingKey, 1) or "")
	UpdateActive()
	UpdateCombatTip()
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
	UpdateSquares()
	-- An automatic swap lands after combat lockdown starts, when the row can no longer be hidden; hide
	-- it now, while it still can be (owner 2026-11-25: "it left the fishing window open still"). It
	-- comes back after the fight if the pole is still on.
	holder:SetShown(ns.PoleEquipped() and not ns.dismissed and not autoSwapped)
	UpdateKeyTip()
end

local events = CreateFrame("Frame")
-- Core.lua refreshes after equipment changes, once the fishing key is known.
for _, event in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "UPDATE_BINDINGS",
	"ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
	events:RegisterEvent(event)
end
-- A lure applied or worn off shows as the pole changing.
events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		Place()
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- Lockdown starts after this event, so InCombatLockdown can't be asked yet.
		inCombat = true
		autoSwapped = ns.AutoSwapWeapons()
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat = false
		autoSwapped = false
		combatSaid = false
	end
	ns.RefreshButton()
end)

-- Well Fed coming or going. Auras change constantly in combat, so only the sweeps are updated.
local auras = CreateFrame("Frame")
auras:RegisterUnitEvent("UNIT_AURA", "player")
auras:SetScript("OnEvent", UpdateActive)
