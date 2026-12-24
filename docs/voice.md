# Voice

Each voiced line opens "Boltgrip's Tackletron", then a noise, then the report.

## Lines

Every line lives in `Voice.lua`.

- "Escape detected! Anti-escape countermeasures activated, lure application imminent!": a fish got away, and the next press puts a lure on.
- "Sensors detect aquatic anomaly in Wetlands, Journeyman angling skill insufficient, some fish will escape!": the pole goes on in water where some fish escape.
- "Sensors detect crafty fish in Dustwallow Marsh, Journeyman angling skill insufficient to cast!": the pole goes on in water the player's skill is too low to cast in.
- "Countermeasure available, recommending [Nightcrawlers]!" ends a zone line when the best lure in the bags would help.
- "Sensors online, no readings for Riverglades!": nothing is known of the zone yet.
- "Hostile contact detected! Pole retraction engaged!": a fight starts, and the weapons go on.
- "Hostile contact detected! Press to retract pole!": a fight starts, and the next press puts the weapons on (Automatic Weapon Swap off, or the line out).
- "Hostile contact detected! Fishing pole still deployed!": a fight starts, and the swap is off.
- "Angling protocol active! Line extended, sensors monitoring bobber for splash coherence!": the first line out ever.
- "Splash amplification modulator enabled! Surrounding noise dampened until the pole is stowed!": the first time a volume is lowered, never while music, ambience and dialog are all at 0.
- "Splash amplification modulator paused! Surrounding noise no longer dampened!": the first time Blizzard's options open while a volume is lowered.
- A right-click on the lure square changes the lure setting: "Lure feeder armed!", "Escape sensors armed!" or "Lure feeder disabled!", each with its plain effect.

## When lines are said

- Name a subzone with a fishing level of its own, like Jaguero Isle, in place of its zone.
- Say the zone line once per zone each login, with the pole on, and never in easy water.
- Name the player's Fishing rank, never a number.
- Silence the zone, escape, fight and first line out lines when Show Chat Alerts is off. The two volume lines and the lure square's line always speak.
- Check again when a zone line waits on loading data. Drop it if alerts went off, the pole came off or the player left meanwhile. A dropped line is said on the way back.

## Rules

- Follow the toolkit's shape: noise, then report (kit rules, "Voice").
- Say what the next press does, never what Tackletron might do.
- Keep settings labels and tooltips in Blizzard's wording.
- Take words from the kit's word bank for Tackletron: anti-escape countermeasures, ripples, velocity quotient.
