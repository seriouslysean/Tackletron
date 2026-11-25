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
	autoSwapInCombat = true, fishingLevels = 2 }
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	TackletronDB = TackletronDB or {}
	-- Before the three lure settings there was one switch.
	if TackletronDB.useLures == false then
		TackletronDB.lureMode = ns.LURE_NEVER
	end
	TackletronDB.useLures = nil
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
	-- (toolkit docs/standards.md, "Options"). The key binding row is Blizzard's own, as the Controls page
	-- shows the Interact Key.
	local lureModes = {}
	for mode, label in ipairs(ns.LURE_MODES) do
		table.insert(lureModes, { mode, label })
	end
	toolkit:BuildOptions(module, ns.db, {
		{ heading = KEY_BINDING, rows = {
			{ kind = "keybinding", binding = ns.BINDING,
				note = ("Press once to equip your fishing pole, again to cast, and again to reel in. "
					.. "Without a key set here, %s does this while a fishing pole is equipped. Saved with your global "
					.. "or character-specific key bindings, as \"%s\" under %s sets."):format(ns.DEFAULT_KEY,
					CHARACTER_SPECIFIC_KEYBINDINGS, SETTINGS_KEYBINDINGS_LABEL) },
		} },
		{ heading = COMBAT, rows = {
			{ kind = "checkbox", key = "swapInCombat", label = "Weapons Back in Combat", default = DEFAULTS.swapInCombat,
				tooltip = "In combat with a fishing pole equipped, your fishing key puts your weapons back.",
				onChange = function()
					ns.ApplyBindings()
					ns.RefreshButton()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = "Swap Automatically", default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = "Put your weapons back by themselves as combat starts, without a key press. Not while your line is out." },
		} },
		{ heading = "Lures", rows = {
			{ kind = "dropdown", key = "lureMode", label = "Use Lures", default = DEFAULTS.lureMode, values = lureModes,
				tooltip = "When your fishing key puts a lure on your pole before casting.",
				note = "Uses the best lure in your bags. Right-click the lure beside the fishing button to switch.",
				onChange = ns.RefreshButton },
		} },
		{ heading = "Fishing Levels", rows = {
			{ kind = "dropdown", key = "fishingLevels", label = "Fishing Levels", default = DEFAULTS.fishingLevels,
				values = { { ns.LEVELS_OWN, ns.LEVELS_CHOICES[1] }, { ns.LEVELS_COMMUNITY, ns.LEVELS_CHOICES[2] } },
				tooltip = "Which fishing levels the fishing button shows for where you stand.",
				note = "Your own casts, catches and escapes always come first. Community data is the fishing levels "
					.. "other Classic fishing addons use, shown as expected until your own fishing confirms it.",
				onChange = ns.RefreshButton },
		} },
		{ heading = SOUND, rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = "Lower Other Sounds", default = DEFAULTS.quietWhileFishing,
				tooltip = "Lower music, ambience and dialog while a fishing pole is equipped, so the splash is easier to hear.",
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
