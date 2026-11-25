local _, ns = ...

-- Every chat line Tackletron says. A line reads as something the device does, shaped like the game's
-- own emotes (CHAT_EMOTE_GET: the name, a space, the action) but in the toolkit's colors, not the
-- emote color (owner 2026-11-24: "Boltgrip's Tackletron deploys a bobber!"; "fitting in game was exactly
-- my goal ... I just didn't want it the [same] colors as the in game stuff"). Stopgap delivery: the
-- shared library is to own the prefix, the colors and the shape; then ns.Say goes.
ns.voice = {
	-- The lure setting, by ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER.
	lureMode = {
		"loads a lure for every cast!",
		"arms its escape sensors!",
		"stows its lures!",
	},
}

-- The toolkit's mark: the world map's gear, drawn inline at the text's height as the game's own chat
-- lines carry icons (BN_INLINE_TOAST_FRIEND_ONLINE). Owner 2026-11-24: "World map gear is nice".
local MARK = "|TInterface\\WorldMap\\GEAR_64GREY:0|t"
local PREFIX = "Boltgrip's"
-- The device's own color, and how much of it is mixed into the NPC speech color for its name.
local DEVICE_COLOR = { r = 60 / 255, g = 140 / 255, b = 1 }
local DEVICE_SHARE = 0.6

function ns.Say(text)
	local base = ChatTypeInfo.MONSTER_SAY
	local name = CreateColor(
		base.r + (DEVICE_COLOR.r - base.r) * DEVICE_SHARE,
		base.g + (DEVICE_COLOR.g - base.g) * DEVICE_SHARE,
		base.b + (DEVICE_COLOR.b - base.b) * DEVICE_SHARE):WrapTextInColorCode(ns.module.title)
	DEFAULT_CHAT_FRAME:AddMessage(("%s %s %s %s"):format(MARK, PREFIX, name, text), base.r, base.g, base.b)
end
