local _, ns = ...
local L = ns.L

-- Every chat line as a noise and a report; the library prints "Boltgrip's Tackletron <noise>. <report>".
-- The noise has no end mark; each beat of the report ends in "!".
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER; a setting change ends with its
	-- plain effect.
	lureMode = {
		{ noise = L["whirs and clicks"], report = L["Lure feeder armed! A lure for every cast!"] },
		{ noise = L["whirs and clicks"], report = L["Escape sensors armed! Lures only when needed!"] },
		{ noise = L["whirs and clicks"], report = L["Lure feeder disabled! No lures on any cast!"] },
	},
	-- A fish got away and the next press will put a lure on.
	lureNeeded = { noise = L["clicks rapidly"], report = L["Escape detected! Anti-escape countermeasures activated, lure application imminent!"] },
	-- Combat started with the fishing pole in hand. combatSwap: the weapons went on. combatPress: the next
	-- press puts them on.
	combatSwap = { noise = L["starts whirring and beeping"], report = L["Hostile contact detected! Pole retraction engaged!"] },
	combatPress = { noise = L["starts whirring and beeping"], report = L["Hostile contact detected! Press to retract pole!"] },
	combat = { noise = L["starts whirring and beeping"], report = L["Hostile contact detected! Fishing pole still deployed!"] },
	-- The first line out ever, on either input: neither shows tutorial tips.
	firstCast = { noise = L["whirs and clicks"], report = L["Angling protocol active! Line extended, sensors monitoring bobber for splash coherence!"] },
	-- The pole on in a new zone: its fish against the player's skill, and the best lure in the bags when it
	-- would help. The zone's name, the player's own Fishing rank name, then the lure's.
	zone = {
		possible = { noise = L["pings twice"], report = L["Sensors detect aquatic anomaly in %s, %s angling skill insufficient, some fish will escape!"] },
		possibleLure = { noise = L["pings twice"],
			report = L["Sensors detect aquatic anomaly in %s, %s angling skill insufficient, some fish will escape! Countermeasure available, recommending %s!"] },
		impossible = { noise = L["pings twice"], report = L["Sensors detect crafty fish in %s, %s angling skill insufficient to cast!"] },
		impossibleLure = { noise = L["pings twice"],
			report = L["Sensors detect crafty fish in %s, %s angling skill insufficient to cast! Countermeasure available, recommending %s!"] },
		unknown = { noise = L["pings twice"], report = L["Sensors online, no readings for %s!"] },
	},
	-- Said once, the first time.
	soundLowered = { noise = L["whirs and clicks"],
		report = L["Splash amplification modulator enabled! Surrounding noise dampened until the pole is stowed!"] },
	-- Said once, the first time the options open with the sound lowered.
	soundRestoredForOptions = { noise = L["whirs and clicks"],
		report = L["Splash amplification modulator paused! Surrounding noise no longer dampened!"] },
}
