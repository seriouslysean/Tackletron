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
	autoSwapInCombat = true, chatAlerts = true, padQuickEquip = false, timeLeftStyle = ns.TIME_LEFT_COOLDOWNS }
-- A save with no schema number runs every step; each is safe on data it doesn't touch.
local SCHEMA = 6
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
	-- each character's start.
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
-- Steps for each character's own table, run on that character's login.
local CHARACTER_MIGRATIONS = {
	-- 6: the cast bar's spot is kept from the bottom centre (dx); one saved from the bottom-left (x) is dropped.
	[6] = function(charDB)
		if type(charDB.castBarSpot) == "table" and charDB.castBarSpot.x ~= nil then
			charDB.castBarSpot = nil
		end
	end,
}

local function LoadSaved()
	--@debug@
	local started = debugprofilestop()
	--@end-debug@
	-- ns.db keeps what the account learns (zone records, lines said once, the log); ns.charDB is this
	-- character's options and gear.
	ns.db, ns.charDB = ns.toolkit:LoadSaved(ns.module, addonName .. "DB", { schema = SCHEMA, migrations = MIGRATIONS, characterMigrations = CHARACTER_MIGRATIONS,
		defaults = { zoneFishing = {}, areaFishing = {} }, character = addonName .. "CharDB",
		legacy = function() return 0 end })
	-- A character's save can predate its options (the cast bar's spot, the weapons), so each option is
	-- seeded on its own, from the account's options, else the default. A value of the wrong kind, in the
	-- character's save or the account's, from a hand-edited or damaged file, is seeded again.
	for key, value in pairs(DEFAULTS) do
		if type(ns.charDB[key]) ~= type(value) then
			local seeds = type(ns.db.newCharacter) == "table" and ns.db.newCharacter or {}
			local start = value
			if type(seeds[key]) == type(value) then
				start = seeds[key]
			end
			ns.charDB[key] = start
		end
	end
	--@debug@
	ns.toolkit:Time(ns.module, "saved load", started)
	--@end-debug@
end
EventUtil.ContinueOnAddOnLoaded(addonName, LoadSaved)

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
		{ value = ns.LURE_NEVER, label = ns.LURE_MODES[ns.LURE_NEVER], description = L["Your fishing key never puts a lure on."] },
		{ value = ns.LURE_NEEDED, label = ns.LURE_MODES[ns.LURE_NEEDED],
			description = L["Your fishing key puts a lure on after a fish gets away."] },
		{ value = ns.LURE_ALWAYS, label = ns.LURE_MODES[ns.LURE_ALWAYS],
			description = L["Your fishing key puts a lure on every cast without one."] },
	}
	toolkit:BuildOptions(module, ns.charDB, {
		{ heading = FISHING, place = "features", rows = {
			{ kind = "keybinding", binding = ns.BINDING },
			{ kind = "choice", key = "lureMode", label = L["Use Lures"], default = DEFAULTS.lureMode, values = lureModes,
				tooltip = L["Choose when your fishing key puts a lure on your fishing pole."],
				onChange = ns.RefreshButton },
			{ kind = "choice", key = "timeLeftStyle", label = L["Time Left Style"], default = DEFAULTS.timeLeftStyle,
				tooltip = L["Shows the time left on your lure and food. Choose an action button cooldown or a buff duration counter."],
				values = {
					{ value = ns.TIME_LEFT_COOLDOWNS, label = L["Cooldowns"] },
					{ value = ns.TIME_LEFT_BUFFS, label = L["Buff Durations"] },
				},
				onChange = ns.RefreshButton },
			{ kind = "checkbox", key = "chatAlerts", label = L["Show Chat Alerts"], default = DEFAULTS.chatAlerts,
				tooltip = L["Shows a message in chat when you need a lure, enter combat or reach new water."] },
			{ kind = "checkbox", key = "padQuickEquip", label = L["Gamepad Quick Equip"], default = DEFAULTS.padQuickEquip,
				tooltip = L["Hold %s, then press %s to equip your fishing pole with a gamepad."]:format(
					ButtonText(ns.BackKey(), L["B"]), ButtonText(ns.UpKey(), L["up"])),
				onChange = ns.RefreshButton },
		} },
		{ heading = COMBAT_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "swapInCombat", label = L["Combat Weapon Swap"], default = DEFAULTS.swapInCombat,
				tooltip = L["Equips your weapons when you press your fishing key in combat."],
				onChange = function()
					ns.Reapply()
				end },
			{ kind = "checkbox", key = "autoSwapInCombat", label = L["Automatic Weapon Swap"], default = DEFAULTS.autoSwapInCombat,
				under = "swapInCombat",
				tooltip = L["Equips your weapons as soon as you enter combat, without pressing your fishing key."] },
		} },
		{ heading = AUDIO_LABEL, place = "blizzard", rows = {
			{ kind = "checkbox", key = "quietWhileFishing", label = L["Lower Other Sounds"], default = DEFAULTS.quietWhileFishing,
				tooltip = L["Lowers the music, ambient and dialog volume while your fishing pole is equipped. The bobber's splash is easier to hear."],
				onChange = ns.UpdateSound },
		} },
	})
	toolkit:RegisterCommands(module, ns.commands)
	toolkit:FinishModule(module)
end

-- The game's addon menu calls these by the names in the TOC (Blizzard_Minimap/Mainline/AddonCompartment.lua). It runs
-- them insecurely on purpose, so a press only opens Tackletron's own options page.
function Tackletron_OnAddonCompartmentClick()
	if InCombatLockdown() then
		return
	end
	ns.toolkit:OpenOptions(ns.module)
end

function Tackletron_OnAddonCompartmentEnter(_, button)
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ns.module.title)
	GameTooltip:Show()
end

function Tackletron_OnAddonCompartmentLeave()
	GameTooltip_Hide()
end
