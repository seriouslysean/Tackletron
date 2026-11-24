local addonName, ns = ...

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
function ns.OpenOptions()
	Settings.OpenToCategory(ns.module.category:GetID())
end
table.insert(ns.commands, 1, { action = "", description = "Open Tackletron's options", run = ns.OpenOptions })

-- Saved options, ready before PLAYER_LOGIN.
local DEFAULTS = { quietWhileFishing = true, useLures = true }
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
			("Optional. Your own key also equips your fishing pole. Without one, %s fishes while a pole is equipped."):format(ns.DEFAULT_KEY)))
		local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
		initializer:AddSearchTags(GetBindingName(ns.BINDING))
		module.layout:AddInitializer(initializer)
	end

	module.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Lures"))
	local lures = Settings.RegisterAddOnSetting(module.category, addonName .. "_useLures",
		"useLures", ns.db, Settings.VarType.Boolean, "Use a lure when fish get away", DEFAULTS.useLures)
	lures:SetValueChangedCallback(function()
		ns.RefreshButton()
	end)
	Settings.CreateCheckbox(module.category, lures,
		"After a fish gets away, the lure beside the button lights up, and your key puts it on your pole before casting. When it wears off, you get another only if a fish gets away again. Right-click the lure to turn this on or off.")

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
