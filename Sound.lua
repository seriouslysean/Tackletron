-- While a pole is equipped, music, ambience and dialog play lower, so the bobber's splash stands out.
-- The splash is a sound effect, which no setting can single out; lowering the rest is what Forever
-- Fishing, another addon and another addon do. Temporary CVars are never saved (C_CVar.SetTempCVar), so a
-- crash or disconnect can't leave volumes lowered.
local _, ns = ...

-- Share of each volume kept while fishing (owner: "Lower, not mute").
local QUIET_SHARE = 0.2
local QUIET_CVARS = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }

-- name = { original value, value Tackletron set }
local lowered = {}

local function Lower()
	for _, name in ipairs(QUIET_CVARS) do
		if not lowered[name] then
			local original = GetCVar(name)
			local value = tostring((tonumber(original) or 0) * QUIET_SHARE)
			C_CVar.SetTempCVar(name, value)
			lowered[name] = { original, GetCVar(name) }
		end
	end
end

-- A volume the player moved while fishing keeps their new value.
local function Restore()
	for name, values in pairs(lowered) do
		if GetCVar(name) == values[2] then
			C_CVar.SetTempCVar(name, values[1])
		end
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

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function(_, event, slot)
	if event == "PLAYER_LOGIN" or slot == INVSLOT_MAINHAND then
		ns.UpdateSound()
	end
end)
