-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- While a pole is equipped, the key's button shows above the player's cast bar; the leave arrow beside
-- it puts the weapons back. Secure frames, so showing and hiding waits for combat to end.
local addonName, ns = ...
local L = ns.L

local CAST_BAR_GAP, EXIT_GAP = 12, 24
-- Every prompt is the template's own size, centered this far below its button.
local PROMPT_SIZE, PROMPT_DROP = 24, 30

-- ActionButton.lua's shade for what can't be used.
local UNUSABLE_SHADE = 0.4

local holder, button = ns.holder, ns.button
holder:Hide()
button:SetPoint("CENTER", holder)

-- The row's art and sizes follow the device, its places never do. Mouse and keyboard wear the templates' own
-- art, so nothing is drawn over it until a controller has been used.
local EXIT_SIZE = 32
local dressed
local function Dress()
	local pad = ns.toolkit.IsGamepadUI() and true or false
	if pad == dressed then
		return
	end
	local row = pad and ns.PAD_ROW or {}
	if pad or dressed then
		ns.Dress(button, row.fishing)
		ns.Dress(ns.lureSquare, row.lure, "left")
		ns.Dress(ns.foodSquare, row.food, "right")
	end
	dressed = pad
	ns.DressExit(ns.closeButton, pad)
	ns.closeButton:SetSize(unpack(row.exit or { EXIT_SIZE, EXIT_SIZE }))
	holder:SetSize(button:GetSize())
	local gap = row.gap or ns.MOUSE_GAP
	-- The fishing button in the middle, the lure left and the food right as the D-pad has them, then the exit
	-- apart. Frame to frame, since a protected frame can't anchor to a texture; an absent item keeps its place.
	ns.lureSquare:SetPoint("RIGHT", button, "LEFT", -gap, 0)
	ns.foodSquare:SetPoint("LEFT", button, "RIGHT", gap, 0)
	ns.closeButton:SetPoint("LEFT", ns.foodSquare, "RIGHT", EXIT_GAP, 0)
end

-- The hidden cast bar has no position, so the row sits where it appears: saved per character, on the
-- bar's container until the first cast. In controller mode that is mid-screen, so the row sits above
-- the gamepad bars' page markers instead.
local function Place()
	local spot = ns.charDB.castBarSpot
	local bar = PlayerCastingBarFrame
	local pad = ns.toolkit.IsGamepadUI() and GamepadMainActionBarFrame
	if InCombatLockdown() then
		return
	end
	Dress()
	holder:ClearAllPoints()
	if pad then
		-- The gap is the prompts', which hang below the row.
		holder:SetPoint("CENTER", pad.PageUnit.PageTracker, "TOP", 0, CAST_BAR_GAP + PROMPT_DROP + PROMPT_SIZE / 2)
	elseif spot then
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
-- next cast.
EventRegistry:RegisterCallback("EditMode.Exit", function()
	if not InCombatLockdown() then
		ns.charDB.castBarSpot = nil
		Place()
	end
end, holder)

-- Clicking a CheckButton checks it. The macro is emptied after each press, so a press in combat, where
-- PreClick can't pick the step, does nothing instead of repeating a stale equip or lure.
button:SetScript("PostClick", function(self)
	self:SetChecked(false)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", "")
	end
end)

local ZONE_SKILL = L["Your Fishing skill is %d."]
local ZONE_EXPECTED = L["This zone needs Fishing %d to cast and %d to keep every fish. Not yet tested here."]
local ZONE_LEARNED = L["This zone needs Fishing %d to cast and %d to keep every fish."]
local ZONE_CAUGHT = L["You caught a fish here at %d."]
local ZONE_ESCAPED = L["A fish got away from you here at %d."]
local ZONE_REFUSED = L["Skill not high enough here at %d."]

-- The game's own place for an action button's tooltip (ActionButton.lua, SetTooltip).
local function AnchorTooltip(frame)
	if GetCVar("UberTooltips") == "1" then
		GameTooltip_SetDefaultAnchor(GameTooltip, frame)
	else
		GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
	end
end

-- The game rebuilds a tooltip from its own data and drops added lines, unless the frame's UpdateTooltip
-- builds it again (GameTooltip.lua, TooltipDataHandler.lua).
local function SetTooltip(frame, show)
	frame:SetScript("OnEnter", show)
	frame.UpdateTooltip = show
end

SetTooltip(button, function(self)
	AnchorTooltip(self)
	GameTooltip:SetSpellByID(ns.RankSpell() or ns.FISHING_SPELL_ID)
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
	if not ns.toolkit.IsGamepadUI() then
		GameTooltip_AddInstructionLine(GameTooltip, BANK_TAB_TOOLTIP_CLICK_INSTRUCTION)
	end
	GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- Secure so its click can equip.
local close = CreateFrame("Button", addonName .. "PutBackButton", holder, "SecureActionButtonTemplate")
close:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
close:SetPushedTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
close:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
close:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.WeaponsMacro() and L["Put Weapons Back"] or CLOSE)
	GameTooltip:Show()
end)
close:SetScript("OnLeave", GameTooltip_Hide)
-- Act on release, like Blizzard's buttons. Without useOnKeyDown false, SecureActionButton follows
-- Cast on Key Down (on by default) and waits for a down click this button never gets.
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
local function Dismiss()
	ns.dismissed = true
	ns.ApplyBindings()
	ns.RefreshButton()
end
close:SetScript("PostClick", function()
	if not ns.WeaponsMacro() then
		Dismiss()
	end
end)

local function Prompt(parent)
	local picture = CreateFrame("Frame", nil, parent, "InputIconTextureFrameTemplate")
	picture:SetPoint("CENTER", parent, "CENTER", 0, -PROMPT_DROP)
	picture:Hide()
	return picture
end

-- The template fails on a key its controller has no picture for, such as a keyboard's.
local function HasPicture(key)
	return key ~= nil and ns.toolkit.IsGamepadUI()
		and InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key) ~= nil
end

local pictureKeys = {}
local function SetPictureKey(picture, key)
	if key ~= pictureKeys[picture] then
		pictureKeys[picture] = key
		picture:SetInputKey(key)
	end
end

-- A pad can't reach the arrow, so holding Back does its work; Blizzard acts on the press itself, so a
-- tap stays theirs and a hold has brought the line in. Read each frame, since taking the button's
-- events would block that press. Out of combat only, as the swap is no secure click. The time is
-- PVPHelper.lua's.
local HOLD_TIME = 0.5
local hold = Prompt(close)
hold:SetIsHoldAction(true)
ns.holdIcon = hold
local holdKey, heldFor
-- A press that closes a menu is the menu's, and the menu is already gone when this reads it, so a press
-- counts only when no menu was open the frame before.
local wasDown, wasMenu = true, true

local function EndHold()
	if heldFor then
		heldFor = nil
		hold:EndHold()
	end
end

local function WatchHold(_, elapsed)
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	local down, menu = IsKeyDown(holdKey), ns.GamepadMenuOpen()
	local pressed = down and not wasDown and not wasMenu
	wasDown, wasMenu = down, menu
	local blocked = menu or InCombatLockdown() or ns.BarTriggerHeld()
	hold:SetEnabled(not blocked)
	local shade = blocked and UNUSABLE_SHADE or 1
	close.exitIcon:SetVertexColor(shade, shade, shade)
	if not down or blocked then
		EndHold()
	elseif pressed then
		heldFor = 0
		hold:BeginHold(HOLD_TIME)
	elseif heldFor then
		heldFor = heldFor + elapsed
		if heldFor >= HOLD_TIME then
			EndHold()
			if ns.WeaponsMacro() then
				ns.EquipWeapons("hold")
			else
				Dismiss()
			end
		end
	end
	--@debug@
	ns.toolkit:Time(ns.module, "hold", started)
	--@end-debug@
end
hold:SetScript("OnUpdate", WatchHold)
hold:SetScript("OnHide", function()
	EndHold()
	wasDown, wasMenu = true, true
end)

local function UpdateBackHold()
	local key = ns.BackKey()
	if key then
		SetPictureKey(hold, key)
	end
	holdKey = key or holdKey
	hold:SetShown(key ~= nil)
end

-- Squares for the best lure and Fishing food in the bags. The key never eats, since eating means
-- sitting.
local function ItemSquare(name)
	local square = CreateFrame("CheckButton", addonName .. name, holder, "SmallActionButtonTemplate, SecureActionButtonTemplate")
	square:RegisterForClicks("AnyUp")
	square:SetAttribute("useOnKeyDown", false)
	square:SetAttribute("type", "macro")
	-- As Blizzard sweeps a buff (TargetFrameAuraButton.xml); the plain sweep means not ready.
	square.cooldown:SetReverse(true)
	--@debug@
	square:SetScript("PreClick", function(self)
		if ns.choosing then
			ns.toolkit:Trace(ns.module, "pad choice", "pick", self:GetName(), "item", self.item)
		end
	end)
	--@end-debug@
	square:SetScript("PostClick", function(self)
		self:SetChecked(false)
	end)
	SetTooltip(square, function(self)
		if self.item then
			AnchorTooltip(self)
			GameTooltip:SetItemByID(self.item)
			GameTooltip:Show()
		end
	end)
	square:SetScript("OnLeave", GameTooltip_Hide)
	square:Hide()
	return square
end

local lureSquare, foodSquare = ItemSquare("LureSquare"), ItemSquare("FoodSquare")
ns.lureSquare, ns.foodSquare = lureSquare, foodSquare
for _, frame in ipairs({ button, lureSquare, foodSquare }) do
	ns.ReadStock(frame)
end

-- What a click on the square does, or nil while it shows nothing usable.
function ns.SquareMacro(square)
	local macro = square:GetAttribute("macrotext")
	return holder:IsShown() and square:IsShown() and macro ~= "" and macro or nil
end

-- Under each square the choice key, swapped in place for the direction that uses it while the key is
-- held, as Blizzard's radial shows one for each choice (GamepadRadial.lua).
local keyPicture, lurePicture, foodPicture = Prompt(button), Prompt(lureSquare), Prompt(foodSquare)
ns.keyPicture, ns.lurePicture = keyPicture, lurePicture

local inCombat = false

-- Each button's own shade, under the one for a press that is the game's.
local shades = {}

local function UpdatePrompt(picture, frame, key, ours)
	local pad = ns.toolkit.IsGamepadUI()
	local shown = HasPicture(key)
	if shown then
		SetPictureKey(picture, key)
		picture:SetEnabled(ours)
	end
	picture:SetShown(shown)
	local shade = (ours or not pad) and (shades[frame] or 1) or UNUSABLE_SHADE
	frame.icon:SetVertexColor(shade, shade, shade)
end

function ns.UpdatePrompts()
	UpdateBackHold()
	local fight = inCombat or InCombatLockdown()
	-- In a fight the key is armed to put the weapons back.
	local fishing = ns.fishes
	if fight then
		fishing = ns.charDB.swapInCombat and ns.PoleEquipped() and ns.WeaponsMacro() ~= nil
	end
	UpdatePrompt(keyPicture, button, ns.fishingKey, fishing or false)
	local keys = ns.padKeys or {}
	for _, entry in ipairs({
		{ lurePicture, lureSquare, keys.left, ns.lureKey },
		{ foodPicture, foodSquare, keys.right, ns.foodKey },
	}) do
		local picture, square, direction, taken = unpack(entry)
		local key, ours = keys.choice, ns.choiceKey ~= nil
		if ns.choosing then
			key, ours = direction, taken ~= nil
		end
		UpdatePrompt(picture, square, ns.SquareMacro(square) and key or nil, ours and not fight)
	end
end

-- Right-click steps through when the key uses the lure, shown as the pet bar shows autocast: corner
-- marks while it may, circling lights for always. Left-click uses the lure.
local LURE_CHANGE_HINT = L["<Right-click to change>"]

lureSquare:SetAttribute("type", nil)
lureSquare:SetAttribute("type1", "macro")
lureSquare:SetScript("PostClick", function(self, mouseButton)
	self:SetChecked(false)
	if mouseButton == "RightButton" then
		ns.charDB.lureMode = ns.charDB.lureMode % #ns.LURE_MODES + 1
		ns.RefreshButton()
		ns.toolkit:Say(ns.module, ns.voice.lureMode[ns.charDB.lureMode])
		if GameTooltip:IsOwned(self) then
			self:GetScript("OnEnter")(self)
		end
	end
end)
SetTooltip(lureSquare, function(self)
	AnchorTooltip(self)
	if self.item then
		GameTooltip:SetItemByID(self.item)
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
	elseif ns.LureOn() then
		-- A stand-in: the lure on the pole, none left in the bags.
		GameTooltip:SetInventoryItem("player", INVSLOT_MAINHAND)
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
	end
	GameTooltip_AddHighlightLine(GameTooltip, ns.LURE_MODE_LABEL:format(ns.LURE_MODES[ns.charDB.lureMode]))
	GameTooltip_AddInstructionLine(GameTooltip, LURE_CHANGE_HINT)
	GameTooltip:Show()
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
	local lure, lureInBags = LureForSquare()
	local food = ns.FindFood()
	for _, entry in ipairs({
		{ lureSquare, lure, lureInBags, ns.LureMacro },
		{ foodSquare, food, food ~= nil, ns.FoodMacro },
	}) do
		local square, item, inBags, macro = unpack(entry)
		-- A stand-in has no item of its own: no item tooltip, and a click uses nothing.
		square.item = inBags and item or nil
		-- A controller's empty slot shows its direction; on mouse and keyboard nothing is drawn.
		square.icon:SetShown(item ~= nil)
		if item then
			shades[square] = inBags and 1 or UNUSABLE_SHADE
			square.icon:SetTexture(not inBags and ns.LureIcon() or C_Item.GetItemIconByID(item))
			square.Count:SetText(inBags and C_Item.GetItemCount(item) or 0)
		else
			square.Count:SetText("")
		end
		square:SetAttribute("macrotext", item and inBags and macro(item) or "")
		if ns.toolkit.IsGamepadUI() then
			square.SlotArt:SetShown(item == nil)
		end
		square:SetShown(item ~= nil or ns.toolkit.IsGamepadUI())
	end
end

-- Time left on a lure or Well Fed, as a buff's sweep. The client gives a lure's time
-- left but not its length, so the sweep starts when the lure is first seen.
local lureStart, lureLength, lureEnd

-- Blizzard's own updater reads the CVar through a cache its secure code shares, so it is read here.
local COUNTDOWN_NUMBERS = "countdownForCooldowns"
local function UpdateNumbers()
	local hidden = not GetCVarBool(COUNTDOWN_NUMBERS)
	lureSquare.cooldown:SetHideCountdownNumbers(hidden)
	foodSquare.cooldown:SetHideCountdownNumbers(hidden)
end

local function UpdateActive()
	-- GetWeaponEnchantInfo is a deprecated shim over this call.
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

local combatSaid, autoSwapped = false, false

local function UpdateCombatLine()
	local poleInFight = inCombat and not ns.dismissed and ns.PoleEquipped() and ns.WeaponsMacro() ~= nil
	if poleInFight and not combatSaid then
		combatSaid = true
		if ns.charDB.chatAlerts then
			ns.toolkit:Say(ns.module, ns.charDB.swapInCombat and ns.voice.combatSwap or ns.voice.combat)
		end
	end
end

-- The text's size and place are copied from ActionButton.lua, UpdateHotkeys.
local function ShowKey(key)
	local hotkey = button.HotKey
	hotkey:SetShown(not HasPicture(key))
	local width = button:GetWidth()
	if key and IsBindingForGamePad(key) then
		hotkey:SetSize(width, 16)
		hotkey:SetPoint("TOPRIGHT", button, "TOPRIGHT", button.hotkeyTextGamepadX, button.hotkeyTextGamepadY)
	else
		hotkey:SetSize(width - 8, 10)
		hotkey:SetPoint("TOPRIGHT", button, "TOPRIGHT", button.hotkeyTextKeyboardX, button.hotkeyTextKeyboardY)
	end
	hotkey:SetText(key and GetBindingText(key, 1) or "")
end

function ns.RefreshButton()
	-- No pole and nothing of the row showing: nothing to update, so ordinary play costs next to nothing.
	if not ns.PoleEquipped() and not holder:IsShown() then
		if not InCombatLockdown() then
			ns.dismissed = nil
		end
		return
	end
	-- Fishing's icon even while the key hooks; the cast bar shows the line is out.
	button.icon:SetTexture(C_Spell.GetSpellTexture(ns.FISHING_SPELL_ID))
	-- Dimmed when the player's skill is below this zone's fishing level, or no higher than a skill the
	-- game refused here.
	local estimate, skill, seen = ns.FishingEstimate(), ns.EffectiveSkill(), ns.ZoneFishing()
	local below = skill and (estimate and skill < estimate.minimum or seen and seen.maxRefused and skill <= seen.maxRefused)
	shades[button] = below and UNUSABLE_SHADE or 1
	-- A needed lure gets the template's steady "new" frame, not the animated alert. Marked whether or not
	-- the key applies lures; the setting only decides that.
	local lure = LureForSquare() ~= nil
	lureSquare.NewActionTexture:SetShown(lure and not ns.LureOn() and (ns.ZoneNeedsLure() or ns.charDB.lureMode == ns.LURE_ALWAYS))
	lureSquare.AutoCastOverlay:SetShown(lure and ns.charDB.lureMode ~= ns.LURE_NEVER)
	lureSquare.AutoCastOverlay:ShowAutoCastEnabled(ns.charDB.lureMode == ns.LURE_ALWAYS)
	ShowKey(ns.fishingKey)
	UpdateNumbers()
	UpdateActive()
	UpdateCombatLine()
	if InCombatLockdown() then
		ns.UpdatePrompts()
		return
	end
	-- Kept filled in, so the leave arrow still works once combat has started, when PreClick can no
	-- longer set it.
	ns.closeButton:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
	UpdateSquares()
	-- An automatic swap lands after lockdown starts, when the row can't be hidden; hide it now. It
	-- comes back after the fight if the pole is still on.
	local show = ns.PoleEquipped() and not ns.dismissed and not autoSwapped
	if show ~= holder:IsShown() then
		local point, anchor = holder:GetPoint(1)
		ns.toolkit:Trace(ns.module, "row", "shown", show, "pole", ns.PoleEquipped(), "dismissed", ns.dismissed,
			"swapped", autoSwapped, "point", point, "anchor", anchor and anchor:GetDebugName())
	end
	holder:SetShown(show)
	-- A direction is offered for what its square holds now.
	if ns.choosing then
		ns.ApplyBindings()
	else
		ns.UpdatePrompts()
	end
end

-- Core.lua refreshes after equipment and key changes, once the fishing key is known. Login sends a
-- burst of the events below in one frame, so they share one refresh.
local Refresh = ns.toolkit:Coalesce(ns.module, function() ns.RefreshButton() end, nil, "row refresh")

local Entered = ns.toolkit:Coalesce(ns.module, function()
	Place()
	ns.RefreshButton()
	ns.toolkit:Trace(ns.module, "row entered", "shown", holder:IsShown(), "visible", holder:IsVisible(),
		"bottom", (holder:GetBottom()))
end, nil, "row entered")

local handlers = {
	PLAYER_LOGIN = Place,
	-- The gamepad bars lay themselves out on entering the world, after login; place the row again then.
	PLAYER_ENTERING_WORLD = Entered,
	BAG_UPDATE_DELAYED = Refresh,
	ZONE_CHANGED_NEW_AREA = Refresh,
	ZONE_CHANGED = Refresh,
	SKILL_LINES_CHANGED = Refresh,
	UNIT_INVENTORY_CHANGED = Refresh,
	CVAR_UPDATE = function(name)
		if name == COUNTDOWN_NUMBERS then
			UpdateNumbers()
		end
	end,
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
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_INVENTORY_CHANGED = "player", UNIT_AURA = "player" } })
