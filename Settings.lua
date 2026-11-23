local addonName, ns = ...

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
table.insert(ns.commands, 1, { action = "", description = "Open Tackletron's options", run = function()
	Settings.OpenToCategory(ns.module.category:GetID())
end })

-- Saved options, ready before PLAYER_LOGIN.
local DEFAULTS = { quietWhileFishing = true, useInteractKey = true, useDefaultKey = true }
EventUtil.ContinueOnAddOnLoaded(addonName, function()
	TackletronDB = TackletronDB or {}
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
	local module = toolkit:RegisterModule(addonName)
	ns.module = module

	-- Blizzard's own key binding row, as the Controls page shows the Interact Key (Controls.lua), so
	-- the key is set here or under Keybindings, with no command of our own.
	local bindingIndex = C_KeyBindings.GetBindingIndex(ns.BINDING)
	if bindingIndex then
		module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Key",
			"Press it to cast Fishing. Press it again when the bobber splashes to hook. Optional: without one, F or your Interact Key fishes while a pole is equipped."))
		local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
		initializer:AddSearchTags(GetBindingName(ns.BINDING))
		module.layout:AddInitializer(initializer)
	end

	local interact = Settings.RegisterAddOnSetting(module.category, addonName .. "_useInteractKey",
		"useInteractKey", ns.db, Settings.VarType.Boolean, "Fish with my Interact Key", DEFAULTS.useInteractKey)
	interact:SetValueChangedCallback(function()
		ns.ApplyBindings()
		ns.RefreshButton()
	end)
	Settings.CreateCheckbox(module.category, interact,
		"While a fishing pole is equipped, your Interact Key also casts and hooks. It still talks to people and opens things when they are in reach.")

	local default = Settings.RegisterAddOnSetting(module.category, addonName .. "_useDefaultKey",
		"useDefaultKey", ns.db, Settings.VarType.Boolean, "Fish with " .. ns.DEFAULT_KEY, DEFAULTS.useDefaultKey)
	default:SetValueChangedCallback(function()
		ns.ApplyBindings()
		ns.RefreshButton()
	end)
	Settings.CreateCheckbox(module.category, default, ("While a fishing pole is equipped and you have no Tackletron key, %s casts, hooks, and interacts with whatever is in reach. Your usual %s returns when the pole comes off."):format(ns.DEFAULT_KEY, ns.DEFAULT_KEY))

	module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Sound"))
	local quiet = Settings.RegisterAddOnSetting(module.category, addonName .. "_quietWhileFishing",
		"quietWhileFishing", ns.db, Settings.VarType.Boolean, "Quieter while fishing", DEFAULTS.quietWhileFishing)
	quiet:SetValueChangedCallback(function()
		ns.UpdateSound()
	end)
	Settings.CreateCheckbox(module.category, quiet,
		"While a fishing pole is equipped, play music, ambience and dialog lower so the splash stands out.")

	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
