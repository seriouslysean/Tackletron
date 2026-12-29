-- One key to fish, bound to a secure button that picks the next step before each press: equip a
-- pole, apply a lure, or cast. While the line is out, the key is the Interact Key, which hooks the
-- soft-targeted bobber.
local addonName, ns = ...
-- A RAID_CLASS_COLORS key, for the device's name in chat.
ns.module = ns.toolkit:NewModule(addonName, "SHAMAN")
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L
local IsGamepadUI = ns.toolkit.IsGamepadUI

local BUTTON_NAME = addonName .. "Button"
ns.BINDING = "CLICK " .. BUTTON_NAME .. ":LeftButton"
-- The first rank's spell; cast by its name, the game uses the highest rank known.
ns.FISHING_SPELL_ID = 7620
-- Every rank's spell, lowest first (docs/design.md, "Fishing skill and messages").
ns.FISHING_RANKS = { ns.FISHING_SPELL_ID, 7731, 7732, 18248 }
local isFishingRank = {}
for _, id in ipairs(ns.FISHING_RANKS) do
	isFishingRank[id] = true
end

_G["BINDING_NAME_" .. ns.BINDING] = L["Fish with %s"]:format(addonName)

-- Every step is a macro, so one action type serves the pole, a lure and the cast.
-- SecureActionButtonTemplate comes last, or the flyout template's OnClick replaces the secure click.
-- "AnyDown", "AnyUp" follows the player's Cast on Key Down setting on mouse and keyboard.
ns.holder = CreateFrame("Frame", nil, UIParent)
local button = CreateFrame("CheckButton", BUTTON_NAME, ns.holder, "ActionButtonTemplate, SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
-- The left button only: keys arrive as left clicks, and a right-click opens the options, never the macro.
button:SetAttribute("type1", "macro")
ns.button = button

local fishingName

function ns.FishingName()
	return fishingName
end

function ns.CastMacro()
	return fishingName and (SLASH_CAST1 or "/cast") .. " " .. fishingName
end

-- Insecure code may change a secure button's attributes out of combat, so PreClick picks the step.
-- In combat the last macro stands. The button takes both phases; only the one that acts (useOnKeyDown) picks
-- a step, so a press is traced and scanned once.
local function ActsOn(self, down)
	return (down and true or false) == (self:GetAttribute("useOnKeyDown") and true or false)
end

-- A pad's buttons always act on the press, as Blizzard's do (ActionBarButton.lua,
-- GamepadActionBarStandardButtonMixin:OnLoad); a key follows the player's Cast on Key Down.
local function ActsOnPress()
	return IsGamepadUI() or GetCVarBool("ActionButtonUseKeyDown")
end

button:SetScript("PreClick", function(self, mouseButton, down)
	if InCombatLockdown() then
		return
	end
	-- Key bindings always arrive as LeftButton, so a key press never lands here. The options open once,
	-- on release.
	if mouseButton == "RightButton" then
		self:SetAttribute("macrotext", "")
		if not down then
			ns.toolkit:OpenOptions(ns.module)
		end
		return
	end
	if not ActsOn(self, down) then
		return
	end
	local macro = ns.NextStep()
	self:SetAttribute("macrotext", macro or "")
end)

-- An inert button for the key while the line is out but the bobber isn't soft-targeted yet. The
-- Interact Key acts on the current target when nothing is soft-targeted, so an early press could
-- talk to an NPC or attack a mob.
local guard = CreateFrame("Button", addonName .. "GuardButton", UIParent)

-- Held on a pad, it puts the lure and food squares on the D-pad; alone it does nothing.
local choice = CreateFrame("Button", addonName .. "ChoiceButton", UIParent)
choice:RegisterForClicks("AnyDown", "AnyUp")

-- Holds the hook override; combat clears it in restricted code, where insecure code can't.
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
-- In a fight with the pole on, the fishing button's next press puts the weapons back. The macro and
-- keys wait on this frame out of combat, since only restricted code can change the button in combat.
owner:SetFrameRef("button", button)
owner:SetFrameRef("holder", ns.holder)
ns.secureOwner = owner
-- "armed": in combat with a pole on, from the start or put on mid-fight; "combat": without one.
owner:SetAttribute("_onstate-fight", [[
	if newstate == "peace" then
		return
	end
	self:ClearBindings()
	local fishing, holder = self:GetFrameRef("button"), self:GetFrameRef("holder")
	local macro = self:GetAttribute("combatmacro")
	if newstate ~= "armed" or not macro then
		fishing:SetAttribute("combatswap", nil)
		fishing:SetAttribute("macrotext", "")
		holder:Hide()
		return
	end
	fishing:SetAttribute("macrotext", macro)
	fishing:SetAttribute("combatswap", true)
	for key in string.gmatch(self:GetAttribute("combatkeys") or "", "%S+") do
		self:SetBindingClick(true, key, fishing)
	end
	holder:Show()
]])

-- Registered at login, when the pole's type name is known: [equipped] takes it in the game's language.
local function WatchFights()
	local pole = C_Item.GetItemSubClassInfo(Enum.ItemClass.Weapon, Enum.ItemWeaponSubclass.Fishingpole)
	local armed = pole and ("[combat,equipped:%s]armed;"):format(pole) or ""
	RegisterStateDriver(owner, "fight", armed .. "[combat]combat;peace")
end
-- The swap press done, the default key goes back to its job for the rest of the fight. Only the phase
-- that acts swaps: with Cast on Key Down off, the press would disarm the key and the release would
-- find nothing. Only the left button swaps, as only it runs the macro; any other click would disarm
-- the swap and hide the row.
SecureHandlerWrapScript(button, "OnClick", owner, [[
	if self:GetAttribute("combatswap") and button == "LeftButton"
		and (down and true or false) == (self:GetAttribute("useOnKeyDown") and true or false) then
		return nil, "swap"
	end
]], [[
	self:SetAttribute("combatswap", nil)
	self:SetAttribute("macrotext", "")
	owner:ClearBindings()
	-- Insecure code can't hide the row in combat; it shows again after the fight if the pole is on.
	owner:GetFrameRef("holder"):Hide()
]])

-- The line is out; Keybindings' answer when last read; the pad bindings last logged.
local hooking, keybinds, lastBinds

function ns.IsHooking()
	return hooking or false
end

-- Any rank of Fishing, by its ID. A spell can be secret where casts are restricted; then it is not
-- taken as fishing.
function ns.IsFishingSpell(spellID)
	return ns.toolkit.Readable(spellID) and isFishingRank[spellID] or false
end

local function IsFishingChannel()
	local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
	return ns.IsFishingSpell(spellID)
end

-- The bobber's GUID can be secret in restricted areas; then any game object targeted while the line is out is
-- taken for it (docs/design.md, "The bobber").
function ns.BobberTargeted()
	local guid = UnitGUID("softinteract")
	if guid ~= nil and not ns.toolkit.Readable(guid) then
		return hooking and UnitIsGameObject("softinteract") or false
	end
	return ns.toolkit.ObjectID(guid) == ns.toolkit.BOBBER_ID
end

-- Blizzard's own values for a controller (Blizzard_Gamepad/Core.lua), which no API exposes.
local INTERACT_RANGE, INTERACT_ARC = 20, 1

-- Temporary CVars are never saved, so no setting of the player's is changed: soft interact while a
-- pole is on, so the Interact Key reaches the bobber, and the game object icon and the longer reach
-- while the line is out, since a cast can land past the default reach. The toolkit holds each for every
-- module that wants it, and leaves them to Blizzard's code on a controller.
local function Hold(name, value)
	if value then
		ns.toolkit:HoldCVar(ns.module, name, value)
	else
		ns.toolkit:ReleaseCVar(ns.module, name)
	end
end

local function UpdateCVars()
	Hold("SoftTargetInteract",
		ns.PoleEquipped() and bit.bor(tonumber(GetCVar("SoftTargetInteract")) or 0, Enum.SoftTargetEnableFlags.Kbm))
	Hold("SoftTargetIconGameObject", hooking and 1)
	Hold("SoftTargetInteractRange", hooking and INTERACT_RANGE)
	-- Exactly the arc: another addon's or the player's wider one could give the key a person beside the player.
	Hold("SoftTargetInteractArc", hooking and INTERACT_ARC)
	if hooking then
		ns.toolkit:HoldCVar(ns.module, "SoftTargetInteractArc", INTERACT_ARC, "at most")
	end
end

local GAMEPAD_BINDINGS = Enum.BindingContext and Enum.BindingContext.GamepadModeInGameCore
function ns.GamepadMenuOpen()
	local stack = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	return stack ~= nil and not stack:IsOnlyCoreBindingSetActive()
end

-- A held bar trigger makes the same button that bar's slot 5, chosen in the gamepad bars' own code.
function ns.BarTriggerHeld()
	return GamepadMode ~= nil and (GamepadMode.IsLeftModifierDown() or GamepadMode.IsRightModifierDown())
end

-- Interact first loots, uses or attacks what is near, in the pad's order (MainActionBarFrame.lua,
-- interactActions); fishing comes after all of them. The pad also confirms pet orders. A mob that only
-- passes under the reticle or the cursor takes nothing, so fishing goes on past it; a target still does.
local function InteractBusy()
	local pad = IsGamepadUI()
	if pad and C_PetInfo.IsPetOrderMoveToPending() then
		return true
	end
	if (UnitExists("softinteract") or UnitIsGameObject("softinteract")) and UnitIsInInteractRange("softinteract") then
		return true
	end
	return UnitExists("target") and (UnitHasLootInteraction("target") or UnitIsInteractable("target")
		or UnitCanAttack("player", "target"))
end

local function Unchorded(...)
	local keys = {}
	for _, key in ipairs({ ... }) do
		if not key:find("-", 1, true) then
			table.insert(keys, key)
		end
	end
	return keys
end

-- A gamepad bar slot's keys. None beside ConsolePort, which owns the pad's buttons.
local function PadKeys(slot)
	if not IsGamepadUI() or C_AddOns.IsAddOnLoaded("ConsolePort") then
		return {}
	end
	return Unchorded(GetBindingKey("GAMEPADACTIONBUTTON" .. slot, nil, GAMEPAD_BINDINGS))
end

local function PadKey(slot)
	return PadKeys(slot)[1]
end

function ns.BackKey()
	return PadKey(7)
end

function ns.UpKey()
	return PadKey(2)
end

-- Both shoulders held are the game's HUD modifier, and neither targeting modifier then reads as down
-- (HoldBindings.lua).
local function PadModifierHeld()
	return GamepadMode ~= nil and (GamepadMode.IsTargetingModifierDown() or GamepadMode.IsHUDBindingModifierDown())
end

-- A gamepad menu, a bar trigger or a shoulder modifier holds the pad's buttons.
local function PadBlocked()
	return ns.GamepadMenuOpen() or ns.BarTriggerHeld() or PadModifierHeld()
end
ns.PadBlocked = PadBlocked

-- Blizzard's Inspect button, slot 6, opens the target's menu on release and does nothing without a
-- target (MainActionBarFrame.lua, SetupNonBindableInspect), so it is free only then.
local fighting = false
local function ChoiceFree()
	return not fighting and IsGamepadUI() and ns.PoleEquipped() and not ns.IsHooking() and not ns.dismissed and not UnitExists("target")
		and not PadBlocked()
		and (ns.FindLure() or ns.FindFood()) ~= nil
end

-- Gamepad bar slot 5 in controller mode. Forever binds no key to Interact, so a keyboard without one
-- fishes with F.
local DEFAULT_KEY = "F"
local INTERACT = "INTERACTTARGET"
local function InteractKeys()
	local keys
	if IsGamepadUI() then
		keys = PadKeys(5)
	else
		keys = ns.toolkit.KeysHere(GetBindingKey(INTERACT))
	end
	if #keys == 0 and not IsGamepadUI() then
		return { DEFAULT_KEY }, false
	end
	return keys, true
end

-- What the keys were last bound for, so an event that changes no answer rebinds nothing.
local interactBusy, modifierHeld, choiceFree, borrowing, menuOpen, onBobber

-- What each of Tackletron's keys is bound to now, and the player's own bindings as last read.
local applied, bound = {}, nil

local function ReadBound()
	local interact, isInteract = InteractKeys()
	return { own = { GetBindingKey(ns.BINDING) }, interact = interact, isInteract = isInteract, choice = PadKey(6),
		left = PadKey(1), up = PadKey(2), right = PadKey(3) }
end

-- Whether a key is held. The game can raise an error for a key it was given (issue 111), and this is asked every frame. Such a
-- key counts as up, and a beta's log names it once, with the device, as what makes the game refuse it is not known: the
-- key's name, or a controller that is off.
local refused = {}
function ns.KeyDown(key)
	local read, down = pcall(IsKeyDown, key)
	if not read and not refused[tostring(key)] then
		refused[tostring(key)] = true
		ns.module.log.beta("key refused", "key", (tostring(key)), "pad_ui", IsGamepadUI(),
			"pad_device", (C_GamePad.GetActiveDeviceID()))
	end
	return read and down or false
end

-- A chord is not one key, so it is never read as held.
local function PadKeyDown(key)
	return IsGamepadUI() and not key:find("-", 1, true) and ns.KeyDown(key)
end

local function HeldOnPad()
	for key in pairs(applied) do
		if PadKeyDown(key) then
			return true
		end
	end
	return false
end

-- The player's own keys for the device in use.
local function OwnHere()
	return ns.toolkit.KeysHere(unpack(bound.own))
end

-- The player's own and Interact's keys as Keybindings has them. An override hides its key from GetBindingKey,
-- so each key Tackletron may hold is also asked for the binding saved under it.
local function KeybindsNow()
	local text = { table.concat({ GetBindingKey(ns.BINDING) }, " "), table.concat({ GetBindingKey(INTERACT) }, " ") }
	for _, keys in ipairs({ bound.own, bound.interact, { bound.choice }, { bound.left }, { bound.up }, { bound.right } }) do
		for _, key in ipairs(keys) do
			table.insert(text, GetBindingAction(key) or "")
		end
	end
	return table.concat(text, ";")
end

-- Tackletron's own binding is always active; with none for the device, Interact while a pole is on and it is free.
-- The pad's button is not free while a gamepad menu holds the face buttons, nor beside ConsolePort.
-- The fight's swap press is armed on these keys whatever Interact holds at the time, and on a pad on
-- the player's own keys too, with or without a pole yet: one put on mid-fight arms them.
local function FishingKeys()
	local own = bound.own
	if #OwnHere() > 0 then
		return own, {}, IsGamepadUI() and own or {}
	end
	if not ns.PoleEquipped() or (IsGamepadUI() and C_AddOns.IsAddOnLoaded("ConsolePort")) then
		-- ConsolePort leaves no pad keys to read (PadKeys).
		return own, {}, bound.interact
	end
	local keys = bound.interact
	interactBusy, modifierHeld = InteractBusy(), PadModifierHeld()
	local taken = (bound.isInteract and interactBusy)
		or (IsGamepadUI() and (ns.GamepadMenuOpen() or ns.BarTriggerHeld() or modifierHeld))
	return own, taken and {} or keys, keys
end

-- Pad keys to look at again once they are let go: one to take once the game's own press of it ends, and
-- the held choice key, whose release may never arrive.
local waitingFor = {}
local WaitForRelease
WaitForRelease = ns.toolkit:Coalesce(ns.module, function()
	local released = false
	for key in pairs(waitingFor) do
		if not PadKeyDown(key) then
			waitingFor[key] = nil
			released = true
			if key == ns.choiceKey then
				ns.choosing = false
				ns.EndChoiceHold()
			end
		end
	end
	if next(waitingFor) then
		WaitForRelease()
	end
	if released then
		ns.ApplyBindings()
	end
end, nil, "key release")

local function WaitFor(key)
	waitingFor[key] = true
	WaitForRelease()
end

-- For the log (CastLog.lua): the keys that fish or interact with the line out, by name. The same table until they are read again.
local lineKeys, lineKeysOf = {}, nil
function ns.LineKeys()
	if lineKeysOf ~= bound then
		lineKeys, lineKeysOf = {}, bound
		local own = bound and OwnHere() or {}
		for _, keys in ipairs({ own, bound and (bound.isInteract or #own == 0) and bound.interact or {} }) do
			for _, key in ipairs(keys) do
				lineKeys[key] = true
			end
		end
	end
	return lineKeys
end

-- What one of them does now, whether that hooks, and whether the bobber was picked. "game" is Interact's own binding,
-- which a pad's menu, bar trigger or shoulder takes from it; "fight" is what restricted code made of it. Nil for a key
-- bound to something else since the line went out.
function ns.LineKey(key)
	if InCombatLockdown() then
		return "fight", false, onBobber or false
	end
	local target = applied[key]
	if not target and not IsGamepadUI() and GetBindingAction(key) ~= INTERACT then
		return nil
	end
	local hooks = target == INTERACT or not target and onBobber and not (IsGamepadUI() and PadBlocked())
	return target or "game", hooks, onBobber or false
end

local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	if ns.castLog then
		ns.castLog.Look()
	end
	-- Overrides hide keys from GetBindingKey, so they are cleared to read it; not under a held pad key,
	-- whose release may be lost with its binding, where the last reading stands.
	local last = applied
	local read = not (bound and (ns.choosing or HeldOnPad()))
	if read then
		-- No answer to compare with until these writes end, as each may fire UPDATE_BINDINGS.
		keybinds = nil
		ClearOverrideBindings(owner)
		applied = {}
		bound = ReadBound()
	end
	UpdateCVars()
	menuOpen, onBobber = ns.GamepadMenuOpen(), hooking and ns.BobberTargeted()
	local own, borrowed, combat = FishingKeys()
	-- The phase that acts, where the fight's swap snippet can see it. The secure click reads the attribute
	-- before the setting (SecureTemplates.lua).
	button:SetAttribute("useOnKeyDown", ActsOnPress())
	-- Kept ready even without a pole on, since one can be put on mid-fight.
	local weapons = ns.WeaponsMacro()
	local swap = ns.options.swapInCombat and weapons or nil
	owner:SetAttribute("combatmacro", swap)
	-- What the key does in a fight. The option can change in one, where the key can't.
	ns.swapArmed = swap ~= nil
	owner:SetAttribute("combatkeys", swap and table.concat(combat, " ") or nil)
	button:SetAttribute("combatswap", nil)
	-- The dismiss square's PreClick can't set it once combat has started.
	ns.dismissButton:SetAttribute("macrotext", weapons or "")
	local ownHere = OwnHere()
	borrowing = #ownHere == 0
	-- The key shown on the button, kept while overrides hide it.
	ns.fishingKey = ownHere[1] or borrowed[1] or bound.interact[1]
	local fishing, wanted = {}, {}
	if hooking then
		-- On a pad, Blizzard's own Interact hooks the bobber itself. Interact stays held beside an NPC, but
		-- not where the game owns the pad's button.
		local held = borrowing and ns.PoleEquipped() and not (IsGamepadUI() and PadBlocked()) and combat or {}
		for _, keys in ipairs({ own, held }) do
			for _, key in ipairs(keys) do
				if not onBobber then
					fishing[key] = guard:GetName()
				elseif keys == own or not IsGamepadUI() then
					fishing[key] = INTERACT
				end
			end
		end
	else
		-- In controller mode the gamepad bars' bindings outrank the player's own, so those are raised too.
		for _, keys in ipairs({ borrowed, IsGamepadUI() and own or {} }) do
			for _, key in ipairs(keys) do
				fishing[key] = BUTTON_NAME
			end
		end
	end
	-- The game's own press of a key ends before it is taken, and a player's own key wins.
	local function Take(key, target)
		if not key or wanted[key] then
			return nil
		elseif not applied[key] and PadKeyDown(key) then
			WaitFor(key)
			return nil
		end
		wanted[key] = target
		return key
	end
	for key, target in pairs(fishing) do
		Take(key, target)
	end
	choiceFree = ChoiceFree()
	ns.choiceKey = choiceFree and Take(bound.choice, choice:GetName()) or nil
	ns.choosing = ns.choosing and ns.choiceKey ~= nil
	ns.lureKey = ns.choosing and ns.SquareMacro(ns.lureSquare) and Take(bound.left, ns.lureSquare:GetName()) or nil
	ns.foodKey = ns.choosing and ns.SquareMacro(ns.foodSquare) and Take(bound.right, ns.foodSquare:GetName()) or nil
	-- Gamepad Quick Equip: up does nothing while Back's ring fills and puts the pole on once it is full
	-- (UI.lua). Kept as it is until it is let go, or its release would run another target.
	local upLast = bound.up and last[bound.up]
	local upHeld = (upLast == BUTTON_NAME or upLast == guard:GetName()) and PadKeyDown(bound.up)
	if upHeld then
		Take(bound.up, upLast)
		WaitFor(bound.up)
	elseif ns.offeringPole then
		Take(bound.up, BUTTON_NAME)
	elseif ns.poleRingShown then
		Take(bound.up, guard:GetName())
	end
	-- The release goes with the key, so the button would stay drawn pressed (GamepadActionBars/ActionBar.lua,
	-- CollapseActionButtons).
	for key, target in pairs(last) do
		if target ~= INTERACT and wanted[key] ~= target then
			_G[target]:SetButtonState("NORMAL")
		end
	end
	if not tCompare(applied, wanted) then
		if ns.module.log.WORKING then
			local binds = {}
			for key, target in pairs(wanted) do
				table.insert(binds, key .. ">" .. target)
			end
			table.sort(binds)
			local bindsText = table.concat(binds, " ")
			if bindsText ~= lastBinds then
				lastBinds = bindsText
				ns.module.log.working("pad bind", "to", bindsText)
			end
		end
		-- Key by key, so the choice key stays bound under its own press.
		local before = applied
		applied = wanted
		for key in pairs(before) do
			if not wanted[key] then
				SetOverrideBinding(owner, true, key, nil)
			end
		end
		for key, target in pairs(wanted) do
			if target == INTERACT and before[key] ~= target then
				SetOverrideBinding(owner, true, key, target)
			elseif before[key] ~= target then
				SetOverrideBindingClick(owner, true, key, target)
			end
		end
	end
	-- Taken with the overrides in place, as UPDATE_BINDINGS finds them.
	if read then
		keybinds = KeybindsNow()
	end
	-- Whether the key's press fishes: Tackletron's casts, and either Interact hooks the bobber.
	local elsewhere = IsGamepadUI() and #ownHere == 0 and PadBlocked()
	ns.fishes = wanted[ns.fishingKey] == BUTTON_NAME or onBobber and not elsewhere
	ns.padKeys = bound
	ns.UpdatePrompts()
end
ns.ApplyBindings = ApplyBindings

-- A change to what the key does or what the row shows.
local function Reapply()
	ApplyBindings()
	ns.RefreshButton()
end
ns.Reapply = Reapply

choice:SetScript("OnClick", function(_, _, down)
	if InCombatLockdown() then
		return
	end
	-- The directions come once the ring under the squares is full, as Blizzard's held prompts act (PromptedBinding.lua).
	if down and ns.choiceKey ~= nil then
		WaitFor(ns.choiceKey)
		ns.BeginChoiceHold()
		return
	end
	ns.EndChoiceHold()
	ns.choosing = false
	ApplyBindings()
end)

-- Y held until its ring filled: the directions take the squares.
function ns.ChoiceHeld()
	if InCombatLockdown() or ns.choiceKey == nil or not PadKeyDown(ns.choiceKey) then
		return
	end
	ns.choosing = true
	ApplyBindings()
end

-- With no pole on, no ring and no offer, nothing on the pad changes with its menus and triggers.
local function PadMatters()
	return ns.PoleEquipped() or ns.poleRingShown or ns.offeringPole
end

-- A bar trigger pressed or released: let go of the pad's button at once, or take it back.
EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
	hooksecurefunc(GamepadMode, "OnCrossBarModifierChanged", function()
		if PadMatters() then
			ApplyBindings()
		end
	end)
end)

local function StartHook()
	hooking = true
	ApplyBindings()
	if ns.castLog then
		ns.castLog.Out()
	end
end

local swapAfterLine

local function StopHook()
	local wasHooking = hooking
	hooking = false
	ApplyBindings()
	if ns.castLog then
		ns.castLog.In()
	end
	-- The hold's swap waited for the line to come in.
	local why = swapAfterLine
	swapAfterLine = nil
	if wasHooking and why and not InCombatLockdown() then
		ns.EquipWeapons(why)
	end
end

-- Stops the line for a swap that waits for the cast's stop event, as Blizzard's Back does (MainActionBarFrame.lua,
-- SetupNonBindableBack). Out of combat only.
function ns.StopLineThenEquip(why)
	swapAfterLine = why
	if not SpellStopCasting() then
		swapAfterLine = nil
	end
end

local function SyncChannel()
	if IsFishingChannel() then
		StartHook()
	else
		StopHook()
	end
end

-- Targets change constantly while moving, so the pad's buttons are reapplied only when an answer changes.
local function TargetsChanged()
	if not bound or not ns.PoleEquipped() then
		return
	end
	if hooking then
		if PadModifierHeld() ~= modifierHeld then
			ApplyBindings()
		end
	elseif borrowing and (InteractBusy() ~= interactBusy or PadModifierHeld() ~= modifierHeld)
		or ChoiceFree() ~= choiceFree then
		ApplyBindings()
	end
end

-- A gamepad menu opening or closing changes who may hold the pad's buttons; the gamepad bars announce it, and every
-- target and equipment change with it. Never hook the binding stack itself (docs/design.md, "Taint").
local PadAnnounced = ns.toolkit:Coalesce(ns.module, function()
	if ns.GamepadMenuOpen() ~= menuOpen then
		ApplyBindings()
	else
		TargetsChanged()
	end
end, nil, "bindings next frame")
EventRegistry:RegisterCallback("Gamepad.PreferredGamepadInteractTargetChanged", function()
	if PadMatters() then
		PadAnnounced()
	end
end, ns)

EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
	GamepadMode.RegisterTargetModifierStateChanged(TargetsChanged, ns)
	GamepadMode.RegisterTargetModifierStateCancelled(TargetsChanged, ns)
	GamepadMode.RegisterInputModifierStateChangeCallback(TargetsChanged, ns)
end)

local handlers = {
	PLAYER_LOGIN = function()
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		ns.InitSettings()
		ns.toolkit:StartLog(ns.module, ns.db, { beta = ns.castEvents })
		WatchFights()
		SyncChannel()
		ns.RefreshButton()
	end,
	PLAYER_REGEN_DISABLED = function()
		-- Before lockdown; the restricted code runs on the next frame (SecureStateDriver.lua).
		fighting, ns.choosing, ns.offeringPole, ns.poleRingShown = true, false, false, false
		ns.EndChoiceHold()
		ApplyBindings()
	end,
	-- After combat, the secure frame has dropped the overrides; put them back.
	PLAYER_REGEN_ENABLED = function()
		bound, fighting = nil, false
		button:SetButtonState("NORMAL")
		SyncChannel()
	end,
	UNIT_SPELLCAST_CHANNEL_START = function()
		SyncChannel()
		if IsFishingChannel() then
			ns.RecordLanded()
		end
		-- Neither input shows tutorial tips: the first line out says what happens next.
		if IsFishingChannel() and ns.options.chatAlerts then
			ns.toolkit:SayOnce(ns.module, ns.db, "firstCastTold", ns.voice.firstCast)
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = SyncChannel,
	-- The stop event can be lost behind a loading screen, so the channel is read again, as the cast bar does
	-- (CastingBarFrame.lua).
	PLAYER_ENTERING_WORLD = SyncChannel,
	PLAYER_SOFT_INTERACT_CHANGED = function()
		if not hooking then
			TargetsChanged()
			return
		end
		if ns.BobberTargeted() ~= onBobber then
			ApplyBindings()
		end
	end,
	PLAYER_TARGET_CHANGED = TargetsChanged,
	PET_ORDER_MOVE_TO_PENDING_CHANGED = TargetsChanged,
	-- The last lure or Fishing food used, or the first one picked up.
	BAG_UPDATE_DELAYED = TargetsChanged,
	CVAR_UPDATE = function(name)
		if name == "ActionButtonUseKeyDown" and not InCombatLockdown() then
			button:SetAttribute("useOnKeyDown", ActsOnPress())
		end
	end,
	-- A key bound in Keybindings: reapply when Tackletron's own keys or Interact's changed. Overrides may
	-- fire this event too, so it is acted on only when the saved bindings differ. With the line out, its
	-- end reads them again.
	UPDATE_BINDINGS = function()
		if not hooking and bound and keybinds and KeybindsNow() ~= keybinds then
			Reapply()
		end
		ns.UpdateWatch()
	end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			Reapply()
		end
	end,
	-- The interface style switches without a reload: read the keys again, after combat if in one.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		bound = nil
		Reapply()
	end,
}
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player" } })
