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

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED }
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

	-- Blizzard's own key binding row, as the Controls page shows the Interact Key (Controls.lua), so
	-- the key is set here or under Keybindings, with no command of our own.
	local bindingIndex = C_KeyBindings.GetBindingIndex(ns.BINDING)
	if bindingIndex then
		module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(KEY_BINDING))
		local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
		initializer:AddSearchTags(GetBindingName(ns.BINDING))
		module.layout:AddInitializer(initializer)
		toolkit:AddNote(module.layout, ("Press once to equip your fishing pole, again to cast, and again to reel in. "
			.. "Without a key set here, %s does this while a fishing pole is equipped."):format(ns.DEFAULT_KEY))
	end

	module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Lures"))
	local lures = Settings.RegisterAddOnSetting(module.category, addonName .. "_lureMode",
		"lureMode", ns.db, Settings.VarType.Number, "Use Lures", DEFAULTS.lureMode)
	lures:SetValueChangedCallback(function()
		ns.RefreshButton()
	end)
	Settings.CreateDropdown(module.category, lures, function()
		local container = Settings.CreateControlTextContainer()
		for mode, label in ipairs(ns.LURE_MODES) do
			container:Add(mode, label)
		end
		return container:GetData()
	end, "When your fishing key puts a lure on your pole before casting.")
	toolkit:AddNote(module.layout, "Uses the best lure in your bags. Right-click the lure beside the fishing button to switch.")

	module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(SOUND))
	local quiet = Settings.RegisterAddOnSetting(module.category, addonName .. "_quietWhileFishing",
		"quietWhileFishing", ns.db, Settings.VarType.Boolean, "Lower Other Sounds", DEFAULTS.quietWhileFishing)
	quiet:SetValueChangedCallback(function()
		ns.UpdateSound()
	end)
	Settings.CreateCheckbox(module.category, quiet,
		"Lower music, ambience and dialog while a fishing pole is equipped, so the splash is easier to hear.")

	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
