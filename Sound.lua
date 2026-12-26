-- While a pole is on, music, ambience and dialog play lower so the splash stands out; no setting can
-- single out the splash. Temporary CVars are never saved; Blizzard's options panel can save one as the
-- player's own (docs/design.md, "Sound"), so the player's volume is remembered and put back.
local _, ns = ...

-- Share of each volume kept while fishing: lower, not muted.
local QUIET_SHARE = 0.2
local QUIET_CVARS = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
-- Volumes are read back as text, so a value counts as Tackletron's within this much.
local SAME = 0.0001

-- The temporary volume Tackletron set for each name, and the player's own volume it lowered.
local lowered, own = {}, {}
-- A volume set raises CVAR_UPDATE at once, before the call returns.
local lowering = false

-- The three volumes as the game reads them, after each step.
local function LogSound(step)
	if ns.module.log.BETA then
		ns.module.log.beta("sound", "step", step, "music", GetCVar("Sound_MusicVolume"),
			"ambience", GetCVar("Sound_AmbienceVolume"), "dialog", (GetCVar("Sound_DialogVolume")))
	end
end

-- The temporary value is shared with every addon: lower a volume again when it is no longer Tackletron's.
-- Another addon's set raises CVAR_UPDATE; its removal raises no event and waits for the next equip
-- or fight's end (docs/design.md, "Temporary CVars").
-- One volume a frame, from the frame after the pole goes on: all three at once took about 5 ms of that
-- frame (Deck, build 71619). Each update visits all three once, in turn from where the last one was, so an addon that
-- keeps setting one of them cannot keep the others from being lowered.
local position, left = 0, 0
local LowerSoon, StopLowering
LowerSoon, StopLowering = ns.toolkit:Coalesce(ns.module, function()
	while left > 0 do
		position, left = position % #QUIET_CVARS + 1, left - 1
		local name = QUIET_CVARS[position]
		local current = tonumber(GetCVar(name)) or 0
		if not (lowered[name] and math.abs(current - lowered[name]) < SAME) then
			-- Only the player's own volume is remembered, so another addon's temporary value is dropped before the
			-- read; Tackletron's replaces it anyway.
			if not lowered[name] then
				C_CVar.RemoveTempCVar(name)
				own[name] = tonumber(GetCVar(name)) or 0
			end
			lowered[name] = current * QUIET_SHARE
			lowering = true
			C_CVar.SetTempCVar(name, tostring(lowered[name]))
			lowering = false
			LogSound("lowered " .. name)
			-- A volume already at 0 has nothing to lower, and the line says what the player hears.
			if lowered[name] < current then
				ns.toolkit:SayOnce(ns.module, ns.db, "soundTold", ns.voice.soundLowered)
			end
			if left > 0 then
				LowerSoon()
			end
			return
		end
	end
end, nil, "volume lowered")

local function Restore()
	StopLowering()
	position = 0
	local had = next(lowered) ~= nil
	for name in pairs(lowered) do
		lowered[name] = nil
		C_CVar.RemoveTempCVar(name)
		-- Blizzard's Audio slider saves a lowered value it was shown, snapped to its steps; the player's own
		-- volume goes back in its place.
		if math.abs((tonumber(GetCVar(name)) or 0) - own[name]) >= SAME then
			C_CVar.SetCVar(name, tostring(own[name]))
		end
		own[name] = nil
	end
	if had then
		LogSound("restored")
	end
end

function ns.SoundLowered()
	return next(lowered) ~= nil
end

-- A slider moved in Blizzard's options panel over a lowered volume does not take (docs/design.md, "Sound"), so
-- while it is open the player's own volumes stand, and its close lowers them again from what was set.
local settingsOpen = false

function ns.UpdateSound()
	if ns.options.quietWhileFishing and ns.PoleEquipped() and not settingsOpen then
		left = #QUIET_CVARS
		LowerSoon()
	else
		Restore()
	end
end

if SettingsPanel then
	SettingsPanel:HookScript("OnShow", function()
		settingsOpen = true
		LogSound("options open")
		local wasLowered = next(lowered) ~= nil
		Restore()
		if wasLowered then
			ns.toolkit:SayOnce(ns.module, ns.db, "soundPanelTold", ns.voice.soundRestoredForOptions)
		end
	end)
end
EventRegistry:RegisterCallback("SettingsPanel.OnHide", function()
	settingsOpen = false
	LogSound("options closed")
	ns.UpdateSound()
end, ns.module)

-- Volumes change in combat lockdown too, so weapons back mid-fight bring the sound back at once
-- (docs/design.md, "Sound").
local handlers = {
	PLAYER_LOGIN = ns.UpdateSound,
	PLAYER_REGEN_ENABLED = ns.UpdateSound,
	PLAYER_LOGOUT = Restore,
	PLAYER_EQUIPMENT_CHANGED = function(slot)
		if slot == INVSLOT_MAINHAND then
			ns.UpdateSound()
		end
	end,
	CVAR_UPDATE = function(name)
		if lowered[name] and not lowering then
			LogSound("changed " .. name)
			ns.UpdateSound()
		end
	end,
}
ns.toolkit:EventFrame(ns.module, handlers)
