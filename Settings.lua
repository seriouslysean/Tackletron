local addonName, ns = ...

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
function ns.OpenOptions()
	Settings.OpenToCategory(ns.module.category:GetID())
end
table.insert(ns.commands, 1, { action = "", description = "Open the options", run = ns.OpenOptions })

-- Saved options, ready before PLAYER_LOGIN.
-- When the key puts a lure on the pole. Right-clicking the lure's square steps through these too.
ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER = 1, 2, 3
ns.LURE_MODES = { "Always", "When a Fish Gets Away", "Never" }
ns.LURE_MODE_LABEL = "Lures: %s"

-- Tackletron's color in the toolkit family, a RAID_CLASS_COLORS key: the library tints the addon's
-- name with it in chat (toolkit docs/standards.md, "Delivery").
local DEVICE_CLASS = "SHAMAN"

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED, swapInCombat = true,
	autoSwapInCombat = true, fishingLevels = 3 }
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	TackletronDB = TackletronDB or {}
	-- Before the three lure settings there was one switch.
	if TackletronDB.useLures == false then
		TackletronDB.lureMode = ns.LURE_NEVER
	end
	TackletronDB.useLures = nil
	-- Fishing Levels was a dropdown whose second choice was 2; the cards use Recipe Vacuum's 3 for it.
	if TackletronDB.fishingLevels == 2 then
		TackletronDB.fishingLevels = 3
	end
	for key, value in pairs(DEFAULTS) do
		if TackletronDB[key] == nil then
			TackletronDB[key] = value
		end
	end
	ns.db = TackletronDB
	TackletronCharDB = TackletronCharDB or {}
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
		{ heading = "Fishing Sources", place = "sources", rows = {
			{ kind = "cards", key = "fishingLevels", label = "Fishing Sources", default = DEFAULTS.fishingLevels,
				values = toolkit:SourceCards(ns.LEVEL_TEXTS), onChange = ns.RefreshButton },
		} },
		{ heading = "Lures", place = "features", rows = {
			{ kind = "dropdown", key = "lureMode", label = "Use Lures", default = DEFAULTS.lureMode, values = lureModes,
				tooltip = "When your fishing key puts a lure on your fishing pole before it casts.",
				note = "Uses the strongest lure in your bags that your Fishing skill allows. Right-click the lure beside the "
					.. "fishing button to switch between Always, When a Fish Gets Away and Never.",
				onChange = ns.RefreshButton },
		} },
		{ heading = KEY_BINDING, place = "blizzard", rows = {
			{ kind = "keybinding", binding = ns.BINDING,
				note = ("Press once to equip your fishing pole, again to cast, and again to reel in. "
					.. "Without a key set here, %s does this while a fishing pole is equipped. Saved with your global "
					.. "or character-specific key bindings, as \"%s\" under %s sets."):format(ns.DEFAULT_KEY,
					CHARACTER_SPECIFIC_KEYBINDINGS, SETTINGS_KEYBINDINGS_LABEL) },
		} },
		{ heading = COMBAT, place = "blizzard", rows = {
			{ kind = "checkbox", key = "swapInCombat", label = "Weapons Back in Combat", default = DEFAULTS.swapInCombat,
				tooltip = "In combat with a fishing pole equipped, your fishing key puts your weapons back.",
				onChange = function()
					ns.ApplyBindings()
					ns.RefreshButton()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = "Swap Automatically", default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = "Equips your weapons the moment combat starts, without a key press; while your line is out, your fishing key does it instead." },
		} },
		{ heading = SOUND, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = "Lower Other Sounds", default = DEFAULTS.quietWhileFishing,
				tooltip = "Lower music, ambience and dialog while a fishing pole is equipped, so the splash is easier to hear.",
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
