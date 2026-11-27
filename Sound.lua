-- While a pole is on, music, ambience and dialog play lower so the splash stands out; no setting can
-- single out the splash. Temporary CVars are never saved, so a crash can't leave volumes lowered.
local _, ns = ...

-- Share of each volume kept while fishing: lower, not muted.
local QUIET_SHARE = 0.2
local QUIET_CVARS = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }

-- Names Tackletron holds a temporary volume for. Undone with RemoveTempCVar, which brings back the
-- saved value, including a slider the player moved meanwhile (Blizzard_Gamepad/Core.lua undoes its temp
-- CVars the same way).
local lowered = {}

-- A reload keeps temporary values. Tackletron's own from before it are dropped, so the share is
-- taken of the saved volume; another addon's are left alone, so it knows to drop only its own.
local function DropLeftover()
	if ns.db.soundLowered then
		for _, name in ipairs(QUIET_CVARS) do
			C_CVar.RemoveTempCVar(name)
		end
		ns.db.soundLowered = nil
	end
end

local function Lower()
	DropLeftover()
	for _, name in ipairs(QUIET_CVARS) do
		if not lowered[name] then
			C_CVar.SetTempCVar(name, tostring((tonumber(GetCVar(name)) or 0) * QUIET_SHARE))
			lowered[name] = true
			ns.db.soundLowered = true
		end
	end
	if not ns.db.soundTold and ns.module then
		ns.db.soundTold = true
		ns.Say(ns.voice.soundLowered)
	end
end

local function Restore()
	for name in pairs(lowered) do
		C_CVar.RemoveTempCVar(name)
		lowered[name] = nil
	end
	ns.db.soundLowered = nil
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

-- Not during combat lockdown: CVar changes from addon code then can taint Blizzard's action bars.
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
		DropLeftover()
		ns.UpdateSound()
	elseif slot == INVSLOT_MAINHAND and not InCombatLockdown() then
		ns.UpdateSound()
	end
end)
--@debug@
ns.TimeEvents(events)
ns.toolkit:WatchEvents(ns.logModule, events)
--@end-debug@
--@debug@
ns.MarkLoaded("Sound")
--@end-debug@
