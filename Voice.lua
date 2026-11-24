local _, ns = ...

-- Every chat line Tackletron says, in the toolkit's machine voice; read the toolkit's docs/standards.md,
-- "Voice", before adding one. Delivery follows Recipe Vacuum's ns.Log: the addon's name, a colon and
-- the text, in the color the game gives an NPC's speech.
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER.
	lureMode = {
		"Lure dispenser enabled! Output set to constant!",
		"Escape sensors enabled! Lures issued on demand!",
		"Lure rigging disabled! Hooks running bare!",
	},
}

function ns.Say(text)
	local color = ChatTypeInfo.MONSTER_SAY
	DEFAULT_CHAT_FRAME:AddMessage(("%s: %s"):format(ns.module.title, text), color.r, color.g, color.b)
end
