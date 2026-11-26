-- While a pole is equipped, music, ambience and dialog play lower, so the bobber's splash stands out.
-- The splash is a sound effect, which no setting can single out; lowering the rest is what Forever
-- Fishing, another addon and another addon do. Temporary CVars are never saved (C_CVar.SetTempCVar), so a
-- crash or disconnect can't leave saved volumes lowered.
local _, ns = ...

-- Share of each volume kept while fishing (owner: "Lower, not mute").
local QUIET_SHARE = 0.2
local QUIET_CVARS = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }

-- Names Tackletron holds a temporary volume for. Undone with RemoveTempCVar, which brings back the
-- saved value, including a slider the player moved meanwhile (Blizzard_Gamepad/Core.lua undoes its temp
-- CVars the same way).
local lowered = {}

local function Lower()
	for _, name in ipairs(QUIET_CVARS) do
		if not lowered[name] then
			-- Drop any temporary value left from before a reload, so the share is taken of the saved volume.
			C_CVar.RemoveTempCVar(name)
			C_CVar.SetTempCVar(name, tostring((tonumber(GetCVar(name)) or 0) * QUIET_SHARE))
			lowered[name] = true
		end
	end
end

local function Restore()
	for name in pairs(lowered) do
		C_CVar.RemoveTempCVar(name)
		lowered[name] = nil
	end
end

function ns.SoundLowered()
	return next(lowered) ~= nil
end

function ns.UpdateSound()
	if ns.db.quietWhileFishing and ns.PoleEquipped() then
		Lower()
	else
		Restore()
	end
end

-- Not during combat lockdown: CVar changes from addon code then are a likely source of taint for
-- Blizzard's action bars (standards review 2026-11-25); they wait for the fight to end.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, slot)
	if event == "PLAYER_REGEN_ENABLED" then
		ns.UpdateSound()
	elseif event == "PLAYER_LOGOUT" then
		Restore()
	elseif event == "PLAYER_LOGIN" then
		-- A reload keeps temporary values; start from the saved volumes.
		for _, name in ipairs(QUIET_CVARS) do
			C_CVar.RemoveTempCVar(name)
		end
		ns.UpdateSound()
	elseif slot == INVSLOT_MAINHAND and not InCombatLockdown() then
		ns.UpdateSound()
	end
end)
