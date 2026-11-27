-- One key to fish, bound to a secure button that picks the next step before each press: equip a
-- pole, apply a lure, or cast. While the line is out, the key is the Interact Key, which hooks the
-- soft-targeted bobber. Every step is a key press.
local addonName, ns = ...
-- The libraries, looked up once: LibStub names each by its major version.
ns.toolkit = LibStub("JigBoltgripToolkit-1.0")
-- What the working log is filed under; the kit keys logs by the addon's name.
ns.logModule = { addon = addonName }
--@debug@
-- Working builds time Tackletron's work for the log's PERF lines, from the first file loading.
ns.loadStarted = debugprofilestop()
local function Finish(name, started, ...)
	ns.toolkit:Time(ns.logModule, name, started)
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
	ns.toolkit:Time(ns.logModule, "load " .. file, lastMark)
	lastMark = debugprofilestop()
end
-- Times a frame's event handler, one PERF line per event. Set before the kit's event count, which
-- hooks the handler and would be lost if the handler were set after it.
function ns.TimeEvents(frame)
	local handler = frame:GetScript("OnEvent")
	frame:SetScript("OnEvent", function(self, event, ...)
		local started = debugprofilestop()
		handler(self, event, ...)
		ns.toolkit:Time(ns.logModule, "event " .. event, started)
	end)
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

-- Every step is a macro: the spell attribute may not cast Fishing here, and equipping takes /equipslot.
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
-- In combat the last macro stands.
button:SetScript("PreClick", function(self, mouseButton)
	if InCombatLockdown() then
		return
	end
	-- Right-click opens the options, where Blizzard's key binding row changes the key. Key bindings
	-- always arrive as LeftButton (CLICK TackletronButton:LeftButton), so a key press never lands here.
	if mouseButton == "RightButton" then
		self:SetAttribute("macrotext", "")
		ns.db.keyTipDone = true
		ns.OpenOptions()
		ns.RefreshButton()
		return
	end
	ns.AcknowledgeKeyTip()
	local macro, step, item = ns.NextStep()
	ns.Trace(("press: %s %s"):format(tostring(step), tostring(item)))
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
-- The swap press done, the default key goes back to its job for the rest of the fight.
SecureHandlerWrapScript(button, "OnClick", owner, [[
	if self:GetAttribute("combatswap") then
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
	if spellID == nil or (issecretvalue and issecretvalue(spellID)) then
		return false
	end
	return C_Spell.GetSpellName(spellID) == fishingName
end

-- The bobber is a game object. Its GUID can be secret in restricted areas; then we can't tell, so
-- the key stays inert.
function ns.BobberTargeted()
	local guid = UnitGUID("softinteract")
	return guid ~= nil and not (issecretvalue and issecretvalue(guid)) and guid:find("^GameObject") ~= nil
end

-- In controller mode Blizzard's gamepad code owns the soft-target CVars and rewrites them as targets
-- change, so Tackletron leaves them to it.
local function GamepadStyle()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end
ns.GamepadStyle = GamepadStyle

-- Temporary CVars are never saved, so no setting of the player's is changed: soft interact while a
-- pole is on, so the Interact Key reaches the bobber, and the game object icon while the line is out.
local function WantedCVars()
	local wanted = {}
	if GamepadStyle() then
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
local function GamepadMenuOpen()
	local stack = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
	return stack ~= nil and not stack:IsOnlyCoreBindingSetActive()
end

-- A held bar trigger makes the same button that bar's slot 5, chosen in the gamepad bars' own code.
local function BarTriggerHeld()
	return GamepadMode ~= nil and (GamepadMode.IsLeftModifierDown() or GamepadMode.IsRightModifierDown())
end

-- Interact first loots, uses or attacks what is near, in the pad's order of interactActions
-- (Blizzard_GamepadActionBars MainActionBarFrame.lua); fishing comes after all of them. The pad also
-- attacks reticle enemies and confirms pet orders.
local function InteractBusy()
	local pad = GamepadStyle()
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

-- The keys that press Interact, without their chords: the pad's Interact button in controller mode.
-- Forever binds no key to Interact, so a keyboard without one fishes with F.
local DEFAULT_KEY = "F"
local function InteractKeys()
	local keys = {}
	local found = GamepadStyle() and { GetBindingKey("GAMEPADACTIONBUTTON5", false, GAMEPAD_BINDINGS) }
		or { GetBindingKey("INTERACTTARGET") }
	for _, key in ipairs(found) do
		if not key:find("-", 1, true) then
			table.insert(keys, key)
		end
	end
	if #keys == 0 and not GamepadStyle() then
		return { DEFAULT_KEY }, false
	end
	return keys, true
end

local interactBusy, lastKeys

-- The key that fishes when the player has set none, as the game shows it.
function ns.DefaultKeyText()
	local key = InteractKeys()[1]
	return key and GetBindingText(key, 1) or NOT_BOUND
end

-- Tackletron's own binding is always active; with none, Interact while a pole is on and it is free.
-- The fight's swap press is armed on these keys whatever Interact holds at the time, and on a pad on
-- the player's own keys too. Read with the overrides cleared, which hide keys from GetBindingKey.
local function FishingKeys()
	local own = { GetBindingKey(ns.BINDING) }
	if #own > 0 then
		return own, {}, GamepadStyle() and own or {}
	end
	if not ns.PoleEquipped() or (GamepadStyle() and C_AddOns.IsAddOnLoaded("ConsolePort")) then
		return own, {}, {}
	end
	local keys, isInteract = InteractKeys()
	interactBusy = InteractBusy()
	local taken = (isInteract and interactBusy) or (GamepadStyle() and (GamepadMenuOpen() or BarTriggerHeld()))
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
	-- Which keys fish and why, written when that changes.
	local state = ("keys: own %s, fishing %s, fight %s, interact busy %s, trigger %s, menu %s"):format(
		table.concat(own, " "), table.concat(borrowed, " "), table.concat(combat, " "), tostring(interactBusy),
		tostring(BarTriggerHeld()), tostring(GamepadMenuOpen()))
	if state ~= lastKeys then
		lastKeys = state
		ns.Trace(state)
	end
	-- Kept ready even without a pole on, since one can be put on mid-fight.
	local swap = ns.db.swapInCombat and ns.WeaponsMacro() or nil
	owner:SetAttribute("combatmacro", swap)
	owner:SetAttribute("combatkeys", swap and table.concat(combat, " ") or nil)
	button:SetAttribute("combatswap", nil)
	ns.ownKeys = table.concat(own, " ")
	-- The key shown on the button and checked for the first-time tip, kept while overrides hide it.
	ns.fishingKey = own[1] or borrowed[1] or InteractKeys()[1]
	if ns.hooking then
		local onBobber = ns.BobberTargeted()
		-- On a pad the borrowed button is Blizzard's Interact, which hooks a soft-targeted bobber itself.
		for _, keys in ipairs({ own, GamepadStyle() and {} or borrowed }) do
			for _, key in ipairs(keys) do
				if onBobber then
					SetOverrideBinding(owner, true, key, "INTERACTTARGET")
				else
					SetOverrideBindingClick(owner, true, key, guard:GetName())
				end
			end
		end
	else
		-- In controller mode the gamepad bars' bindings outrank the player's own, so those are raised too.
		for _, keys in ipairs({ borrowed, GamepadStyle() and own or {} }) do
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

-- A gamepad menu opening or closing changes who may hold the pad's buttons; apply again after it.
EventUtil.ContinueOnAddOnLoaded("Blizzard_GamepadSharedUtility", function()
	local stack = GamepadSharedUtility.InputBindingManager
	for _, method in ipairs({ "AddBindingSet", "RemoveSet", "ClearBindings" }) do
		if stack[method] then
			hooksecurefunc(stack, method, function()
				RunNextFrame(ApplyBindings)
			end)
		end
	end
end)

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
	ns.hooking = false
	ApplyBindings()
	ns.RefreshButton()
end

local function Refresh()
	if IsFishingChannel() then
		StartHook()
	else
		StopHook()
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
for _, event in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_TARGET_CHANGED",
	"UPDATE_MOUSEOVER_UNIT", "PET_ORDER_MOVE_TO_PENDING_CHANGED" }) do
	events:RegisterEvent(event)
end
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:RegisterEvent("CVAR_UPDATE")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "PLAYER_SOFT_INTERACT_CHANGED" and ns.hooking then
		bobberSeen = bobberSeen or ns.BobberTargeted()
		ApplyBindings()
		return
	end
	-- Targets change constantly while moving, so the pad's button is reapplied only when its
	-- answer changes.
	if event:find("^PLAYER_SOFT_") or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT"
		or event == "PET_ORDER_MOVE_TO_PENDING_CHANGED" then
		if not ns.hooking and ns.ownKeys == "" and ns.PoleEquipped() and InteractBusy() ~= interactBusy then
			ApplyBindings()
		end
		return
	end
	if event == "CVAR_UPDATE" then
		if raised[arg1] and not InCombatLockdown() then
			UpdateCVars()
		end
		return
	end
	if event == "PLAYER_LOGOUT" then
		ns.RemoveTempCVars()
		return
	end
	-- A key bound in Keybindings: reapply when Tackletron's own keys changed. Overrides may fire this
	-- event too, so it is acted on only when the own keys differ (and never while the line is out, when
	-- the overrides hide them).
	if event == "UPDATE_BINDINGS" then
		local own = table.concat({ GetBindingKey(ns.BINDING) }, " ")
		if not ns.hooking and own ~= ns.ownKeys then
			ApplyBindings()
			ns.RefreshButton()
		end
		return
	end
	if event == "PLAYER_EQUIPMENT_CHANGED" then
		if arg1 == INVSLOT_MAINHAND then
			ApplyBindings()
			ns.RefreshButton()
		end
		return
	end
	-- Blizzard has just set or removed its own temporary values for the new style; forget Tackletron's
	-- claim on them and apply again, after combat if in one.
	if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
		for name in pairs(raised) do
			raised[name] = nil
		end
		ApplyBindings()
		ns.RefreshButton()
		return
	end
	if event == "PLAYER_LOGIN" then
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		ns.InitSettings()
		-- Working builds only: Troubleshooting.lua defines it inside its debug markers.
		if ns.StartWorkingLog then ns.StartWorkingLog() end
		ns.WatchFights()
	end
	-- After combat, the secure frame has dropped the overrides; put them back.
	Refresh()
end)
--@debug@
ns.TimeEvents(events)
ns.toolkit:WatchEvents(ns.logModule, events)
--@end-debug@
--@debug@
ns.MarkLoaded("Core")
--@end-debug@
