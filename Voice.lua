local _, ns = ...

-- Every chat line Tackletron says: the rest of a sentence that starts "Boltgrip's Tackletron". Read the
-- toolkit's docs/standards.md, "Voice", before adding one. The library prints them (lib:Say).
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER.
	lureMode = {
		"loads a lure for every cast!",
		"arms its escape sensors!",
		"stows its lures!",
	},
}
