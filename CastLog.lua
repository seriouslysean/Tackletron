-- What a beta's log says of each cast: a fishing key pressed with the line out and what it was bound to, and how the
-- line came in. The client announces no bite (docs/design.md, "Casting and hooking").
local _, ns = ...

-- The game's own message for each, by its string ID.
local RESULTS = { ERR_FISH_ESCAPED = "escape", ERR_FISH_NOT_HOOKED = "not_hooked" }
-- The loot and the messages can come after the cast ends, and either follows the press that brought the line in.
local RESULT_SECONDS, PRESS_SECONDS = 1, 2
local MODIFIERS = { SHIFT = IsShiftKeyDown, CTRL = IsControlKeyDown, ALT = IsAltKeyDown }

local cast
local watch = CreateFrame("Frame")
watch:Hide()

-- A bound key's name leads with its modifiers, as in CTRL-F.
local function IsDown(key)
	local modifiers, base = key:match("^(.*)%-(.+)$")
	for name, down in pairs(MODIFIERS) do
		if modifiers and modifiers:find(name, 1, true) and not down() then
			return false
		end
	end
	return IsKeyDown(base or key) or false
end

local function LineIn(result)
	if not cast then
		return
	end
	local by
	if result ~= "none" then
		by = cast.pressed and GetTime() - cast.pressed <= PRESS_SECONDS and "key" or "click"
	end
	ns.module.log.beta("line in", "result", result, "by", by, "out_s", (cast.ended or GetTime()) - cast.began)
	cast = nil
	watch:Hide()
end

-- The Interact binding tells no addon of a press, and a hook on its function could block it, so the keys are looked at.
watch:SetScript("OnUpdate", function()
	local typing = GetCurrentKeyBoardFocus() ~= nil
	for key, wasDown in pairs(cast.keys) do
		local down = IsDown(key)
		cast.keys[key] = down
		if down and not wasDown and not typing and not cast.ended then
			local target, hooks = ns.LineKey(key)
			if hooks then
				cast.pressed = GetTime()
			end
			ns.module.log.beta("line key", "key", key, "bound", target, "bobber", (ns.BobberTargeted()))
		end
	end
	if cast.ended and GetTime() - cast.ended > RESULT_SECONDS then
		LineIn("none")
	elseif not cast.ended and not ns.IsHooking() then
		cast.ended = GetTime()
	end
end)

local function Message(messageType)
	local result = RESULTS[GetGameMessageInfo(messageType) or ""]
	if result then
		LineIn(result)
	end
end

local function Loot()
	if IsFishingLoot() then
		LineIn("catch")
	end
end

-- Core.lua starts the log with these.
ns.castEvents = {
	UNIT_SPELLCAST_CHANNEL_START = function(unit)
		local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
		if unit ~= "player" or not ns.IsFishingSpell(spellID) then
			return
		end
		LineIn("none") -- the last cast, when this one came within its wait
		cast = { began = GetTime(), keys = {} }
		-- The press that cast can still be held.
		for _, key in ipairs(ns.LineKeys()) do
			cast.keys[key] = IsDown(key)
		end
		watch:Show()
	end,
	UI_INFO_MESSAGE = Message,
	UI_ERROR_MESSAGE = Message,
	LOOT_READY = Loot,
	LOOT_OPENED = Loot,
}
