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
	-- The first time the pad's Interact button fishes, said once: a pad shows no tutorial tips.
	padKey = { noise = L["clicks into place"], report = L["Interact circuit rerouted! Fishing takes over when nothing else is in reach!"] },
	-- The first time other sounds are lowered, said once.
	soundLowered = { noise = L["whirs softly"],
		report = L["Splash amplifier enabled! Dampening world audio!"] },
}
--@debug@
ns.MarkLoaded("Voice")
--@end-debug@
