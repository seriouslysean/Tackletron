local _, ns = ...
local L = ns.L

-- Every chat line as a noise and a report; the library prints "Boltgrip's Tackletron <noise>. <report>".
-- The noise has no end mark; each beat of the report ends in "!".
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER; a setting change ends with its
	-- plain effect.
	lureMode = {
		{ noise = L["hums"], report = L["Lure feeder armed! A lure for every cast!"] },
		{ noise = L["chirps"], report = L["Escape sensors armed! Lures on escape only!"] },
		{ noise = L["clunks"], report = L["Lure feeder offline! Lures disabled!"] },
	},
	-- A fish got away and the next press will put a lure on.
	lureNeeded = { noise = L["clicks rapidly"], report = L["Escape detected! Lure application imminent!"] },
	-- Combat started with the fishing pole in hand: with the swap on, the next press puts the weapons back.
	combatSwap = { noise = L["starts whirring and beeping"], report = L["Hostile contact detected! Pole retraction engaged!"] },
	combat = { noise = L["starts whirring and beeping"], report = L["Hostile contact detected! Fishing pole still deployed!"] },
	-- The first time other sounds are lowered: what changed and where to turn it off, said once.
	soundLowered = { noise = L["whirs softly"],
		report = L["Audio dampers engaged! Music, ambience and dialog lowered for the splash! Lower Other Sounds in the options turns them off!"] },
}

function ns.Say(line)
	ns.toolkit:Say(ns.module, line.noise, line.report)
end

-- A line in the working build's log while it is logging, nothing in a release (toolkit lib:Trace):
-- what Tackletron decided and why, for reading back after a test.
function ns.Trace(line)
	if ns.module then
		ns.toolkit:Trace(ns.module, line)
	end
end
