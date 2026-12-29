local addonName, ns = ...
local L = ns.L

-- One table drives the chat help and the Commands rows; Troubleshooting.lua adds its own to it.
ns.commands = {}

-- When the key puts a lure on the pole. Right-clicking the lure's square steps through these too.
ns.LURE_ALWAYS, ns.LURE_NEEDED, ns.LURE_NEVER = 1, 2, 3
ns.LURE_MODES = { ALWAYS, L["Auto"], NEVER }
-- How the lure and food squares show their time left.
ns.TIME_LEFT_COOLDOWNS, ns.TIME_LEFT_BUFFS = 1, 2
ns.LURE_MODE_LABEL = L["Lures: %s"]

-- The controller's own picture for a button, as Blizzard's prompts show it: B is Circle on a PlayStation
-- layout (InputIconTexture.lua). Words where no picture is active, such as at a keyboard.
local function ButtonText(key, words)
	local active = key and ns.toolkit.IsGamepadUI() and InputIconTextureSetUtility.GetActiveInputIconButtonTextures(key)
	return active and CreateAtlasMarkup(InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture(key), 16, 16)
		or words
end

local DEFAULTS = { quietWhileFishing = true, lureMode = ns.LURE_NEEDED, swapInCombat = true,
	autoSwapInCombat = true, chatAlerts = true, padQuickEquip = false, openClams = false, timeLeftStyle = ns.TIME_LEFT_COOLDOWNS }
-- The last beta's shape; an older save starts fresh.
local OLDEST, SCHEMA = 6, 7
local MIGRATIONS = {
	-- 7: options moved to the account, from the first character to log in, else from what a new character started with.
	[7] = function(db, charDB)
		local seeds = type(db.newCharacter) == "table" and db.newCharacter or {}
		for key, value in pairs(DEFAULTS) do
			if type(charDB[key]) == type(value) then
				db[key] = charDB[key]
			else
				db[key] = seeds[key]
			end
		end
		db.newCharacter = nil
	end,
}
-- Steps for each character's own table, run on that character's login.
local CHARACTER_MIGRATIONS = {
	[7] = function(charDB)
		for key in pairs(DEFAULTS) do
			charDB[key] = nil
		end
		charDB.testIcon = nil
	end,
}

-- An option of the wrong kind, or a lure setting out of range, from a hand-edited or damaged file, gets its fallback.
local function Repair(options, fallbacks)
	for key, value in pairs(DEFAULTS) do
		if type(options[key]) ~= type(value) or key == "lureMode" and not ns.LURE_MODES[options[key]] then
			options[key] = fallbacks[key]
		end
	end
end

local function LoadSaved()
	-- ns.db keeps the account's options and what it learns (zone records, lines said once, the log); ns.charDB is this
	-- character's weapons, cast bar spot and own options.
	ns.db, ns.charDB = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, oldest = OLDEST,
		migrations = MIGRATIONS, characterMigrations = CHARACTER_MIGRATIONS,
		defaults = { zoneFishing = {}, areaFishing = {} }, character = addonName .. "CharDB" })
	Repair(ns.db, DEFAULTS)
	-- The character's own, even while not in use: turning them on needs no login. One left empty takes the account's.
	if type(ns.charDB.settings) == "table" then
		Repair(ns.charDB.settings, {})
	else
		ns.charDB.settings = nil
	end
	-- Every option is read and written here: the set in use, the account's or the character's own.
	ns.options = ns.toolkit:CharacterSettings(ns.module, ns.db)
end
EventUtil.ContinueOnAddOnLoaded(addonName, ns.toolkit:Timed(ns.module, "saved load", LoadSaved))

-- Called at login, once the client has read Bindings.xml.
function ns.InitSettings()
	local toolkit = ns.toolkit
	local module = toolkit:RegisterModule(addonName)
	-- Names Tackletron in a working build's build line; its capitals alone give one letter.
	module.short = "tt"
	-- The toolkit page's Once-Only Lines reset clears these too, flags the kit has not listed included.
	for _, key in ipairs({ "firstCastTold", "soundTold", "soundPanelTold" }) do
		toolkit:RememberOnce(module, ns.db, key)
	end

	-- Stops run least to most, as Blizzard's sliders do.
	local lureModes = {
		{ value = ns.LURE_NEVER, label = ns.LURE_MODES[ns.LURE_NEVER], description = L["Do not apply lures."] },
		{ value = ns.LURE_NEEDED, label = ns.LURE_MODES[ns.LURE_NEEDED],
			description = L["Only apply a lure after a fish gets away or when your skill is too low."] },
		{ value = ns.LURE_ALWAYS, label = ns.LURE_MODES[ns.LURE_ALWAYS],
			description = L["Always apply a lure when your fishing pole has none."] },
	}
	local sections = {
		{ heading = FISHING, place = "features", rows = {
			{ kind = "keybinding", binding = ns.BINDING },
			{ kind = "choice", key = "lureMode", label = L["Use Lures"], default = DEFAULTS.lureMode, values = lureModes,
				tooltip = L["Choose when your fishing key applies a lure to your fishing pole."],
				onChange = ns.RefreshButton },
			{ kind = "choice", key = "timeLeftStyle", label = L["Time Left Style"], default = DEFAULTS.timeLeftStyle,
				tooltip = L["Display the time left on your lure and food as an action button cooldown or a buff duration."],
				values = {
					{ value = ns.TIME_LEFT_COOLDOWNS, label = L["Cooldowns"] },
					{ value = ns.TIME_LEFT_BUFFS, label = L["Buff Durations"] },
				},
				onChange = ns.RefreshButton },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = DEFAULTS.chatAlerts,
				tooltip = L["Display a message in chat when you need a lure, reach new water or enter combat while fishing."] },
			{ kind = "checkbox", key = "padQuickEquip", label = L["Gamepad Quick Equip"], default = DEFAULTS.padQuickEquip,
				tooltip = L["Hold down %s and press %s to equip your fishing pole."]:format(
					ButtonText(ns.toolkit.PadKey(ns.SLOTS.back), L["Back"]), ButtonText(ns.toolkit.PadKey(ns.SLOTS.up), L["Up"])),
				onChange = ns.RefreshButton },
			{ kind = "checkbox", key = "openClams", label = L["Open Clams"], default = DEFAULTS.openClams,
				tooltip = L["Automatically open clams in your bags after each catch while your fishing pole is equipped."] },
		} },
		{ heading = COMBAT_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "swapInCombat", label = L["Combat Weapon Swap"], default = DEFAULTS.swapInCombat,
				tooltip = L["Use your fishing key to equip your weapons in combat."],
				onChange = function()
					ns.Reapply()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = L["Automatic Weapon Swap"], default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = L["Automatically equip your weapons when you enter combat."] },
		} },
		{ heading = AUDIO_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = L["Lower Other Sounds"], default = DEFAULTS.quietWhileFishing,
				tooltip = L["Lower the music, ambient and dialog volume while your fishing pole is equipped, to help you hear the splash."],
				onChange = ns.UpdateSound },
		} },
	}
	if ns.testIconSection then table.insert(sections, ns.testIconSection) end -- Troubleshooting.lua
	toolkit:BuildOptions(module, ns.options, sections)
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

-- What a report needs of Tackletron; the kit writes it as one state line.
ns.module.state = function()
	local skill = ns.FishingSkillInfo()
	local _, step = ns.NextStep()
	local options = ns.options
	return "lures", options.lureMode, "swap_in_combat", options.swapInCombat, "auto_swap", options.autoSwapInCombat,
		"quiet", options.quietWhileFishing, "chat_alerts", options.chatAlerts, "quick_equip", options.padQuickEquip, "open_clams", options.openClams,
		"key", table.concat({ GetBindingKey(ns.BINDING) }, ","), "fishing_key", ns.fishingKey, "pole", ns.PoleEquipped(),
		"lure", ns.LureOn(), "lure_wanted", ns.ZoneNeedsLure(), "next", step, "line_out", ns.IsHooking(),
		"bobber", ns.BobberTargeted(), "sound_lowered", ns.SoundLowered(), "skill", skill and skill.rank, "mod", skill and skill.modifier
end
ns.module.stateCVars = { "SoftTargetInteract", "SoftTargetInteractRange", "SoftTargetInteractArc", "ActionButtonUseKeyDown",
	"Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
