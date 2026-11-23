local addonName, ns = ...

-- Player commands; Troubleshooting.lua adds diagnostics. One table drives the chat help and the
-- Commands rows.
ns.commands = ns.commands or {}
table.insert(ns.commands, 1, { action = "", description = "Open Tackletron's options", run = function()
	Settings.OpenToCategory(ns.module.category:GetID())
end })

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
			"Press it to cast Fishing. Press it again when the bobber splashes to hook."))
		local initializer = CreateKeybindingEntryInitializer(bindingIndex, true)
		initializer:AddSearchTags(GetBindingName(ns.BINDING))
		module.layout:AddInitializer(initializer)
	end

	toolkit:RegisterCommands(module, "tackletron", ns.commands)
	toolkit:FinishModule(module)
end
