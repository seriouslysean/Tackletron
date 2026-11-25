local _, ns = ...

-- Every chat line Tackletron says: the rest of a sentence that starts "Boltgrip's Tackletron". Read the
-- toolkit's docs/standards.md, "Voice", before adding one. The library prints them (lib:Say).
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER.
	-- Flavor, then the plain effect (owner 2026-11-25: "written like the flavor, but add the plain
	-- effect clearly").
	lureMode = {
		"arms its lure feeder! Every cast gets a lure!",
		"arms its escape sensors! A lure goes on when a fish gets away!",
		"stows its lures! Lures are off!",
	},
	-- A fish got away and the next press will put a lure on. Modeled on the game's robots ("Threat
	-- analyzed! Activating combat plan beta!", Homing Robot OOX-17/TN), owner 2026-11-25: "detected an
	-- escape ... lure application imminent".
	lureNeeded = "detects an escape! Lure application imminent!",
	-- Combat started with the fishing pole in hand.
	combat = "detects hostile contact! Fishing pole still equipped!",
}
