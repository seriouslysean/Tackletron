-- Troubleshooting commands. Shipped in every build and listed in the chat help, not on the settings page
-- (as other addons list theirs). Nothing runs until a command does.
local _, ns = ...

local toolkit = LibStub("JigBoltgripToolkit-1.0")

-- The values that decide whether one key can cast and hook, in a copyable window.
local function Status()
	local keys = { GetBindingKey(ns.BINDING) }
	local lines = {
		"Tackletron " .. (C_AddOns.GetAddOnMetadata("Tackletron", "Version") or "?"),
		"Client: " .. table.concat({ GetBuildInfo() }, " ", 1, 4),
		"Fishing spell name: " .. tostring(ns.FishingName()),
		"Key: " .. (#keys > 0 and table.concat(keys, ", ") or "not bound"),
		"Hooking (override on): " .. tostring(ns.IsHooking()),
		"Channel: " .. tostring((UnitChannelInfo("player"))),
	}
	for _, cvar in ipairs({ "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc",
		"ActionButtonUseKeyDown" }) do
		table.insert(lines, ("%s: %s (default %s)"):format(cvar, tostring(GetCVar(cvar)),
			tostring(GetCVarDefault(cvar))))
	end
	toolkit:ShowText("Tackletron status: select all, then copy", table.concat(lines, "\n"))
end

ns.commands = ns.commands or {}
table.insert(ns.commands, { action = "status", description = "Show the key, fishing and interact settings Tackletron uses",
	troubleshooting = true, run = Status })
