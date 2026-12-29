-- While a pole is equipped, the key's button shows above the player's cast bar; the dismiss square beside
-- it puts the weapons back. Secure frames, so showing and hiding waits for combat to end.
local addonName, ns = ...
local L = ns.L
local IsGamepadUI = ns.toolkit.IsGamepadUI

local CAST_BAR_GAP = 12
-- How far the cast bar's border stands out of its frame (CastingBarFrame.xml).
local CAST_BAR_BORDER = 2
-- Every prompt is the template's own size, centered this far below its button.
local PROMPT_SIZE, PROMPT_DROP = 24, 30

-- ActionButton.lua's shade for what can't be used.
local UNUSABLE_SHADE = 0.4

local holder, button = ns.holder, ns.button
holder:Hide()

-- The row can be dragged and sized in Edit Mode, with a spot and a size for each device.
local Place
local mover = ns.EditModeMover({
	frame = holder,
	Key = function() return IsGamepadUI() and "pad" or "mouse" end,
	Load = function(key)
		local spots = ns.charDB.rowSpots
		return type(spots) == "table" and spots[key] or nil
	end,
	Save = function(key, spot)
		if type(ns.charDB.rowSpots) ~= "table" then
			ns.charDB.rowSpots = {}
		end
		ns.charDB.rowSpots[key] = spot
	end,
	Changed = function()
		Place()
		ns.RefreshButton()
	end,
})

-- The row's art and sizes follow the device, its places never do. Mouse and keyboard wear the templates' own
-- art, so nothing is drawn over it until a controller has been used.
local dressed
local function DressForDevice()
	local pad = IsGamepadUI() and true or false
	if pad == dressed then
		return
	end
	local row = pad and ns.PAD_ROW or {}
	if pad or dressed then
		ns.Dress(button, row.fishing)
		ns.Dress(ns.lureSquare, row.lure, "left")
		ns.Dress(ns.foodSquare, row.food, "right")
		ns.Dress(ns.dismissButton, row.dismiss)
	end
	dressed = pad
	ns.FillDismissIcon(ns.dismissButton.icon)
	holder:SetSize(button:GetSize())
end

-- The lure left of the fishing button and the food right as the D-pad has them, then the weapons beside
-- the food, the same on both devices. The squares shown sit centered on the holder, and an absent item
-- closes up. Frame to frame, since a protected frame can't anchor to a texture. Out of combat only.
local function Layout()
	local gap = IsGamepadUI() and ns.PAD_ROW.gap or ns.MOUSE_GAP
	local lure, food, dismiss = ns.lureSquare, ns.foodSquare, ns.dismissButton
	local left = lure:IsShown() and lure:GetWidth() + gap or 0
	local right = (food:IsShown() and food:GetWidth() + gap or 0) + dismiss:GetWidth() + gap
	button:ClearAllPoints()
	button:SetPoint("CENTER", holder, "CENTER", (left - right) / 2, 0)
	lure:ClearAllPoints()
	lure:SetPoint("RIGHT", button, "LEFT", -gap, 0)
	food:ClearAllPoints()
	food:SetPoint("LEFT", button, "RIGHT", gap, 0)
	dismiss:ClearAllPoints()
	dismiss:SetPoint("LEFT", food:IsShown() and food or button, "RIGHT", gap, 0)
	-- A controller's prompts hang below the row.
	local height = button:GetHeight()
	mover:SetBounds(left + button:GetWidth() + right, height, IsGamepadUI() and PROMPT_DROP + (PROMPT_SIZE - height) / 2 or 0)
end

-- The hidden cast bar has no position, so the row sits where it appears: saved per character, on the
-- bar's container until the first cast. In controller mode that is mid-screen, so the row sits above
-- the gamepad bars' page markers instead. A spot the player dragged it to comes before all of these.
-- Its center stays where it is at any size, until the row would reach what it stands above. Offsets
-- are in the row's own scale.
function Place()
	local spot = ns.charDB.castBarSpot
	local bar = PlayerCastingBarFrame
	local pad = IsGamepadUI() and GamepadMainActionBarFrame
	if InCombatLockdown() or mover:IsDragging() then
		return
	end
	DressForDevice()
	-- Also with no pole on, as a pole put on mid-fight shows the row from secure code.
	Layout()
	holder:ClearAllPoints()
	if mover:Place() then
		return
	end
	-- From the row's center to its lowest edge, which on a controller is its prompts'.
	local reach = pad and PROMPT_DROP + PROMPT_SIZE / 2 or button:GetHeight() / 2
	local scale = holder:GetScale()
	local gap = math.max(CAST_BAR_GAP + reach * (1 - scale), CAST_BAR_BORDER)
	if pad then
		holder:SetPoint("CENTER", pad.PageUnit.PageTracker, "TOP", 0, gap / scale + reach)
	elseif spot and spot.dx and spot.y then
		holder:SetPoint("BOTTOM", UIParent, "BOTTOM", spot.dx / scale, (spot.y + gap) / scale)
	elseif bar:GetNumPoints() > 0 then
		holder:SetPoint("BOTTOM", bar, "TOP", 0, gap / scale)
	else
		holder:SetPoint("BOTTOM", bar.layoutParent or GetBottomManagedFrameContainer(), "TOP", 0, gap / scale)
	end
end

PlayerCastingBarFrame:HookScript("OnShow", function(bar)
	local x, top = bar:GetCenter(), bar:GetTop()
	if not (x and top) or InCombatLockdown() then
		return
	end
	local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
	-- From the bottom centre, as Blizzard's bottom frames are laid out, so a window or scale change keeps
	-- the row over the bar (ManagedFrameSystem.lua).
	local dx = x * scale - UIParent:GetWidth() / 2
	local spot = ns.charDB.castBarSpot or {}
	if spot.dx ~= dx or spot.y ~= top * scale then
		spot.dx, spot.y = dx, top * scale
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

button:SetScript("OnEnter", function(self)
	AnchorTooltip(self)
	GameTooltip:SetSpellByID(ns.RankSpell() or ns.FISHING_SPELL_ID)
	GameTooltip:Show()
end)
button:SetScript("OnLeave", GameTooltip_Hide)

-- "low" over the button while the zone's fish beat the player's skill, in a quest's difficulty colors: red
-- where a cast is refused, orange where some get away.
local LOW_COLORS = { impossible = QuestDifficultyColors.impossible, possible = QuestDifficultyColors.verydifficult }
local low = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
low:SetPoint("BOTTOM", button, "TOP", 0, 3)
-- Lowercase, as a readout rather than a label.
low:SetText(strlower(LOW))
low:Hide()
ns.lowText = low

-- Secure so its click can equip.
local dismiss = CreateFrame("CheckButton", addonName .. "DismissButton", holder,
	"SmallActionButtonTemplate, SecureActionButtonTemplate")
dismiss:SetScript("OnEnter", function(self)
	AnchorTooltip(self)
	local weapon = ns.WeaponToPutBack()
	-- Blizzard's word for sending a pet away; the row is Tackletron deployed.
	GameTooltip_SetTitle(GameTooltip, PET_DISMISS)
	local name = weapon and C_Item.GetItemNameByID(weapon)
	if name then
		GameTooltip_AddNormalLine(GameTooltip, name)
	end
	GameTooltip:Show()
end)
dismiss:SetScript("OnLeave", GameTooltip_Hide)
-- Act on release, like Blizzard's buttons. Without useOnKeyDown false, SecureActionButton follows
-- Cast on Key Down (on by default) and waits for a down click this button never gets.
dismiss:RegisterForClicks("AnyUp")
dismiss:SetAttribute("useOnKeyDown", false)
dismiss:SetAttribute("type", "macro")
ns.dismissButton = dismiss
-- Insecure code can't hide the row in combat, so the square's click hides it through secure code.
SecureHandlerWrapScript(dismiss, "OnClick", ns.secureOwner, [[
	if PlayerInCombat() then
		return nil, "hide"
	end
]], [[
	owner:GetFrameRef("holder"):Hide()
]])
dismiss:SetScript("PreClick", function(self)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", ns.WeaponsMacro() or "")
	end
end)
-- With no weapons remembered (the pole was already on), the square just hides the button until the pole
-- comes off.
local function Dismiss()
	ns.dismissed = true
	ns.Reapply()
end
dismiss:SetScript("PostClick", function(self)
	self:SetChecked(false)
	if not ns.WeaponToPutBack() then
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
	return key ~= nil and IsGamepadUI()
		and InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key) ~= nil
end

local pictureKeys = {}
local function SetPictureKey(picture, key)
	if key ~= pictureKeys[picture] then
		pictureKeys[picture] = key
		picture:SetInputKey(key)
	end
end

-- A pad can't reach the square, so holding Back does its work; Blizzard acts on the press itself, so a
-- tap stays theirs and a hold has brought the line in. Read each frame, since taking the button's
-- events would block that press. Out of combat only, as the swap is no secure click. The time is
-- PVPHelper.lua's.
local HOLD_TIME = 0.5
-- Only the key is read every frame; while it is up, the rest is read this often.
local READ_EVERY = 0.1
local hold = Prompt(dismiss)
hold:SetIsHoldAction(true)
ns.holdIcon = hold
local holdKey, heldFor
-- A press that closes a menu is the menu's, and the menu is already gone when this reads it, so a press
-- counts only when no menu was open the frame before.
local wasDown, wasMenu, sinceRead = true, true, 0

local function EndHold()
	if heldFor then
		heldFor = nil
		hold:EndHold()
	end
end

local ReadHold = ns.toolkit:Timed(ns.module, "hold", function(down, elapsed)
	local menu = ns.toolkit.GamepadMenuOpen()
	local pressed = down and not wasDown and not wasMenu
	wasDown, wasMenu = down, menu
	local blocked = menu or InCombatLockdown() or ns.OtherBarActive()
	hold:SetEnabled(not blocked)
	local shade = blocked and UNUSABLE_SHADE or 1
	dismiss.icon:SetVertexColor(shade, shade, shade)
	if not down or blocked then
		EndHold()
	elseif pressed then
		heldFor = 0
		hold:BeginHold(HOLD_TIME)
	elseif heldFor then
		heldFor = heldFor + elapsed
		if heldFor >= HOLD_TIME then
			EndHold()
			if ns.IsHooking() then
				ns.StopLineThenEquip("hold")
			elseif ns.WeaponToPutBack() then
				ns.EquipWeapons("hold")
			else
				Dismiss()
			end
		end
	end
end)
hold:SetScript("OnUpdate", function(_, elapsed)
	local down = ns.KeyDown(holdKey)
	sinceRead = sinceRead + elapsed
	if down or wasDown or sinceRead >= READ_EVERY then
		sinceRead = 0
		ReadHold(down, elapsed)
	end
end)
hold:SetScript("OnHide", function()
	EndHold()
	wasDown, wasMenu = true, true
end)

local function UpdateBackHold()
	local key = ns.toolkit.PadKey(ns.SLOTS.back)
	if HasPicture(key) then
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
	-- The time left on the player's own buff, as a bag shows a cooldown: its own child Cooldown, a level over the item
	-- count (ContainerFrame.xml), where the template's sits at the button's level under it. Drawn as the action bar's,
	-- dark at first, the icon showing again clockwise, with no edge or bling (ActionButtonTemplate.xml). Numbers in
	-- aura form.
	square.cooldown = CreateFrame("Cooldown", nil, square, "CooldownFrameTemplate")
	square.cooldown:SetAllPoints(square.icon)
	square.cooldown:SetDrawEdge(false)
	square.cooldown:SetDrawBling(false)
	-- A shade darker than the template's, for the count under it: the Cooldown Manager's item cooldown (copied,
	-- ITEM_COOLDOWN_COLOR, CooldownViewer.lua).
	square.cooldown:SetSwipeColor(0, 0, 0, 0.7)
	square.cooldown:SetUseAuraDisplayTime(true)
	-- The count on the button, under the fill, as a bag's; the template lifts it into a text overlay over everything.
	square.Count:SetParent(square)
	-- Buff Durations: the time as the buff frame shows a weapon enchant (BuffFrame.lua), in the aura font above the
	-- square, clear of its border, which buff icons lack.
	square.duration = square:CreateFontString(nil, "OVERLAY", DEFAULT_AURA_DURATION_FONT)
	square.duration:SetPoint("BOTTOM", square, "TOP", 0, 3)
	square.duration:Hide()
	-- The outlined font Blizzard gives an arena debuff's countdown, an icon this size (CompactArenaFrame.lua).
	square.cooldown:SetCountdownFont("GameFontHighlightOutline")
	square:SetScript("PostClick", function(self)
		self:SetChecked(false)
	end)
	square:SetScript("OnEnter", function(self)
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
for _, frame in ipairs({ button, lureSquare, foodSquare, ns.dismissButton }) do
	ns.ReadStock(frame)
end

-- A row that shows only to be moved gives a controller nothing to press.
function ns.SquareMacro(square)
	local macro = square:GetAttribute("macrotext")
	local onlyMoved = mover:IsEditing() and (ns.dismissed or not ns.PoleEquipped())
	return holder:IsShown() and not onlyMoved and square:IsShown() and macro ~= "" and macro or nil
end

-- Under each square Y, swapped in place for the direction that uses it while Y is held, as Blizzard's
-- radial shows one for each choice (GamepadRadial.lua). Y wears the hold ring; a direction is a press and
-- does not.
local keyPicture, lurePicture, foodPicture = Prompt(button), Prompt(lureSquare), Prompt(foodSquare)
ns.keyPicture, ns.lurePicture, ns.foodPicture = keyPicture, lurePicture, foodPicture

local inCombat = false

-- Each button's own shade, under the one for a press that is the game's.
local shades = {}

local holdRings = {}
local function UpdatePrompt(picture, frame, key, ours, isHold)
	local shown = HasPicture(key)
	if shown then
		SetPictureKey(picture, key)
		-- Setting it redraws the picture, so only on a change.
		if holdRings[picture] ~= isHold then
			-- A fill that ends after the switch puts the hold mark back (InputIconTexture.lua, SetHoldState), so it ends first.
			if holdRings[picture] then
				picture:EndHold()
			end
			holdRings[picture] = isHold
			picture:SetIsHoldAction(isHold)
		end
		picture:SetEnabled(ours)
	end
	picture:SetShown(shown)
	local shade = (ours or not shown) and (shades[frame] or 1) or UNUSABLE_SHADE
	frame.icon:SetVertexColor(shade, shade, shade)
end

-- The text's size and place are copied from ActionButton.lua, UpdateHotkeys.
local shownKey
local function ShowKey(key)
	shownKey = key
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

-- What the toolkit gives a held Y's directions to, by direction; what it had as Y was pressed, which is what a hold keeps
-- to; and whether Y was held until the squares have theirs.
local offered, atPress, choosing = {}, {}, false

local function DrawPrompts()
	UpdateBackHold()
	-- A key bound with the line out is read as the line comes in, which draws no row.
	if ns.fishingKey ~= shownKey then
		ShowKey(ns.fishingKey)
	end
	local fight = inCombat or InCombatLockdown()
	-- In a fight the key is armed to put the weapons back.
	local fishing = ns.fishes
	if fight then
		fishing = ns.swapArmed and ns.PoleEquipped()
	end
	UpdatePrompt(keyPicture, button, ns.fishingKey, fishing or false, false)
	for _, entry in ipairs({ { lurePicture, lureSquare, "left" }, { foodPicture, foodSquare, "right" } }) do
		local picture, square, direction = unpack(entry)
		local picks = choosing and atPress[direction] ~= nil and offered[direction] ~= nil
		local key = ns.SquareMacro(square) and ns.toolkit.PadKey(ns.SLOTS[picks and direction or "y"])
		UpdatePrompt(picture, square, key or nil, picks or ns.choiceFree or false, not picks)
	end
end

-- The toolkit holds Y for all its addons and gives each direction to one of them, for as long as it is offered
-- (SetPadChoice). It hears of a change only, and of a direction another addon has until that one gives it back.
local function Offer(direction, frame, onHold)
	local name = frame and IsGamepadUI() and frame:GetName() or nil
	if offered[direction] ~= name then
		offered[direction] = ns.toolkit:SetPadChoice(ns.module, direction, name, onHold) and name or nil
	end
	return offered[direction] ~= nil
end

-- Holding Y fills the ring under each square, as holding Back fills its own, and then shows the direction.
local function SquaresHold(phase)
	choosing = phase == "full"
	if phase == "begin" then
		atPress = { left = offered.left, right = offered.right }
	end
	for _, picture in ipairs({ lurePicture, foodPicture }) do
		if holdRings[picture] and phase ~= "begin" then
			picture:EndHold()
		elseif holdRings[picture] and picture:IsShown() then
			picture:BeginHold(HOLD_TIME)
		end
	end
	DrawPrompts()
end

function ns.UpdatePrompts()
	local free = not ns.IsHooking()
	Offer("left", free and ns.SquareMacro(lureSquare) and lureSquare, SquaresHold)
	Offer("right", free and ns.SquareMacro(foodSquare) and foodSquare, SquaresHold)
	DrawPrompts()
end

-- Right-click steps through when the key uses the lure, shown as the pet bar shows autocast: corner
-- marks while it may, circling lights for always. Left-click uses the lure.
local LURE_CHANGE_HINT = L["<Right-click to change>"]

lureSquare:SetAttribute("type", nil)
lureSquare:SetAttribute("type1", "macro")
lureSquare:SetScript("PostClick", function(self, mouseButton)
	self:SetChecked(false)
	if mouseButton == "RightButton" then
		ns.options.lureMode = ns.options.lureMode % #ns.LURE_MODES + 1
		ns.RefreshButton()
		ns.toolkit:Say(ns.module, ns.voice.lureMode[ns.options.lureMode])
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
	GameTooltip_AddHighlightLine(GameTooltip, ns.LURE_MODE_LABEL:format(ns.LURE_MODES[ns.options.lureMode]))
	GameTooltip_AddInstructionLine(GameTooltip, LURE_CHANGE_HINT)
	GameTooltip:Show()
end)

-- Out of combat only, since the squares are secure. The lure square also stays while a lure is on the
-- pole and none is in the bags, dimmed at 0 like an action button out of items, with the buff's icon.
local PLACEHOLDER_LURE = ns.SHINY_BAUBLE -- its icon only

local function LureForSquare()
	local lure = ns.FindLure()
	if lure then
		return lure, true
	end
	if ns.LureOn() then
		return PLACEHOLDER_LURE, false
	end
end

-- Well Fed while its time can be read. Aura numbers can be secret in restricted areas.
local function WellFed()
	local fed = C_UnitAuras.GetPlayerAuraBySpellID(ns.WELL_FED)
	return fed and ns.toolkit.Readable(fed.duration) and fed.duration > 0 and fed or nil
end

local PLACEHOLDER_FOOD = 4593 -- Bristle Whisker Catfish, for its icon only
local wasFed = false

local function UpdateSquares()
	local lure, lureInBags = LureForSquare()
	local food, fed = ns.FindFood(), WellFed()
	wasFed = fed ~= nil
	-- The last food eaten leaves its square, so the time left still shows.
	for _, entry in ipairs({
		{ lureSquare, lure, lureInBags, ns.LureMacro, ns.LureIcon },
		{ foodSquare, food or fed and PLACEHOLDER_FOOD or nil, food ~= nil, ns.FoodMacro, function() return fed and ns.toolkit.Readable(fed.icon) and fed.icon end },
	}) do
		local square, item, inBags, macro, standInIcon = unpack(entry, 1, 5)
		-- A stand-in has no item of its own: no item tooltip, and a click uses nothing.
		square.item = inBags and item or nil
		-- A controller's empty slot shows its direction; on mouse and keyboard nothing is drawn.
		square.icon:SetShown(item ~= nil)
		if item then
			shades[square] = inBags and 1 or UNUSABLE_SHADE
			square.icon:SetTexture(not inBags and standInIcon() or C_Item.GetItemIconByID(item))
			square.Count:SetText(inBags and C_Item.GetItemCount(item) or 0)
		else
			square.Count:SetText("")
		end
		square:SetAttribute("macrotext", item and inBags and macro(item) or "")
		if IsGamepadUI() then
			square.SlotArt:SetShown(item == nil)
		end
		square:SetShown(item ~= nil or IsGamepadUI())
	end
	Layout()
end

-- Time left on a lure or Well Fed, as a buff's sweep. The client gives a lure's time
-- left but not its length, so the sweep starts when the lure is first seen.
local lureStart, lureLength, lureEnd
-- Seconds the end time read from the client may wander between reads of the same lure.
local LURE_END_SLACK = 2

-- Read as Blizzard's action buttons read it (ActionButton.lua); the cache keeps only a value read in
-- secure code, so this read can't taint it (CvarUtil.lua).
local COUNTDOWN_NUMBERS = "countdownForCooldowns"
local function UpdateNumbers()
	local hidden = not CVarCallbackRegistry:GetCVarValueBool(COUNTDOWN_NUMBERS)
	lureSquare.cooldown:SetHideCountdownNumbers(hidden)
	foodSquare.cooldown:SetHideCountdownNumbers(hidden)
end
CVarCallbackRegistry:RegisterCallback(COUNTDOWN_NUMBERS, UpdateNumbers)

-- Buff Durations: white under BUFF_DURATION_WARNING_TIME, flashing under BUFF_WARNING_TIME, with no sweep, as the
-- buff frame does.
local FLASH_PERIOD, FLASH_MIN_ALPHA = 1.5, 0.3 -- copied, BuffFrameTemplates.xml
local textEnds = {}
local texts = CreateFrame("Frame", nil, holder)
local function ShowTimes()
	local now, any = GetTime(), false
	for _, square in ipairs({ lureSquare, foodSquare }) do
		local left = textEnds[square] and textEnds[square] - now
		local shown = left ~= nil and left > 0
		local alpha = 1
		if shown then
			any = true
			square.duration:SetFormattedText(SecondsToTimeAbbrev(left))
			local color = left < BUFF_DURATION_WARNING_TIME and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
			square.duration:SetTextColor(color:GetRGB())
			if left < BUFF_WARNING_TIME then
				alpha = FLASH_MIN_ALPHA + (1 - FLASH_MIN_ALPHA) * (math.cos(now * 2 * math.pi / FLASH_PERIOD) + 1) / 2
			end
		end
		square.duration:SetShown(shown and CVarCallbackRegistry:GetCVarValueBool("buffDurations"))
		square.icon:SetAlpha(alpha)
	end
	if not any then
		texts:SetScript("OnUpdate", nil)
	end
end
-- Returns whether the times show as text, so the cooldowns stay clear.
local function ShowAsText(lureEnds, fedEnds)
	local on = ns.options.timeLeftStyle == ns.TIME_LEFT_BUFFS
	textEnds[lureSquare], textEnds[foodSquare] = on and lureEnds or nil, on and fedEnds or nil
	texts:SetScript("OnUpdate", on and ShowTimes or nil)
	ShowTimes()
	return on
end

local function UpdateActive()
	-- GetWeaponEnchantInfo is a deprecated shim over this call.
	local lure = C_PaperDollInfo.GetTemporaryEnchantmentInfo(INVSLOT_MAINHAND)
	local msLeft = lure and lure.remainingTimeMs
	if lure and ns.PoleEquipped() and msLeft then
		local ends = GetTime() + msLeft / 1000
		-- A new or refreshed lure ends at a different time.
		if not lureEnd or math.abs(ends - lureEnd) > LURE_END_SLACK then
			lureStart, lureLength, lureEnd = GetTime(), msLeft / 1000, ends
		end
	else
		lureEnd = nil
	end
	local fed = WellFed()
	if ShowAsText(lureEnd, fed and fed.expirationTime) then
		CooldownFrame_Clear(lureSquare.cooldown)
		CooldownFrame_Clear(foodSquare.cooldown)
		return
	end
	if lureEnd then
		CooldownFrame_Set(lureSquare.cooldown, lureStart, lureLength, true)
	else
		CooldownFrame_Clear(lureSquare.cooldown)
	end
	if fed then
		CooldownFrame_Set(foodSquare.cooldown, fed.expirationTime - fed.duration, fed.duration, true)
	else
		CooldownFrame_Clear(foodSquare.cooldown)
	end
end

local combatSaid, autoSwapped = false, false

local function UpdateCombatLine()
	local poleInFight = inCombat and not ns.dismissed and ns.PoleEquipped() and ns.WeaponToPutBack() ~= nil
	if poleInFight and not combatSaid then
		combatSaid = true
		if ns.options.chatAlerts then
			local voice = ns.voice
			ns.toolkit:Say(ns.module, not ns.swapArmed and voice.combat
				or autoSwapped and voice.combatSwap or voice.combatPress)
		end
	end
end

-- Gamepad Quick Equip: with no pole on, hold Back, then press up to put one on. Back is read each frame,
-- as the dismiss hold reads it, so Blizzard's own press stands; up is taken only while the pole shows
-- (Core.lua). Watched only while a pole could go on, and shown only while the player stands idle. While
-- Back is held past Blizzard's wait before a held modifier's legend shows (HoldBindings.lua), the pole
-- shows with Back's hold ring, as the dismiss square does, then with up. A tap shows nothing.
local VISUAL_DELAY = "GamepadTargetingModifierVisualDelay"
local offer = CreateFrame("CheckButton", nil, UIParent, "SmallActionButtonTemplate")
offer:EnableMouse(false)
offer:SetPoint("CENTER", holder)
offer:Hide()
ns.ReadStock(offer)
ns.Dress(offer, ns.PAD_ROW.fishing)
local upPicture = Prompt(offer)
local backPicture = Prompt(offer)
backPicture:SetIsHoldAction(true)
local watch = CreateFrame("Frame")
watch:Hide()
local backKey, backFor
local backWasDown, backWasTaken, backWasStill, backSinceRead = true, true, false, 0

-- Back with a target clears it, with a cast or a targeting cursor stops it, and closes a menu, on its press and before
-- this reads it, so a press counts only when it had nothing else to do the frame before. In a fight or a dungeon the
-- client may hide a cast (UnitDocumentation.lua), so a cast is tested against nil only, and a hidden one counts as a cast.
local function BackTaken()
	return UnitExists("target") or UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil
		or SpellIsTargeting() or UnitOnTaxi("player") or ns.PadBlocked()
end

-- These only put the hold off: its time runs from when the player stands still, B still down.
local function Still()
	return not IsPlayerMoving() and not IsMounted() and not IsSwimming()
end

-- In the row's place, so at the row's size.
local function ShowPole(pole)
	offer.icon:SetTexture(C_Item.GetItemIconByID(pole))
	offer:SetScale(holder:GetScale())
	offer:Show()
end

-- The press: the pole shows with Back's ring filling.
local function ShowHold()
	local pole = ns.PoleInBags()
	if not pole then
		return
	end
	ns.poleRingShown = true
	upPicture:Hide()
	backPicture:SetShown(HasPicture(backKey))
	if HasPicture(backKey) then
		SetPictureKey(backPicture, backKey)
		backPicture:BeginHold(HOLD_TIME)
	end
	ShowPole(pole)
	ns.ApplyBindings()
end

local function SetOffering(on)
	if not on and offer:IsShown() then
		backPicture:EndHold()
		offer:Hide()
		ns.poleRingShown = false
		if not ns.offeringPole then
			ns.ApplyBindings()
		end
	end
	if (ns.offeringPole or false) == on then
		return
	end
	local pole = ns.PoleInBags()
	if on and not pole then
		return
	end
	ns.offeringPole = on
	if on then
		ns.poleRingShown = false
		local up = ns.upKey
		backPicture:Hide()
		upPicture:SetShown(HasPicture(up))
		if HasPicture(up) then
			SetPictureKey(upPicture, up)
		end
		ShowPole(pole)
	end
	ns.ApplyBindings()
end

watch:SetScript("OnUpdate", function(_, elapsed)
	local down = ns.KeyDown(backKey)
	backSinceRead = backSinceRead + elapsed
	if not down and not backWasDown and backSinceRead < READ_EVERY then
		return
	end
	backSinceRead = 0
	local taken, still = BackTaken(), Still()
	local pressed = down and not backWasDown and not backWasTaken
	if not down or taken then
		backFor = nil
	elseif pressed then
		backFor = 0
	elseif backFor then
		backFor = still and backWasStill and backFor + elapsed or 0
	end
	backWasDown, backWasTaken, backWasStill = down, taken, still
	if not backFor or not still then
		SetOffering(false)
		return
	end
	local delay = CVarCallbackRegistry:GetCVarNumberOrDefault(VISUAL_DELAY)
	if backFor >= delay + HOLD_TIME then
		SetOffering(true)
	elseif backFor >= delay and not offer:IsShown() then
		ShowHold()
	end
end)
-- Also on a key bound in Keybindings (Core.lua). Bag events can arrive before the saved settings load.
local function UpdateWatch()
	backKey = ns.toolkit.PadKey(ns.SLOTS.back)
	local on = ns.options ~= nil and ns.options.padQuickEquip and backKey ~= nil and ns.upKey ~= nil
		and not inCombat and not InCombatLockdown() and not ns.PoleEquipped()
		and ns.PoleInBags() ~= nil
	watch:SetShown(on)
	if not on then
		backFor = nil
		backWasDown, backWasTaken = true, true
		SetOffering(false)
	end
end
ns.UpdateWatch = UpdateWatch

function ns.RefreshButton()
	UpdateWatch()
	-- No pole and nothing of the row showing: nothing to update, so ordinary play costs next to nothing.
	if not ns.PoleEquipped() and not holder:IsShown() and not mover:IsEditing() then
		if not InCombatLockdown() then
			ns.dismissed = nil
		end
		return
	end
	ns.NoteLure()
	-- Fishing's icon even while the key hooks; the cast bar shows the line is out.
	button.icon:SetTexture(C_Spell.GetSpellTexture(ns.FISHING_SPELL_ID))
	-- The zone line's answer: "Low" where a cast is refused or some fish get away, dimmed where refused.
	local skill = ns.EffectiveSkill()
	local state = skill and ns.FishingState(skill)
	-- A working build's own setting (Troubleshooting.lua).
	local test = ns.module.log.WORKING and ns.options.testIcon
	if test and test ~= "off" then
		state = test
	end
	shades[button] = state == "impossible" and UNUSABLE_SHADE or 1
	local color = LOW_COLORS[state]
	if color then
		low:SetTextColor(color.r, color.g, color.b)
	end
	low:SetShown(color ~= nil)
	-- A needed lure gets the template's steady "new" frame, not the animated alert. Marked whether or not
	-- the key applies lures; the setting only decides that.
	local lure = LureForSquare() ~= nil
	lureSquare.NewActionTexture:SetShown(lure and not ns.LureOn() and (ns.ZoneNeedsLure() or ns.options.lureMode == ns.LURE_ALWAYS))
	lureSquare.AutoCastOverlay:SetShown(lure and ns.options.lureMode ~= ns.LURE_NEVER)
	lureSquare.AutoCastOverlay:ShowAutoCastEnabled(ns.options.lureMode == ns.LURE_ALWAYS)
	ShowKey(ns.fishingKey)
	UpdateNumbers()
	UpdateActive()
	UpdateCombatLine()
	if InCombatLockdown() then
		ns.UpdatePrompts()
		return
	end
	if not ns.PoleEquipped() then
		ns.dismissed = nil
	end
	UpdateSquares()
	-- An automatic swap lands after lockdown starts, when the row can't be hidden; hide it now. It
	-- comes back after the fight if the pole is still on.
	local show = ns.PoleEquipped() and not ns.dismissed and not autoSwapped
	holder:SetShown(show or mover:IsEditing())
	ns.UpdatePrompts()
end

-- Core.lua refreshes after equipment and key changes, once the fishing key is known. Login sends a
-- burst of the events below in one frame, so they share one refresh.
local RefreshSoon = ns.toolkit:Coalesce(ns.module, function() ns.RefreshButton() end, nil, "row refresh")

local Entered = ns.toolkit:Coalesce(ns.module, function()
	Place()
	ns.RefreshButton()
end, nil, "row entered")

local handlers = {
	PLAYER_LOGIN = Place,
	-- The gamepad bars lay themselves out on entering the world, after login; place the row again then.
	PLAYER_ENTERING_WORLD = Entered,
	-- A spot the player chose is a share of the screen.
	DISPLAY_SIZE_CHANGED = Entered,
	UI_SCALE_CHANGED = Entered,
	BAG_UPDATE_DELAYED = RefreshSoon,
	ZONE_CHANGED_NEW_AREA = RefreshSoon,
	ZONE_CHANGED = RefreshSoon,
	SKILL_LINES_CHANGED = RefreshSoon,
	UNIT_INVENTORY_CHANGED = RefreshSoon,
	PLAYER_REGEN_DISABLED = function()
		-- Lockdown starts after this event, so InCombatLockdown can't be asked yet.
		-- A drag ends first: it refreshes the row, which would speak of the fight before the swap below is known.
		mover:SetFighting(true)
		inCombat = true
		-- A pole put on later in the fight is the player's own doing, so nothing is said of it.
		combatSaid = not ns.PoleEquipped()
		autoSwapped = ns.AutoSwapWeapons()
		ns.RefreshButton()
	end,
	-- The interface style switches without a reload; the row moves with it, after combat if in one.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		Place()
		ns.RefreshButton()
	end,
	PLAYER_REGEN_ENABLED = function()
		mover:SetFighting(false)
		Place()
		inCombat = false
		autoSwapped = false
		combatSaid = false
		ns.RefreshButton()
	end,
	-- Well Fed coming or going. Auras change constantly in combat, so only the sweeps are updated, and
	-- only while the row shows them. The food square itself stays or goes with Well Fed.
	UNIT_AURA = function()
		if holder:IsShown() then
			UpdateActive()
			if (WellFed() ~= nil) ~= wasFed and not InCombatLockdown() then
				RefreshSoon()
			end
		end
	end,
}
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_INVENTORY_CHANGED = "player", UNIT_AURA = "player" } })
