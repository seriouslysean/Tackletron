-- One key to fish. The key is bound to a secure button. Before each press, the button picks the next
-- step: equip a pole, apply a lure, or cast Fishing (Gear.lua). While the Fishing channel runs, the
-- same key is overridden to Blizzard's Interact Key action, which hooks the soft-targeted bobber.
-- Same approach as another addon, another addon and another addon; every step is a key press.
local _, ns = ...

ns.BUTTON_NAME = "TackletronButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
-- Fishing's spell ID on Forever (another addon's and another addon's tables); the name casts the highest
-- rank known.
local FISHING_SPELL_ID = 7620
local INTERACT_CVAR = "SoftTargetInteract"

_G["BINDING_NAME_" .. ns.BINDING] = "Tackletron: cast and hook"

-- Secure button the binding presses. "AnyDown", "AnyUp" lets SecureActionButton follow the player's
-- Cast on Key Down setting (ActionButtonUseKeyDown, SecureTemplates.lua). Every step is a macro:
-- another addon notes the spell attribute may not cast Fishing on this client, and Forever blocks
-- equipping from addon code (another addon Gear.lua), so equip and lure go through /equipslot and /use.
local button = CreateFrame("Button", ns.BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetAttribute("type", "macro")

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
		self:SetAttribute("macrotext", ns.NextStep())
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

-- Interact value to put back after the channel, when Tackletron raised it.
local savedInteract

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

-- The Interact Key only reaches the bobber when soft interact is on for keyboard and mouse. Turn it on
-- for the channel only, with a temporary CVar that is never saved (as Blizzard's gamepad targeting does,
-- TargetLogic.lua), so players need not change a setting.
local function RaiseInteract()
	local value = tonumber(GetCVar(INTERACT_CVAR)) or 0
	local kbm = Enum.SoftTargetEnableFlags.Kbm
	if bit.band(value, kbm) == 0 then
		savedInteract = value
		C_CVar.SetTempCVar(INTERACT_CVAR, tostring(bit.bor(value, kbm)))
	end
end

local function RestoreInteract()
	if savedInteract then
		C_CVar.SetTempCVar(INTERACT_CVAR, tostring(savedInteract))
		savedInteract = nil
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

local function StartHook()
	RaiseInteract()
	ns.hooking = true
	ApplyHook()
end

local function StopHook()
	RestoreInteract()
	ns.hooking = false
	if not InCombatLockdown() then
		ClearOverrideBindings(owner)
	end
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
			ApplyHook()
		end
		return
	end
	if event == "PLAYER_LOGIN" then
		fishingName = C_Spell.GetSpellName(FISHING_SPELL_ID)
		button:SetAttribute("macrotext", ns.CastMacro())
		ns.InitSettings()
	end
	-- After combat, the secure owner has dropped the override; put it back if the line is still out.
	Refresh()
end)
