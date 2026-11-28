-- GPL-3.0 with additional terms under section 7: README.md, "License".

local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}

-- Saved options, ready before PLAYER_LOGIN.
-- When the key puts a lure on the pole. Right-clicking the lure's square steps through these too.
ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER = 1, 2, 3
ns.LURE_MODES = { L["Always"], L["Auto"], L["Never"] }
ns.LURE_MODE_TEXT = {
	L["Your fishing key puts a lure on every cast without one."],
	L["Your fishing key puts a lure on after a fish gets away."],
	L["Your fishing key never puts a lure on."],
}
ns.LURE_MODE_LABEL = L["Lures: %s"]

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED, swapInCombat = true,
	autoSwapInCombat = true, chatAlerts = true }
-- Saved data upgrades, one function per step, in order (toolkit docs/standards.md, "Data"). A save
-- with no schema number is from before this list: every step runs, each safe on data it doesn't touch.
local SCHEMA = 5
local MIGRATIONS = {
	-- 1: one lure switch became three lure settings.
	function(db)
		if db.useLures == false then
			db.lureMode = ns.LURE_NEVER
		end
		db.useLures = nil
	end,
	-- 2: Fishing Levels moved from a dropdown (1, 2) to the toolkit's source cards (1, 3).
	function(db)
		if db.fishingLevels == 2 then
			db.fishingLevels = 3
		end
	end,
	-- 3: the cast bar's spot follows each character's Edit Mode layout, so it is kept per character.
	function(db, charDB)
		if db.castBarSpot and not charDB.castBarSpot then
			charDB.castBarSpot = db.castBarSpot
		end
		db.castBarSpot = nil
	end,
	-- 4: zone fishing levels are built in, so the source choice is gone.
	function(db)
		db.fishingLevels = nil
	end,
	-- 5: options moved to each character, as characters fish differently; the account's options become
	-- the start for each character's first load with them.
	function(db)
		db.newCharacter = db.newCharacter or {}
		for key in pairs(DEFAULTS) do
			if db[key] ~= nil then
				db.newCharacter[key] = db[key]
			end
			db[key] = nil
		end
	end,
}

local function LoadSaved()
	-- ns.db keeps what the account learns (zone records, lines said once, the working log); ns.charDB is this
	-- character's options and gear.
	ns.db, ns.charDB = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = MIGRATIONS,
		defaults = {}, character = addonName .. "CharDB",
		-- A save with no schema number predates the list, so every step runs.
		legacy = function() return 0 end })
	-- A character's save can predate its options (the cast bar's spot, the weapons), so each option is
	-- seeded on its own, from the account's options, else the default.
	for key, value in pairs(DEFAULTS) do
		if ns.charDB[key] == nil then
			local start = ns.db.newCharacter and ns.db.newCharacter[key]
			if start == nil then
				start = value
			end
			ns.charDB[key] = start
		end
	end
end
--@debug@
LoadSaved = ns.Timed("saved load", LoadSaved)
--@end-debug@
EventUtil.ContinueOnAddOnLoaded(addonName, function() LoadSaved() end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	-- Names Tackletron in a working build's build line; its capitals alone give one letter.
	module.short = "tt"
	-- The toolkit page's Once-Only Lines reset clears these too, including flags set before it listed them.
	for _, key in ipairs({ "firstCastTold", "soundTold" }) do
		toolkit:RememberOnce(module, ns.db, key)
	end

	-- The kit builds the page, in its order: sources, features, then Blizzard-named sections.
	local lureModes = {}
	-- Stops run least to most, as Blizzard's sliders do.
	for _, mode in ipairs({ ns.LURE_NEVER, ns.LURE_NEEDED, ns.LURE_ALWAYS }) do
		table.insert(lureModes, { value = mode, label = ns.LURE_MODES[mode], description = ns.LURE_MODE_TEXT[mode] })
	end
	toolkit:BuildOptions(module, ns.charDB, {
		{ heading = FISHING, place = "features", rows = {
			{ kind = "choice", key = "lureMode", label = L["Use Lures"], default = DEFAULTS.lureMode, values = lureModes,
				tooltip = L["Choose when your fishing key puts a lure on your fishing pole."],
				onChange = ns.RefreshButton },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = DEFAULTS.chatAlerts,
				tooltip = L["Says in chat when you need a lure, a fight starts or you reach new water."] },
		} },
		{ heading = SETTINGS_KEYBINDINGS_LABEL, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.BINDING },
		} },
		{ heading = COMBAT_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "swapInCombat", label = L["Combat Weapon Swap"], default = DEFAULTS.swapInCombat,
				tooltip = L["Equips your weapons when you press your fishing key in combat."],
				onChange = function()
					ns.ApplyBindings()
					ns.RefreshButton()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = L["Automatic Weapon Swap"], default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = L["Equips your weapons as soon as combat starts."] },
		} },
		{ heading = AUDIO_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = L["Lower Other Sounds"], default = DEFAULTS.quietWhileFishing,
				tooltip = L["Lowers music, ambience and dialog while your fishing pole is equipped."],
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end
--@debug@
ns.MarkLoaded("Settings")
--@end-debug@
