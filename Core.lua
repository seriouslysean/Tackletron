-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- One key to fish, bound to a secure button that picks the next step before each press: equip a
-- pole, apply a lure, or cast. While the line is out, the key is the Interact Key, which hooks the
-- soft-targeted bobber. Every step is a key press.
local addonName, ns = ...
-- The libraries, looked up once: LibStub names each by its major version.
ns.toolkit = LibStub("JigBoltgripToolkit-1.0")
-- Tackletron's record with the kit from file load. SHAMAN is its color in the toolkit family, a
-- RAID_CLASS_COLORS key that tints its name in chat.
ns.module = ns.toolkit:NewModule(addonName, "SHAMAN")
--@debug@
-- Working builds time Tackletron's work for the log's PERF lines, from the first file loading.
ns.loadStarted = debugprofilestop()
local function Finish(name, started, ...)
	ns.toolkit:Time(ns.module, name, started)
	return ...
end
function ns.Timed(name, fn)
	return function(...)
		return Finish(name, debugprofilestop(), fn(...))
	end
end
-- Each file's load time, from the end of the one before.
local lastMark = ns.loadStarted
function ns.MarkLoaded(file)
	ns.toolkit:Time(ns.module, "load " .. file, lastMark)
	lastMark = debugprofilestop()
end
-- Times each event handler, one PERF line per event.
function ns.TimeHandlers(handlers)
	for event, handler in pairs(handlers) do
		handlers[event] = ns.Timed("event " .. event, handler)
	end
end
--@end-debug@
ns.L = LibStub("AceLocale-3.0"):GetLocale(addonName)
local L = ns.L

ns.BUTTON_NAME = addonName .. "Button"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
-- Fishing's spell ID on Forever (the client's SpellName table); the name casts the highest rank known.
ns.FISHING_SPELL_ID = 7620
ns.FISHING_SKILL_LINE = 356

_G["BINDING_NAME_" .. ns.BINDING] = L["Fish with %s"]:format(addonName)

-- Every step is a macro, so one action type serves the pole (/equipslot), a lure (/use) and the cast (/cast).
-- SecureActionButtonTemplate comes last, or the flyout template's OnClick replaces the secure click.
-- "AnyDown", "AnyUp" follows the player's Cast on Key Down setting.
ns.holder = CreateFrame("Frame", nil, UIParent)
local button = CreateFrame("CheckButton", ns.BUTTON_NAME, ns.holder, "ActionButtonTemplate, SecureActionButtonTemplate")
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
-- In combat the last macro stands. The button takes both phases; only the one that acts (Cast on Key
-- Down, mirrored on useOnKeyDown) picks a step, so a press is traced and scanned once.
local function ActsOn(self, down)
	return (down and true or false) == (self:GetAttribute("useOnKeyDown") and true or false)
end

button:SetScript("PreClick", function(self, mouseButton, down)
	if InCombatLockdown() then
		return
	end
	-- Right-click opens the options, where Blizzard's key binding row changes the key, once, on release.
	-- Key bindings always arrive as LeftButton (CLICK TackletronButton:LeftButton), so a key press never
	-- lands here.
	if mouseButton == "RightButton" then
		self:SetAttribute("macrotext", "")
		if not down then
			ns.toolkit:OpenOptions(ns.module)
			ns.RefreshButton()
		end
		return
	end
	if not ActsOn(self, down) then
		return
	end
	local macro, step, item = ns.NextStep()
	ns.toolkit:Trace(ns.module, "press", "step", step, "item", item)
	self:SetAttribute("macrotext", macro or "")
end)

-- An inert button for the key while the line is out but the bobber isn't soft-targeted yet. The
-- Interact Key acts on the current target when nothing is soft-targeted, so an early press could
-- talk to an NPC or attack a mob.
local guard = CreateFrame("Button", addonName .. "GuardButton", UIParent)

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

-- Registered at login, when the pole's type name is known: [equipped] takes the game's own localized
-- name, read from game data (C_Item.GetItemSubClassInfo), never written here.
function ns.WatchFights()
	local pole = C_Item.GetItemSubClassInfo(Enum.ItemClass.Weapon, Enum.ItemWeaponSubclass.Fishingpole)
	local armed = pole and ("[combat,equipped:%s]armed;"):format(pole) or ""
	RegisterStateDriver(owner, "fight", armed .. "[combat]combat;peace")
end
-- The swap press done, the default key goes back to its job for the rest of the fight. Only the phase
-- that acts swaps: with Cast on Key Down off the press would disarm the key and the release find nothing.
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

function ns.IsHooking()
	return ns.hooking or false
end

local function IsFishingChannel()
	local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
	-- The channel can be secret where spell casts are restricted (UnitChannelInfo,
	-- SecretWhenUnitSpellCastRestricted); then it can't be read, and is taken as not fishing.
	if not ns.toolkit.Readable(spellID) then
		return false
	end
	return C_Spell.GetSpellName(spellID) == fishingName
end

-- The Fishing bobber's game object ID, read from the Deck's log (client-notes.md). Its GUID can be
-- secret in restricted areas; then we can't tell, so the key stays inert.
local BOBBER_ID = 35591
function ns.BobberTargeted()
	local kind, id = ns.toolkit.GUID(UnitGUID("softinteract"))
	return kind == "GameObject" and id == BOBBER_ID
end

local IsGamepadUI = ns.toolkit.IsGamepadUI

-- Temporary CVars are never saved, so no setting of the player's is changed: soft interact while a
-- pole is on, so the Interact Key reaches the bobber, and the game object icon while the line is out.
-- In controller mode Blizzard's gamepad code owns them and rewrites them as targets change.
local function WantedCVars()
	local wanted = {}
	if IsGamepadUI() then
		return wanted
	end
	if ns.PoleEquipped() then
		local interact = tonumber(GetCVar("SoftTargetInteract")) or 0
		wanted.SoftTargetInteract = bit.bor(interact, Enum.SoftTargetEnableFlags.Kbm)
	end
	if ns.hooking then
		wanted.SoftTargetIconGameObject = 1
	end
	return wanted
end
-- Names of the CVars Tackletron holds a temporary value for.
local raised = {}

local function UpdateCVars()
	local wanted = WantedCVars()
	for name in pairs(raised) do
		if not wanted[name] then
			C_CVar.RemoveTempCVar(name)
			raised[name] = nil
		end
	end
	-- Another addon removing its temporary value clears this one too, so a value seen reverted is
	-- asked for again while it is still wanted.
	for name, value in pairs(wanted) do
		if tonumber(GetCVar(name)) ~= value then
			C_CVar.SetTempCVar(name, tostring(value))
			raised[name] = true
		end
	end
end

function ns.RemoveTempCVars()
	for name in pairs(raised) do
		C_CVar.RemoveTempCVar(name)
		raised[name] = nil
	end
end

-- In controller mode the borrowed key is the pad's Interact button (gamepad bar slot 5), not its
-- chords; not while a gamepad menu holds the face buttons, nor beside ConsolePort, which owns them.
local GAMEPAD_BINDINGS = Enum.BindingContext and Enum.BindingContext.GamepadModeInGameCore
function ns.GamepadMenuOpen()
	local stack = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	return stack ~= nil and not stack:IsOnlyCoreBindingSetActive()
end

-- A held bar trigger makes the same button that bar's slot 5, chosen in the gamepad bars' own code.
function ns.BarTriggerHeld()
	return GamepadMode ~= nil and (GamepadMode.IsLeftModifierDown() or GamepadMode.IsRightModifierDown())
end

-- Interact first loots, uses or attacks what is near, in the pad's order of interactActions
-- (Blizzard_GamepadActionBars MainActionBarFrame.lua); fishing comes after all of them. The pad also
-- attacks reticle enemies and confirms pet orders.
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

-- The pad's Back button (gamepad bar slot 7), nil off a pad and beside ConsolePort, which owns the buttons.
function ns.BackKey()
	if not IsGamepadUI() or C_AddOns.IsAddOnLoaded("ConsolePort") then
		return nil
	end
	return Unchorded(GetBindingKey("GAMEPADACTIONBUTTON7", false, GAMEPAD_BINDINGS))[1]
end

-- The keys that press Interact, without their chords: the pad's Interact button in controller mode.
-- Forever binds no key to Interact, so a keyboard without one fishes with F.
local DEFAULT_KEY = "F"
local function InteractKeys()
	local keys
	if IsGamepadUI() then
		keys = Unchorded(GetBindingKey("GAMEPADACTIONBUTTON5", false, GAMEPAD_BINDINGS))
	else
		keys = Unchorded(GetBindingKey("INTERACTTARGET"))
	end
	if #keys == 0 and not IsGamepadUI() then
		return { DEFAULT_KEY }, false
	end
	return keys, true
end

local interactBusy, lastKeys

-- Tackletron's own binding is always active; with none, Interact while a pole is on and it is free.
-- The fight's swap press is armed on these keys whatever Interact holds at the time, and on a pad on
-- the player's own keys too. Read with the overrides cleared, which hide keys from GetBindingKey.
local function FishingKeys()
	local own = { GetBindingKey(ns.BINDING) }
	if #own > 0 then
		return own, {}, IsGamepadUI() and own or {}
	end
	if not ns.PoleEquipped() or (IsGamepadUI() and C_AddOns.IsAddOnLoaded("ConsolePort")) then
		return own, {}, {}
	end
	local keys, isInteract = InteractKeys()
	interactBusy = InteractBusy()
	local taken = (isInteract and interactBusy) or (IsGamepadUI() and (ns.GamepadMenuOpen() or ns.BarTriggerHeld()))
	return own, taken and {} or keys, keys
end

-- Line out: the Interact Key on the bobber, else the inert guard. Otherwise the default key presses
-- Tackletron's button, so it only fishes. In combat the overrides are gone and keys work as usual.
local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	ClearOverrideBindings(owner)
	UpdateCVars()
	local own, borrowed, combat = FishingKeys()
	-- Which keys fish and why, written when that changes; built only while the log is taking lines.
	if ns.toolkit:IsLogging(ns.module) then
		local facts = { "own", table.concat(own, ","), "fishing", table.concat(borrowed, ","), "fight",
			table.concat(combat, ","), "interact_busy", interactBusy, "trigger", ns.BarTriggerHeld(), "menu", ns.GamepadMenuOpen() }
		local state = table.concat({ tostringall(unpack(facts, 1, 12)) }, " ")
		if state ~= lastKeys then
			lastKeys = state
			ns.toolkit:Trace(ns.module, "keys", unpack(facts, 1, 12))
		end
	end
	-- The phase a press acts on follows the player's Cast on Key Down, read where the fight's swap
	-- snippet can see it (SecureTemplates.lua SecureActionButton_ShouldUseOnKeyDown reads it first).
	button:SetAttribute("useOnKeyDown", GetCVarBool("ActionButtonUseKeyDown"))
	-- Kept ready even without a pole on, since one can be put on mid-fight.
	local swap = ns.charDB.swapInCombat and ns.WeaponsMacro() or nil
	owner:SetAttribute("combatmacro", swap)
	owner:SetAttribute("combatkeys", swap and table.concat(combat, " ") or nil)
	button:SetAttribute("combatswap", nil)
	ns.ownKeys = table.concat(own, " ")
	-- The key shown on the button and checked for the first-time tip, kept while overrides hide it.
	ns.fishingKey = own[1] or borrowed[1] or InteractKeys()[1]
	if ns.hooking then
		local onBobber = ns.BobberTargeted()
		-- Every fishing key is inert until the bobber is the soft target, so an early press can't talk or
		-- attack. Then a key hooks; on a pad, Blizzard's own Interact hooks the bobber itself.
		for _, keys in ipairs({ own, #own == 0 and combat or {} }) do
			for _, key in ipairs(keys) do
				if not onBobber then
					SetOverrideBindingClick(owner, true, key, guard:GetName())
				elseif keys == own or not IsGamepadUI() then
					SetOverrideBinding(owner, true, key, "INTERACTTARGET")
				end
			end
		end
	else
		-- In controller mode the gamepad bars' bindings outrank the player's own, so those are raised too.
		for _, keys in ipairs({ borrowed, IsGamepadUI() and own or {} }) do
			for _, key in ipairs(keys) do
				SetOverrideBindingClick(owner, true, key, ns.BUTTON_NAME)
			end
		end
	end
end
--@debug@
ApplyBindings = ns.Timed("bindings", ApplyBindings)
--@end-debug@
ns.ApplyBindings = ApplyBindings

-- A bar trigger pressed or released: let go of the pad's button at once, or take it back.
EventUtil.ContinueOnAddOnLoaded("Blizzard_Gamepad", function()
	hooksecurefunc(GamepadMode, "OnCrossBarModifierChanged", function()
		ApplyBindings()
	end)
end)

local ApplyBindingsNextFrame = ns.toolkit:Coalesce(ns.module, ApplyBindings, nil, "bindings next frame")

-- A gamepad menu opening or closing changes who may hold the pad's buttons; apply again after the gamepad
-- bars announce it (MainActionBarFrame.lua, UpdateInteractIcons). Never hook the binding stack (client-notes.md).
EventRegistry:RegisterCallback("Gamepad.PreferredGamepadInteractTargetChanged", function()
	ApplyBindingsNextFrame()
end, ns)

-- Casts whose bobber never became the soft target landed out of Interact Key range.
ns.casts = { total = 0, outOfRange = 0 }
local bobberSeen

local function StartHook()
	bobberSeen = ns.BobberTargeted()
	ns.hooking = true
	ApplyBindings()
	ns.RefreshButton()
end

local function StopHook()
	if ns.hooking then
		ns.casts.total = ns.casts.total + 1
		if not bobberSeen then
			ns.casts.outOfRange = ns.casts.outOfRange + 1
		end
	end
	local wasHooking = ns.hooking
	ns.hooking = false
	ApplyBindings()
	ns.RefreshButton()
	-- Mounting ends the cast, and the swap waited for the line to come in (Gear.lua EquipWeapons).
	if wasHooking and IsMounted() and not InCombatLockdown() then
		ns.EquipWeapons("mount")
	end
end

local function Refresh()
	if IsFishingChannel() then
		StartHook()
	else
		StopHook()
	end
end

-- Targets change constantly while moving, so the pad's button is reapplied only when its answer changes.
local function TargetsChanged()
	if not ns.hooking and ns.ownKeys == "" and ns.PoleEquipped() and InteractBusy() ~= interactBusy then
		ApplyBindings()
	end
end

local handlers = {
	PLAYER_LOGIN = function()
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		ns.InitSettings()
		-- Troubleshooting.lua defines it inside its debug markers, kept in every beta and release.
		if ns.StartWorkingLog then ns.StartWorkingLog() end
		ns.WatchFights()
		Refresh()
	end,
	-- After combat, the secure frame has dropped the overrides; put them back.
	PLAYER_REGEN_ENABLED = Refresh,
	UNIT_SPELLCAST_CHANNEL_START = function()
		Refresh()
		-- Neither input shows tutorial tips, so the first line out ever says what happens next.
		if IsFishingChannel() then
			ns.toolkit:SayOnce(ns.module, ns.db, "firstCastTold", ns.voice.firstCast)
		end
	end,
	UNIT_SPELLCAST_CHANNEL_STOP = Refresh,
	PLAYER_SOFT_INTERACT_CHANGED = function()
		if not ns.hooking then
			TargetsChanged()
			return
		end
		-- What the soft target is while the line is out, so a log can name the bobber's object ID.
		local kind, id = ns.toolkit.GUID(UnitGUID("softinteract"))
		ns.toolkit:Trace(ns.module, "soft target", "kind", kind, "id", id)
		bobberSeen = bobberSeen or ns.BobberTargeted()
		ApplyBindings()
	end,
	PLAYER_SOFT_ENEMY_CHANGED = TargetsChanged,
	PLAYER_TARGET_CHANGED = TargetsChanged,
	UPDATE_MOUSEOVER_UNIT = TargetsChanged,
	PET_ORDER_MOVE_TO_PENDING_CHANGED = TargetsChanged,
	CVAR_UPDATE = function(name)
		if InCombatLockdown() then
			return
		end
		if raised[name] then
			UpdateCVars()
		elseif name == "ActionButtonUseKeyDown" then
			button:SetAttribute("useOnKeyDown", GetCVarBool(name))
		end
	end,
	PLAYER_LOGOUT = function()
		ns.RemoveTempCVars()
	end,
	-- A key bound in Keybindings: reapply when Tackletron's own keys changed. Overrides may fire this
	-- event too, so it is acted on only when the own keys differ (and never while the line is out, when
	-- the overrides hide them).
	UPDATE_BINDINGS = function()
		local own = table.concat({ GetBindingKey(ns.BINDING) }, " ")
		if not ns.hooking and own ~= ns.ownKeys then
			ApplyBindings()
			ns.RefreshButton()
		end
	end,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			ApplyBindings()
			ns.RefreshButton()
		end
	end,	-- The interface style switches without a reload (Blizzard_SharedXML InputUtil.lua), and Blizzard has
	-- just set or removed its own temporary values for it: forget Tackletron's claim and apply again,
	-- after combat if in one.
	INPUT_DEVICE_INTERFACE_TRANSITION = function()
		for name in pairs(raised) do
			raised[name] = nil
		end
		ApplyBindings()
		ns.RefreshButton()
	end,
}
--@debug@
ns.TimeHandlers(handlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, handlers, { unit = { UNIT_SPELLCAST_CHANNEL_START = "player", UNIT_SPELLCAST_CHANNEL_STOP = "player" } })
--@debug@
ns.MarkLoaded("Core")
--@end-debug@
