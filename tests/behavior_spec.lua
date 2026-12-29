-- Offline specs: load the addon's real files against a stand-in client that keeps the state a player
-- would see (key bindings, CVars, equipped items) and check that state. Run by scripts/check (busted).
-- busted's own names are kept before this file switches to the client's real globals, which the
-- addon files read and busted's private spec environment would hide.
local it, assert = it, assert
setfenv(1, getfenv(0))
local repo = os.getenv("TACKLETRON_REPO") or "."
-- A third argument, the value the check read, is shown when it fails.
local function check(label, ok, ...)
	local got = select("#", ...) > 0 and ("got " .. tostring((...))) or nil
	it(label, function()
		assert.is_true(ok == true, got)
	end)
end

-- Anything not modelled answers every call with itself, so UI calls (Settings, tooltips, textures)
-- run without effect.
local inert = setmetatable({}, { __index = function(t) return t end, __call = function(t) return t, t end })

-- Client state.
local state = {}
local function reset()
	state = {
		combat = false,
		bindings = {}, -- key -> action, as saved in Keybindings (Forever binds nothing to F or Interact)
		overrides = {}, -- key -> action while an addon overrides it
		overrideOwners = {}, -- key -> the frames that do, the last one winning
		cvars = { SoftTargetInteract = "1", SoftTargetIconGameObject = "0", Sound_MusicVolume = "0.5",
			Sound_AmbienceVolume = "0.5", Sound_DialogVolume = "1", Sound_SFXVolume = "1", ActionButtonUseKeyDown = "1" },
		equipped = { [16] = 1001, [17] = 1002 }, -- sword and shield
		bags = { [0] = { [1] = 6256, [2] = 6529 } }, -- Fishing Pole, Shiny Bauble
		temp = {}, -- temporary CVar values
		soft = nil, -- soft interact GUID
		channel = nil, -- channelled spell ID
		lureOn = false,
		map = 1429,
		frames = {},
		loaded = {},
		nextFrame = {},
		onBar = function() end, -- what hears of the pad's active bar
	}
end
reset()

local items = { [1001] = { 2, 7 }, [1002] = { 4, 6 }, [6256] = { 2, 20 }, [6367] = { 2, 20 }, [19970] = { 2, 20 }, [6529] = { 0, 8 },
	[4593] = { 0, 5 }, [4540] = { 0, 5 } } -- class, subclass

-- Frames: scripts, attributes and events are kept; the rest is inert.
local function Region(known)
	return setmetatable(known or {}, { __index = function() return function() return inert end end })
end
-- Shown, and in nothing hidden: only then does the client run its OnUpdate.
local function Visible(frame)
	while type(frame) == "table" and rawget(frame, "shown") ~= false do
		frame = rawget(frame, "parent")
		if frame == nil then return true end
	end
	return false
end
-- OnHide reaches every frame the change takes from the screen.
local function SetFrameShown(frame, shown)
	local seen = {}
	for _, each in ipairs(state.frames) do
		if each.scripts.OnHide and Visible(each) then table.insert(seen, each) end
	end
	frame.shown = shown
	for _, each in ipairs(seen) do
		if not Visible(each) then each.scripts.OnHide(each) end
	end
end
local NewFrame
-- The slider of the options and of Edit Mode: a value set, by the addon or the player, is told to whoever listens.
local function SliderWithSteppers(f)
	f.Slider, f.Back, f.Forward = NewFrame(), NewFrame(), NewFrame()
	function f:Init(value) self.value = value end
	function f:RegisterCallback(_, fn, owner) self.changed = function(v) fn(owner, v) end end
	function f:SetValue(value)
		if value == self.value then return end
		self.value = value
		if self.changed then self.changed(value) end
	end
end
function NewFrame(_, name, parent, template)
	local f = { scripts = {}, hooks = {}, attributes = {}, events = {}, shown = true, name = name, parent = parent }
	for _, part in ipairs({ "IconMask", "SlotBackground", "SlotArt", "NormalTexture", "PushedTexture", "HighlightTexture",
		"CheckedTexture" }) do
		f[part] = Region({ atlas = "own " .. part, SetAtlas = function(self, atlas) self.atlas = atlas end,
			GetAtlas = function(self) return self.atlas end,
			SetShown = function(self, v) self.shown = v end })
	end
	f.icon = Region({ SetTexture = function(self, texture) self.texture = texture end,
		SetVertexColor = function(self, r) self.shade = r end, SetAlpha = function(self, a) self.alpha = a end })
	f.HotKey = { SetText = function(self, text) self.text = text end, SetSize = function() end, SetPoint = function() end,
		SetShown = function(self, v) self.shown = v end }
	f.Count = Region({ SetText = function(self, text) self.text = text end, SetParent = function(self, v) self.parent = v end })
	f.cooldown = Region({ SetReverse = function(self, v) self.reverse = v end,
		SetSwipeColor = function(self, ...) self.swipe = { ... } end })
	f.NewActionTexture = Region({ SetShown = function(_, v) f.highlighted = v and true or false end })
	f.AutoCastOverlay = Region({ SetShown = function(_, v) f.autoMarks = v end, ShowAutoCastEnabled = function(_, v) f.autoOn = v end,
		Corners = Region(), Mask = Region(), Shine = Region() })
	function f:SetButtonState(v) self.buttonState = v end
	function f:SetInputKey(key) self.inputKey = key end
	function f:SetIsHoldAction(v) self.holdAction = v end
	function f:BeginHold(seconds) self.holding = seconds end
	function f:EndHold() self.holding = nil end
	function f:CreateTexture()
		local texture = Region()
		texture.SetShown = function(_, v) texture.shown = v end
		return texture
	end
	function f:CreateFontString()
		return Region({ SetFormattedText = function(text, format, ...) text.text = format:format(...) end,
			SetShown = function(text, v) text.shown = v and true or false end, Hide = function(text) text.shown = false end,
			Show = function(text) text.shown = true end, SetText = function(text, v) text.text = v end,
			SetTextColor = function(text, r, g, b) text.color = { r, g, b } end })
	end
	function f:CreateMaskTexture()
		self.mask = Region({ SetShown = function(mask, v) mask.shown = v end })
		return self.mask
	end
	function f:SetSwipeColor(...) self.swipe = { ... } end
	function f:SetEnabled(v) self.enabled = v end
	function f:SetChecked(v) self.checked = v and true or false end
	function f:SetScript(event, fn) self.scripts[event] = fn end
	function f:SetOnClickHandler(fn) self.scripts.OnClick = fn end
	function f:GetScript(event) return self.scripts[event] end
	function f:HookScript(event, fn)
		self.hooks[event] = self.hooks[event] or {}
		table.insert(self.hooks[event], fn)
	end
	function f:SetAttribute(k, v) self.attributes[k] = v end
	function f:GetAttribute(k) return self.attributes[k] end
	function f:SetFrameRef(k, v) self.attributes["frameref-" .. k] = v end
	function f:GetFrameRef(k) return self.attributes["frameref-" .. k] end
	function f:SetBindingClick(_, key, target) self.bindings = self.bindings or {} self.bindings[key] = target end
	function f:ClearBindings() self.bindings = {} end
	function f:RegisterEvent(e) self.events[e] = true end
	function f:RegisterUnitEvent(e) self.events[e] = true end
	function f:GetName() return self.name end
	function f:Show() SetFrameShown(self, true) end
	function f:Hide() SetFrameShown(self, false) end
	function f:SetShown(v) SetFrameShown(self, v and true or false) end
	function f:IsShown() return self.shown end
	function f:GetSize() return 45, 45 end
	function f:GetWidth() return 45 end
	function f:GetHeight() return 45 end
	function f:ClearAllPoints() self.point = nil end
	function f:SetPoint(...) self.point = { ... } end
	function f:SetText(text) self.text = text end
	function f:SetScale(v) self.scale = v end
	function f:GetScale() return self.scale or 1 end
	setmetatable(f, { __index = function() return function() return inert end end })
	table.insert(state.frames, f)
	if template == "MinimalSliderWithSteppersTemplate" then SliderWithSteppers(f) end
	if template == "EditModeSystemSelectionTemplate" then f.ShowHighlighted, f.ShowSelected = f.Show, f.Show end
	if name then
		_G[name] = f
	end
	return f
end

local function Fire(event, ...)
	for _, f in ipairs(state.frames) do
		if f.events[event] and f.scripts.OnEvent then
			f.scripts.OnEvent(f, event, ...)
		end
	end
end

-- One loot window: the events it raised, then its close.
-- A catch: the cast, then the loot events the game raises for it.
local function Loot(...)
	Fire("UNIT_SPELLCAST_SENT", "player", nil, nil, 7620)
	state.now = (state.now or 1000) + 20 -- the wait for a bite
	for _, event in ipairs({ ... }) do
		Fire(event, true)
	end
end

-- One frame as the client runs it: the timers due, then each shown frame's OnUpdate, where the kit runs delayed work.
-- It passes no time unless told, so a hold's count moves only in the specs that count it.
local function FlushFrame(elapsed)
	local queue = state.nextFrame
	state.nextFrame = {}
	for _, fn in ipairs(queue) do
		fn()
	end
	for _, f in ipairs(state.frames) do
		if f.scripts.OnUpdate and Visible(f) then f.scripts.OnUpdate(f, elapsed or 0) end
	end
end

-- The binding a key runs now, overrides first.
local function KeyAction(key)
	return state.overrides[key] or state.bindings[key]
end

CreateFrame = NewFrame
-- The options page's headings, Blizzard's own strings; the kit asserts every section but the lead has one.
local blizzardStrings = dofile(repo .. "/Libs/JigBoltgripToolkit/tests/globalstrings.lua")
FISHING, COMBAT_LABEL, AUDIO_LABEL, INSPECT = blizzardStrings.FISHING, blizzardStrings.COMBAT_LABEL, blizzardStrings.AUDIO_LABEL, blizzardStrings.INSPECT
GameTooltip = inert
Settings = setmetatable({ OpenToCategory = function() state.optionsOpened = (state.optionsOpened or 0) + 1 end }, { __index = inert })
UIParent = setmetatable({ GetEffectiveScale = function() return 1 end, GetWidth = function() return state.screenWidth or 1000 end,
	GetHeight = function() return 800 end, GetCenter = function() return 500, 400 end },
	{ __index = inert })
-- The cast bar: Blizzard's layout places it only while it shows.
local castBar = { x = 500, top = 100, hooks = {} }
PlayerCastingBarFrame = setmetatable({
	HookScript = function(self, event, fn) self.hooks[event] = fn end,
	GetCenter = function(self) return self.x, 0 end,
	GetTop = function(self) return self.top end,
	GetEffectiveScale = function() return 1 end,
	GetNumPoints = function() return rawget(castBar, "shown") and 1 or 0 end,
	layoutParent = "container",
}, { __index = function(_, k) return castBar[k] or inert end, __newindex = castBar })
CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer = inert, inert
CreateKeybindingEntryInitializer = inert
-- The client runs ADDON_LOADED callbacks once every file has loaded, in no promised order: run them
-- last, newest first, so no callback can lean on another's having run.
EventUtil = {
	ContinueOnAddOnLoaded = function(addon, fn)
		if addon == "Tackletron" or addon == "Blizzard_Gamepad" or addon == "Blizzard_GamepadSharedUtility"
			or addon == "Blizzard_GamepadActionBars" then
			table.insert(state.loaded, 1, fn)
		end
	end,
	ContinueOnPlayerLogin = function(fn) table.insert(state.loaded, 1, fn) end,
}
HUD_EDIT_MODE_REVERT_CHANGES, HUD_EDIT_MODE_RESET_POSITION = "Revert Changes", "Reset To Default Position"
MinimalSliderWithSteppersMixin = { Label = { Right = 1 }, Event = { OnValueChanged = "OnValueChanged" } }
CreateMinimalSliderFormatter = function() end
-- Runs the hook after the original, as the client does. The originals are kept across reloads so
-- hooks from earlier loads don't pile up.
local unhooked = {}
hooksecurefunc = function(tbl, name, fn)
	if type(tbl) ~= "table" then
		return
	end
	unhooked[tbl] = unhooked[tbl] or {}
	unhooked[tbl][name] = unhooked[tbl][name] or tbl[name]
	local original = unhooked[tbl][name]
	tbl[name] = function(...) original(...); fn(...) end
end
GamepadMode = {
	IsLeftModifierDown = function() return false end,
	IsRightModifierDown = function() return state.rightTrigger or false end,
	IsTargetingModifierDown = function() return state.targetModifier or false end,
	IsHUDBindingModifierDown = function() return state.hudModifier or false end,
	RegisterTargetModifierStateChanged = function(fn, owner) state.onModifier = function() fn(owner) end end,
	RegisterTargetModifierStateCancelled = function() end,
	RegisterInputModifierStateChangeCallback = function(fn, owner) state.onHudModifier = function() fn(owner) end end,
	OnCrossBarModifierChanged = function() state.onBar() end,
}
-- The bars answer for an open menu, except in Edit Mode, which they keep to themselves.
local topBar = { IsActionBarUsable = function() return not state.padMenu end, Right = {} }
local anotherBar = {}
GamepadMainActionBarFrame = { PageUnit = { PageTracker = {},
	RegisterActiveActionBarUpdatedCallback = function(_, fn, owner) state.onBar = function() fn(owner) end end,
	GetActiveBar = function() return (state.rightTrigger or state.petBar) and anotherBar or topBar end }, GetActionBars = function() return { topBar = topBar } end }
GetPhysicalScreenSize = function() return 1280, 800 end
debugprofilestop = function() return 0 end
GetFramerate, Screenshot = function() return 60 end, function() end
issecurevariable = function() return true end
-- A zero delay runs on the next frame, as in the client; a longer timer comes due only when a spec waits (Wait).
C_Timer = { After = function(delay, fn)
	if delay == 0 then
		table.insert(state.nextFrame, fn)
	else
		state.timers = state.timers or {}
		table.insert(state.timers, { due = (state.now or 1000) + delay, fn = fn })
	end
end }
strsplit = function(sep, text)
	local parts = {}
	for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do parts[#parts + 1] = part end
	return unpack(parts)
end
C_GamePad = { IsEnabled = function() return state.gamepad or false end, GetActiveDeviceID = function() return 1 end }
InputUtil = { IsGamepadUIEnabled = function() return state.gamepad or false end }
GetLocale = function() return "enUS" end
geterrorhandler = function() return error end
EventRegistry = { callbacks = {} }
-- Blizzard's options panel: its show is hooked, and its hide arrives through EventRegistry.
SettingsPanel = { HookScript = function(_, script, fn) if script == "OnShow" then state.settingsShown = fn end end }
-- Every registered callback runs, as in the client; the kit listens to the panel's hide too.
EventRegistry.owners = {}
function EventRegistry:RegisterCallback(name, fn, owner)
	local owners = self.owners[name] or {}
	self.owners[name] = owners
	owners[owner or {}] = fn
	self.callbacks[name] = function(...) for _, each in pairs(owners) do each(...) end end
end
GetBuildInfo = function() return "1.60.1", "71139", "", 16001 end
date = os.date
GetSubZoneText = function() return "" end
UnitName = UnitName or function() return "Jig" end
ScriptErrorsFrame = {}
C_AddOns = { IsAddOnLoaded = function(name) return name == state.otherAddon end, GetAddOnMetadata = function(_, field) return field == "Version" and state.version or "Tackletron" end }
C_KeyBindings = { GetBindingIndex = function() return 1 end }
GetBindingName = function(a) return a end
GameTooltip_Hide, GameTooltip_SetTitle = inert, inert
GameTooltip_AddBlankLineToTooltip, GameTooltip_AddHighlightLine, GameTooltip_AddNormalLine = inert, inert, inert
GameTooltip_AddErrorLine, GameTooltip_AddColoredLine, GameTooltip_AddInstructionLine = inert, inert, inert
UISpecialFrames = {}
-- Cooldown numbers read through Blizzard's cache; a change calls each registered function.
CVarCallbackRegistry = { callbacks = {},
	GetCVarValueBool = function(_, name) return GetCVar(name) ~= "0" and GetCVar(name) ~= nil end,
	GetCVarNumberOrDefault = function(_, name) return tonumber(GetCVar(name)) or 0 end,
	RegisterCallback = function(self, name, fn) self.callbacks[name] = fn end }
SlashCmdList = {}
CreateColor = function(r, g, b) return { r = r, g = g, b = b } end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text, r) state.chat, state.chatRed = text, r end }
ChatTypeInfo = { SYSTEM = {}, MONSTER_SAY = { r = 0.9, g = 0.8, b = 0.7 } }
RAID_CLASS_COLORS = { SHAMAN = { r = 0, g = 0.44, b = 0.87 } }
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
-- Runs at once when the data is loaded; state.spellLoad holds what waits for it.
Spell = { CreateFromSpellID = function(_, id)
	return {
		GetSpellSubtext = function() return not state.spellLoading and C_Spell.GetSpellSubtext(id) or "" end,
		ContinueOnSpellLoad = function(_, fn) assert(id, "Usage: NonEmptySpell:ContinueOnLoad(callbackFunction)") if state.spellLoading then state.spellLoad = fn else fn() end end,
	}
end }
Item = { CreateFromItemID = function()
	return { ContinueOnItemLoad = function(_, fn) if state.itemLoading then state.itemLoad = fn else fn() end end }
end }
-- An Expert angler: the first three Fishing rank spells are known.
C_SpellBook = { IsSpellKnown = function(id, bank) return bank == 0 and not state.noFishing and (id == 7620 or id == 7731 or id == 7732) end }
-- The client gives bit as a global and PUC Lua 5.1 has none; Core only needs bor on small flag sets.
bit = {
	bor = function(a, b)
		local out, place = 0, 1
		while a > 0 or b > 0 do
			if a % 2 == 1 or b % 2 == 1 then
				out = out + place
			end
			a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
		end
		return out
	end,
}
Enum = { SpellBookSpellBank = { Player = 0 }, BindingContext = { GamepadModeInGameCore = 9 }, WeaponSlot = { MainHand = 0 }, SoftTargetEnableFlags = { Kbm = 2 }, ItemClass = { Weapon = 2, Consumable = 0 }, ItemWeaponSubclass = { Fishingpole = 20 }, UIMapType = { Continent = 2, Zone = 3 } }
INVSLOT_MAINHAND, INVSLOT_OFFHAND, BACKPACK_CONTAINER, NUM_BAG_SLOTS = 16, 17, 0, 4
ALWAYS, NEVER, SHOW = "Always", "Never", "Show"
ERR_FISH_ESCAPED = "Your fish got away!"
SPELL_FAILED_LOW_CASTLEVEL = "Skill not high enough"
GetGameMessageInfo = function(messageType) if messageType == 418 then return "ERR_FISH_ESCAPED" end end
NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end, GetRGB = function() return 1, 0.82, 0 end }
HIGHLIGHT_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end, GetRGB = function() return 1, 1, 1 end }
BUFF_DURATION_WARNING_TIME, BUFF_WARNING_TIME, DEFAULT_AURA_DURATION_FONT = 90, 31, "GameFontNormalSmall"
LOW, strlower = "Low", string.lower
QuestDifficultyColors = { impossible = { r = 1, g = 0.1, b = 0.1 }, verydifficult = { r = 1, g = 0.5, b = 0.25 } }
SecondsToTimeAbbrev = function(seconds)
	if seconds >= 60 then return "%d m", math.ceil(seconds / 60) end
	return "%d s", math.floor(seconds)
end
InCombatLockdown = function() return state.combat end
RegisterStateDriver = function(_, name, rule) state.drivers = state.drivers or {} state.drivers[name] = rule end
SecureHandlerWrapScript = function(frame, _, header, pre, post)
	state.wraps = state.wraps or {}
	state.wraps[frame] = { frame = frame, header = header, pre = pre, post = post }
	if frame:GetName() == "TackletronButton" then
		state.wrap = state.wraps[frame]
	end
end
RunNextFrame = function(fn) table.insert(state.nextFrame, fn) end
tostringall = function(...)
	local out = {}
	for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
	return unpack(out, 1, select("#", ...))
end
-- CVars: saved values plus temporary ones on top, which a reload keeps and RemoveTempCVar drops.
GetCVar = function(n) local t = state.temp[n] if t ~= nil then return t end return state.cvars[n] end
GetCVarDefault = function(n) return state.cvars[n] end
GetCVarBool = function(n) return GetCVar(n) == "1" end
C_CVar = {
	GetCVar = GetCVar,
	SetTempCVar = function(n, v) state.temp[n] = tostring(v) end,
	-- Refused in combat for a secure CVar, as the soft-target ones are (UNVERIFIED in game).
	RemoveTempCVar = function(n) if not (state.combat and n:find("^SoftTarget")) then state.temp[n] = nil end end,
	SetCVar = function(n, v) state.cvars[n] = tostring(v) end,
	-- The sixth value says whether combat locks it.
	GetCVarInfo = function(n) return GetCVar(n), state.cvars[n], false, false, false, n:find("^SoftTarget") ~= nil, false end,
}
GetBindingKey = function(action, _, context)
	local keys = {}
	local bindings = context == 9 and state.padBindings or state.bindings
	for key, a in pairs(bindings or {}) do
		-- An override hides the key it stands on.
		if a == action and not state.overrides[key] then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	return unpack(keys)
end
-- The saved binding; overrides count only when asked for.
GetBindingAction = function(key, checkOverride) return checkOverride and state.overrides[key] or state.bindings[key] or "" end
GetBindingText = function(k) return k end
IsBindingForGamePad = function(k) return k:find("PAD", 1, true) ~= nil end
InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key)
	return (key == "PAD2" or key == "PAD3" or key == "PAD4" or key == "PADDUP" or key == "PADDLEFT" or key == "PADDRIGHT") and { "gamepad-xbox1-buttonx-normal" } or nil end,
	GetNormalActiveInputIconButtonTexture = function() return "gamepad-xbox1-buttonx-normal" end }
CreateAtlasMarkup = function(atlas) return "|A:" .. atlas .. "|a" end
-- Each frame's overrides are its own: the last written wins, and clearing it uncovers another frame's. A write raises no
-- event, as in the client (docs/design.md, "Controller buttons").
-- rebound counts every write of a key, as a write under a held key may lose its release.
local function Override(frame, key, action)
	local owners = state.overrideOwners[key] or {}
	state.overrideOwners[key] = owners
	for i = #owners, 1, -1 do
		if owners[i].frame == frame then table.remove(owners, i) end
	end
	if action then table.insert(owners, { frame = frame, action = action }) end
	state.overrides[key] = owners[1] and owners[#owners].action
end
SetOverrideBinding = function(frame, _, key, action) -- no action clears the key
	state.rebound = state.rebound or {}
	state.rebound[key] = (state.rebound[key] or 0) + 1
	Override(frame, key, action)
end
SetOverrideBindingClick = function(frame, _, key, name) SetOverrideBinding(frame, true, key, "CLICK " .. name) end
ClearOverrideBindings = function(frame)
	for key in pairs(state.overrideOwners) do Override(frame, key, nil) end
end
IsKeyDown = function(key) return state.down ~= nil and state.down[key] or false end
CreateKeyChordStringUsingMetaKeyState = function(key) return (IsKeyDown("CTRL") and "CTRL-" or "") .. key end
GetCurrentKeyBoardFocus = function() return state.typing end
tContains = function(list, value) for _, each in ipairs(list) do if each == value then return true end end return false end
tCompare = function(a, b)
	for key, value in pairs(a) do if b[key] ~= value then return false end end
	for key in pairs(b) do if a[key] == nil then return false end end
	return true
end
UnitExists = function(unit) return state.units and state.units[unit] ~= nil end
UnitIsGameObject = function() return state.softObject or false end
-- With no cursor the texture keeps the art it had.
SetUnitCursorTexture = function(texture, unit)
	local art = unit == "softinteract" and state.cursor or nil
	if art then texture.GetTexture = function() return art end end
	return art ~= nil
end
UnitIsInInteractRange = function() return true end
UnitHasLootInteraction = function() return false end
UnitIsUnit = function() return false end
UnitIsInteractable = function(unit) return state.units and state.units[unit] == "npc" end
UnitCanAttack = function(_, unit) return state.units and state.units[unit] == "enemy" end
C_PetInfo = { IsPetOrderMoveToPending = function() return false end }
UnitGUID = function(unit) return unit == "softinteract" and state.soft or nil end
UnitChannelInfo = function() if state.channel then return "Fishing", nil, nil, nil, nil, nil, nil, state.channel end end
C_Spell = { GetSpellName = function(id) return (id == 7620 or id == 7731) and "Fishing" or nil end,
	GetSpellSubtext = function(id) return ({ [7620] = "Apprentice", [7731] = "Journeyman", [7732] = "Expert", [18248] = "Artisan" })[id] end,
	GetSpellTexture = function() return "fishing icon" end }
-- An empty slot returns no value at all, not nil, as the client does.
GetInventoryItemID = function(_, slot)
	if state.equipped[slot] then
		return state.equipped[slot]
	end
end
C_Item = {
	GetItemSubClassInfo = function(class, sub) return class == 2 and sub == 20 and "Fishing Pole" or nil end,
	EquipItemByName = function(item, slot)
		state.equips = state.equips or {}
		table.insert(state.equips, item .. ">" .. slot)
	end,
	GetWeaponEnchantInfo = function(slot)
		return slot == 0 and state.lureOn and { { hasEnchant = true, enchantIconID = 136243 } } or {}
	end,
	GetItemNameByID = function(id) return id == 6529 and "Shiny Bauble" or nil end,
	GetItemInfo = function(id)
		local name = id == 6529 and "Shiny Bauble" or id == 6533 and "Aquadynamic Fish Attractor"
		if name then return name, ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(id, name) end
	end,
	GetItemInfoInstant = function(id) local i = items[id] return id, nil, nil, nil, nil, i and i[1], i and i[2] end,
	GetItemCount = function(id) for _, bag in pairs(state.bags) do for _, i in pairs(bag) do if i == id then return 1 end end end return 0 end,
	GetItemIconByID = inert,
}
C_Container = {
	GetContainerNumSlots = function(bag) return state.bags[bag] and 4 or 0 end,
	GetContainerItemID = function(bag, slot) return state.bags[bag] and state.bags[bag][slot] end,
	-- The free slots and the bag's type: 0 holds anything, a quiver is 1.
	GetContainerNumFreeSlots = function(bag)
		local free = state.freeSlots and state.freeSlots[bag] or { 0, 0 }
		return free[1], free[2]
	end,
	-- A clam's loot opens and closes a window of its own, and its meat reaches the bags.
	UseContainerItem = function(bag, slot)
		state.used = (state.used or "") .. bag .. ":" .. slot .. " "
		state.bags[bag][slot] = nil
		for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED", "BAG_UPDATE_DELAYED" }) do Fire(event) end
	end,
}
GetCursorInfo = function() end
C_SkillInfo = { GetSkillLineInfoByID = function(id)
	return id == 356 and { rank = state.rank or 60, modifier = state.modifier or 0 } or nil
end }
IsFishingLoot = function() return state.fishingLoot or false end
C_MapExplorationInfo = { GetExploredAreaIDsAtPosition = function() return state.area and { state.area } or nil end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function()
	return state.lureOn and { remainingTimeMs = state.lureMs or 600000 } or nil
end }
UnitLevel = function() return state.level or 20 end
UnitClass, UnitRace = function() return "Warrior", "WARRIOR", 1 end, function() return "Gnome", "Gnome", 7 end
GetProfessions, GetProfessionInfo = function() end, function() end
IsInInstance = function() return false end
-- A cast the client hides is a value that is there and can't be read.
UnitCastingInfo = function() if state.hiddenCast then return inert end end
IsPlayerMoving = function() return state.moving or false end
IsMounted, IsSwimming, UnitOnTaxi = function() return false end, function() return false end, function() return false end
SpellIsTargeting = function() return false end
GetTime = function() return state.now or 1000 end
IsLoggedIn = function() return true end
GetServerTime = os.time
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return id == 1249521 and state.fed or nil end }
CooldownFrame_Set = function(cooldown, start, duration) cooldown.start, cooldown.duration = start, duration end
CooldownFrame_Clear = function(cooldown) cooldown.start, cooldown.duration = nil, nil end
C_Map = { GetAreaInfo = function(id) return "Area " .. id end, GetMapInfo = function(id) return { name = "Map " .. tostring(id), mapType = id == 1415 and 2 or 3 } end, GetPlayerMapPosition = function() return state.area and { GetXY = function() return 0.5, 0.5 end } or nil end, GetBestMapForUnit = function() return state.map end }

-- Load the addon as the client does: TOC order, shared namespace.
local ns = {}
local function Load()
	LibStub = nil -- a login starts with no libraries; kept ones would hold the last login's module record
	EventRegistry.owners = {} -- nor with the last login's callbacks
	local debugBlock = false
	for line in io.lines(repo .. "/Tackletron.toc") do
		if line:find("debug@", 1, true) then
			debugBlock = line == "#@debug@"
		-- A tagged version ships without the debug block, as the packager leaves it.
		elseif line:match("%.lua$") and not (debugBlock and state.version) then
			assert(loadfile(repo .. "/" .. line:gsub("\\", "/")))("Tackletron", ns)
		end
	end
	TackletronDB, TackletronCharDB = TackletronDB or {}, TackletronCharDB or {}
	for _, fn in ipairs(state.loaded) do
		fn()
	end
	state.loaded = {}
	Fire("PLAYER_LOGIN")
	FlushFrame()
end
Load()

-- A new player: no saved data, a fresh client, a login.
local function Fresh()
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
end

local function Press(key)
	local action = KeyAction(key)
	if action == "CLICK TackletronButton:LeftButton" or action == "CLICK TackletronButton" then
		local button = TackletronButton
		-- Cast on Key Down is on: the press acts, the release only clears.
		button.scripts.PreClick(button, "LeftButton", true)
		return "macro", button.attributes.macrotext
	end
	return action
end

local function StartChannel()
	state.channel = 7620
	Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
end

local function StopChannel()
	state.channel = nil
	Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
end

-- Stops the channel, which the game announces with its stop event.
SpellStopCasting = function()
	if state.channel then
		StopChannel()
		return true
	end
end

local function EquipPole()
	-- What was in hand goes to the bags, as in the client.
	state.bags[1] = { [1] = state.equipped[16] ~= 6256 and state.equipped[16] or nil, [2] = state.equipped[17] }
	state.equipped[16], state.equipped[17] = 6256, nil
	Fire("PLAYER_EQUIPMENT_CHANGED", 17)
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	FlushFrame()
end

-- What F does in each situation, with no Tackletron key bound.
do
	local function Npc() state.soft = "Creature-0-1-2-3-4-5"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end
	local function Bobber() state.soft = "GameObject-0-1-2-3-35591-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end
	local rows = {
		{ "pole off: F is left alone", function() end, nil },
		{ "pole on, nothing in reach: F fishes", function() EquipPole() end, "macro" },
		{ "pole on, NPC in reach: F still fishes", function()
			state.units = { softinteract = "npc" }; EquipPole(); Npc() end, "macro" },
		{ "Interact bound to E, NPC in reach: E is left to the game, to talk", function()
			state.bindings.E = "INTERACTTARGET"; state.units = { softinteract = "npc" }; EquipPole(); Npc() end, "INTERACTTARGET", "E" },
		{ "line out, bobber not targeted: F does nothing", function() EquipPole(); StartChannel() end, "CLICK TackletronGuardButton" },
		{ "line out, bobber targeted: F hooks", function() EquipPole(); StartChannel(); Bobber() end, "INTERACTTARGET" },
		-- Any game object counted as the bobber, so a chest or herb in reach took the hook press.
		{ "line out, another game object targeted: F does nothing", function()
			EquipPole(); StartChannel(); state.soft = "GameObject-0-1-2-3-1617-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end,
			"CLICK TackletronGuardButton" },
		{ "line in again: F fishes", function() EquipPole(); StartChannel(); StopChannel() end, "macro" },
		{ "own key G bound, pole on: F is left alone", function() state.bindings.G = "CLICK TackletronButton:LeftButton"; EquipPole() end, nil },
	}
	for _, row in ipairs(rows) do
		Fresh()
		row[2]()
		check(row[1], Press(row[4] or "F") == row[3])
	end
end

-- The next step a press takes.
do
	Fresh()
	state.bindings.G = "CLICK TackletronButton:LeftButton"
	local _, macro = Press("G")
	check("no pole in hand: the key equips the pole from its bag slot", macro == "/equipslot 16 0 1")
	-- Big Iron Fishing Pole needs level 25 and Fishing 100: until then the key and Quick Equip take the basic pole.
	state.bags[0][3] = 6367
	state.level, state.rank = 10, 60
	Fire("BAG_UPDATE_DELAYED")
	_, macro = Press("G")
	check("a better pole the character can't use yet: the key equips the one it can",
		macro == "/equipslot 16 0 1" and ns.PoleInBags() == 6256, tostring(macro))
	state.level, state.rank = 25, 100
	Fire("SKILL_LINES_CHANGED")
	_, macro = Press("G")
	check("once the character can use it: the key equips the better pole",
		macro == "/equipslot 16 0 3" and ns.PoleInBags() == 6367, tostring(macro))
	-- Item level 20 to the Big Iron's 30, but +35 Fishing to its +20.
	state.bags[0][4], state.rank = 19970, 300
	Fire("BAG_UPDATE_DELAYED")
	_, macro = Press("G")
	check("a pole of a lower item level with more Fishing: the key equips it", macro == "/equipslot 16 0 4", tostring(macro))
	state.bags[0][3], state.bags[0][4], state.level, state.rank = nil, nil, nil, nil
	Fire("BAG_UPDATE_DELAYED")
	EquipPole()
	_, macro = Press("G")
	check("pole in hand: the key casts", macro == "/cast Fishing")
	state.chat = nil
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	check("a fish got away: chat says a lure goes on next",
		state.chat and state.chat:find("clicks rapidly. Escape detected! Anti-escape countermeasures activated, lure application imminent!", 1, true) ~= nil)
	state.chat = nil
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	check("a second escape before the lure goes on says nothing more", state.chat == nil)
	_, macro = Press("G")
	check("after a fish got away: the lure's square is highlighted and the key applies the lure, then the pole",
		macro == "/use item:6529\n/use 16" and ns.lureSquare.highlighted)
	ns.db.lureMode = ns.LURE_NEVER
	_, macro = Press("G")
	ns.RefreshButton()
	check("lures set to never: the key casts; the lure's square stays highlighted, with no corner marks",
		macro == "/cast Fishing" and ns.lureSquare.highlighted and ns.lureSquare.autoMarks == false)
	ns.lureSquare.scripts.PostClick(ns.lureSquare, "LeftButton")
	state.chat = nil
	ns.lureSquare.scripts.PostClick(ns.lureSquare, "RightButton")
	check("right-click on the lure steps never to always, lights on, and says so in chat: the gear, the name in the shaman color, the action, in the family's teal",
		ns.db.lureMode == ns.LURE_ALWAYS and ns.lureSquare.autoOn == true and state.chat == "|TInterface\\WorldMap\\GEAR_64GREY:0|t Boltgrip's |cff178adeTackletron|r whirs and clicks. Lure feeder armed! A lure for every cast!" and math.abs(state.chatRed - 0x5B / 255) < 1e-9)
	ns.lureSquare.scripts.PostClick(ns.lureSquare, "RightButton")
	check("right-click again: when fish get away, corner marks without lights",
		ns.db.lureMode == ns.LURE_NEEDED and ns.lureSquare.autoMarks == true and ns.lureSquare.autoOn == false)
	-- Logging in with the row shown sent 134 of these in one frame, each a full refresh: a 42 ms frame (Deck, 2026-11-28).
	local refreshes, refresh = 0, ns.RefreshButton
	ns.RefreshButton = function() refreshes = refreshes + 1; refresh() end
	for _ = 1, 134 do Fire("UNIT_INVENTORY_CHANGED", "player") end
	FlushFrame()
	ns.RefreshButton = refresh
	check("a burst of inventory changes in one frame: one refresh", refreshes == 1)
	state.lureOn = true
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	state.lureOn = false
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	_, macro = Press("G")
	local wornOff = macro == "/cast Fishing" and not ns.lureSquare.highlighted
	ns.db.lureMode = ns.LURE_ALWAYS
	_, macro = Press("G")
	ns.RefreshButton()
	check("lures set to always: the key applies one with no fish lost, and the square is highlighted",
		macro == "/use item:6529\n/use 16" and ns.lureSquare.highlighted)
	ns.db.lureMode = ns.LURE_NEEDED
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	_, macro = Press("G")
	check("lure worn off: the key casts and nothing is highlighted until another fish gets away, then it applies one",
		wornOff and macro == "/use item:6529\n/use 16")
end

-- When Auto puts a lure on.
do
	local function Next(map, rank, before)
		Fresh()
		state.bindings.G = "CLICK TackletronButton:LeftButton"
		state.map, state.rank = map, rank
		EquipPole()
		if before then before() end
		ns.RefreshButton()
		local _, macro = Press("G")
		local lure = macro:find("^/use item:%d+\n/use 16$") ~= nil
		if lure ~= (ns.lureSquare.highlighted and true or false) then
			return "the key and the highlight disagree"
		end
		return lure and "lure" or "cast"
	end
	local function Escape() Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED) end
	local function Refuse()
		Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
		Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	end
	-- Stranglethorn takes casts from 126 and Jaguero Isle in it from 201; the Shiny Bauble adds 25. Map 9999 has no known
	-- level.
	for _, case in ipairs({
		{ "casts refused at 110 and the lure makes them land", 1434, 110, nil, "lure" },
		{ "casts refused at 90, too low for the lure as well", 1434, 90, nil, "cast" },
		{ "a fish got away in a dungeon, which has no map", nil, 60, Escape, "lure" },
		-- The mark of an escape covered the whole map and outlived the skill it came at.
		{ "a fish got away on Jaguero Isle at 230, then the mainland, where none can", 1434, 230,
			function() state.area = 297; Escape(); state.area = nil end, "cast" },
		{ "a fish got away on the mainland at 150, then Jaguero Isle, which refuses 175 too", 1434, 150,
			function() Escape(); state.area = 297 end, "cast" },
		-- From 126 or from 201, for all that was seen.
		{ "casts refused where the lure may not be enough", 9999, 110, Refuse, "cast" },
		-- From 126 or from 201 again, and the lure's 225 is enough for both, though fish get away in only one.
		{ "casts refused at 125 where one landed at 225 with the lure", 9999, 225, function()
			StartChannel(); StopChannel()
			state.rank, state.bags[0][2] = 125, 6533
			Refuse()
		end, "lure" },
		{ "the pole off and on with its lure running, then the lure ends", 1429, 60, function()
			state.lureOn = true
			Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
			Escape()
			state.equipped[16] = 1001
			Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
			state.equipped[16] = 6256
			Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
			state.lureOn = false
			Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
		end, "lure" },
	}) do
		local got = Next(case[2], case[3], case[4])
		check(case[1] .. ": the key " .. (case[5] == "lure" and "applies the lure" or "casts"), got == case[5], got)
	end
end

-- A press in combat, where the step can't be picked, does nothing.
do
	Fresh()
	state.bindings.G = "CLICK TackletronButton:LeftButton"
	Press("G") -- equips the pole
	TackletronButton.scripts.PostClick(TackletronButton)
	state.combat = true
	local _, macro = Press("G")
	check("in combat after an equip press: the key does nothing", macro == "")
end

-- The line tells of a fight that found the pole on. One put on in the middle of a fight is the player's own doing.
do
	Fresh()
	TackletronDB.autoSwapInCombat, TackletronDB.quietWhileFishing = false, false -- its line would come after
	Fire("PLAYER_REGEN_DISABLED")
	state.combat, state.chat = true, nil
	EquipPole()
	check("a pole put on in the middle of a fight: chat says nothing of the fight",
		not (state.chat and state.chat:find("Hostile contact", 1, true)), tostring(state.chat))
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	Fire("PLAYER_REGEN_DISABLED")
	check("the next fight, the pole still on: chat says to press",
		state.chat and state.chat:find("Press to retract pole!", 1, true) ~= nil)
end

-- Combat with the pole in hand: one chat line.
do
	Fresh()
	TackletronDB.autoSwapInCombat = false -- the fallback path: the key
	EquipPole()
	state.chat = nil
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	check("combat starts with the pole on and the swap waiting for the key: chat says to press, once",
		state.chat and state.chat:find("starts whirring and beeping. Hostile contact detected! Press to retract pole!", 1, true) ~= nil)
	state.chat = nil
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	state.equipped[16] = 6256
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("the pole back on in the same fight: chat stays quiet", state.chat == nil)
end

-- The dismiss square puts back what was in hand before the pole, however the pole went on.
do
	Fresh()
	EquipPole() -- by hand: off hand changes first, then main hand
	ns.RefreshButton()
	check("the dismiss square after a hand equip is ready before any click, for combat: sword and shield come back",
		TackletronDismissButton.attributes.macrotext == "/equipslot 16 item:1001\n/equipslot 17 item:1002")
	StartChannel()
	check("dismiss with the line out: the cast stops first",
		ns.WeaponsMacro() == "/stopcasting\n/equipslot 16 item:1001\n/equipslot 17 item:1002")
end

-- Riding from pool to pool took the pole off at each one.
do
	Fresh()
	EquipPole(); StartChannel()
	state.equips = nil
	state.mounted = true
	Fire("PLAYER_MOUNT_DISPLAY_CHANGED"); StopChannel(); FlushFrame()
	check("mounting with the line out: the pole stays on", state.equips == nil)
end

-- A dungeon hides the bobber's GUID, and a loading screen can swallow the line's end.
do
	Fresh()
	EquipPole(); StartChannel()
	local secret = {}
	issecretvalue = function(value) return value == secret end
	state.soft = secret; Fire("PLAYER_SOFT_INTERACT_CHANGED")
	check("the line out, a hidden creature targeted: the key does nothing", KeyAction("F") == "CLICK TackletronGuardButton", KeyAction("F"))
	state.softObject = true; Fire("PLAYER_SOFT_INTERACT_CHANGED")
	check("the line out, a hidden game object targeted: the key hooks it", KeyAction("F") == "INTERACTTARGET", KeyAction("F"))
	-- Any hidden object was taken for the bobber, a herb beside the water too.
	for _, case in ipairs({
		{ "a herb", "Cursor Crosshair_UnableGatherHerbs_64", "CLICK TackletronGuardButton" },
		{ "a mailbox", "Cursor Crosshair_Mail_64", "CLICK TackletronGuardButton" },
		{ "no cursor read", nil, "INTERACTTARGET" },
		{ "the bobber's cursor", "Cursor Crosshair_Interact_64", "INTERACTTARGET" },
		{ "the bobber's cursor in another size, out of reach", "Cursor Crosshair_UnableInteract_128", "INTERACTTARGET" },
	}) do
		state.cursor = case[2]; Fire("PLAYER_SOFT_INTERACT_CHANGED")
		check("the line out, a hidden game object with " .. case[1] .. ": the key " .. (case[3] == "INTERACTTARGET" and "hooks it" or "does nothing"),
			KeyAction("F") == case[3], KeyAction("F"))
	end
	state.cursor = nil
	issecretvalue = function() return false end
	state.soft, state.softObject, state.channel = nil, nil, nil
	Fire("PLAYER_ENTERING_WORLD", false, false); FlushFrame()
	check("a loading screen ends the line with no stop event: the key fishes again",
		KeyAction("F") == "CLICK TackletronButton", KeyAction("F"))
end

-- Channel CVars: raised for the cast, put back after.
do
	Fresh()
	state.cvars.SoftTargetInteract = "1" -- gamepad only
	EquipPole(); StartChannel()
	local during = GetCVar("SoftTargetInteract") == "3" and GetCVar("SoftTargetIconGameObject") == "1"
	StopChannel()
	local afterCast = GetCVar("SoftTargetInteract") == "3" and GetCVar("SoftTargetIconGameObject") == "0"
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	local poleOff = GetCVar("SoftTargetInteract") == "1" and state.temp.SoftTargetInteract == nil
		and state.temp.SoftTargetIconGameObject == nil
	check("interact on while the pole is on, bobber icon for the cast, all temporary values gone with the pole",
		during and afterCast and poleOff)
end

-- A bobber past the default 10 yards, or off to one side, was never soft-targeted, so the key could not hook it.
do
	Fresh()
	state.cvars.SoftTargetInteractRange, state.cvars.SoftTargetInteractArc = "10.000000", "0"
	EquipPole(); StartChannel()
	local during = tonumber(GetCVar("SoftTargetInteractRange")) == 20 and tonumber(GetCVar("SoftTargetInteractArc")) == 1
	StopChannel()
	check("line out: interact reaches 20 yards and the whole front; line in: the player's own reach again", during
		and state.temp.SoftTargetInteractRange == nil and state.temp.SoftTargetInteractArc == nil)
end

-- Another addon's wider arc could put a person beside the player under the key in place of the bobber.
do
	Fresh()
	state.cvars.SoftTargetInteractArc = "0"
	EquipPole()
	ns.toolkit:HoldCVar({ addon = "OtherAddon" }, "SoftTargetInteractArc", 2)
	local before = tonumber(GetCVar("SoftTargetInteractArc"))
	StartChannel()
	local during = tonumber(GetCVar("SoftTargetInteractArc"))
	StopChannel()
	local after = tonumber(GetCVar("SoftTargetInteractArc"))
	check("another addon holds the interact arc at 2: 1 while the line is out, 2 again once it is in",
		before == 2 and during == 1 and after == 2, ("%s, %s, %s"):format(tostring(before), tostring(during), tostring(after)))
end

-- A selected NPC in reach was picked in place of the bobber, so the key did nothing for the whole cast.
do
	Fresh()
	state.cvars.SoftTargetMatchLocked = "1"
	EquipPole(); StartChannel()
	local during = tonumber(GetCVar("SoftTargetMatchLocked"))
	StopChannel()
	check("line out: the pick does not follow the selected target; line in: the player's own setting again",
		during == 0 and state.temp.SoftTargetMatchLocked == nil, tostring(during))
end

-- A reload in a fight with the line out left reach 20 until the game closed: the next load never knew the claim.
do
	Fresh()
	state.cvars.SoftTargetInteractRange = "10.000000"
	EquipPole(); StartChannel()
	state.combat = true
	Fire("PLAYER_LOGOUT")
	state.frames = {}
	ns = {}; Load()
	Fire("PLAYER_ENTERING_WORLD", false, true)
	state.combat = false
	StopChannel()
	state.equipped[16] = 1001
	Fire("PLAYER_REGEN_ENABLED")
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	FlushFrame()
	check("reload mid-fight with the line out: after the fight, the pole off gives the player's own reach back",
		state.temp.SoftTargetInteractRange == nil)
end

-- Switching to a controller with the line out: Blizzard's pad reach was removed as if it were Tackletron's.
do
	Fresh()
	EquipPole(); StartChannel()
	state.gamepad = true
	C_CVar.SetTempCVar("SoftTargetInteractRange", "20") -- Blizzard_Gamepad/Core.lua, before Tackletron's transition handler
	Fire("CVAR_UPDATE", "SoftTargetInteractRange", "20")
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("switching to a controller with the line out: the pad keeps Blizzard's reach of 20",
		state.temp.SoftTargetInteractRange == "20")
end

-- Another addon setting the same temporary value replaces Tackletron's; it is asked for again.
do
	Fresh()
	state.cvars.SoftTargetInteract = "1"
	EquipPole()
	C_CVar.SetTempCVar("SoftTargetInteract", "1")
	Fire("CVAR_UPDATE", "SoftTargetInteract", "1")
	check("another addon sets the temporary interact value: Tackletron sets it again while the pole is on",
		GetCVar("SoftTargetInteract") == "3")
end

-- Sound: lower with the pole, back without; a reload doesn't compound.
do
	Fresh()
	EquipPole()
	FlushFrame()
	FlushFrame()
	check("pole on: music, ambience, dialog at 20%, effects untouched",
		tonumber(GetCVar("Sound_MusicVolume")) == 0.1 and tonumber(GetCVar("Sound_AmbienceVolume")) == 0.1
			and tonumber(GetCVar("Sound_DialogVolume")) == 0.2 and GetCVar("Sound_SFXVolume") == "1")
	Fire("PLAYER_LOGOUT") -- a reload logs out first (PLAYER_LOGOUT fires on /reload), then drops every frame
	state.frames = {}
	ns = {}; Load()
	check("reload with the pole on: still 20% of the saved volume, not 20% of 20%",
		tonumber(GetCVar("Sound_MusicVolume")) == 0.1)
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("pole off: saved volumes back",
		GetCVar("Sound_MusicVolume") == "0.5" and GetCVar("Sound_AmbienceVolume") == "0.5")
	for _, case in ipairs({
		{ "the pole off", function() state.equipped[16] = 1001; Fire("PLAYER_EQUIPMENT_CHANGED", 16) end },
		{ "the options open", function() state.settingsShown() end },
	}) do
		state.equipped[16] = 6256
		Fire("PLAYER_EQUIPMENT_CHANGED", 16)
		case[2]()
		FlushFrame()
		check(case[1] .. " before the first volume is lowered: all three stay the player's",
			not (state.temp.Sound_MusicVolume or state.temp.Sound_AmbienceVolume or state.temp.Sound_DialogVolume))
	end
end

-- The first lowering says so once, never again.
do
	Fresh()
	state.chat = nil
	EquipPole()
	local first = state.chat and state.chat:find("Splash amplification modulator enabled!", 1, true) ~= nil
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	state.chat = nil
	EquipPole()
	check("other sounds lowered: said the first time only", first and state.chat == nil)
end

-- Music, ambience and dialog already at 0: nothing was lowered, so nothing is said and the line is kept for later.
do
	Fresh()
	state.cvars.Sound_MusicVolume, state.cvars.Sound_AmbienceVolume, state.cvars.Sound_DialogVolume = "0", "0", "0"
	state.chat = nil
	EquipPole()
	local silent = state.chat == nil and not TackletronDB.soundTold
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	state.cvars.Sound_MusicVolume = "0.5"
	state.chat = nil
	EquipPole()
	check("every volume already 0: the pole says nothing of lowering, and says it once a volume can be lowered",
		silent and state.chat and state.chat:find("Surrounding noise dampened until the pole is stowed!", 1, true) ~= nil)
end

-- A slider moved in Blizzard's options while Tackletron's volume stood did not take (Mac, 2026-12-04), so the
-- player's own volumes stand while the panel is open.
do
	Fresh()
	EquipPole()
	local lowered = tonumber(GetCVar("Sound_MusicVolume")) == 0.1
	state.chat = nil
	state.settingsShown()
	local own = GetCVar("Sound_MusicVolume") == "0.5"
	local told = state.chat and state.chat:find("Surrounding noise no longer dampened!", 1, true) ~= nil
	state.cvars.Sound_MusicVolume = "0.8"
	EventRegistry.callbacks["SettingsPanel.OnHide"]()
	FlushFrame()
	check("options open with sound lowered: the player's volumes stand and it is said; on close, lowered again",
		lowered and own and told and math.abs(tonumber(GetCVar("Sound_MusicVolume")) - 0.16) < 0.0001, GetCVar("Sound_MusicVolume"))
end

-- Blizzard's options panel answers a lowered volume's CVAR_UPDATE by saving it through the Audio slider, snapped to
-- 5% (Blizzard_SettingsPanel.lua, Blizzard_SettingControls.lua; Mac, 2026-12-04): 0.9 became 0.2, then 0.05.
do
	Fresh()
	EquipPole()
	state.cvars.Sound_MusicVolume = "0.1" -- the slider saved the lowered value
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("the pole comes off after Blizzard's slider saved a lowered volume: the player's own volume is back",
		GetCVar("Sound_MusicVolume") == "0.5", GetCVar("Sound_MusicVolume"))
end

-- A fight ending with the pole still on keeps the sound lowered.
do
	Fresh()
	EquipPole()
	Fire("PLAYER_REGEN_ENABLED")
	check("a fight ends with the pole on: other sounds stay lowered", tonumber(GetCVar("Sound_MusicVolume")) == 0.1)
end

-- Another addon's temporary volume is not Tackletron's to drop at login.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
	state.temp.Sound_MusicVolume = "0.25"
	Load()
	check("another addon's temporary music volume survives Tackletron's login", GetCVar("Sound_MusicVolume") == "0.25")
end

-- A key bound in Keybindings after login is picked up at once.
do
	reset(); state.bindings = {}; TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole()
	state.bindings.J = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	check("bound in Keybindings: F is released right away, J fishes", Press("F") == nil and Press("J") == "macro")
end

-- With the pole on, a new Interact key was not read until the next target or swap, so the old one kept fishing.
do
	Fresh()
	EquipPole()
	state.bindings.E = "INTERACTTARGET"
	Fire("UPDATE_BINDINGS")
	check("Interact bound to E with the pole on: F is let go and E fishes", Press("F") == nil and Press("E") == "macro")
	state.bindings.E, state.bindings.R = nil, "INTERACTTARGET"
	Fire("UPDATE_BINDINGS")
	check("Interact moved to R: E is let go and R fishes", Press("E") == nil and Press("R") == "macro")
	state.rebound = {}
	Fire("UPDATE_BINDINGS")
	check("another key bound: the fishing key is not written again", next(state.rebound) == nil)
	state.bindings.R = nil
	Fire("UPDATE_BINDINGS")
	check("Interact unbound: F fishes again", Press("R") == nil and Press("F") == "macro")
	-- Interact on a key with Shift was read as no key, so F was taken from its own action.
	state.bindings["SHIFT-E"] = "INTERACTTARGET"
	Fire("UPDATE_BINDINGS")
	check("Interact on Shift-E: Shift-E fishes and F is left alone", Press("F") == nil and Press("SHIFT-E") == "macro")
	state.bindings["SHIFT-E"] = nil
	Fire("UPDATE_BINDINGS")
	-- A pad's button on Interact took F from the keyboard.
	state.bindings.PAD3 = "INTERACTTARGET"
	Fire("UPDATE_BINDINGS")
	check("Interact on a pad's button only: F still fishes on the keyboard", Press("F") == "macro" and state.overrides.PAD3 == nil)
end

-- A key bound with the line out fished once it was in, but the button named the old key until the row was next drawn.
do
	Fresh()
	EquipPole()
	StartChannel()
	state.bindings.G = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	StopChannel()
	check("a key bound with the line out: once it is in, G fishes and the button says G",
		Press("G") == "macro" and ns.button.HotKey.text == "G", ns.button.HotKey.text)
end

-- The lure square: the best lure in the bags, shown only when there is one.
do
	Fresh()
	EquipPole()
	check("a lure in the bags: its square shows, and a click puts it on the pole",
		ns.lureSquare.shown and ns.lureSquare.item == 6529 and ns.lureSquare.attributes.macrotext == "/use item:6529\n/use 16")
	state.bags[0][2] = nil
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	state.lureOn = true
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("last lure on the pole: a dimmed square stays with the enchantment's icon and uses nothing",
		ns.lureSquare.shown and rawget(ns.lureSquare, "item") == nil and ns.lureSquare.Count.text == 0
			and ns.lureSquare.icon.texture == 136243
			and ns.lureSquare.icon.shade == 0.4 and ns.lureSquare.attributes.macrotext == "")
end

-- A poison or stone on a fight's weapon is no lure, and must not clear the lure the next pole needs.
do
	Fresh()
	state.lureOn = true
	check("a temporary enchantment on the sword in hand: no lure on", ns.LureOn() == false)
	EquipPole()
	check("the same enchantment on the pole: a lure is on", ns.LureOn() == true)
end

-- The food square: the best Fishing food the character can eat; plain food doesn't count.
do
	Fresh()
	EquipPole()
	state.bags[0][3], state.bags[0][4] = 4540, 4594 -- Tough Hunk of Bread, Rockscale Cod (level 25)
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("Fishing food above the character's level: no food square", not ns.foodSquare.shown)
	state.bags[0][3] = 4593 -- Bristle Whisker Catfish (level 15)
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("Fishing food in the bags: its square shows, and a click eats it",
		ns.foodSquare.shown and ns.foodSquare.item == 4593 and ns.foodSquare.attributes.macrotext == "/use item:4593")
	-- Eating the last one hid the square, and Well Fed's time with it.
	state.bags[0][3], state.bags[0][4] = nil, nil
	state.fed = { duration = 900, expirationTime = GetTime() + 900 }
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("the last food eaten: its square stays while Well Fed lasts, and a click does nothing",
		ns.foodSquare.shown and rawget(ns.foodSquare, "item") == nil and ns.foodSquare.attributes.macrotext == ""
		and ns.foodSquare.cooldown.duration == 900)
	state.fed = nil
	Fire("UNIT_AURA", "player"); FlushFrame()
	check("Well Fed over with no food left: the square goes", not ns.foodSquare.shown)
end

-- The squares shown sit centered over the cast bar; an absent one closes up. Every stand-in frame is 45 wide.
do
	local function ButtonX() return ns.button.point[4] end
	local function DismissAfter() return ns.dismissButton.point[2] end
	Fresh()
	EquipPole()
	local gap = ns.MOUSE_GAP
	check("a lure and no food: the button is centered, the weapons beside it",
		ns.lureSquare.shown and not ns.foodSquare.shown and ButtonX() == 0 and DismissAfter() == ns.button)
	state.bags[0][3] = 4593 -- Bristle Whisker Catfish (level 15)
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("a lure and food: the row shifts left by half a square, the weapons beside the food",
		ButtonX() == -(45 + gap) / 2 and DismissAfter() == ns.foodSquare)
	state.bags[0][2] = nil
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("food and no lure: the gap closes and the row shifts left by a square",
		not ns.lureSquare.shown and ButtonX() == -(45 + gap))
end

-- A lure on the pole and Well Fed show as the time left on their squares.
do
	Fresh()
	EquipPole()
	state.lureOn = true
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	local first = ns.lureSquare.cooldown.duration
	state.now, state.lureMs = 1300, 300000
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	check("lure on the pole: the square counts down ten minutes; five minutes later it is the same sweep",
		first == 600 and ns.lureSquare.cooldown.start == 1000 and ns.lureSquare.cooldown.duration == 600)
	state.fed = { duration = 900, expirationTime = 2100 }
	Fire("UNIT_AURA", "player")
	check("Well Fed: the food square counts down from when it began",
		ns.foodSquare.cooldown.start == 1200 and ns.foodSquare.cooldown.duration == 900)
	check("lure and Well Fed: the fill and its numbers sit over the item count, as a bag's cooldown does",
		ns.lureSquare.cooldown.parent == ns.lureSquare and ns.foodSquare.cooldown.parent == ns.foodSquare
		and ns.lureSquare.Count.parent == ns.lureSquare and ns.foodSquare.Count.parent == ns.foodSquare)
	check("lure and Well Fed: the squares fill as the action bar's cooldowns do, a shade darker",
		rawget(ns.lureSquare.cooldown, "reverse") == nil and rawget(ns.foodSquare.cooldown, "reverse") == nil
		and ns.lureSquare.cooldown.swipe[4] == 0.7 and ns.foodSquare.cooldown.swipe[4] == 0.7)
end

-- Time Left Style, Buff Durations: the lure's time is text above the square, with no fill.
do
	Fresh()
	EquipPole()
	state.cvars.buffDurations = "1"
	ns.db.timeLeftStyle = ns.TIME_LEFT_BUFFS
	state.lureOn = true
	Fire("UNIT_INVENTORY_CHANGED", "player"); FlushFrame()
	local square = ns.lureSquare
	check("Buff Durations: the lure's time is text above the square, no fill",
		square.duration.shown and square.duration.text == "10 m" and type(square.cooldown.duration) ~= "number",
		tostring(square.duration.text) .. " " .. tostring(square.cooldown.duration))
	state.now = 1000 + 600 - 20
	FlushFrame()
	check("Buff Durations: under 31 s the text is white and the icon flashes",
		square.duration.text == "20 s" and square.duration.color[3] == 1 and square.icon.alpha < 1,
		tostring(square.duration.text) .. " " .. tostring(square.icon.alpha))
	ns.db.timeLeftStyle = ns.TIME_LEFT_COOLDOWNS
	ns.RefreshButton()
	check("Cooldowns, chosen again: the fill is back and the text is gone",
		type(square.cooldown.duration) == "number" and not square.duration.shown)
end

-- First login, bar never shown: the button sits on the bar's container, not on the pointless bar.
do
	Fresh()
	check("first login, no cast yet: the button sits on the cast bar's container",
		ns.holder.point and ns.holder.point[2] == "container")
end

-- The button stays where the cast bar shows, whether or not the bar is showing.
do
	Fresh()
	castBar.x, castBar.top = 500, 100
	castBar.hooks.OnShow(PlayerCastingBarFrame) -- cast starts, Blizzard places the bar
	local holder = ns.holder
	local during = holder.point and holder.point[2] == UIParent and holder.point[3] == "BOTTOM" and holder.point[4] == 0
		and holder.point[5] == 112
	castBar.x, castBar.top = 500, 60 -- cast ends, the container lets the bar go
	local after = holder.point and holder.point[2] == UIParent and holder.point[5] == 112
	check("button pinned 12 px above where the cast bar shows, and stays when it hides", during and after)
	ns = {}; Load() -- next login
	check("next login: the button starts at the saved spot", ns.holder.point and ns.holder.point[5] == 112)
	-- Saved from the bottom-left, the row sat off-centre after a window or scale change until the next cast.
	state.screenWidth = 1400
	ns = {}; Load()
	check("a wider window: the row stays centred over the bar",
		ns.holder.point[3] == "BOTTOM" and ns.holder.point[4] == 0)
end

-- Restricted snippets, run here as plain Lua against the stand-in frames.
local function RunSnippet(body, env)
	local chunk = assert(loadstring(body))
	setfenv(chunk, setmetatable(env, { __index = { string = string } }))
	return chunk()
end

-- A wrapped click: the post body runs only when the pre body returned a message, and gets it
-- (warcraft.wiki.gg, SecureHandlerWrapScript). Returns the message.
local function RunWrap(wrap, env)
	local _, message = RunSnippet(wrap.pre, env)
	if message ~= nil then
		env.message = message
		RunSnippet(wrap.post, env)
	end
	return message
end

-- Combat with the pole in hand: the next press puts the weapons back, from F too, then F is released.
do
	Fresh()
	EquipPole()
	local owner, fishing = state.wrap.header, state.wrap.frame
	check("the fight state is armed in combat with a pole equipped, by its type name from game data",
		state.drivers.fight == "[combat,equipped:Fishing Pole]armed;[combat]combat;peace")
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	check("combat starts: the button's macro puts the weapons back, and F presses it",
		fishing.attributes.macrotext == ns.WeaponsMacro() and owner.bindings.F == fishing)
	-- A right-click in a fight passed the check, ran the after-step and hid the row with the swap disarmed.
	ns.holder:Show()
	local right = RunWrap(state.wrap, { self = fishing, owner = owner, button = "RightButton", down = true })
	check("a right-click in a fight neither swaps nor disarms the swap, and the row stays", right == nil
		and fishing.attributes.combatswap == true and fishing.attributes.macrotext == ns.WeaponsMacro()
		and owner.bindings.F == fishing and ns.holder.shown == true)
	local _, message = RunSnippet(state.wrap.pre, { self = fishing, owner = owner, button = "LeftButton", down = true })
	RunSnippet(state.wrap.post, { self = fishing, owner = owner, message = message, button = "LeftButton", down = true })
	check("after the swap press: the button empties, F has its usual job, and the row hides", message == "swap"
		and fishing.attributes.macrotext == "" and next(owner.bindings) == nil and ns.holder.shown == false)
	ns.holder:Show()
	local dismiss = state.wraps[ns.dismissButton]
	local hide = RunWrap(dismiss, { self = ns.dismissButton, owner = owner, PlayerInCombat = function() return true end })
	local inCombat = hide == "hide" and ns.holder.shown == false
	ns.holder:Show()
	local calm = RunWrap(dismiss, { self = ns.dismissButton, owner = owner, PlayerInCombat = function() return false end })
	check("the dismiss square clicked in combat hides the row; out of combat it does not", inCombat and calm == nil
		and ns.holder.shown == true)
	TackletronDB.swapInCombat = false
	ns.ApplyBindings()
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	local _, quiet = RunSnippet(state.wrap.pre, { self = fishing, owner = owner, button = "LeftButton", down = true })
	check("setting off: a press in combat is not a swap", quiet == nil)
	TackletronDB.swapInCombat = true
	ns.ApplyBindings()
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "combat" })
	ns.holder:Hide()
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	check("a pole put on mid-fight: the swap is armed and the row shows", fishing.attributes.combatswap == true
		and owner.bindings.F == fishing and ns.holder.shown == true)
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "combat" })
	check("the pole comes off mid-fight: nothing armed, the swap macro gone, the row hides", fishing.attributes.combatswap == nil
		and fishing.attributes.macrotext == "" and next(owner.bindings) == nil and ns.holder.shown == false)
end

-- A pole put on in a fight with weapons on and no key of Tackletron's own: the key that fishes arms the swap.
do
	Fresh()
	ns.ApplyBindings()
	local owner, fishing = state.wrap.header, state.wrap.frame
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	state.equipped[16], state.equipped[17] = 6256, nil
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	check("weapons on at the fight's start, the pole put on mid-fight: F arms the swap", owner.bindings.F == fishing
		and fishing.attributes.combatswap == true)
	-- The square had no macro, so its click hid the row and left the pole on.
	check("the pole put on mid-fight: the dismiss square puts the weapons back too",
		ns.dismissButton.attributes.macrotext == "/equipslot 16 item:1001\n/equipslot 17 item:1002",
		ns.dismissButton.attributes.macrotext)
	state.combat = false
end

-- Logged in with no pole: a pole put on mid-fight shows the row from secure code, which can't place it.
do
	Fresh()
	Fire("PLAYER_LOGIN")
	Fire("PLAYER_ENTERING_WORLD")
	FlushFrame()
	check("logged in with no pole: the fishing button is already placed on the row",
		not ns.PoleEquipped() and rawget(ns.button, "point") ~= nil and ns.button.point[2] == ns.holder)
end

-- Combat starts with the pole on: the weapons go back by themselves, in the moment before lockdown.
do
	Fresh()
	EquipPole()
	state.equips, state.chat = nil, nil
	Fire("PLAYER_REGEN_DISABLED")
	check("combat starts with the pole on: the weapons are equipped by the addon and the row hides",
		state.equips and state.equips[1] == "item:1001>16" and ns.holder.shown == false)
	check("the automatic swap: chat says the pole is retracting",
		state.chat and state.chat:find("Hostile contact detected! Pole retraction engaged!", 1, true) ~= nil)
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	TackletronDB.autoSwapInCombat = false
	state.equips = nil
	Fire("PLAYER_REGEN_DISABLED")
	check("Automatic Weapon Swap off: nothing is equipped and the row shows", state.equips == nil
		and ns.holder.shown == true)
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	TackletronDB.autoSwapInCombat = true
	StartChannel()
	state.equips = nil
	state.chat = nil
	Fire("PLAYER_REGEN_DISABLED")
	check("line out as combat starts: no automatic swap, the key does it, and chat says to press", state.equips == nil
		and state.chat and state.chat:find("Hostile contact detected! Press to retract pole!", 1, true) ~= nil)
end

-- A pole put back on after the fight's automatic swap: once the fight ends, the row shows.
do
	Fresh()
	EquipPole()
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	state.equipped[16], state.equipped[17] = 1001, 1002
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	local swapped = ns.holder.shown == false
	EquipPole()
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	FlushFrame()
	check("a pole put back on after the fight's automatic swap: the row shows once the fight ends",
		swapped and ns.holder.shown == true)
end

-- Zone fishing levels, learned from hooks: facts only.
do
	Fresh()
	state.rank, state.modifier = 60, 8
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	local seen = TackletronDB.zoneFishing and TackletronDB.zoneFishing[1429]
	check("an escape at skill 68 (60 plus 8 from food) is kept for the zone", seen and seen.maxEscape == 68
		and seen.hooks[65][2] == 1)
	state.fishingLoot = true
	Loot("LOOT_OPENED")
	check("fishing loot at skill 68 is kept as a catch", seen.hooks[65][1] == 1)
	state.fishingLoot = false
	Loot("LOOT_OPENED")
	check("other loot is not a catch", seen.hooks[65][1] == 1)
	state.area = 87
	state.rank = 50
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	local area = TackletronDB.areaFishing and TackletronDB.areaFishing[87]
	state.area = nil
	state.equipped[16] = 6256
	state.rank, state.modifier = 28, 25
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	check("a cast refused for low skill is kept: the zone's minimum is above 53", seen.maxRefused == 53)
	state.area = 87
	check("in a subzone, a hook is kept under its area ID as well as the zone", area and area.maxEscape == 58
		and seen.maxEscape == 68 and ns.ZoneFishing(state.map, 87) == area)
end

-- Auto loot raised LOOT_READY and not always LOOT_OPENED, so catches went uncounted (Mac, 2026-11-27: 23 against 6).
do
	Fresh()
	state.rank, state.modifier, state.fishingLoot = 60, 0, true
	local function Catches()
		local seen = TackletronDB.zoneFishing[1429]
		return seen and seen.hooks[60] and seen.hooks[60][1] or 0
	end
	for _, row in ipairs({
		{ "LOOT_READY alone", { "LOOT_READY" }, 1 },
		{ "LOOT_OPENED alone", { "LOOT_OPENED" }, 2 },
		{ "LOOT_READY, then LOOT_OPENED for the same window", { "LOOT_READY", "LOOT_OPENED" }, 3 },
	}) do
		Loot(unpack(row[2]))
		check("a fishing catch by " .. row[1] .. ": counted once", Catches() == row[3], Catches())
	end
	state.fishingLoot = false
	Loot("LOOT_READY", "LOOT_OPENED")
	check("other loot by LOOT_READY: not a catch", Catches() == 3, Catches())
end

-- The fishing level where the player stands: expected from the zone's levels, then fitted to what is seen.
do
	-- What the player meets here: casts refused below the first skill, no fish lost from the second.
	local function Water(castsFrom, noEscapes)
		return ns.FishingState(castsFrom) == "possible" and (castsFrom == 1 or ns.FishingState(castsFrom - 1) == "impossible")
			and (not noEscapes or ns.FishingState(noEscapes) == "easy" and ns.FishingState(noEscapes - 1) == "possible")
	end
	Fresh()
	for _, row in ipairs({
		{ "Dustwallow with nothing seen: community data expects fishing from 126, no escapes from 225", 1445, nil, 126, 225 },
		{ "Jaguero Isle, a subzone above its zone: community data uses its own 205, from 201", 1434, 297, 201, 300 },
	}) do
		state.map, state.area = row[2], row[3]
		check(row[1], Water(row[4], row[5]))
	end
	-- A refusal on Jaguero Isle (base 205) raised the mainland's minimum above its own base 130.
	state.map, state.area = 1434, 297
	state.equipped[16] = 6256
	state.rank, state.modifier = 180, 0
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	state.area = nil
	check("refused on Jaguero Isle at 180: the mainland of Stranglethorn is still from 126",
		Water(126))
	state.area = 297
	check("refused on Jaguero Isle at 180: the isle itself is from 201", Water(201))
	-- The mainland's facts say nothing of the isle: a fish that got away at 150 on the mainland cannot lower the isle's 201.
	Fresh()
	state.map, state.area = 1434, nil
	state.rank, state.modifier = 150, 0
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	state.area = 297
	check("an escape at 150 on the mainland: Jaguero Isle with nothing seen there is still from 201",
		Water(201))
	state.map, state.area = 1445, nil
	state.equipped[16] = 6256
	state.rank, state.modifier = 28, 25
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	check("refused at 53 there: still from 126", Water(126))
	ns.RefreshButton()
	check("skill below the zone's level: the fishing button is dimmed", ns.button.icon.shade == 0.4)
	Fresh()
	state.map = 1437
	state.rank, state.modifier = 28, 25
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	check("Wetlands where a cast landed at 53: the 55 tier still fits, as casts land from 51",
		Water(51, 150))
end

-- Just after login the player's map can still be the continent (Deck, 2026-11-27): a catch read there is no zone's fact.
do
	Fresh()
	state.map = 1415
	state.rank, state.modifier = 140, 0
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	check("an escape while the map is the continent: nothing is kept under it", TackletronDB.zoneFishing[1415] == nil)
	state.map = 1434
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	check("the same escape in a zone: kept under it", TackletronDB.zoneFishing[1434] ~= nil)
end

-- A zone with no built-in level (Forever's new zones) is settled by the player's own casts.
do
	Fresh()
	state.map = 99999
	state.rank, state.modifier = 140, 0
	state.equipped[16] = 6256
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	state.chat = nil
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("a refused cast there: the alert says impossible at that skill",
		(state.chat or ""):find("Sensors detect crafty fish in Map 99999", 1, true) ~= nil)
end

-- The first catch in a subzone says less than its zone's record, and hid it.
do
	Fresh()
	state.map, state.rank, state.modifier = 99999, 140, 0
	Fire("UI_INFO_MESSAGE", 418, ERR_FISH_ESCAPED)
	local zone = ns.FishingState(140)
	state.area, state.fishingLoot = 88888, true
	Loot("LOOT_OPENED")
	check("no built-in level, a first catch in a subzone: the zone's record still answers",
		zone == "possible" and ns.FishingState(140) == "possible", tostring(ns.FishingState(140)))
end

-- "Low" stays over the fishing button while a cast is refused (red) or some fish get away (orange), and goes
-- once the skill is enough; the button dims where a cast is refused.
do
	for _, zone in ipairs({
		{ "easy", 1411, 140, nil, 1 },
		{ "some get away", 1434, 140, 0.5, 1 },
		{ "refused", 1434, 100, 0.1, 0.4 },
		{ "no data", 99999, 140, nil, 1 },
	}) do
		local name, map, rank, green, shade = unpack(zone)
		Fresh()
		state.map, state.rank, state.modifier = map, rank, 0
		EquipPole()
		ns.RefreshButton()
		local low = ns.lowText
		check("Low over the fishing button, " .. name,
			low.text == "low" and (low.shown == (green ~= nil)) and (not green or low.color[2] == green) and ns.button.icon.shade == shade,
			tostring(low.shown) .. " " .. tostring(ns.button.icon.shade))
	end
	Fresh()
	state.map, state.rank, state.modifier = 1434, 140, 0
	EquipPole()
	ns.RefreshButton()
	state.modifier = 200
	ns.RefreshButton()
	check("Low: gone once a lure or food lifts the skill past the escapes", not ns.lowText.shown)
end

-- The water said a cast is refused, and one lands: that is known before any catch.
do
	Fresh()
	state.map, state.area, state.rank, state.modifier = 1434, 88888, 100, 40
	EquipPole()
	local function Send() Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620) end
	Send()
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	ns.db.areaFishing = {}
	local refused = ns.button.icon.shade
	Send()
	StartChannel()
	check("a cast lands where one was refused: the button brightens at once", refused == 0.4 and ns.button.icon.shade == 1,
		tostring(refused) .. " " .. tostring(ns.button.icon.shade))
	StopChannel()
	check("a landing alone starts no record for a subzone, which would hide the zone's", next(ns.db.areaFishing) == nil)
	Send()
	state.modifier = 0
	StartChannel()
	state.fishingLoot = true
	Fire("LOOT_OPENED")
	check("a lure that runs out with the line out: the zone's minimum stays at the skill the cast was sent with",
		ns.db.zoneFishing[1434].minLanded == 140, tostring(ns.db.zoneFishing[1434].minLanded))
	StopChannel()
	state.modifier, state.fishingLoot = 40, false
	Send()
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	check("a cast is refused where one landed: the button dims again", ns.button.icon.shade == 0.4, tostring(ns.button.icon.shade))
end

-- A working build's Test Icon shows the warning or the refused shade in easy water; a beta takes no notice of one saved.
for _, case in ipairs({ { "possible", nil, true, 1 }, { "impossible", nil, true, 0.4 }, { "impossible", "v0.1.0-beta.9", false, 1 } }) do
	local value, version, shown, shade = unpack(case, 1, 4)
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
	state.version = version
	Load()
	state.map, state.rank, state.modifier = 1411, 140, 0
	EquipPole()
	ns.db.testIcon = value
	ns.RefreshButton()
	check("Test Icon " .. value .. ", " .. (version or "a working build"),
		(ns.lowText.shown or false) == shown and ns.button.icon.shade == shade,
		tostring(ns.lowText.shown) .. " " .. tostring(ns.button.icon.shade))
end

-- Where no level is known, a skill a little over a refused one was told it is too low, with the button bright.
do
	Fresh()
	state.map, state.rank = 99999, 40
	EquipPole()
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	state.rank = 45
	ns.RefreshButton()
	check("a cast refused at 40, the skill now 45, the next level from 51: the button stays dim", ns.button.icon.shade == 0.4,
		ns.button.icon.shade)
end

-- The pole on in a new zone: one line on how its fish fare, once per zone each login.
do
	Fresh()
	local function Said() local text = state.chat; state.chat = nil; return text or "" end
	state.rank, state.modifier = 140, 0
	-- Just after login the map was still the continent, and the alert named Eastern Kingdoms (Deck, 2026-11-27).
	state.map = 1415
	state.chat = nil
	EquipPole()
	check("the continent's map just after login: no alert yet", not Said():find("Sensors", 1, true))
	state.map = 1434 -- Stranglethorn Vale, base 130: casts land from 126, none get away from 225
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("possible: sensors report an aquatic anomaly in the zone",
		Said():find("pings twice. Sensors detect aquatic anomaly in Map 1434, Expert angling skill insufficient, some fish will escape!", 1, true) ~= nil)
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("the same zone again this login: nothing more", Said() == "")
	state.map = 1411 -- Durotar: no fish get away at 140
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("easy water: nothing said", Said() == "")
	-- Jaguero Isle (area 297, base 205) is a place of its own: the mainland's line was no answer for it.
	state.rank = 140
	state.map, state.area = 1434, 297
	Fire("ZONE_CHANGED"); FlushFrame()
	check("the isle after the mainland in one login: its own line, crafty fish at 140",
		Said():find("Sensors detect crafty fish in Area 297", 1, true) ~= nil)
	Fire("ZONE_CHANGED"); FlushFrame()
	check("the isle again: nothing more", Said() == "")
	state.area = nil
	state.rank = 100
	state.bags[2] = { [1] = 6529 }
	state.map = 1445 -- Dustwallow Marsh, base 130: a Shiny Bauble lifts 100 to 125, still short of 126
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	local said = Said()
	check("impossible, and the best lure would not help: no lure named",
		said:find("Sensors detect crafty fish in Map 1445, Expert angling skill insufficient to cast!", 1, true) ~= nil
			and not said:find("Shiny Bauble", 1, true))
	state.rank = 105
	state.map = 1437 -- Wetlands, base 55: 105 is possible, a Shiny Bauble makes 130, still short of 150
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	said = Said()
	check("possible, and the lure would not make it easy: no lure named",
		said:find("Sensors detect aquatic anomaly in Map 1437, Expert", 1, true) ~= nil and not said:find("Shiny Bauble", 1, true))
	state.rank = 130
	state.map = 1442 -- a base 55 zone: 130 is possible, a Shiny Bauble makes 155, so none get away
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	local lureLine = Said()
	state.map = 99999
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("no readings for a zone with no data", Said():find("Sensors online, no readings for Map 99999!", 1, true) ~= nil)
	-- A rank name still loading at the first alert left the line without it.
	state.spellLoading = true
	state.map = 1443
	state.rank = 100
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	local early = Said()
	state.spellLoading = nil
	if state.spellLoad then state.spellLoad() end
	check("the rank name still loading: the line waits for it, then names it",
		early == "" and Said():find("Expert angling skill insufficient", 1, true) ~= nil)
	-- A lure not yet loaded was named by its bare name, or as its item number.
	state.itemLoading = true
	state.map = 1431 -- another base 55 zone
	state.rank = 130
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	early = Said()
	state.itemLoading = nil
	if state.itemLoad then state.itemLoad() end
	check("the lure still loading: the line waits for it, then names it by its link",
		early == "" and Said():find("|Hitem:6529|h", 1, true) ~= nil)
	-- A line waiting on loading data was said in the next zone, and never in its own again.
	state.map, state.spellLoading, state.spellLoad = 1416, true, nil
	state.rank = 100
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	state.map = 1411
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	state.spellLoading = nil
	if state.spellLoad then state.spellLoad() end
	local late = Said()
	state.map = 1416
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("the zone left while its line loads: nothing said there, and said once back", late == ""
		and Said():find("in Map 1416", 1, true) ~= nil, late)
	-- A line waiting on loading data was still said after Chat Alerts went off or the pole came off.
	for _, row in ipairs({
		{ "Chat Alerts turned off", 1424, function() TackletronDB.chatAlerts = false end },
		{ "the pole taken off", 1417, function() state.equipped[16] = 1001; Fire("PLAYER_EQUIPMENT_CHANGED", 16) end },
	}) do
		state.rank, state.map, state.spellLoading, state.spellLoad = 100, row[2], true, nil
		Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
		row[3]()
		state.spellLoading = nil
		if state.spellLoad then state.spellLoad() end
		check("the rank name still loading, then " .. row[1] .. ": nothing said", Said() == "")
		TackletronDB.chatAlerts = true
		EquipPole()
		Said()
	end
	TackletronDB.chatAlerts = false
	state.map = 1440
	Fire("ZONE_CHANGED_NEW_AREA"); FlushFrame()
	check("Chat Alerts off: nothing said", Said() == "")
	check("possible, and the best lure would make it easy: the lure is named with what it does",
		lureLine:find("Sensors detect aquatic anomaly in Map 1442, Expert angling skill insufficient, some fish will escape! Countermeasure available, recommending |cffffffff|Hitem:6529|h[Shiny Bauble]|h|r!", 1, true) ~= nil)
end

-- Refused at 125 where one landed at 225: the lure is known to land it, though not whether fish get away then.
do
	Fresh()
	state.map, state.rank = 9999, 225
	EquipPole()
	StartChannel(); StopChannel()
	state.rank = 125
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	local account, character = TackletronDB, TackletronCharDB
	reset(); TackletronDB, TackletronCharDB = account, character; ns = {}
	state.map, state.rank, state.bags[0][2] = 9999, 125, 6533
	Load()
	EquipPole(); FlushFrame()
	check("a refused cast that the lure is known to land: the zone's line names the lure, as Auto puts it on",
		(state.chat or ""):find("Hitem:6533|h", 1, true) ~= nil, tostring(state.chat))
end

-- A pole on before Fishing is learned: no rank to name, and asking for its name was a Lua error.
do
	Fresh()
	state.noFishing, state.rank, state.map = true, 0, 1434
	state.chat = nil
	local ok = pcall(EquipPole)
	check("a pole on without Fishing learned: no error and no line on the zone's fish",
		ok and not (state.chat or ""):find("Sensors", 1, true))
end

-- The last beta kept options on each character; they move to the account, and the gear stays.
do
	reset()
	TackletronDB = { schema = 6, newCharacter = { lureMode = 2, chatAlerts = false }, zoneFishing = { [1429] = { minLanded = 9 } } }
	TackletronCharDB = { schema = 6, lureMode = 3, padQuickEquip = true, castBarSpot = { dx = 1, y = 2 }, weapons = { main = 5 } }
	ns = {}; Load()
	check("a save from the last beta: the first character's options are the account's, else what a new character started with",
		ns.db.lureMode == ns.LURE_NEVER and ns.db.padQuickEquip == true and ns.db.chatAlerts == false
			and ns.db.swapInCombat == true and ns.db.newCharacter == nil and TackletronDB.schema == 7)
	check("a save from the last beta: zone records, weapons and the row's spot stay, and the character keeps no options",
		ns.db.zoneFishing[1429].minLanded == 9 and TackletronCharDB.castBarSpot.dx == 1 and TackletronCharDB.weapons ~= nil
			and TackletronCharDB.lureMode == nil and TackletronCharDB.padQuickEquip == nil)
	local saved = ns.holder.point[2] == UIParent
	EventRegistry.callbacks["EditMode.Exit"]()
	check("leaving Edit Mode: the row leaves the saved spot and follows the moved cast bar",
		saved and ns.holder.point[2] == "container" and TackletronCharDB.castBarSpot == nil)

	local account = TackletronDB
	reset(); TackletronDB, TackletronCharDB = account, { schema = 6, lureMode = 1, castBarSpot = { dx = 3, y = 4 } }; ns = {}; Load()
	check("a second character logs in: the account's options stand, and its own spot is kept",
		ns.db.lureMode == ns.LURE_NEVER and TackletronCharDB.lureMode == nil and TackletronCharDB.castBarSpot.dx == 3)
end

-- Controller mode: Blizzard's gamepad code owns the soft-target CVars, so Tackletron writes none.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
	state.gamepad = true
	Load()
	EquipPole()
	check("controller mode with the pole on: Tackletron sets no soft-target values of its own",
		state.temp.SoftTargetInteract == nil and state.temp.SoftTargetIconGameObject == nil)
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("switching to keyboard mode with the pole on: soft interact comes back at once",
		state.temp.SoftTargetInteract ~= nil)
end

-- Controller mode: the pad's Interact button fishes while the pole is on, and Blizzard's own
-- Interact hooks; chords and open gamepad menus are left alone.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
	state.gamepad = true
	state.padBindings = { PAD3 = "GAMEPADACTIONBUTTON5", ["SHIFT-PAD3"] = "GAMEPADACTIONBUTTON5" }
	Load()
	EquipPole()
	check("controller mode, pole on: the Interact button presses Tackletron's button",
		KeyAction("PAD3") == "CLICK TackletronButton")
	state.channel = 7620
	Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	FlushFrame()
	check("controller mode, line out before the bobber is targeted: the Interact button does nothing, so it can't attack",
		KeyAction("PAD3") == "CLICK TackletronGuardButton")
	state.soft = "GameObject-0-1-2-3-35591-6"
	Fire("PLAYER_SOFT_INTERACT_CHANGED")
	check("controller mode, bobber targeted: the Interact button is Blizzard's again, to hook", KeyAction("PAD3") == nil)
	state.soft = nil
	state.channel = nil
	Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
	state.bindings.PAD4 = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	check("controller mode, own pad key: raised over the gamepad bars, which otherwise keep it",
		state.overrides.PAD4 == "CLICK TackletronButton")
	state.bindings.PAD4 = nil
	Fire("UPDATE_BINDINGS")
	state.units = { target = "enemy" }
	Fire("PLAYER_TARGET_CHANGED")
	local attacks = KeyAction("PAD3") == nil
	state.units = nil
	Fire("PLAYER_TARGET_CHANGED")
	check("an enemy targeted: the Interact button is the game's, to attack, and fishes again with nothing targeted",
		attacks and KeyAction("PAD3") == "CLICK TackletronButton")
	check("the left trigger's chord is never taken, so it reaches the left bar", state.overrides["SHIFT-PAD3"] == nil)
	state.rightTrigger = true
	GamepadMode.OnCrossBarModifierChanged("right", true)
	local letGo = state.overrides.PAD3 == nil
	state.rightTrigger = false
	GamepadMode.OnCrossBarModifierChanged("right", false)
	check("a bar trigger held: Tackletron lets go of the button, so that bar's slot fires, and takes it back on release",
		letGo and KeyAction("PAD3") == "CLICK TackletronButton")
	-- The button is that bar's pet or stance action then, and the key took it.
	state.petBar = true; state.onBar()
	letGo = state.overrides.PAD3 == nil
	state.petBar = nil; state.onBar()
	check("a pet or stance bar in the top bar's place: the button is that bar's, and fishes again after",
		letGo and KeyAction("PAD3") == "CLICK TackletronButton")
	-- What has the buttons, how the game shows it, and what announces it opening and closing.
	local BARS = "Gamepad.PreferredGamepadInteractTargetChanged"
	for _, case in ipairs({
		{ "a gamepad menu", function(open) state.padMenu = open end, BARS, BARS },
		{ "the action bar editor", function(open) GamepadActionBarEditFrame = { IsVisible = function() return open end } end, BARS, BARS },
		{ "Edit Mode, which the bars don't announce", function(open) GamepadMainActionBarFrame.editModeActive = open end,
			"EditMode.Enter", "EditMode.Exit" },
	}) do
		local name, Set, opens, closes = unpack(case)
		Set(true)
		EventRegistry.callbacks[opens]()
		FlushFrame()
		letGo = state.overrides.PAD3 == nil
		Set(false)
		EventRegistry.callbacks[closes]()
		FlushFrame()
		check(name .. ": Tackletron lets go of the button, and takes it back as it closes",
			letGo and KeyAction("PAD3") == "CLICK TackletronButton")
	end
	GamepadActionBarEditFrame = nil
	state.units = { target = "enemy" }
	Fire("PLAYER_TARGET_CHANGED")
	local owner = state.wrap.header
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	check("a fight starts with an enemy targeted: the button still puts the weapons back once",
		owner.bindings.PAD3 == state.wrap.frame)
	state.units = nil
	state.bindings.PAD4 = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	owner.bindings = {}
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	check("a fight starts with an own pad key: that key puts the weapons back", owner.bindings.PAD4 == state.wrap.frame)
end

do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	TackletronDB.autoSwapInCombat = false
	EquipPole()
	FlushFrame()
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")

	-- With Cast on Key Down off, the swap press disarmed itself and the release found nothing.
	state.cvars.ActionButtonUseKeyDown = "0"
	ns.ApplyBindings()
	local owner, fishing = state.wrap.header, state.wrap.frame
	RunSnippet(owner.attributes["_onstate-fight"], { self = owner, newstate = "armed" })
	local _, onPress = RunSnippet(state.wrap.pre, { self = fishing, owner = owner, button = "LeftButton", down = true })
	local _, onRelease = RunSnippet(state.wrap.pre, { self = fishing, owner = owner, button = "LeftButton", down = false })
	check("Cast on Key Down off: the press leaves the swap armed and the release swaps",
		onPress == nil and onRelease == "swap" and fishing.attributes.macrotext == ns.WeaponsMacro())
	state.cvars.ActionButtonUseKeyDown = "1"

	-- A right-click ran on press and release, opening the options twice.
	TackletronButton:SetAttribute("macrotext", "/cast Fishing")
	TackletronButton.scripts.PreClick(TackletronButton, "RightButton", true)
	TackletronButton.scripts.PreClick(TackletronButton, "RightButton", false)
	check("a right-click on the fishing button opens the options once and casts nothing",
		state.optionsOpened == 1 and TackletronButton.attributes.macrotext == "")
	-- The click's action is its button's own attribute, else the plain one (SecureTemplates.lua,
	-- SecureButton_GetModifiedAttribute): in a fight a right-click must not run the swap macro.
	local function ActionOf(frame, number)
		return frame.attributes["type" .. number] or frame.attributes.type
	end
	check("the fishing button runs its macro for the left button only, so a fight's right-click swaps nothing",
		ActionOf(TackletronButton, 1) == "macro" and ActionOf(TackletronButton, 2) == nil)

	-- Weapons sold or banked left the dismiss square dead and the row stuck.
	state.bags[1] = {}
	local dismiss, shown = ns.dismissButton, ns.holder.shown
	dismiss.scripts.PreClick(dismiss)
	local macro = dismiss.attributes.macrotext
	dismiss.scripts.PostClick(dismiss)
	check("remembered weapons gone from the bags: the dismiss square equips nothing and dismisses the row",
		shown and macro == "" and ns.holder.shown == false)
end

do
	-- Ten catches and no escape gave a point (skill minus 95) that overrode the zone's known level.
	Fresh()
	state.map, state.rank, state.modifier, state.fishingLoot = 1411, 300, 0, true
	for _ = 1, 10 do
		Loot("LOOT_OPENED")
	end
	check("ten catches at 300 in Durotar, no escape: still its known level, no fish lost from 25",
		ns.FishingState(1) == "possible" and ns.FishingState(24) == "possible" and ns.FishingState(25) == "easy")

	-- A refusal was kept for good, and any spell's "Skill not high enough" counted.
	state.rank = 40
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	local seen = TackletronDB.zoneFishing[1411]
	check("Skill not high enough with no Fishing cast sent: not a refusal", seen.maxRefused == nil)
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 133)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	check("Skill not high enough after another spell was sent since Fishing: not a refusal", seen.maxRefused == nil)
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	state.rank = 35
	Loot("LOOT_OPENED")
	check("a catch below a refused skill: the refusal is dropped as wrong", seen.maxRefused == nil)

	-- A cast refused where no level is known left the button bright until something else redrew it.
	Fresh()
	state.map, state.rank = 99999, 40
	EquipPole()
	local bright = ns.button.icon.shade
	Fire("UNIT_SPELLCAST_SENT", "player", "", "cast", 7620)
	Fire("UI_ERROR_MESSAGE", 57, SPELL_FAILED_LOW_CASTLEVEL)
	check("a cast refused for low skill: the fishing button dims at once", bright == 1 and ns.button.icon.shade == 0.4,
		ns.button.icon.shade)
end

do
	-- Another addon's temporary volume replaced the lowered music, and it was never asked for again.
	Fresh()
	EquipPole()
	C_CVar.SetTempCVar("Sound_MusicVolume", "0.5")
	Fire("CVAR_UPDATE", "Sound_MusicVolume", "0.5")
	for _ = 1, 3 do FlushFrame() end
	check("another addon sets the lowered music back: it is lowered again while the pole is on",
		tonumber(GetCVar("Sound_MusicVolume")) == 0.1)

	-- Another addon's temporary volume is not the player's own, so it is never saved back as theirs.
	Fresh()
	state.cvars.Sound_MusicVolume = "0.7"
	EquipPole()
	C_CVar.SetTempCVar("Sound_MusicVolume", "0.5")
	Fire("CVAR_UPDATE", "Sound_MusicVolume", "0.5")
	for _ = 1, 3 do FlushFrame() end
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("another addon's temporary music replaced the lowered one: the pole off puts the player's 0.7 back",
		GetCVar("Sound_MusicVolume") == "0.7", GetCVar("Sound_MusicVolume"))

	-- One already standing when the pole went on was taken for the player's own, and saved as theirs.
	Fresh()
	state.cvars.Sound_MusicVolume = "0.7"
	C_CVar.SetTempCVar("Sound_MusicVolume", "0.25")
	EquipPole()
	local quiet = tonumber(GetCVar("Sound_MusicVolume"))
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("another addon's temporary music before the pole went on: lowered from it, and the player's 0.7 stays saved",
		quiet == 0.05 and state.cvars.Sound_MusicVolume == "0.7" and GetCVar("Sound_MusicVolume") == "0.7",
		state.cvars.Sound_MusicVolume)

	-- After the automatic swap at a fight's start, sound stayed lowered for the whole fight.
	EquipPole()
	local dampened = state.temp.Sound_MusicVolume ~= nil
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("the automatic swap at a fight's start: sound comes back when the weapons land",
		dampened and state.temp.Sound_MusicVolume == nil)
end

do
	-- Neither input shows tutorial tips, so a first-time angler was never told what the key does next.
	Fresh()
	TackletronDB.soundTold = true
	EquipPole()
	state.chat = nil
	state.channel = 7620
	Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	local said = state.chat and state.chat:find("Angling protocol active! Line extended, sensors monitoring bobber for splash coherence!", 1, true) ~= nil
	state.channel = nil
	Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
	state.chat = nil
	state.channel = 7620
	Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	check("the first line out: said once, ever", said and state.chat == nil)

	-- It spoke with Show Chat Alerts off.
	Fresh()
	TackletronDB.soundTold, TackletronDB.chatAlerts = true, false
	EquipPole()
	state.chat = nil
	StartChannel()
	local quiet = state.chat == nil
	StopChannel()
	TackletronDB.chatAlerts = true
	StartChannel()
	check("Chat Alerts off: the first line out says nothing, and is said once they are on", quiet
		and (state.chat or ""):find("Angling protocol active!", 1, true) ~= nil, state.chat)
end

do
	-- A tap of Back, or one that closed a menu, must never take the pole off; only a held press does.
	Fresh()
	state.gamepad = true
	state.padBindings = { PAD2 = "GAMEPADACTIONBUTTON7" }
	local down = false
	local keyDown = IsKeyDown
	IsKeyDown = function(key) return key == "PAD2" and down end
	EquipPole()
	ns.RefreshButton()
	state.equips = nil
	local function Frames(seconds)
		for _ = 1, seconds * 10 do ns.holdIcon.scripts.OnUpdate(ns.holdIcon, 0.1) end
	end
	Frames(0.2)
	down = true; Frames(0.3); down = false; Frames(1)
	check("a tap of Back keeps the pole on", state.equips == nil)
	state.padMenu = true; Frames(0.2)
	down, state.padMenu = true, false; Frames(1); down = false; Frames(0.2)
	check("the press that closed a menu keeps the pole on however long it is held", state.equips == nil)
	state.combat = true
	down = true; Frames(1); down = false; Frames(0.2)
	state.combat = false
	check("holding Back in combat does nothing", state.equips == nil)
	down = true; Frames(1)
	check("holding Back puts the weapons back once", state.equips and #state.equips == 2
		and state.equips[1] == "item:1001>16" and state.equips[2] == "item:1002>17", state.equips and #state.equips)
	down = false; Frames(0.2)
	-- With the line out the cast stops first, as the dismiss square's macro does, and the swap lands once it is in.
	state.equipped[16], state.equipped[17] = 1001, 1002
	Fire("PLAYER_EQUIPMENT_CHANGED", 16); FlushFrame()
	EquipPole()
	ns.RefreshButton()
	state.equips = nil
	StartChannel()
	down = true; Frames(1); down = false
	check("holding Back with the line out: the cast stops, then the weapons go back",
		state.channel == nil and state.equips and #state.equips == 2 and state.equips[1] == "item:1001>16",
		state.equips and #state.equips)
	IsKeyDown = keyDown
end

do
	-- A key name the game does not take (issue 111).
	Fresh()
	state.gamepad = true
	state.padBindings = { ODDKEY = "GAMEPADACTIONBUTTON7", PADDUP = "GAMEPADACTIONBUTTON2" }
	local keyDown = IsKeyDown
	IsKeyDown = function(key)
		if key == "ODDKEY" then error("bad argument #1 to 'IsKeyDown'") end
		return false
	end
	ns.options.padQuickEquip = true
	ns.RefreshButton()
	local ran, frames = true, 0
	for _ = 1, 2 do
		for _, f in ipairs(state.frames) do
			if f.shown and f.scripts.OnUpdate then
				frames = frames + 1
				ran = pcall(f.scripts.OnUpdate, f, 0.5) and ran
			end
		end
		EquipPole()
		ns.RefreshButton()
	end
	check("a key the game refuses raises no error with the pole off or on", ran and frames > 0, frames)
	IsKeyDown = keyDown
end

do
	-- On a pad the fishing button showed "3", the game's short name for PAD3, not the button's picture.
	Fresh()
	state.gamepad = true
	state.padBindings = { PAD3 = "GAMEPADACTIONBUTTON5" }
	EquipPole()
	ns.RefreshButton()
	check("controller mode: the fishing button shows the pad button's picture, not its name",
		ns.keyPicture.shown == true and ns.button.HotKey.shown == false)
end

-- What the fishing button does on the press and on the release.
local function Click(name, seconds)
	local pressed = _G[name]
	local function Phase(down)
		pressed.scripts.PreClick(pressed, "LeftButton", down)
		local acts = (down and true or false) == (pressed.attributes.useOnKeyDown and true or false)
		local macro = pressed.attributes.macrotext
		pressed.scripts.PostClick(pressed, "LeftButton", down)
		return acts and macro or ""
	end
	local onPress = Phase(true)
	state.now = (state.now or 1000) + seconds
	return onPress, Phase(false)
end
local function PadLogin()
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
	state.gamepad = true
	state.padBindings = { PAD3 = "GAMEPADACTIONBUTTON5", PAD4 = "GAMEPADACTIONBUTTON6",
		PADDLEFT = "GAMEPADACTIONBUTTON1", PADDUP = "GAMEPADACTIONBUTTON2", PADDRIGHT = "GAMEPADACTIONBUTTON3" }
	Load()
	EquipPole()
	ns.RefreshButton()
end

do
	-- A mob passing under the reticle took the Interact button, so its press attacked and targeted it.
	PadLogin()
	state.units = { softenemy = "enemy", mouseover = "enemy" }
	Fire("PLAYER_TARGET_CHANGED"); FlushFrame()
	check("controller mode, a mob under the reticle: the Interact button still fishes",
		KeyAction("PAD3") == "CLICK TackletronButton", KeyAction("PAD3"))
	state.units = { target = "enemy" }
	Fire("PLAYER_TARGET_CHANGED"); FlushFrame()
	check("controller mode, an enemy targeted: the Interact button is the game's", KeyAction("PAD3") == nil, KeyAction("PAD3"))
	state.units = nil
end

do
	-- Casting on release, with a hold beside it, moved the cast away from the press.
	PadLogin()
	state.bags[0][3] = 4593
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	local press, release = Click("TackletronButton", 0.6)
	check("controller mode: the button casts on the press, and nothing on the release, however long it is held",
		press == "/cast Fishing" and release == "")
end

do
	-- Every target change took the key away and gave it back, under a press still held.
	PadLogin()
	state.down = { PAD3 = true }
	local before = state.rebound.PAD3
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	ns.ApplyBindings()
	local kept = state.rebound.PAD3 == before and KeyAction("PAD3") == "CLICK TackletronButton"
	state.units = { target = "enemy" }
	Fire("PLAYER_TARGET_CHANGED")
	local letGo = KeyAction("PAD3") == nil
	state.down, state.units = nil, nil
	Fire("PLAYER_TARGET_CHANGED")
	state.overrides, state.overrideOwners = {}, {} -- a fight's restricted code drops them
	Fire("PLAYER_REGEN_ENABLED")
	check("a key held through changes that leave it Tackletron's is never rebound; one that takes it away, and the end of a fight, are applied",
		kept and letGo and KeyAction("PAD3") == "CLICK TackletronButton")
end

do
	-- A key taken in the middle of the game's own press left that press unfinished.
	PadLogin()
	state.units = { target = "enemy" }
	Fire("PLAYER_TARGET_CHANGED")
	state.down, state.units = { PAD3 = true }, nil
	Fire("PLAYER_TARGET_CHANGED"); FlushFrame()
	local held = KeyAction("PAD3") == nil
	state.down = nil
	FlushFrame()
	check("a pad key held from the game's own press is taken only once it is let go",
		held and KeyAction("PAD3") == "CLICK TackletronButton")
end

do
	-- The button kept X while a shoulder was held, where the game uses it to target.
	PadLogin()
	state.targetModifier = true
	state.onModifier()
	local held = KeyAction("PAD3")
	state.targetModifier = false
	state.onModifier()
	check("controller mode, a shoulder held: the Interact button is the game's, and fishes again on release",
		held == nil and KeyAction("PAD3") == "CLICK TackletronButton")
end

-- Time passes: the timers it brings due run, then a frame.
local function Wait(seconds, elapsed)
	state.now = (state.now or 1000) + seconds
	local due, left = {}, {}
	for _, timer in ipairs(state.timers or {}) do
		table.insert(timer.due <= state.now and due or left, timer)
	end
	state.timers = left
	for _, timer in ipairs(due) do
		timer.fn()
	end
	FlushFrame(elapsed)
end

-- Test Dungeon, a working build's alone: a reload keeps a temporary CVar, so without this the game would go on hiding what
-- things are with the option off.
do
	Fresh()
	C_Secrets = { ShouldUnitIdentityBeSecret = function() return state.temp.addonMapRestrictionsForced == "1" end }
	ns.options.testDungeon = true
	C_CVar.SetTempCVar("addonMapRestrictionsForced", "1")
	Fire("PLAYER_ENTERING_WORLD", false, true)
	check("Test Dungeon: a reload turns it off, and the game shows what things are again",
		not ns.options.testDungeon and state.temp.addonMapRestrictionsForced == nil)
end

-- What a beta's log says of a cast: the key pressed with the line out, what it was bound to, and how the line came in.
do
	local messages = GetGameMessageInfo
	GetGameMessageInfo = function(id) return id == 419 and "ERR_FISH_NOT_HOOKED" or messages(id) end
	local function Hold(...)
		state.down = {}
		for _, key in ipairs({ ... }) do state.down[key] = true end
	end
	local function Bobber() Hold(); FlushFrame(); state.soft = "GameObject-0-1-2-3-35591-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end
	local function Tap(...) Hold(); FlushFrame(); Hold(...); FlushFrame(); Hold(); FlushFrame() end
	local function FishLoot() state.fishingLoot = true; Fire("LOOT_READY"); Fire("LOOT_OPENED"); state.fishingLoot = false end
	local function Caught() StopChannel(); FishLoot() end
	local HOOKED = "line key key=CTRL-` bound=INTERACTTARGET bobber=true"
	for _, row in ipairs({
		{ "the key hooks", function() Bobber(); Tap("CTRL", "`"); Caught() end, HOOKED .. "; line in result=catch by=key" },
		{ "the line in before the next frame", function() Bobber(); Hold("CTRL", "`"); Caught() end, HOOKED .. "; line in result=catch by=key" },
		{ "the loot in before the next frame and the stop", function() Bobber(); Hold("CTRL", "`"); FishLoot(); StopChannel() end,
			HOOKED .. "; line in result=catch by=key" },
		{ "Interact's key bound to something else since", function() Bobber(); state.bindings.E = "ASSISTTARGET"; Tap("E"); Caught() end,
			"line in result=catch by=click" },
		{ "Interact's own key", function() Bobber(); Tap("E"); Caught() end,
			"line key key=E bound=game bobber=true; line in result=catch by=key" },
		{ "the key pressed in a fight", function() Bobber(); state.combat = true; Tap("CTRL", "`"); state.combat = false; StopChannel(); Wait(1) end,
			"line key key=CTRL-` bound=fight bobber=true; line in result=none by=-" },
		{ "a click hooks", function() Bobber(); Caught() end, "line in result=catch by=click" },
		{ "the key pressed with no bobber picked, then a click", function() Tap("CTRL", "`"); Caught() end,
			"line key key=CTRL-` bound=TackletronGuardButton bobber=false; line in result=catch by=click" },
		{ "the key bound to something else without its modifier", function() Bobber(); Tap("`"); Caught() end, "line in result=catch by=click" },
		{ "the key typed in chat", function() Bobber(); state.typing = {}; Tap("CTRL", "`"); state.typing = nil; Caught() end,
			"line in result=catch by=click" },
		{ "the key pressed too early", function() Bobber(); Tap("CTRL", "`"); StopChannel(); Fire("UI_ERROR_MESSAGE", 419, "") end,
			HOOKED .. "; line in result=not_hooked by=key" },
		{ "the fish gets away", function() StopChannel(); Fire("UI_INFO_MESSAGE", 418, "") end, "line in result=escape by=click" },
		{ "no answer", function() StopChannel(); Wait(1) end, "line in result=none by=-" },
		{ "cast again before the loot comes", function() Bobber(); Tap("CTRL", "`"); StopChannel(); StartChannel(); FishLoot() end,
			HOOKED .. "; line in result=catch by=key" },
		{ "a release", function() Bobber(); Tap("CTRL", "`"); Caught() end, "", "v0.1.0" },
	}) do
		reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}
		state.version = row[4] or "v0.1.0-beta.9"
		state.bindings["CTRL-`"] = "CLICK TackletronButton:LeftButton"
		state.bindings.E = row[1]:find("Interact") and "INTERACTTARGET" or nil
		Load()
		EquipPole()
		Hold("CTRL", "`") -- the press that cast is still held
		StartChannel()
		FlushFrame()
		row[2]()
		Fire("PLAYER_LOGOUT")
		local lines = {}
		for line in table.concat(TackletronDB.log, "\n"):gmatch("line %l+ [^\n]+") do
			table.insert(lines, (line:gsub(" out_s=.*", "")))
		end
		local got = table.concat(lines, "; ")
		-- A release has no cast log at all, or it would look at the keys each frame and write nothing.
		check("the cast in a beta's log: " .. row[1], got == row[3] and (ns.castLog == nil) == (row[4] ~= nil), got)
	end
	state.version, GetGameMessageInfo = nil, messages
end

-- The pad's Y as the game sends it: down until let go, its press and release on the toolkit's button while that has it.
local Y_HELD = "CLICK JigBoltgripToolkitPadHold"
local function Seconds(count)
	for _ = 1, count * 10 do Wait(0.1, 0.1) end
end
local function Y(down)
	Seconds(0.2) -- the toolkit reads the pad ten times a second
	state.down = { PAD4 = down or nil }
	if KeyAction("PAD4") == Y_HELD then
		JigBoltgripToolkitPadHold.scripts.PreClick(JigBoltgripToolkitPadHold, "LeftButton", down)
	end
end
local LURE, FOOD, POLE = "CLICK TackletronLureSquare", "CLICK TackletronFoodSquare", "CLICK TackletronButton"
local function Picks()
	return KeyAction("PADDLEFT") == LURE, KeyAction("PADDRIGHT") == FOOD
end
local function GameHasDpad()
	return KeyAction("PADDLEFT") == nil and KeyAction("PADDRIGHT") == nil and KeyAction("PADDUP") == nil
end
local function LoginWithFood()
	PadLogin()
	state.bags[0][3] = 4593 -- Bristle Whisker Catfish
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
end
local function HoldY()
	LoginWithFood()
	Y(true); Seconds(0.6)
end

-- Edit Mode shows the row with no pole on, to be moved: its lure and food then took left and right on a held Y. A drag still
-- on as a fight began left the row there for the whole fight, since nothing can be moved in one.
do
	LoginWithFood()
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16); FlushFrame()
	local row = ns.holder
	local hidden, place = not row.shown, row.point
	EventRegistry.callbacks["EditMode.Enter"](); FlushFrame()
	Y(true); Seconds(0.6)
	check("Edit Mode with no pole on: the row shows, and with Y held left and right are the game's",
		hidden and row.shown and KeyAction("PADDLEFT") == nil and KeyAction("PADDRIGHT") == nil)
	Y(false); Seconds(0.2)

	local moving
	row.StartMoving = function() moving, row.point = true, {} end
	row.StopMovingOrSizing = function() moving = state.combat and moving end
	for _, frame in ipairs(state.frames) do
		if frame.parent == row and frame.scripts.OnDragStart then frame.scripts.OnDragStart(frame) end
	end
	local dragged = moving
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true; FlushFrame()
	check("a fight in the middle of a drag: the row is back in its place, hidden and let go before the lockdown",
		dragged and not moving and not row.shown and table.concat({ row.point[1], row.point[4], row.point[5] }, " ")
			== table.concat({ place[1], place[4], place[5] }, " "))
end

-- Ending the drag refreshes the row, which spoke of the fight before the weapons were swapped, then again after.
do
	Fresh()
	EquipPole(); FlushFrame()
	EventRegistry.callbacks["EditMode.Enter"](); FlushFrame()
	for _, frame in ipairs(state.frames) do
		if frame.parent == ns.holder and frame.scripts.OnDragStart then frame.scripts.OnDragStart(frame) end
	end
	local said, AddMessage = {}, DEFAULT_CHAT_FRAME.AddMessage
	DEFAULT_CHAT_FRAME.AddMessage = function(_, text) table.insert(said, text:match("Hostile.*")) end
	Fire("PLAYER_REGEN_DISABLED")
	DEFAULT_CHAT_FRAME.AddMessage = AddMessage
	check("a fight in the middle of a drag, the pole on: chat has one line, for the swap",
		#said == 1 and not said[1]:find("Press to", 1, true), table.concat(said, " / "))
end

local function Pictures(left, right, ring)
	return ns.lurePicture.inputKey == left and ns.foodPicture.inputKey == right
		and ns.lurePicture.holdAction == ring and ns.foodPicture.holdAction == ring
end

do
	LoginWithFood()
	check("controller mode: Y shows its hold ring under the lure and the food, and the D-pad is the game's",
		Pictures("PAD4", "PAD4", true) and GameHasDpad())
	Y(true)
	local filling = ns.lurePicture.holding == 0.5 and ns.foodPicture.holding == 0.5
	Seconds(0.3)
	local lure, food = Picks()
	check("controller mode, Y pressed: the rings fill for half a second, and left and right use nothing yet",
		filling and not lure and not food)
	Seconds(0.3)
	lure, food = Picks()
	check("controller mode, Y held: left is the lure's and right the food's, each shown with no ring",
		lure and food and Pictures("PADDLEFT", "PADDRIGHT", false) and rawget(ns.lurePicture, "holding") == nil)
	check("controller mode: the D-pad's press uses each square's own item",
		TackletronLureSquare.attributes.macrotext == "/use item:6529\n/use 16" and TackletronFoodSquare.attributes.macrotext == "/use item:4593")
	Y(false); Seconds(0.2)
	check("controller mode, Y let go: the D-pad is the game's and the pictures are Y again",
		GameHasDpad() and Pictures("PAD4", "PAD4", true) and ns.lurePicture.enabled == true)
	-- Tapped twice, then held: the fill ended before the direction showed, or its end put the hold mark beside it.
	Y(true); Y(false)
	local empty = rawget(ns.lurePicture, "holding") == nil
	Y(true); Seconds(0.6)
	check("controller mode, Y tapped then held: the tap empties the ring, and the direction shows with no fill left on it",
		empty and Picks() and ns.lurePicture.inputKey == "PADDLEFT" and rawget(ns.lurePicture, "holding") == nil)
end

do
	-- Y did nothing for the lure while a friend was targeted.
	LoginWithFood()
	state.units = { target = "friend" }
	Fire("PLAYER_TARGET_CHANGED")
	Y(true); Seconds(0.6)
	check("controller mode, someone selected: holding Y still gives left to the lure", (Picks()))
	state.units = nil
end

-- With nothing to use, Y is the game's, before a hold and in the middle of one.
for _, case in ipairs({
	{ "the line out", StartChannel },
	{ "the row dismissed", function()
		TackletronCharDB.weapons = nil
		TackletronDismissButton.scripts.PostClick(TackletronDismissButton)
	end },
	{ "no lure and no food", function()
		state.bags[0][2], state.bags[0][3] = nil, nil
		Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	end },
	{ "mouse and keyboard", function() state.gamepad = false; Fire("INPUT_DEVICE_INTERFACE_TRANSITION") end },
}) do
	LoginWithFood()
	case[2](); Seconds(0.2)
	local before = KeyAction("PAD4")
	HoldY()
	case[2](); Seconds(0.2)
	local lure, food = Picks()
	state.down = nil; Seconds(0.2)
	check("controller mode, " .. case[1] .. ": Y and the D-pad are the game's, also from the middle of a hold",
		before == nil and not lure and not food and KeyAction("PAD4") == nil and GameHasDpad(), before)
end

do
	-- One hold does one thing, and it has what was offered as Y was pressed; the pictures went on naming more.
	HoldY()
	for _, hook in ipairs(TackletronLureSquare.hooks.PreClick) do hook(TackletronLureSquare, "LeftButton", false) end
	Seconds(0.2)
	local _, food = Picks()
	check("controller mode, the lure used in a hold of Y: right does nothing more, and the food's picture is Y again",
		not food and ns.foodPicture.inputKey == "PAD4")
	PadLogin()
	Y(true); Seconds(0.6)
	state.bags[0][3] = 4593
	Fire("BAG_UPDATE_DELAYED"); FlushFrame(); Seconds(0.2)
	local lure
	lure, food = Picks()
	check("controller mode, food picked up in a hold of Y: right waits for the next hold, and so does its picture",
		lure and not food and ns.lurePicture.inputKey == "PADDLEFT" and ns.foodPicture.inputKey == "PAD4")
end

-- The line went out under a held Y, and the squares kept the direction or a filling ring once it was in.
for _, held in ipairs({ 0.2, 0.6 }) do
	LoginWithFood()
	Y(true); Seconds(held)
	StartChannel(); Seconds(0.1)
	local gray = ns.lurePicture.enabled == false and ns.foodPicture.enabled == false
	state.down = nil; Seconds(0.2)
	StopChannel()
	check("controller mode, the line out " .. held .. " s into a hold, then in: its pictures are gray while it is out, then Y with an empty ring",
		gray and Pictures("PAD4", "PAD4", true) and rawget(ns.lurePicture, "holding") == nil)
end

do
	-- Left was drawn for the lure while another addon had it, and stayed so once that one gave it back.
	LoginWithFood()
	local other = { addon = "Another" }
	state.gamepad = false; Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	CreateFrame("Button", "OtherAddonButton")
	local theirs = ns.toolkit:SetPadChoice(other, "left", "OtherAddonButton")
	state.gamepad = true; Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	Y(true); Seconds(0.6)
	theirs = theirs and KeyAction("PADDLEFT") == "CLICK OtherAddonButton" and ns.lurePicture.inputKey ~= "PADDLEFT"
	Y(false); Seconds(0.2)
	ns.toolkit:SetPadChoice(other, "left", nil)
	ns.RefreshButton()
	Y(true); Seconds(0.6)
	check("left another addon's: no picture says it uses the lure, and once given back it does",
		theirs and Picks() and ns.lurePicture.inputKey == "PADDLEFT")
end

do
	-- A direction with nothing to use took the action bar's button, or stayed taken after its item ran out.
	HoldY()
	state.bags[0][3] = nil
	Fire("BAG_UPDATE_DELAYED"); Seconds(0.1)
	local lure, food = Picks()
	local gone = lure and not food
	state.bags[0][3] = 4593
	Fire("BAG_UPDATE_DELAYED"); Seconds(0.1)
	lure, food = Picks()
	check("controller mode, Y held: the last food gone gives right back, and food picked up takes it", gone and lure and food)
end

-- The toolkit leaves Y to the game here, so its picture is gray, and lit again after.
for _, case in ipairs({
	{ "a menu open", function(on)
		state.padMenu = on
		EventRegistry.callbacks["Gamepad.PreferredGamepadInteractTargetChanged"]()
	end },
	{ "a shoulder held", function(on) state.targetModifier = on; state.onModifier() end },
	{ "both shoulders held", function(on) state.hudModifier = on; state.onHudModifier() end },
	{ "a trigger held", function(on) state.rightTrigger = on; GamepadMode.OnCrossBarModifierChanged("right", on) end },
	{ "a pet bar in place of the bar", function(on) state.petBar = on; state.onBar() end },
	{ "another addon's key on Y", function(on)
		state.bindings.PAD4 = on and "CLICK OtherAddonButton:LeftButton" or nil
		ns.ApplyBindings()
	end },
}) do
	LoginWithFood()
	case[2](true); Seconds(0.2)
	local gray = ns.lurePicture.enabled == false and ns.foodPicture.enabled == false
	case[2](false); Seconds(0.2)
	check("controller mode, " .. case[1] .. ": Y is gray under the lure and the food, and lit again after",
		gray and ns.lurePicture.enabled == true and ns.foodPicture.enabled == true)
end

do
	-- A player's own key on Y was taken from them by the choice, or not seen under the toolkit's hold.
	LoginWithFood(); Seconds(0.2)
	local held = KeyAction("PAD4") == Y_HELD
	state.bindings.PAD4 = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS"); Seconds(0.2)
	check("controller mode, own key put on Y: it fishes, and no lit picture says Y picks",
		held and KeyAction("PAD4") == "CLICK TackletronButton" and not (ns.lurePicture.shown and ns.lurePicture.enabled))
end

do
	HoldY()
	TackletronDB.autoSwapInCombat = false
	Fire("PLAYER_REGEN_DISABLED")
	check("controller mode, Y held as a fight starts: Y and the D-pad are the game's at once, and the fight's key stays armed",
		KeyAction("PAD4") == nil and GameHasDpad() and state.wrap.header.attributes.combatkeys == "PAD3"
			and ns.lurePicture.inputKey == "PAD4")
end

-- Gamepad Quick Equip: with no pole on, hold B, then press up. B is the game's too and is only read, so a press that did
-- something else there must offer nothing.
local INERT = "CLICK TackletronGuardButton"
local function Hands(pole)
	if pole then
		EquipPole()
	else
		state.equipped[16], state.equipped[17] = 1001, 1002
		Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	end
	Seconds(0.3)
	state.equips = nil
end
-- With the weapons in hand, after a pole was on: the square that puts them back has been drawn and hidden.
local function QuickLogin()
	PadLogin()
	state.padBindings.PAD2 = "GAMEPADACTIONBUTTON7"
	state.cvars.GamepadTargetingModifierVisualDelay = "0.25"
	ns.db.padQuickEquip = true
	ns.Reapply(); Seconds(0.3)
	Hands(false)
end
local function B(down)
	state.down = state.down or {}
	state.down.PAD2 = down or nil
end
-- The pole's square holds two pictures: B's, the hold one, and up's.
local function PoleSquare()
	local ring, up
	for _, f in ipairs(state.frames) do
		if rawget(f, "holdAction") and f.parent ~= ns.dismissButton and f.parent ~= ns.lureSquare and f.parent ~= ns.foodSquare then ring = f end
	end
	for _, f in ipairs(state.frames) do
		if rawget(f, "parent") == ring.parent and f ~= ring then up = f end
	end
	return ring.parent, ring, up
end

do
	QuickLogin()
	local pole, ring, up = PoleSquare()
	ns.db.padQuickEquip = false; ns.RefreshButton()
	B(true); Seconds(1)
	check("Quick Equip off: holding B offers nothing", not pole.shown and KeyAction("PADDUP") == nil)
	B(false); Seconds(0.2)
	ns.db.padQuickEquip = true; ns.RefreshButton(); Seconds(0.2)
	B(true); Seconds(0.2)
	local quiet = not pole.shown and KeyAction("PADDUP") == nil
	B(false); Seconds(1)
	check("a tap of B, shorter than Blizzard's visual delay, shows nothing", quiet and not pole.shown and KeyAction("PADDUP") == nil)
	B(true); Seconds(0.4)
	check("B held past the delay: the pole shows with B's ring filling for 0.5 s, and up does nothing yet",
		pole.shown and ring.shown and ring.inputKey == "PAD2" and ring.holding == 0.5 and not up.shown and KeyAction("PADDUP") == INERT)
	-- The bags are read again in the middle of it, with up's own key hidden under the offer's.
	Fire("BAG_UPDATE_DELAYED"); Seconds(0.3)
	check("the ring runs its full 0.5 s from when it shows, also as the bags change: up still does nothing", ring.shown and KeyAction("PADDUP") == INERT)
	Seconds(0.2)
	check("the ring full: the pole shows with up, which puts it on from its bag slot",
		pole.shown and up.shown and up.inputKey == "PADDUP" and not ring.shown and KeyAction("PADDUP") == POLE
			and select(2, Press("PADDUP")) == "/equipslot 16 0 1")
	-- With no pole on, Y was taken from the game for the pole.
	check("the pole offered: Y, left and right are the game's",
		KeyAction("PAD4") == nil and KeyAction("PADDLEFT") == nil and KeyAction("PADDRIGHT") == nil)
	B(false); Seconds(0.1)
	check("B let go: the pole is gone and up is the game's", not pole.shown and KeyAction("PADDUP") == nil)
	-- Up pressed early and held as the ring fills ran the pole on its release.
	B(true); Seconds(0.4)
	state.down.PADDUP = true; Seconds(0.5)
	local inertHeld = KeyAction("PADDUP") == INERT
	state.down.PADDUP = nil; Seconds(0.1)
	check("up held from mid-ring past full: it does nothing until let go, then puts the pole on",
		inertHeld and KeyAction("PADDUP") == POLE)
	-- Up let go after the offer ended ran the action bar's up.
	state.down.PADDUP = true; Seconds(0.1)
	local writes = state.rebound.PADDUP
	B(false); Seconds(0.3)
	local kept = not pole.shown and KeyAction("PADDUP") == POLE and state.rebound.PADDUP == writes
	state.down.PADDUP = nil; Seconds(0.1)
	check("B let go before up: up is left alone until it is let go, then is the game's", kept and KeyAction("PADDUP") == nil)
end

-- Up bound or moved with no pole on: nothing else reads the keys again.
do
	QuickLogin()
	local got = {}
	for _, key in ipairs({ "none", "PADDUP", "PADDDOWN", "none" }) do
		state.padBindings.PADDUP, state.padBindings.PADDDOWN = nil, nil
		if key ~= "none" then state.padBindings[key] = "GAMEPADACTIONBUTTON2" end
		Fire("UPDATE_BINDINGS"); Seconds(0.2)
		B(true); Seconds(1)
		table.insert(got, KeyAction("PADDUP") == POLE and "PADDUP" or KeyAction("PADDDOWN") == POLE and "PADDDOWN" or "none")
		B(false); Seconds(0.2)
	end
	got = table.concat(got, " ")
	check("up unbound, bound, moved and unbound again: holding B puts the pole on the key up has then", got == "none PADDUP PADDDOWN none", got)
end

-- B does something else here, so its hold offers nothing. A target is gone before the press is read.
for _, case in ipairs({
	{ "someone selected", function(on) state.units = on and { target = "friend" } or nil end },
	{ "the target the press clears", function(on) state.units = on and { target = "friend" } or nil end, true },
	{ "the menu the press closes", function(on) state.padMenu = on end, true },
	{ "a cast the client hides", function(on) state.hiddenCast = on end },
	{ "a shoulder held", function(on) state.targetModifier = on end },
	{ "a trigger held", function(on) state.rightTrigger = on end },
	{ "a pet bar in place of the bar", function(on) state.petBar = on end },
}) do
	local name, Set, endsAtPress = unpack(case)
	QuickLogin()
	local pole = PoleSquare()
	Set(true); Seconds(0.2)
	if endsAtPress then Set(nil) end
	B(true); Seconds(1)
	check("holding B with " .. name .. ": no pole is offered", not pole.shown and KeyAction("PADDUP") == nil)
end

do
	-- B pressed while coasting to a stop did nothing however long it was held.
	QuickLogin()
	state.moving = true; Seconds(0.2)
	B(true); Seconds(1)
	local moving = KeyAction("PADDUP")
	state.moving = nil; Seconds(0.4)
	local early = KeyAction("PADDUP")
	Seconds(0.6)
	local still = KeyAction("PADDUP")
	state.moving = true; Seconds(0.1)
	check("B held on the move: the pole is offered once the player has stood still for the hold, and not after they move on",
		moving == nil and early ~= POLE and still == POLE and KeyAction("PADDUP") == nil, still)
end

do
	-- One press of B put the pole on with up, then took it off again as B's other hold ran out.
	QuickLogin()
	local pole = PoleSquare()
	B(true); Seconds(0.9)
	state.down.PADDUP = true
	EquipPole(); state.equips = nil; Seconds(0.1)
	local kept = KeyAction("PADDUP") == POLE
	state.down.PADDUP = nil; Seconds(1.5)
	check("the pole put on by up, B still down: it stays on, its picture is gone, and up is the game's once let go",
		kept and state.equips == nil and not pole.shown and KeyAction("PADDUP") == nil)
	B(false); Seconds(0.2)
	B(true); Seconds(0.7)
	check("the next hold of B puts the weapons back", state.equips and state.equips[1] == "item:1001>16", state.equips and #state.equips)
	-- And the other way round, with the pole put on from the bags.
	B(false); Hands(false); Hands(true)
	B(true); Seconds(0.7); Hands(false); Seconds(1.5)
	check("the weapons back, B still down: the same press offers no pole", not pole.shown and KeyAction("PADDUP") == nil)
	B(false); Seconds(0.2)
	B(true); Seconds(0.9)
	check("the next hold of B offers the pole", pole.shown and KeyAction("PADDUP") == POLE)
end

-- What ends an offer while B is down, as the ring fills and once it is full. Up stayed Tackletron's after it.
for _, held in ipairs({ 0.4, 0.9 }) do
	QuickLogin()
	local pole = PoleSquare()
	B(true); Seconds(held)
	local offered = pole.shown and KeyAction("PADDUP") ~= nil
	Fire("PLAYER_REGEN_DISABLED")
	local ended = not pole.shown and KeyAction("PADDUP") == nil
	state.combat = true; Seconds(1)
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED"); Seconds(1)
	check("a fight " .. held .. " s into a hold of B: up is the game's before the lockdown, and that press offers nothing after it",
		offered and ended and not pole.shown and KeyAction("PADDUP") == nil)
	for _, case in ipairs({
		{ "a gamepad menu", function(open) state.padMenu = open end },
		{ "Edit Mode", function(open)
			GamepadMainActionBarFrame.editModeActive = open
			EventRegistry.callbacks[open and "EditMode.Enter" or "EditMode.Exit"]()
		end },
	}) do
		local name, Set = unpack(case)
		QuickLogin()
		pole = PoleSquare()
		B(true); Seconds(held)
		offered = pole.shown and KeyAction("PADDUP") ~= nil
		Set(true); Seconds(0.1)
		ended = not pole.shown and KeyAction("PADDUP") == nil
		Set(nil); Seconds(1)
		check(name .. " opened " .. held .. " s into a hold of B: the pole is gone, and does not come back in that press as it closes",
			offered and ended and not pole.shown and KeyAction("PADDUP") == nil)
	end
end

do
	-- Edit Mode shows the row with no pole on, and with it the square that B's hold works.
	QuickLogin()
	local pole = PoleSquare()
	GamepadMainActionBarFrame.editModeActive = true
	EventRegistry.callbacks["EditMode.Enter"](); Seconds(0.2)
	B(true); Seconds(1)
	local shown, quiet = ns.holder.shown, state.equips == nil and not pole.shown and KeyAction("PADDUP") == nil
	GamepadMainActionBarFrame.editModeActive = nil
	EventRegistry.callbacks["EditMode.Exit"](); Seconds(1)
	check("the row shown in Edit Mode with no pole on: holding B swaps nothing and offers nothing, also as Edit Mode closes",
		shown and quiet and state.equips == nil and not pole.shown and KeyAction("PADDUP") == nil)
	B(false)
end

do
	-- The pole put on from the bags in the middle of a hold of Y: the same hold never uses the lure.
	QuickLogin()
	Y(true); Seconds(0.2)
	EquipPole(); Seconds(0.6)
	check("the pole put on with Y down: left is the lure's only from the next hold",
		ns.lurePicture.shown and KeyAction("PADDLEFT") ~= LURE)
end

local function EditMode(open)
	EventRegistry.callbacks[open and "EditMode.Enter" or "EditMode.Exit"](); FlushFrame()
end
-- What the player has in hand in Edit Mode: the row's box and, once that is pressed, its settings.
local function RowInEditMode()
	local at = {}
	for _, frame in ipairs(state.frames) do
		if frame.parent == ns.holder and frame.scripts.OnDragStart then at.box = frame end
		if frame.text == HUD_EDIT_MODE_REVERT_CHANGES then at.revert, at.settings = frame, frame.parent end
		if frame.text == HUD_EDIT_MODE_RESET_POSITION then at.reset = frame end
		if rawget(frame, "Forward") then at.slider = frame end
	end
	-- Dropped with its center at x, y on the screen; the client answers in the frame's own scale.
	function at.Drag(x, y)
		at.box.scripts.OnDragStart(at.box)
		ns.holder.GetCenter = function(row) return x / row:GetScale(), y / row:GetScale() end
		at.box.scripts.OnDragStop(at.box)
	end
	function at.LetGo()
		for _, hook in ipairs(at.slider.Slider.hooks.OnMouseUp) do hook(at.slider.Slider, "LeftButton") end
	end
	function at.Size(size)
		at.slider:SetValue(size)
		at.LetGo()
	end
	function at.Press(button) if button.enabled then button.scripts.OnClick(button) end end
	return at
end

do
	-- The cast bar's own place, saved again at each cast, must never take the row from where the player dragged it.
	Fresh()
	EquipPole()
	local row = ns.holder
	local function Cast(x, top)
		castBar.x, castBar.top = x, top
		castBar.hooks.OnShow(PlayerCastingBarFrame)
	end
	local function At()
		local point = row.point
		return ("%s %s %d %d"):format(point[1], point[3], point[4], point[5])
	end
	Cast(500, 100)
	local above = At()
	EditMode(true)
	local edit = RowInEditMode()
	edit.Drag(700, 600)
	EditMode(false)
	local dragged = At()
	Cast(500, 100)
	local afterCast = At()
	EditMode(true); Cast(400, 200); EditMode(false)
	Cast(400, 200)
	check("the row dragged in Edit Mode, mouse and keyboard: a cast and a moved cast bar leave it there",
		above == "BOTTOM BOTTOM 0 112" and dragged == "CENTER CENTER 200 200" and afterCast == dragged and At() == dragged,
		above .. ", " .. dragged .. ", " .. afterCast .. ", " .. At())
	EditMode(true)
	edit.Press(edit.reset)
	EditMode(false)
	Cast(400, 200)
	check("its position reset: the row is above the cast bar again, where that is now", At() == "BOTTOM BOTTOM -100 212", At())
	castBar.x, castBar.top = 500, 100
end

do
	-- Offsets and centers are in the row's own scale, so a size moved the row off its place, or put it over the cast bar or
	-- the pad bars. From the screen's bottom, or from the top of the pad bars' page markers.
	local BAR_TOP = { mouse = 100, pad = 0 }
	for _, case in ipairs({
		-- device, dragged, size, the row's center as at 100%
		{ "mouse", false, 50, 134.5 }, { "mouse", false, 140, 134.5 }, { "mouse", false, 200 },
		{ "pad", false, 50, 54 }, { "pad", false, 120, 54 }, { "pad", false, 200 },
		{ "mouse", true, 50, 200 }, { "mouse", true, 200, 200 }, { "pad", true, 200, 200 },
	}) do
		local device, dragged, size, center = unpack(case)
		if device == "pad" then PadLogin() else Fresh(); EquipPole() end
		EditMode(true)
		local edit = RowInEditMode()
		-- Dropped once at another size, so both the reading and the placing are at a scale.
		if dragged then edit.Size(150); edit.Drag(700, 600) end
		edit.Size(size)
		EditMode(false)
		castBar.hooks.OnShow(PlayerCastingBarFrame)
		local scale, point = ns.holder:GetScale(), ns.holder.point
		local x, y = point[4] * scale, point[5] * scale
		if point[1] == "BOTTOM" then y = y + 45 / 2 * scale end
		local lowest = y - (device == "pad" and 42 or 45 / 2) * scale
		check(("the row at %d%%, %s, %s: its center %s"):format(size, device, dragged and "dragged" or "never dragged",
			center and "stays" or "rises only as far as keeps it off the bar"),
			scale == size / 100 and math.abs(x - (dragged and 200 or 0)) < 0.01
				and (center and math.abs(y - center) < 0.01 or not center and lowest >= BAR_TOP[device] and lowest < BAR_TOP[device] + 12),
			("scale %s, x %s, y %s, lowest %s"):format(scale, x, y, lowest))
	end
end

do
	-- Revert Changes went back to an earlier visit's row, or took the other device's with it.
	reset(); TackletronDB, ns = nil, {}
	TackletronCharDB = { schema = 7, rowSpots = { pad = { x = 0.1, y = 0.1, size = 120 }, mouse = { x = 0.2, y = 0.2, size = 80 } } }
	state.gamepad = true
	Load(); EquipPole()
	local function Device(pad) state.gamepad = pad; Fire("INPUT_DEVICE_INTERFACE_TRANSITION") end
	local function Row() return ("%d%% %d %d"):format(ns.holder.scale * 100 + 0.5, ns.holder.point[4] * ns.holder.scale + 0.5, ns.holder.point[5] * ns.holder.scale + 0.5) end
	local opened = Row()
	EditMode(true)
	local edit = RowInEditMode()
	local quiet = not edit.revert.enabled and edit.reset.enabled
	edit.Size(150); edit.Drag(700, 600); edit.Press(edit.reset)
	local changed = edit.revert.enabled and not edit.reset.enabled and edit.slider.value == 150
	Device(false)
	local other = Row() == "80% 200 160" and not edit.revert.enabled and edit.slider.value == 80
	Device(true)
	edit.Press(edit.revert)
	check("Revert Changes: place and size are as Edit Mode opened, on this device alone, and it is off again",
		quiet and changed and other and opened == "120% 100 80" and Row() == opened and not edit.revert.enabled and edit.slider.value == 120,
		("%s, %s, %s, %s, %s"):format(tostring(quiet), tostring(changed), tostring(other), opened, Row()))
	edit.Size(200)
	EditMode(false); EditMode(true)
	check("Edit Mode opened again: the last visit's change is no longer one to revert", not edit.revert.enabled and Row() == "200% 100 80", Row())
	EditMode(false)
end

do
	-- The settings are no part of the row, so in a fight they stayed up with a slider that moves a protected frame.
	Fresh()
	EquipPole()
	EditMode(true)
	local edit = RowInEditMode()
	edit.box.scripts.OnMouseDown(edit.box)
	local shown = edit.settings.shown
	edit.slider:SetValue(150)
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	local gone = not edit.settings.shown and not edit.box.shown
	state.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	check("a fight starting while the row is sized in Edit Mode: its settings close, and the size chosen stays",
		shown and gone and edit.box.shown and not edit.settings.shown and ns.holder:GetScale() == 1.5)
	EditMode(false)
end

do
	-- A key taken from the button while it was down never brought the release, and the button stayed drawn pressed.
	PadLogin()
	TackletronButton.buttonState = "PUSHED"
	StartChannel()
	local lineOut = TackletronButton.buttonState
	StopChannel()
	TackletronButton.buttonState = "PUSHED"
	ns.ApplyBindings()
	local kept = TackletronButton.buttonState
	Fire("PLAYER_REGEN_DISABLED"); Fire("PLAYER_REGEN_ENABLED")
	check("a press whose key goes elsewhere, or into a fight, leaves the button drawn released; one that keeps its key is left pressed",
		lineOut == "NORMAL" and kept == "PUSHED" and TackletronButton.buttonState == "NORMAL")
end

do
	-- The squares closed up when one was absent, so left and right on the D-pad named the wrong one.
	Fresh()
	EquipPole()
	local function Row()
		return table.concat({ ns.lureSquare.point[1], ns.lureSquare.point[3], ns.foodSquare.point[1], ns.foodSquare.point[3] }, " "),
			ns.lureSquare.point[2] == ns.button and ns.foodSquare.point[2] == ns.button
	end
	local lureOnly, anchored = Row()
	state.bags[0][2], state.bags[0][3] = nil, 4593
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	local foodOnly, still = Row()
	check("the row: lure left of the fishing button and food right, whichever items are there",
		lureOnly == "RIGHT LEFT LEFT RIGHT" and foodOnly == lureOnly and anchored and still)
end

do
	-- A bright button picture promised Tackletron's press where the game's would answer.
	local function Prompts()
		return ns.keyPicture.shown and ns.keyPicture.enabled, ns.lurePicture.shown and ns.lurePicture.enabled
	end
	PadLogin()
	local x, y = Prompts()
	local ours = x == true and y == true and ns.button.icon.shade == 1 and ns.lureSquare.icon.shade == 1
	state.units = { target = "npc" }
	Fire("PLAYER_TARGET_CHANGED")
	x, y = Prompts()
	check("controller mode, someone selected: the fishing button's picture is gray and its icon dim, as Interact is the game's, and Y stays bright",
		ours and x == false and y == true and ns.button.icon.shade == 0.4 and ns.lureSquare.icon.shade == 1)
	state.units = nil
	Fire("PLAYER_TARGET_CHANGED")
	StartChannel()
	x, y = Prompts()
	local idle = x == false and y == false
	state.soft = "GameObject-0-1-2-3-35591-6"
	Fire("PLAYER_SOFT_INTERACT_CHANGED")
	x, y = Prompts()
	local hooks = x == true and y == false
	state.targetModifier = true
	state.onModifier()
	local shoulder = Prompts()
	state.targetModifier = false
	state.onModifier()
	check("controller mode, the line out: X is greyed while it does nothing, bright once it hooks, greyed under a shoulder; Y is greyed",
		idle and hooks and shoulder == false and Prompts() == true)
	state.soft = nil
	StopChannel()
	TackletronDB.autoSwapInCombat = false
	Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	ns.RefreshButton()
	check("controller mode, a fight with the pole on: the lure's picture shows greyed",
		ns.lurePicture.shown == true and ns.lurePicture.enabled == false)
	-- The options open in a fight too, and the key keeps what the fight started with.
	local armed = ns.keyPicture.enabled
	TackletronDB.swapInCombat = false
	ns.Reapply()
	check("controller mode, Combat Weapon Swap turned off in a fight: the picture stays bright while the key still swaps",
		armed == true and ns.keyPicture.enabled == true, tostring(armed) .. " " .. tostring(ns.keyPicture.enabled))
	TackletronDB.swapInCombat = true
	state.combat = false
	state.gamepad = false
	Fire("PLAYER_REGEN_ENABLED")
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("mouse and keyboard: no pictures, and nothing dimmed for a key",
		not ns.keyPicture.shown and not ns.lurePicture.shown and ns.button.icon.shade == 1)
end

do
	-- The row kept one device's art after a switch to the other.
	PadLogin()
	local pad = ns.button.NormalTexture.atlas
	local empty = ns.foodSquare.shown
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	local mouse, gone = ns.button.NormalTexture.atlas, not ns.foodSquare.shown
	state.gamepad = true
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("the art follows the device both ways; an empty slot is drawn on a controller only",
		pad == "gamepad-actionbar-circleslot-border-normal" and mouse == "own NormalTexture"
			and ns.button.NormalTexture.atlas == pad and empty and gone and ns.foodSquare.shown)
end

do
	-- The line out, nothing soft-targeted: the guard took the pad's button even where the game owns it.
	local rows = {
		{ "nothing held", function() end, "CLICK TackletronGuardButton" },
		{ "a gamepad menu open", function()
			state.padMenu = true
			EventRegistry.callbacks["Gamepad.PreferredGamepadInteractTargetChanged"]() end, nil },
		{ "a shoulder held", function() state.targetModifier = true; state.onModifier() end, nil },
		{ "a bar trigger held", function()
			state.rightTrigger = true; GamepadMode.OnCrossBarModifierChanged("right", true) end, nil },
		{ "a pet bar in the top bar's place", function() state.petBar = true; state.onBar() end, nil },
		{ "an NPC beside the line", function() state.units = { softinteract = "npc" }; Fire("PLAYER_SOFT_INTERACT_CHANGED") end,
			"CLICK TackletronGuardButton" },
	}
	for _, row in ipairs(rows) do
		PadLogin()
		StartChannel()
		row[2]()
		FlushFrame()
		check("controller mode, line out and no bobber yet, " .. row[1] .. ": the Interact button is "
			.. (row[3] and "held inert" or "the game's"), KeyAction("PAD3") == row[3], KeyAction("PAD3"))
	end
end

do
	-- A keyboard key of the player's own made the pad prompt say the press fishes while a menu owned the button.
	PadLogin()
	StartChannel()
	state.soft = "GameObject-0-1-2-3-35591-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED"); FlushFrame()
	state.bindings.G = "CLICK TackletronButton:LeftButton"; Fire("UPDATE_BINDINGS")
	state.padMenu = true
	EventRegistry.callbacks["Gamepad.PreferredGamepadInteractTargetChanged"](); FlushFrame()
	check("controller mode, a menu open, a keyboard own key bound, the bobber targeted: the pad prompt does not say it fishes",
		not ns.fishes)
	state.padMenu = nil
	EventRegistry.callbacks["Gamepad.PreferredGamepadInteractTargetChanged"](); FlushFrame()
	local fishes = ns.fishes
	state.petBar = true; state.onBar()
	check("controller mode, a pet bar in the top bar's place, the bobber targeted: nor does it then", fishes and not ns.fishes)
end

do
	-- With Cast on Key Down off, a pad's button waited for the release, unlike the pad bars' own buttons.
	PadLogin()
	state.cvars.ActionButtonUseKeyDown = "0"
	Fire("CVAR_UPDATE", "ActionButtonUseKeyDown", "0")
	ns.ApplyBindings()
	local press, release = Click("TackletronButton", 0.1)
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	local keyPress, keyRelease = Click("TackletronButton", 0.1)
	check("Cast on Key Down off: the button still casts on the press on a controller, and on the release with a keyboard",
		press == "/cast Fishing" and release == "" and keyPress == "" and keyRelease == "/cast Fishing")
end

do
	-- Beside an addon that owns the pad's buttons, the row showed X and dimmed as if the game had taken it.
	PadLogin()
	state.otherAddon = "ConsolePort"
	ns.ApplyBindings()
	ns.RefreshButton()
	check("ConsolePort beside the Gamepad UI: no pictures, and nothing dimmed",
		not ns.keyPicture.shown and not ns.lurePicture.shown and ns.button.icon.shade == 1 and ns.lureSquare.icon.shade == 1)
end

do
	-- A keyboard key of the player's own took X from the pad, which then said there was no target.
	PadLogin()
	state.bindings.J = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	ns.RefreshButton()
	local pad = KeyAction("PAD3") == "CLICK TackletronButton" and ns.keyPicture.shown
	-- And a pad button of the player's own took F from the keyboard.
	state.bindings.J, state.bindings.PAD1 = nil, "CLICK TackletronButton:LeftButton"
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("each device's own key counts only there: X fishes beside a keyboard key, F beside a pad button",
		pad and KeyAction("F") == "CLICK TackletronButton")
end

do
	-- Keys read on one device were kept after a switch to the other.
	PadLogin()
	state.down = { PAD3 = true }
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	local mouse = KeyAction("PAD3") == nil and KeyAction("F") == "CLICK TackletronButton"
	state.down, state.gamepad = { F = true }, true
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	state.down = nil
	check("a switch of device: each has its own keys, with nothing left on the other's",
		mouse and KeyAction("F") == nil and KeyAction("PAD3") == "CLICK TackletronButton")
end

do
	-- A controller's empty slot stays shown, and kept the last item's macro for the next press.
	PadLogin()
	state.bags[0][2] = nil
	Fire("BAG_UPDATE_DELAYED"); FlushFrame()
	check("controller mode, the last lure gone: its slot shows and uses nothing",
		ns.lureSquare.shown and ns.lureSquare.attributes.macrotext == "")
end

do
	-- The round mask stayed on the fishing icon after a switch to mouse and keyboard.
	PadLogin()
	local round = ns.button.mask.shown == true and ns.button.IconMask.shown == false
	state.gamepad = false
	Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
	check("the controller's mask goes with its art, and the button's own comes back",
		round and ns.button.mask.shown == false and ns.button.IconMask.shown == true)
end

-- A hand-edited or damaged saved file raised Lua errors at login or on the next catch.
do
	local rows = {
		{ "lures setting not a number", {}, { schema = 7, lureMode = "auto" } },
		{ "row spot with no height", { schema = 7, castBarSpot = { dx = 0 } }, {} },
		{ "moved row's spots not a table", { schema = 7, rowSpots = 5 }, {} },
		{ "moved row's spot with no height", { schema = 7, rowSpots = { mouse = { x = 0 } } }, {} },
		{ "moved row's size not a number", { schema = 7, rowSpots = { mouse = { x = 0, y = 0, size = "big" } } }, {} },
		{ "zone record with no hook counts", {}, { schema = 7, zoneFishing = { [1429] = { minLanded = 1 } } } },
		{ "a character's option of the wrong kind", { schema = 6, lureMode = "bad", chatAlerts = false }, { schema = 6 }, false },
		{ "the account's start options of the wrong kind", { schema = 6 }, { schema = 6, newCharacter = { lureMode = "auto", chatAlerts = false } }, false },
		{ "the account's start options not a table", { schema = 6, chatAlerts = false }, { schema = 6, newCharacter = 5 }, false },
		{ "a character's own option of the wrong kind", { schema = 7, characterSettings = true, settings = { lureMode = "bad", chatAlerts = false } }, { schema = 7 }, false },
		{ "a character's own lure setting out of range", { schema = 7, characterSettings = true, settings = { lureMode = 4, chatAlerts = false } }, { schema = 7 }, false },
		{ "a character's own options not a table", { schema = 7, characterSettings = true, settings = 5 }, { schema = 7, chatAlerts = false }, false },
	}
	for _, row in ipairs(rows) do
		reset(); TackletronDB, TackletronCharDB = row[3], row[2]; ns = {}
		state.map = 1429
		local ok = pcall(function()
			Load()
			EquipPole(); StartChannel()
			ns.RecordHook(true)
		end)
		check("damaged save, " .. row[1] .. ": login and a catch run, that setting at its default and a good one kept",
			ok and ns.holder:GetScale() == 1 and ns.options.lureMode == ns.LURE_NEEDED and ns.options.chatAlerts == (row[4] == nil))
	end
end

-- Character Specific Settings: one character keeps its own options, and the account's stay as they were.
do
	local register, settings = rawget(Settings, "RegisterAddOnSetting"), {}
	Settings.RegisterAddOnSetting = function(_, _, key, store)
		local setting = setmetatable({}, { __index = inert })
		function setting:SetValueChangedCallback(fn) self.changed = fn end
		function setting:GetValue() return store[key] end
		function setting:NotifyUpdate() if self.changed then self.changed(self, store[key]) end end
		function setting:SetValue(value) store[key] = value; self:NotifyUpdate() end
		settings[key] = setting
		return setting
	end
	local function RightClick() return pcall(ns.lureSquare.scripts.PostClick, ns.lureSquare, "RightButton") end
	Fresh()
	EquipPole()
	settings.characterSettings:SetValue(true)
	check("a character's own options on: a right-click on the lure changes only its own",
		RightClick() and ns.options.lureMode == ns.LURE_NEVER and TackletronDB.lureMode == ns.LURE_NEEDED)
	settings.characterSettings:SetValue(false)
	check("own options off: the account's lure setting is back, and the square's corner marks with it",
		ns.options.lureMode == ns.LURE_NEEDED and ns.lureSquare.autoMarks == true)
	settings.characterSettings:SetValue(true)
	check("own options on again: the character's lure setting was kept, and the marks go",
		ns.options.lureMode == ns.LURE_NEVER and ns.lureSquare.autoMarks == false)
	settings.characterSettings:SetValue(false)

	reset(); ns = {}
	TackletronDB, TackletronCharDB = { schema = 7 }, { schema = 7, characterSettings = true, settings = { lureMode = 1 } }
	Load()
	EquipPole()
	settings.characterSettings:SetValue(false)
	check("own options off with none saved on the account: the lure setting is at its default and a right-click works",
		RightClick() and ns.options.lureMode == ns.LURE_NEVER)
	Settings.RegisterAddOnSetting = register
end

do
	-- Fishing was recognized by its name; by ID, each rank's channel has to be known.
	Fresh()
	EquipPole()
	state.channel = 18248
	Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
	check("an Artisan's rank Fishing channel is taken as the line out", ns.IsHooking() == true)
end

-- Work repeated for the same answer: a catch took a 5.9 ms frame, the pole going on 11 ms (Deck, 2026-12-14 to 20).
do
	-- Counts the calls to owner[name] while run runs.
	local function Calls(owner, name, run)
		local original, calls = owner[name], 0
		owner[name] = function(...) calls = calls + 1; return original(...) end
		run()
		owner[name] = original
		return calls
	end
	-- Another spell's channel read every key and wrote the temporary CVars again, as it started and as it ended.
	Fresh()
	EquipPole()
	local again = Calls(_G, "GetBindingKey", function()
		state.channel = 5143
		Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
		StopChannel()
	end)
	check("another spell's channel: no key is read again", again == 0, again)

	local function Announce() EventRegistry.callbacks["Gamepad.PreferredGamepadInteractTargetChanged"](); FlushFrame() end
	local function Bobber() state.soft = "GameObject-0-1-2-3-35591-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end

	PadLogin()
	Announce()
	local calls = Calls(_G, "ClearOverrideBindings", function() for _ = 1, 5 do Announce() end end)
	check("the pad bars announce a target with no menu change: no rebind", calls == 0, calls)
	StartChannel()
	calls = Calls(_G, "ClearOverrideBindings", function() Bobber(); Bobber() end)
	check("the bobber targeted, announced twice: one rebind", calls == 1, calls)
	calls = Calls(ns, "RefreshButton", function() StopChannel(); StartChannel() end)
	check("the line in and out: the row is not drawn again", calls == 0, calls)

	-- All three volumes in the pole's own frame took 5 ms of it, and an addon that put its music back each frame kept
	-- ambience and dialog from being lowered.
	local setTemp, sets = C_CVar.SetTempCVar, 0
	local function OthersMusic() setTemp("Sound_MusicVolume", "0.5"); Fire("CVAR_UPDATE", "Sound_MusicVolume", "0.5") end
	for _, case in ipairs({
		{ "alone", nil, "0 1 1 1 0 0" },
		{ "beside an addon that puts its music back each frame", "each frame", "0 1 1 1 1 1" },
		{ "beside an addon that puts its music back at once", "at once", "0 1 1 1 0 0" },
	}) do
		local name, contested, expected = unpack(case)
		Fresh()
		C_CVar.SetTempCVar = function(cvar, value)
			setTemp(cvar, value)
			if cvar:find("^Sound_") then sets = sets + 1 end
			Fire("CVAR_UPDATE", cvar, value)
			if contested == "at once" and cvar == "Sound_MusicVolume" then OthersMusic() end
		end
		local perFrame = {}
		local function Count()
			perFrame[#perFrame + 1], sets = sets, 0
			if contested == "each frame" then OthersMusic() end
		end
		sets = 0
		state.equipped[16] = 6256
		Fire("PLAYER_EQUIPMENT_CHANGED", 16)
		Count()
		for _ = 1, 5 do FlushFrame(); Count() end
		C_CVar.SetTempCVar = setTemp
		perFrame = table.concat(perFrame, " ")
		check("the pole going on lowers one volume a frame, " .. name, perFrame == expected
			and tonumber(GetCVar("Sound_AmbienceVolume")) == 0.1 and tonumber(GetCVar("Sound_DialogVolume")) == 0.2, perFrame)
	end

	-- One second at 60 frames, no key held.
	for _, case in ipairs({ { "the pole on", true }, { "Quick Equip waiting", false } }) do
		local name, poleOn = unpack(case)
		Fresh()
		state.gamepad = true
		state.padBindings = { PAD2 = "GAMEPADACTIONBUTTON7", PAD4 = "GAMEPADACTIONBUTTON6", PADDUP = "GAMEPADACTIONBUTTON2" }
		ns.db.padQuickEquip = true
		if poleOn then EquipPole() end
		ns.Reapply()
		calls = Calls(topBar, "IsActionBarUsable", function()
			for _ = 1, 60 do
				for _, f in ipairs(state.frames) do
					if f.shown and f.scripts.OnUpdate and (f == ns.holdIcon) == poleOn then f.scripts.OnUpdate(f, 1 / 60) end
				end
			end
		end)
		check("a second with no button down, " .. name .. ": menus are read about ten times, not sixty", calls > 5 and calls <= 25, calls)
	end
end

-- Open Clams uses an item with no key press, so at the wrong moment it sells the clam or opens one no catch asked for.
do
	local CLAM, atLogin = 5524, nil
	local function Bags() Fire("BAG_UPDATE_DELAYED"); FlushFrame(); FlushFrame() end
	local function Catch()
		state.fishingLoot = true
		Fire("LOOT_READY"); Fire("LOOT_OPENED")
		state.fishingLoot = false
		Fire("LOOT_CLOSED"); FlushFrame(); FlushFrame()
	end
	local function Lands() state.bags[0][3] = CLAM; Bags() end
	local function Open(window) _G[window] = { IsShown = function() return true end } end
	for _, row in ipairs({
		{ "two clams in the bags, two catches: one opens for each", function()
			state.bags[0][4] = CLAM; Catch(); state.used = state.used .. "then "; Catch() end, "0:3 then 0:4 " },
		{ "a clam that lands after its window closes: it opens", function()
			state.bags[0][3] = nil; Catch(); state.now = 1000.5; Lands() end, "0:3 " },
		{ "a clam looted elsewhere ten seconds after a catch: it stays closed", function()
			state.bags[0][3] = nil; Catch(); state.now = 1010; Lands() end },
		{ "the option never turned on: none opens", function() ns.options.openClams = atLogin; Catch() end },
		{ "turned on just after a catch: that catch opens none", function()
			ns.options.openClams = atLogin; Catch(); ns.options.openClams = true; Bags() end },
		-- Using it there sells it, or hands it to the other player.
		{ "a merchant open: none opens", function() Open("MerchantFrame"); Catch() end },
		{ "a trade open: none opens", function() Open("TradeFrame"); Catch() end },
		-- The meat had no slot to go to.
		{ "free slots in a quiver alone: none opens", function()
			state.freeSlots = { [0] = { 1, 0 }, [1] = { 8, 1 } }; Catch() end },
		{ "the line already out again: none opens", function() state.channel = 7620; Catch() end },
		{ "a fight: none opens", function() state.combat = true; Catch() end },
	}) do
		local name, play, expected = unpack(row, 1, 3)
		Fresh()
		EquipPole()
		state.now, atLogin, ns.options.openClams = 1000, ns.options.openClams, true
		state.freeSlots, state.bags[0][3] = { [0] = { 2, 0 } }, CLAM
		play()
		MerchantFrame, TradeFrame = nil, nil
		check("Open Clams, " .. name, state.used == expected, state.used)
	end
end
