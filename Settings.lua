local addonName, ns = ...
local L = LibStub("AceLocale-3.0"):GetLocale("Tackletron")

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
function ns.OpenOptions()
	Settings.OpenToCategory(ns.module.category:GetID())
end
table.insert(ns.commands, 1, { action = "", description = L["Open the options"], run = ns.OpenOptions })

-- Saved options, ready before PLAYER_LOGIN.
-- When the key puts a lure on the pole. Right-clicking the lure's square steps through these too.
ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER = 1, 2, 3
ns.LURE_MODES = { L["Always"], L["When a Fish Gets Away"], L["Never"] }
ns.LURE_MODE_LABEL = L["Lures: %s"]

-- Tackletron's color in the toolkit family, a RAID_CLASS_COLORS key: the library tints the addon's
-- name with it in chat (toolkit docs/standards.md, "Delivery").
local DEVICE_CLASS = "SHAMAN"

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED, swapInCombat = true,
	autoSwapInCombat = true, fishingLevels = 3 }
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

EventUtil.ContinueOnAddOnLoaded(addonName, function()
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
end)

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = LibStub("JigBoltgripToolkit-1.0")
	local module = toolkit:RegisterModule(addonName, DEVICE_CLASS)
	ns.module = module

	-- The page is built by the toolkit from this table, so every toolkit addon's page looks the same
	-- (toolkit docs/standards.md, "Options"), in the toolkit's order: sources, the addon's own features,
	-- then Blizzard-named sections in Blizzard's order (owner 2026-11-25: "Sources first"). The key binding row is Blizzard's own, as the Controls page
	-- shows the Interact Key.
	local lureModes = {}
	for mode, label in ipairs(ns.LURE_MODES) do
		table.insert(lureModes, { mode, label })
	end
	toolkit:BuildOptions(module, ns.db, {
		{ heading = L["Fishing Sources"], place = "sources", rows = {
			{ kind = "cards", key = "fishingLevels", label = L["Fishing Sources"], default = DEFAULTS.fishingLevels,
				values = toolkit:SourceCards(ns.LEVEL_CARDS), onChange = ns.RefreshButton },
		} },
		{ heading = L["Lures"], place = "features", rows = {
			{ kind = "dropdown", key = "lureMode", label = L["Use Lures"], default = DEFAULTS.lureMode, values = lureModes,
				tooltip = L["Choose when your fishing key puts a lure on your fishing pole."],
				note = L["Right-click the lure next to the fishing button to change this."],
				onChange = ns.RefreshButton },
		} },
		{ heading = KEY_BINDING, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.BINDING,
				note = (L["Press once to equip your pole, again to cast and to reel in. Without a key, %s fishes."]):format(
					ns.DEFAULT_KEY) },
		} },
		{ heading = COMBAT, place = "blizzard", rows = {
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
		{ heading = SOUND, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = L["Lower Other Sounds"], default = DEFAULTS.quietWhileFishing,
				tooltip = L["Lower music, ambience and dialog while your fishing pole is equipped."],
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
