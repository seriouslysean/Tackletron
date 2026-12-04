-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- One key to fish, bound to a secure button that picks the next step before each press: equip a
-- pole, apply a lure, or cast. While the line is out, the key is the Interact Key, which hooks the
-- soft-targeted bobber.
local addonName, ns = ...
-- A RAID_CLASS_COLORS key, for the device's name in chat.
ns.module = ns.toolkit:NewModule(addonName, "SHAMAN")
--@debug@
ns.loadStarted = debugprofilestop()
--@end-debug@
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
button:SetAttribute("type", "macro")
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
-- find nothing.
SecureHandlerWrapScript(button, "OnClick", owner, [[
	if self:GetAttribute("combatswap")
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

-- The line is out; the own keys last applied; the pad bindings last logged.
local hooking, ownKeys, lastBinds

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

-- The bobber's GUID can be secret in restricted areas; then the key stays inert. The ID is measured
-- (docs/design.md, "The bobber").
local BOBBER_ID = 35591
function ns.BobberTargeted()
	local kind, id = ns.toolkit.GUID(UnitGUID("softinteract"))
	return kind == "GameObject" and id == BOBBER_ID
end

-- Blizzard's own values for a controller (Blizzard_Gamepad/Core.lua), which no API exposes.
local INTERACT_RANGE, INTERACT_ARC = 20, 1

-- Temporary CVars are never saved, so no setting of the player's is changed: soft interact while a
-- pole is on, so the Interact Key reaches the bobber, and the game object icon and the longer reach
-- while the line is out, since a cast can land past the default reach. In controller mode Blizzard's
-- gamepad code owns them and rewrites them as targets change.
local function WantedCVars()
	local wanted = {}
	if IsGamepadUI() then
		return wanted
	end
	if ns.PoleEquipped() then
		local interact = tonumber(GetCVar("SoftTargetInteract")) or 0
		wanted.SoftTargetInteract = bit.bor(interact, Enum.SoftTargetEnableFlags.Kbm)
	end
	if hooking then
		wanted.SoftTargetIconGameObject = 1
		wanted.SoftTargetInteractRange = INTERACT_RANGE
		wanted.SoftTargetInteractArc = INTERACT_ARC
	end
	return wanted
end
-- Names of the CVars Tackletron holds a temporary value for.
local raised = {}

local function UpdateCVars()
	-- A controller's soft-target values are Blizzard's: its gamepad code sets them on the switch and
	-- removes them on leaving (Blizzard_Gamepad/Core.lua). The value is one, shared, so removing ours
	-- now would remove the pad's.
	if IsGamepadUI() then
		for name in pairs(raised) do
			raised[name] = nil
		end
		return
	end
	local wanted = WantedCVars()
	for name in pairs(raised) do
		if not wanted[name] then
			C_CVar.RemoveTempCVar(name)
			raised[name] = nil
		end
	end
	-- The temporary value is shared with every addon, so one that is no longer the wanted value is set
	-- again. Another addon's set raises CVAR_UPDATE; its removal raises no event and waits for the next
	-- ApplyBindings (docs/design.md, "Temporary CVars").
	for name, value in pairs(wanted) do
		if tonumber(GetCVar(name)) ~= value then
			C_CVar.SetTempCVar(name, tostring(value))
			raised[name] = true
		end
	end
end

local function RemoveTempCVars()
	for name in pairs(raised) do
		C_CVar.RemoveTempCVar(name)
		raised[name] = nil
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
-- interactActions); fishing comes after all of them. The pad also attacks reticle enemies and confirms
-- pet orders.
local function InteractBusy()
	local pad = IsGamepadUI()
	if pad and C_PetInfo.IsPetOrderMoveToPending() then
		return true
	end
	if (UnitExists("softinteract") or UnitIsGameObject("softinteract")) and UnitIsInInteractRange("softinteract") then
		return true
	end
	if UnitExists("target") and (UnitHasLootInteraction("target") or UnitIsInteractable("target")
		or UnitCanAttack("player", "target")) then
		return true
	end
	for _, unit in ipairs(pad and { "mouseover", "softenemy" } or {}) do
		if UnitExists(unit) and UnitCanAttack("player", unit) then
			return true
		end
	end
	return false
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

-- Whether an action slot casts Fishing now: a spell, or a macro whose conditions resolve to one, whose
-- resolved spell the game gives (docs/design.md, "Bar keys").
local function CastsFishing(slot)
	local kind, id, subType = GetActionInfo(slot)
	return (kind == "spell" or kind == "macro" and subType == "spell") and ns.IsFishingSpell(id)
end

-- Blizzard's mouse-and-keyboard bar buttons that cast Fishing now.
local function FishingButtons()
	local found = {}
	for _, barName in ipairs(ActionButtonUtil.ActionBarButtonNames) do
		for i = 1, NUM_ACTIONBAR_BUTTONS do
			local actionButton = _G[barName .. i]
			if actionButton and actionButton.action and actionButton.bindingAction and CastsFishing(actionButton.action) then
				found[actionButton] = true
			end
		end
	end
	return found
end

-- The player's keys on bar buttons that cast Fishing now, found as Blizzard finds a button by its spell
-- (ActionButtonUtil.lua, GetActionButtonBySpellID) and read as its hotkey is (ActionButton.lua). On a pad,
-- the buttons of the gamepad bar's active page (MainActionBarFrame.lua, PressActionButton).
local function BarKeys()
	local keys = {}
	if IsGamepadUI() then
		local bar = GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit:GetActiveBar()
		for slot = 1, bar and #bar.actionButtons or 0 do
			local action = bar:GetActionButtonByIndex(slot).action
			if action and CastsFishing(action) then
				for _, key in ipairs(PadKeys(slot)) do
					table.insert(keys, key)
				end
			end
		end
		return keys
	end
	for actionButton in pairs(FishingButtons()) do
		for _, key in ipairs({ GetBindingKey(actionButton.bindingAction) }) do
			if not IsBindingForGamePad(key) then
				table.insert(keys, key)
			end
		end
	end
	return keys
end

-- A click on a Fishing bar button runs the next step out of combat, as the key does, except the hook: no secure
-- action interacts, so a click while the line is out does nothing rather than cast again. The bar button's
-- secure wrap renames the click (SecureHandlers.lua, Wrapped_Click), so the button reads its action under
-- that name (SecureTemplates.lua, SecureButton_GetModifiedAttribute) and passes the click to the relay. A
-- passed click arrives as a release, so the relay acts on the release.
local CLICK_NAME = "tackletron"
local relay = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
relay:RegisterForClicks("AnyUp")
relay:SetAttribute("type", "macro")
relay:SetAttribute("useOnKeyDown", false)
relay:SetScript("PreClick", function(self)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", ns.NextStep() or "")
	end
end)
ns.clickRelay = relay
local CLICK_WRAP = ([[
	if button == "LeftButton" and self:GetAttribute("tackletron-fishing") and not PlayerInCombat() then
		return "%s"
	end
]]):format(CLICK_NAME)
local wrapped = {}

-- Out of combat: wraps a bar button the first time it casts Fishing, and marks which ones do now.
local function ClaimClicks()
	local fishing = ns.PoleEquipped() and FishingButtons() or {}
	for actionButton in pairs(wrapped) do
		actionButton:SetAttribute("tackletron-fishing", fishing[actionButton] or nil)
	end
	for actionButton in pairs(fishing) do
		if not wrapped[actionButton] then
			wrapped[actionButton] = true
			actionButton:SetAttribute("type-" .. CLICK_NAME, "click")
			actionButton:SetAttribute("clickbutton-" .. CLICK_NAME, relay)
			SecureHandlerWrapScript(actionButton, "OnClick", owner, CLICK_WRAP)
		end
		actionButton:SetAttribute("tackletron-fishing", true)
	end
end

function ns.BackKey()
	return PadKey(7)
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
		keys = Unchorded(GetBindingKey(INTERACT))
	end
	if #keys == 0 and not IsGamepadUI() then
		return { DEFAULT_KEY }, false
	end
	return keys, true
end

local interactBusy, modifierHeld, choiceFree, borrowing, takingBar

-- What each key of ours is bound to now, and the player's own bindings as last read.
local applied, bound = {}, nil

local function ReadBound()
	local interact, isInteract = InteractKeys()
	return { own = { GetBindingKey(ns.BINDING) }, interact = interact, isInteract = isInteract, choice = PadKey(6),
		left = PadKey(1), right = PadKey(3), bar = BarKeys() }
end

-- A chord is not one key, so it is never read as held.
local function PadKeyDown(key)
	return IsGamepadUI() and not key:find("-", 1, true) and IsKeyDown(key)
end

local function HeldOnPad()
	for key in pairs(applied) do
		if PadKeyDown(key) then
			return true
		end
	end
	return false
end

-- The player's own keys for the device in use: a keyboard key does not take X from the pad, nor a pad
-- button F from the keyboard, as the gamepad's bindings are a set of their own (Blizzard_Gamepad/Core.lua).
local function OwnHere()
	local keys = {}
	for _, key in ipairs(bound.own) do
		if (not IsBindingForGamePad(key)) == (not IsGamepadUI()) then
			table.insert(keys, key)
		end
	end
	return keys
end

-- Tackletron's own binding is always active. While a pole is on, so is a bar key whose action casts Fishing
-- now; only with neither for the device does Interact stand in, while it is free. The pad's buttons are not
-- free while a gamepad menu, a bar trigger or a shoulder modifier holds them, nor beside ConsolePort.
-- The fight's swap press is armed on Interact's keys whatever Interact holds at the time, and on a pad on
-- the player's own keys too; never on a bar key, so the player's own macro runs in the fight.
-- Returns the own keys, the keys taken to fish, the keys armed for the swap, and the bar keys taken.
local function FishingKeys()
	local own = bound.own
	local bar = ns.PoleEquipped() and bound.bar or {}
	modifierHeld = PadModifierHeld()
	local barNow = IsGamepadUI() and #bar > 0 and PadBlocked() and {} or bar
	takingBar = #bar > 0
	if #OwnHere() > 0 then
		return own, barNow, IsGamepadUI() and own or {}, barNow
	end
	if not ns.PoleEquipped() or (IsGamepadUI() and C_AddOns.IsAddOnLoaded("ConsolePort")) then
		return own, {}, {}, {}
	end
	local keys = bound.interact
	interactBusy = InteractBusy()
	if takingBar then
		return own, barNow, keys, barNow
	end
	local taken = (bound.isInteract and interactBusy)
		or (IsGamepadUI() and (ns.GamepadMenuOpen() or ns.BarTriggerHeld() or modifierHeld))
	return own, taken and {} or keys, keys, {}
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

local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	-- Overrides hide keys from GetBindingKey, so they are cleared to read it; not under a held pad key,
	-- whose release may be lost with its binding, where the last reading stands.
	local last = applied
	if not (bound and (ns.choosing or HeldOnPad())) then
		ClearOverrideBindings(owner)
		applied = {}
		bound = ReadBound()
	end
	UpdateCVars()
	local own, borrowed, combat, bar = FishingKeys()
	-- The phase that acts, where the fight's swap snippet can see it. The secure click reads the attribute
	-- before the setting (SecureTemplates.lua).
	button:SetAttribute("useOnKeyDown", ActsOnPress())
	-- Kept ready even without a pole on, since one can be put on mid-fight.
	local swap = ns.charDB.swapInCombat and ns.WeaponsMacro() or nil
	owner:SetAttribute("combatmacro", swap)
	owner:SetAttribute("combatkeys", swap and table.concat(combat, " ") or nil)
	button:SetAttribute("combatswap", nil)
	ownKeys = table.concat(own, " ")
	local ownHere = OwnHere()
	borrowing = #ownHere == 0 and not takingBar
	-- The key shown on the button, kept while overrides hide it.
	ns.fishingKey = ownHere[1] or borrowed[1] or bound.interact[1]
	local fishing, wanted = {}, {}
	if hooking then
		local onBobber = ns.BobberTargeted()
		-- On a pad, Blizzard's own Interact hooks the bobber itself.
		local standIn = borrowing and combat or {}
		for _, keys in ipairs({ own, bar, standIn }) do
			for _, key in ipairs(keys) do
				if not onBobber then
					fishing[key] = guard:GetName()
				elseif keys ~= standIn or not IsGamepadUI() then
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
	-- The release goes with the key, so the button would stay drawn pressed (GamepadActionBars/ActionBar.lua,
	-- CollapseActionButtons).
	for key, target in pairs(last) do
		if target ~= INTERACT and wanted[key] ~= target then
			_G[target]:SetButtonState("NORMAL")
		end
	end
	if not tCompare(applied, wanted) then
		--@debug@
		local binds = {}
		for key, target in pairs(wanted) do
			table.insert(binds, key .. ">" .. target)
		end
		table.sort(binds)
		local bindsText = table.concat(binds, " ")
		if bindsText ~= lastBinds then
			lastBinds = bindsText
			ns.toolkit:Trace(ns.module, "pad bind", "to", bindsText)
		end
		--@end-debug@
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
	-- Whether the key's press fishes: Tackletron's casts, and either Interact hooks the bobber.
	local elsewhere = IsGamepadUI() and #own == 0 and PadBlocked()
	ns.fishes = wanted[ns.fishingKey] == BUTTON_NAME or hooking and ns.BobberTargeted() and not elsewhere
	ns.padKeys = bound
	ClaimClicks()
	ns.UpdatePrompts()
end
ns.ApplyBindings = ApplyBindings

-- A key the player bound to or took from a Fishing bar button. Overrides hide the keys taken, so those
-- are left out of the comparison.
local function BarKeysChanged()
	if not bound then
		return false
	end
	local seen, expected = {}, {}
	for _, key in ipairs(BarKeys()) do
		seen[key] = true
	end
	for _, key in ipairs(bound.bar) do
		if not applied[key] then
			expected[key] = true
		end
	end
	return not tCompare(seen, expected)
end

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
	--@debug@
	ns.toolkit:Trace(ns.module, "pad choice", "held", down and true or false)
	--@end-debug@
	ns.choosing = down and ns.choiceKey ~= nil
	if ns.choosing then
		WaitFor(ns.choiceKey)
	end
	ApplyBindings()
end)

-- A bar trigger pressed or released: let go of the pad's button at once, or take it back.
EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
	hooksecurefunc(GamepadMode, "OnCrossBarModifierChanged", function()
		ApplyBindings()
	end)
end)

local ApplyBindingsNextFrame = ns.toolkit:Coalesce(ns.module, ApplyBindings, nil, "bindings next frame")

-- A gamepad menu opening or closing changes who may hold the pad's buttons; the gamepad bars announce
-- it. Never hook the binding stack itself (docs/design.md, "Taint").
EventRegistry:RegisterCallback("Gamepad.PreferredGamepadInteractTargetChanged", function()
	ApplyBindingsNextFrame()
end, ns)

--@debug@
-- Casts whose bobber never became the soft target landed out of Interact Key range.
ns.casts = { total = 0, outOfRange = 0 }
local bobberSeen
--@end-debug@

local function StartHook()
	--@debug@
	bobberSeen = ns.BobberTargeted()
	--@end-debug@
	hooking = true
	Reapply()
end

local function StopHook()
	--@debug@
	if hooking then
		ns.casts.total = ns.casts.total + 1
		if not bobberSeen then
			ns.casts.outOfRange = ns.casts.outOfRange + 1
		end
	end
	--@end-debug@
	local wasHooking = hooking
	hooking = false
	Reapply()
	-- Mounting ends the cast, and the swap waited for the line to come in.
	if wasHooking and IsMounted() and not InCombatLockdown() then
		ns.EquipWeapons("mount")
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
	if not ownKeys or not ns.PoleEquipped() then
		return
	end
	if hooking then
		if PadModifierHeld() ~= modifierHeld then
			ApplyBindings()
		end
	elseif borrowing and InteractBusy() ~= interactBusy or (borrowing or takingBar) and PadModifierHeld() ~= modifierHeld
		or ChoiceFree() ~= choiceFree then
		ApplyBindings()
	end
end

EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
	GamepadMode.RegisterTargetModifierStateChanged(TargetsChanged, ns)
	GamepadMode.RegisterTargetModifierStateCancelled(TargetsChanged, ns)
	GamepadMode.RegisterInputModifierStateChangeCallback(TargetsChanged, ns)
end)

-- Only a pole in hand makes a bar key Tackletron's.
local function BarChanged()
	if ns.PoleEquipped() then
		ApplyBindingsNextFrame()
	end
end

local handlers = {
	PLAYER_LOGIN = function()
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		ns.InitSettings()
		-- Defined inside debug markers, which the checks' release build drops.
		if ns.StartWorkingLog then ns.StartWorkingLog() end
		WatchFights()
		SyncChannel()
	end,
	PLAYER_REGEN_DISABLED = function()
		-- Before lockdown; the restricted code runs on the next frame (SecureStateDriver.lua).
		fighting, ns.choosing = true, false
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
		-- Neither input shows tutorial tips, so the first line out ever says what happens next.
		if IsFishingChannel() then
			ns.toolkit:SayOnce(ns.module, ns.db, "firstCastTold", ns.voice.firstCast)
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = SyncChannel,
	PLAYER_SOFT_INTERACT_CHANGED = function()
		if not hooking then
			TargetsChanged()
			return
		end
		--@debug@
		bobberSeen = bobberSeen or ns.BobberTargeted()
		--@end-debug@
		ApplyBindings()
	end,
	PLAYER_SOFT_ENEMY_CHANGED = TargetsChanged,
	PLAYER_TARGET_CHANGED = TargetsChanged,
	UPDATE_MOUSEOVER_UNIT = TargetsChanged,
	PET_ORDER_MOVE_TO_PENDING_CHANGED = TargetsChanged,
	-- The last lure or Fishing food used, or the first one picked up.
	BAG_UPDATE_DELAYED = TargetsChanged,
	CVAR_UPDATE = function(name)
		if InCombatLockdown() then
			return
		end
		if raised[name] then
			UpdateCVars()
		elseif name == "ActionButtonUseKeyDown" then
			button:SetAttribute("useOnKeyDown", ActsOnPress())
		end
	end,
	-- A reload keeps temporary values, and in combat the removal of a secure one may be refused, so
	-- the claims are saved for the next load to take back.
	PLAYER_LOGOUT = function()
		local held = {}
		for name in pairs(raised) do
			held[name] = true
		end
		ns.db.heldCVars = next(held) and held or nil
		RemoveTempCVars()
	end,
	PLAYER_ENTERING_WORLD = function(_, isReloadingUi)
		if isReloadingUi and ns.db.heldCVars then
			for name in pairs(ns.db.heldCVars) do
				raised[name] = true
			end
			if not InCombatLockdown() then
				ApplyBindings()
			end
		end
		ns.db.heldCVars = nil
	end,
	-- A key bound in Keybindings: reapply when Tackletron's own keys changed. Overrides may fire this
	-- event too, so it is acted on only when the own keys differ (and never while the line is out, when
	-- the overrides hide them).
	UPDATE_BINDINGS = function()
		local own = table.concat({ GetBindingKey(ns.BINDING) }, " ")
		if not hooking and (own ~= ownKeys or BarKeysChanged()) then
			Reapply()
		end
	end,
	-- What a bar button casts changes with its contents, the bar's page, a form's bar and the macros.
	ACTIONBAR_SLOT_CHANGED = BarChanged,
	ACTIONBAR_PAGE_CHANGED = BarChanged,
	UPDATE_BONUS_ACTIONBAR = BarChanged,
	UPDATE_MACROS = BarChanged,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			Reapply()
		end
	end,
	-- The interface style switches without a reload, and Blizzard has just set or removed its own
	-- temporary values for it: apply again, after combat if in one.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		bound = nil
		Reapply()
	end,
}
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player" } })
