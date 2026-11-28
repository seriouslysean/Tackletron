-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- While a pole is on, music, ambience and dialog play lower so the splash stands out; no setting can
-- single out the splash. Temporary CVars are never saved, so a crash can't leave volumes lowered, and
-- logging out or reloading drops them first.
local _, ns = ...

-- Share of each volume kept while fishing: lower, not muted.
local QUIET_SHARE = 0.2
local QUIET_CVARS = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
-- Volumes are read back as text, so a value counts as ours within this much.
local SAME = 0.0001

-- The temporary volume Tackletron set for each name. Undone with RemoveTempCVar, which brings back the
-- saved value, including a slider the player moved meanwhile (Blizzard_Gamepad/Core.lua undoes its temp
-- CVars the same way).
local lowered = {}

-- Another addon removing its temporary value clears this one too, so a volume seen reverted is lowered
-- again while it is still wanted (toolkit docs/standards.md, "Game settings").
local function Lower()
	for _, name in ipairs(QUIET_CVARS) do
		local current = tonumber(GetCVar(name)) or 0
		if not (lowered[name] and math.abs(current - lowered[name]) < SAME) then
			lowered[name] = current * QUIET_SHARE
			C_CVar.SetTempCVar(name, tostring(lowered[name]))
		end
	end
	ns.toolkit:SayOnce(ns.module, ns.db, "soundTold", ns.voice.soundLowered)
end

local function Restore()
	for name in pairs(lowered) do
		C_CVar.RemoveTempCVar(name)
		lowered[name] = nil
	end
end
ns.RestoreSound = Restore

function ns.SoundLowered()
	return next(lowered) ~= nil
end

function ns.UpdateSound()
	if ns.charDB.quietWhileFishing and ns.PoleEquipped() then
		Lower()
	else
		Restore()
	end
end

-- Volumes change in combat lockdown too, so weapons back mid-fight bring the sound back at once
-- (docs/client-notes.md, "Sound in combat").
local handlers = {
	PLAYER_LOGIN = function() ns.UpdateSound() end,
	PLAYER_REGEN_ENABLED = function() ns.UpdateSound() end,
	PLAYER_LOGOUT = Restore,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			ns.UpdateSound()
		end
	end,
	CVAR_UPDATE = function(name)
		if lowered[name] then
			ns.UpdateSound()
		end
	end,
}
--@debug@
ns.TimeHandlers(handlers)
--@end-debug@
ns.toolkit:EventFrame(ns.module, handlers)
--@debug@
ns.MarkLoaded("Sound")
--@end-debug@
