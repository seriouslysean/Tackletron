local _, ns = ...

-- Every chat line Tackletron says, as a noise and a report: the library prints "Boltgrip's Tackletron
-- <noise>. <report>" (lib:Say). Read the toolkit's docs/standards.md, "Voice", before adding one. The
-- noise has no end mark; each beat of the report ends in "!". Owner 2026-11-25: "Boltgrip's Tackletron
-- starts whirring and beeping. Hostile contact detected! Pole retraction functionality engaged."
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER; a setting change ends with its
	-- plain effect.
	lureMode = {
		{ "hums", "Lure feeder armed! A lure for every cast!" },
		{ "chirps", "Escape sensors armed! Lures on escape only!" },
		{ "clunks", "Lure feeder offline! Lures disabled!" },
	},
	-- A fish got away and the next press will put a lure on.
	lureNeeded = { "clicks rapidly", "Escape detected! Lure application imminent!" },
	-- Combat started with the fishing pole in hand: with the swap on, the next press puts the weapons back.
	combatSwap = { "starts whirring and beeping", "Hostile contact detected! Pole retraction engaged!" },
	combat = { "starts whirring and beeping", "Hostile contact detected! Fishing pole still deployed!" },
}

function ns.Say(line)
	LibStub("JigBoltgripToolkit-1.0"):Say(ns.module, line[1], line[2])
end
