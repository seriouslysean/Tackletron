-- What a beta's log says of each cast: a fishing key pressed with the line out and what it was bound to, and how the
-- line came in. The client announces no bite (docs/design.md, "Casting and hooking").
local _, ns = ...
if not ns.module.log.BETA then
	return
end

-- The game's own message for each, by its string ID.
local RESULTS = { ERR_FISH_ESCAPED = "escape", ERR_FISH_NOT_HOOKED = "not_hooked" }
-- The loot and the messages can come after the line is in, and follow the press that brought it in.
local RESULT_SECONDS, PRESS_SECONDS = 1, 2

-- The cast with its line out, and the one before while its result can still come.
local out, ended
local lootAt
-- The keys to look at, without their modifiers, for the list they were read from.
local bases, basesOf = {}, nil

local function Report(cast, result)
	local by
	if result ~= "none" then
		by = cast.pressed and (cast.ended or GetTime()) - cast.pressed <= PRESS_SECONDS and "key" or "click"
	end
	ns.module.log.beta("line in", "result", result, "by", by, "out_s", (cast.ended or GetTime()) - cast.began)
end

local ReportNone, StopWaiting = ns.toolkit:Coalesce(ns.module, function()
	if ended then
		Report(ended, "none")
		ended = nil
	end
end, RESULT_SECONDS, "cast result")

local Look

local function Result(result)
	Look() -- the press can be in this same frame
	local cast = ended or out
	if not cast or cast.reported then
		return
	end
	cast.reported = true
	Report(cast, result)
	if ended then
		ended = nil
		StopWaiting()
	end
end

-- The binding a press ran: the key with the modifiers held, else the key alone, as the game falls back.
local function Pressed(base)
	local keys, chord = ns.LineKeys(), CreateKeyChordStringUsingMetaKeyState(base)
	local key = keys[chord] and chord or keys[base] and GetBindingAction(chord, true) == "" and base
	if not key then
		return
	end
	local target, hooks, bobber = ns.LineKey(key)
	if not target then
		return
	end
	if hooks then
		out.pressed = GetTime()
	end
	ns.module.log.beta("line key", "key", key, "bound", target, "bobber", bobber)
	ns.module.log.working("line press", "has_target", UnitExists("target"), "bobber", bobber)
end

-- The Interact binding tells no addon of a press, and a hook on its function could block it, so the keys are looked at:
-- each frame with the line out, and before each change to what they are bound to.
function Look()
	if not out then
		return
	end
	if basesOf ~= ns.LineKeys() then
		bases, basesOf = {}, ns.LineKeys()
		for key in pairs(basesOf) do
			bases[key:match("^.*%-(.+)$") or key] = true
		end
	end
	for base in pairs(bases) do
		local wasDown = out.down[base]
		out.down[base] = IsKeyDown(base) or false
		-- One down as the line goes out is the press that cast.
		if out.down[base] and not wasDown and not out.new and not GetCurrentKeyBoardFocus() then
			Pressed(base)
		end
	end
end

local watch = CreateFrame("Frame")
watch:Hide()
watch:SetScript("OnUpdate", function()
	Look()
end)

local function Message(messageType)
	local result = RESULTS[GetGameMessageInfo(messageType) or ""]
	if result then
		Result(result)
	end
end

-- One window can raise both events.
local function Loot()
	if IsFishingLoot() and not (lootAt and GetTime() - lootAt < RESULT_SECONDS) then
		lootAt = GetTime()
		Result("catch")
	end
end

-- Core.lua calls these as the line goes out, as its keys are about to change and as it comes in.
ns.castLog = { Look = Look }

function ns.castLog.Out()
	local _, _, _, start = UnitChannelInfo("player")
	-- The same cast, read again after a loading screen.
	if out and out.start == start then
		return
	end
	ns.castLog.In() -- a cast whose stop never came
	out = { start = start, began = GetTime(), down = {}, new = true }
	Look()
	out.new = nil
	watch:Show()
end

function ns.castLog.In()
	watch:Hide()
	if not out then
		return
	end
	if ended then
		Report(ended, "none")
		StopWaiting()
	end
	out.ended = GetTime()
	ended = not out.reported and out or nil
	out = nil
	if ended then
		ReportNone()
	end
end

-- Core.lua starts the log with these.
ns.castEvents = { UI_INFO_MESSAGE = Message, UI_ERROR_MESSAGE = Message, LOOT_READY = Loot, LOOT_OPENED = Loot }
