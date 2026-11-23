-- One key to fish. The key is bound to a secure button that casts Fishing. While the Fishing channel
-- runs, the same key is overridden to Blizzard's Interact Key action, which hooks the soft-targeted
-- bobber. Same approach as another addon and another addon; every cast and hook is a key press.
local _, ns = ...

ns.BUTTON_NAME = "TackletronButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
-- Fishing's spell ID on Forever (another addon's table); the name casts the highest rank known.
local FISHING_SPELL_ID = 7620
local INTERACT_CVAR = "SoftTargetInteract"

_G["BINDING_NAME_" .. ns.BINDING] = "Tackletron: cast and hook"

-- Secure button the binding presses. "AnyDown", "AnyUp" lets SecureActionButton follow the player's
-- Cast on Key Down setting (ActionButtonUseKeyDown, SecureTemplates.lua). A /cast macro rather than a
-- spell attribute: another addon notes the spell attribute may not cast Fishing on this client.
local button = CreateFrame("Button", ns.BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetAttribute("type", "macro")

-- Owns the hook override. Combat clears it in the restricted environment, where insecure code cannot
-- (another addon's double-click owner does the same).
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("_onstate-combat", [[if newstate == "combat" then self:ClearBindings() end]])
RegisterStateDriver(owner, "combat", "[combat]combat;peace")

local fishingName
-- Interact value to put back after the channel, when Tackletron raised it.
local savedInteract

function ns.FishingName()
	return fishingName
end

function ns.IsHooking()
	return ns.hooking or false
end

local function IsFishingChannel()
	local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
	return spellID ~= nil and C_Spell.GetSpellName(spellID) == fishingName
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

local function StartHook()
	if InCombatLockdown() then
		return
	end
	RaiseInteract()
	for _, key in ipairs({ GetBindingKey(ns.BINDING) }) do
		SetOverrideBinding(owner, true, key, "INTERACTTARGET")
	end
	ns.hooking = true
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
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		fishingName = C_Spell.GetSpellName(FISHING_SPELL_ID)
		if fishingName then
			button:SetAttribute("macrotext", (SLASH_CAST1 or "/cast") .. " " .. fishingName)
		end
		ns.InitSettings()
	end
	-- After combat, the secure owner has dropped the override; put it back if the line is still out.
	Refresh()
end)
