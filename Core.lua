-- One key to fish. The key is bound to a secure button. Before each press, the button picks the next
-- step: equip a pole, apply a lure, or cast Fishing (Gear.lua). While the Fishing channel runs, the
-- same key is overridden to Blizzard's Interact Key action, which hooks the soft-targeted bobber.
-- Same approach as another addon, another addon and another addon; every step is a key press.
local _, ns = ...

ns.BUTTON_NAME = "TackletronButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
-- Fishing's spell ID on Forever (another addon's and another addon's tables); the name casts the highest
-- rank known.
ns.FISHING_SPELL_ID = 7620

_G["BINDING_NAME_" .. ns.BINDING] = "Tackletron: cast and hook"

-- Secure button the binding presses. "AnyDown", "AnyUp" lets SecureActionButton follow the player's
-- Cast on Key Down setting (ActionButtonUseKeyDown, SecureTemplates.lua). Every step is a macro:
-- another addon notes the spell attribute may not cast Fishing on this client, and Forever blocks
-- equipping from addon code (another addon Gear.lua), so equip and lure go through /equipslot and /use.
-- It is also the visible button above the cast bar (UI.lua), so it carries Blizzard's action button
-- look; a CheckButton because ActionButtonTemplate is one.
ns.holder = CreateFrame("Frame", nil, UIParent)
local button = CreateFrame("CheckButton", ns.BUTTON_NAME, ns.holder, "SecureActionButtonTemplate, ActionButtonTemplate")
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

-- Insecure code may change a secure button's attributes out of combat, so PreClick picks the step
-- (another addon Cast.lua). In combat the last macro stands.
button:SetScript("PreClick", function(self)
	if not InCombatLockdown() then
		self:SetAttribute("macrotext", ns.NextStep() or "")
	end
end)

-- An inert button for the key while the line is out but the bobber isn't soft-targeted yet. The
-- Interact Key acts on the current target when nothing is soft-targeted, so an early press could
-- talk to an NPC or attack a mob (another addon Cast.lua warns of it; another addon guards the same way).
local guard = CreateFrame("Button", "TackletronGuardButton", UIParent)

-- Owns the hook override. Combat clears it in the restricted environment, where insecure code cannot
-- (another addon's double-click owner does the same).
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("_onstate-combat", [[if newstate == "combat" then self:ClearBindings() end]])
RegisterStateDriver(owner, "combat", "[combat]combat;peace")

function ns.IsHooking()
	return ns.hooking or false
end

local function IsFishingChannel()
	local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
	return spellID ~= nil and C_Spell.GetSpellName(spellID) == fishingName
end

-- The bobber is a game object. Its GUID can be secret in restricted areas; then we can't tell, so
-- the key stays inert.
function ns.BobberTargeted()
	local guid = UnitGUID("softinteract")
	return guid ~= nil and not (issecretvalue and issecretvalue(guid)) and guid:find("^GameObject") ~= nil
end

-- Temporary CVars for the channel, never saved (as Blizzard's gamepad targeting does, TargetLogic.lua),
-- so players need not change a setting. The Interact Key only reaches the bobber when soft interact is
-- on for keyboard and mouse; Blizzard's Interact Key Icons (Accessibility) mark game objects such as
-- the bobber only with SoftTargetIconGameObject on.
local CHANNEL_CVARS = {
	SoftTargetInteract = function(value)
		return bit.bor(value, Enum.SoftTargetEnableFlags.Kbm)
	end,
	SoftTargetIconGameObject = function()
		return 1
	end,
}
-- name = value to put back after the channel, for CVars Tackletron changed.
local savedCVars = {}

local function RaiseCVars()
	for name, Wanted in pairs(CHANNEL_CVARS) do
		local value = tonumber(GetCVar(name)) or 0
		local wanted = Wanted(value)
		if wanted ~= value and not savedCVars[name] then
			savedCVars[name] = value
			C_CVar.SetTempCVar(name, tostring(wanted))
		end
	end
end

local function RestoreCVars()
	for name, value in pairs(savedCVars) do
		C_CVar.SetTempCVar(name, tostring(value))
		savedCVars[name] = nil
	end
end

-- Points the key at the Interact Key action when the bobber is targeted, otherwise at the guard.
local function ApplyHook()
	if InCombatLockdown() then
		return
	end
	local onBobber = ns.BobberTargeted()
	for _, key in ipairs({ GetBindingKey(ns.BINDING) }) do
		if onBobber then
			SetOverrideBinding(owner, true, key, "INTERACTTARGET")
		else
			SetOverrideBindingClick(owner, true, key, guard:GetName())
		end
	end
end

-- Measurement for the range question (owner: "Measure first"): casts this session, and casts whose
-- bobber never became the soft target, i.e. landed out of Interact Key range.
ns.casts = { total = 0, outOfRange = 0 }
local bobberSeen

local function StartHook()
	bobberSeen = ns.BobberTargeted()
	RaiseCVars()
	ns.hooking = true
	ApplyHook()
	ns.RefreshButton()
end

local function StopHook()
	if ns.hooking then
		ns.casts.total = ns.casts.total + 1
		if not bobberSeen then
			ns.casts.outOfRange = ns.casts.outOfRange + 1
		end
	end
	RestoreCVars()
	ns.hooking = false
	if not InCombatLockdown() then
		ClearOverrideBindings(owner)
	end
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
events:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_SOFT_INTERACT_CHANGED" then
		if ns.hooking then
			bobberSeen = bobberSeen or ns.BobberTargeted()
			ApplyHook()
		end
		return
	end
	if event == "PLAYER_LOGIN" then
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		button:SetAttribute("macrotext", ns.CastMacro())
		ns.InitSettings()
	end
	-- After combat, the secure owner has dropped the override; put it back if the line is still out.
	Refresh()
end)
