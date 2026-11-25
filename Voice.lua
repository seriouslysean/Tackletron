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
	-- A fish got away and the next press will put a lure on.
	lureNeeded = "logs an escape! A lure goes on before your next cast!",
}
