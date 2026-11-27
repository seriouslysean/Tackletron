local addonName, ns = ...
local L = ns.L

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
function ns.OpenOptions()
	ns.toolkit:OpenOptions(ns.module)
end
table.insert(ns.commands, 1, { action = "", description = L["Open the options"], run = ns.OpenOptions })

-- Saved options, ready before PLAYER_LOGIN.
-- When the key puts a lure on the pole. Right-clicking the lure's square steps through these too.
ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER = 1, 2, 3
ns.LURE_MODES = { L["Always"], L["When a Fish Gets Away"], L["Never"] }
ns.LURE_MODE_TEXT = {
	L["Every cast gets a lure when none is on your pole."],
	L["A lure goes on after a fish gets away."],
	L["Your fishing key never puts a lure on."],
}
ns.LURE_MODE_LABEL = L["Lures: %s"]

-- Tackletron's color in the toolkit family, a RAID_CLASS_COLORS key: the library tints the addon's
-- name with it in chat (toolkit docs/standards.md, "Delivery").
local DEVICE_CLASS = "SHAMAN"

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED, swapInCombat = true,
	autoSwapInCombat = true, fishingLevels = ns.LEVELS_OWN }
-- Saved data upgrades, one function per step, in order (toolkit docs/standards.md, "Data"). A save
-- with no schema number is from before this list: every step runs, each safe on data it doesn't touch.
local SCHEMA = 3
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
}

local function Migrate(db, charDB)
	for step = (db.schema or 0) + 1, SCHEMA do
		MIGRATIONS[step](db, charDB)
	end
	db.schema = SCHEMA
end

local function LoadSaved()
	TackletronDB = TackletronDB or {}
	TackletronCharDB = TackletronCharDB or {}
	Migrate(TackletronDB, TackletronCharDB)
	for key, value in pairs(DEFAULTS) do
		if TackletronDB[key] == nil then
			TackletronDB[key] = value
		end
	end
	ns.db = TackletronDB
	ns.charDB = TackletronCharDB
end
--@debug@
LoadSaved = ns.Timed("saved load", LoadSaved)
--@end-debug@
EventUtil.ContinueOnAddOnLoaded(addonName, function() LoadSaved() end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName, DEVICE_CLASS)
	-- Names Tackletron in a working build's build line; its capitals alone give one letter.
	module.short = "tt"
	ns.module = module

	-- The kit builds the page, in its order: sources, features, then Blizzard-named sections.
	local lureModes = {}
	for mode, label in ipairs(ns.LURE_MODES) do
		table.insert(lureModes, { value = mode, label = label, description = ns.LURE_MODE_TEXT[mode] })
	end
	toolkit:BuildOptions(module, ns.db, {
		{ heading = L["Fishing Sources"], place = "sources", rows = {
			{ kind = "choice", key = "fishingLevels", label = L["Fishing Sources"], default = DEFAULTS.fishingLevels,
				values = toolkit:SourceChoices(ns.LEVEL_CHOICES), onChange = ns.RefreshButton },
		} },
		{ heading = L["Lures"], place = "features", rows = {
			{ kind = "choice", key = "lureMode", label = L["Use Lures"], default = DEFAULTS.lureMode, values = lureModes,
				tooltip = L["Choose when your fishing key puts a lure on your fishing pole."],
				note = L["Right-click the lure next to the fishing button to change this."],
				onChange = ns.RefreshButton },
		} },
		{ heading = SETTINGS_KEYBINDINGS_LABEL, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.BINDING,
				note = (L["Equips your pole, then casts and reels in. Without a key, %s fishes. Out of combat, a key set here only fishes."]):format(
					ns.DefaultKeyText()) },
		} },
		{ heading = COMBAT_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "swapInCombat", label = L["Weapons Back in Combat"], default = DEFAULTS.swapInCombat,
				tooltip = L["In combat, your fishing key equips your weapons."],
				onChange = function()
					ns.ApplyBindings()
					ns.RefreshButton()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = L["Swap Automatically"], default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = L["Equip your weapons as soon as combat starts."] },
		} },
		{ heading = AUDIO_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = L["Lower Other Sounds"], default = DEFAULTS.quietWhileFishing,
				tooltip = L["Lower music, ambience and dialog while your fishing pole is equipped."],
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, addonName:lower(), ns.commands)
	toolkit:FinishModule(module)
end
--@debug@
ns.MarkLoaded("Settings")
--@end-debug@
