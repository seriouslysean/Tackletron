-- Offline behavior checks: loads the addon's real files against a stand-in client that keeps the
-- state a player would see (key bindings, CVars, equipped items) and checks that state.
-- luajit tests/behavior.lua .
local repo = arg[1] or "."
local failed = false
local function check(label, ok)
	print((ok and "PASS " or "FAIL ") .. label)
	if not ok then
		failed = true
	end
end

-- Anything not modelled answers every call with itself, so UI calls (Settings, tooltips, textures)
-- run without effect.
local inert = setmetatable({}, { __index = function(t) return t end, __call = function(t) return t, t end })

-- Client state.
local state = {}
local function reset()
	state = {
		combat = false,
		bindings = { F = "INTERACTTARGET" }, -- key -> action, as saved in Keybindings
		overrides = {}, -- key -> action while an addon overrides it
		cvars = { SoftTargetInteract = "1", SoftTargetIconGameObject = "0", Sound_MusicVolume = "0.5",
			Sound_AmbienceVolume = "0.5", Sound_DialogVolume = "1", Sound_SFXVolume = "1" },
		equipped = { [16] = 1001, [17] = 1002 }, -- sword and shield
		bags = { [0] = { [1] = 6256, [2] = 6529 } }, -- Fishing Pole, Shiny Bauble
		temp = {}, -- temporary CVar values
		soft = nil, -- soft interact GUID
		channel = nil, -- channelled spell ID
		lureOn = false,
		map = 1429,
		frames = {},
		nextFrame = {},
	}
end
reset()

local items = { [1001] = { 2, 7 }, [1002] = { 4, 6 }, [6256] = { 2, 20 }, [6529] = { 0, 8 } } -- class, subclass
local itemLevel = { [6256] = 1 }

-- Frames: scripts, attributes and events are kept; the rest is inert.
local function NewFrame(_, name)
	local f = { scripts = {}, attributes = {}, events = {}, shown = true, name = name }
	f.icon = { SetTexture = function(self, texture) self.texture = texture end }
	f.HotKey = { SetText = function(self, text) self.text = text end }
	function f:SetScript(event, fn) self.scripts[event] = fn end
	function f:GetScript(event) return self.scripts[event] end
	function f:HookScript() end
	function f:SetAttribute(k, v) self.attributes[k] = v end
	function f:GetAttribute(k) return self.attributes[k] end
	function f:RegisterEvent(e) self.events[e] = true end
	function f:RegisterUnitEvent(e) self.events[e] = true end
	function f:GetName() return self.name end
	function f:Show() self.shown = true end
	function f:Hide() self.shown = false end
	function f:SetShown(v) self.shown = v and true or false end
	function f:IsShown() return self.shown end
	function f:GetSize() return 45, 45 end
	function f:ClearAllPoints() self.point = nil end
	function f:SetPoint(...) self.point = { ... } end
	setmetatable(f, { __index = function() return function() return inert end end })
	table.insert(state.frames, f)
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

local function FlushFrame()
	local queue = state.nextFrame
	state.nextFrame = {}
	for _, fn in ipairs(queue) do
		fn()
	end
end

-- The binding a key runs now, overrides first.
local function KeyAction(key)
	return state.overrides[key] or state.bindings[key]
end

-- Client API used by the addon.
CreateFrame = NewFrame
GameTooltip, Settings = inert, inert
UIParent = setmetatable({ GetEffectiveScale = function() return 1 end }, { __index = inert })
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
HelpTip = setmetatable({ ButtonStyle = {}, Point = {}, shown = {} }, { __index = function() return function() return false end end })
function HelpTip:Show(_, info) self.shown[info.text] = true end
function HelpTip:Hide(_, text) self.shown[text] = nil end
function HelpTip:IsShowing(_, text) return self.shown[text] or false end
CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer = inert, inert
CreateKeybindingEntryInitializer = inert
EventUtil = { ContinueOnAddOnLoaded = function(_, fn) fn() end }
C_AddOns = { GetAddOnMetadata = function() return "Tackletron" end }
C_KeyBindings = { GetBindingIndex = function() return 1 end }
GetBindingName = function(a) return a end
GameTooltip_Hide, GameTooltip_SetTitle = inert, inert
UISpecialFrames = {}
SlashCmdList = {}
DEFAULT_CHAT_FRAME = inert
ChatTypeInfo = { SYSTEM = {} }
tContains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
bit = require("bit")
Enum = { SoftTargetEnableFlags = { Kbm = 2 }, ItemClass = { Weapon = 2 }, ItemWeaponSubclass = { Fishingpole = 20 } }
INVSLOT_MAINHAND, INVSLOT_OFFHAND, BACKPACK_CONTAINER, NUM_BAG_SLOTS = 16, 17, 0, 4
ERR_FISH_ESCAPED = "Your fish got away!"
NORMAL_FONT_COLOR = { WrapTextInColorCode = function(_, text) return text end }
InCombatLockdown = function() return state.combat end
RegisterStateDriver = function() end
RunNextFrame = function(fn) table.insert(state.nextFrame, fn) end
-- CVars: saved values plus temporary ones on top, which a reload keeps and RemoveTempCVar drops.
GetCVar = function(n) local t = state.temp[n] if t ~= nil then return t end return state.cvars[n] end
GetCVarDefault = function(n) return state.cvars[n] end
C_CVar = {
	SetTempCVar = function(n, v) state.temp[n] = tostring(v) end,
	RemoveTempCVar = function(n) state.temp[n] = nil end,
}
GetBindingKey = function(action)
	local keys = {}
	for key, a in pairs(state.bindings) do
		if a == action then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	return unpack(keys)
end
GetBindingText = function(k) return k end
SetOverrideBinding = function(_, _, key, action) state.overrides[key] = action end
SetOverrideBindingClick = function(_, _, key, name) state.overrides[key] = "CLICK " .. name end
ClearOverrideBindings = function() state.overrides = {} end
SetBindingClick = function(key, name) state.bindings[key] = "CLICK " .. name .. ":LeftButton" end
SetBinding = function(key, action) state.bindings[key] = action end
GetBindingAction = function(key) return state.bindings[key] or "" end
KEY_UNBOUND_ERROR = "Action %s is Now Unbound!"
RED_FONT_COLOR = { GetRGB = function() return 1, 0, 0 end }
UIErrorsFrame = { AddMessage = function(_, text) state.errors = state.errors or {}; table.insert(state.errors, text) end }
SaveBindings, GetCurrentBindingSet = function() end, function() end
IsKeyPressIgnoredForBinding = function(k) return k == "LSHIFT" end
CreateKeyChordStringUsingMetaKeyState = function(k) return k end
UnitGUID = function(unit) return unit == "softinteract" and state.soft or nil end
UnitChannelInfo = function() if state.channel then return "Fishing", nil, nil, nil, nil, nil, nil, state.channel end end
C_Spell = { GetSpellName = function(id) return (id == 7620 or id == 7731) and "Fishing" or nil end,
	GetSpellTexture = function() return "fishing icon" end }
GetInventoryItemID = function(_, slot) return state.equipped[slot] end
C_Item = {
	GetItemInfoInstant = function(id) local i = items[id] return id, nil, nil, nil, nil, i and i[1], i and i[2] end,
	GetCurrentItemLevel = function(loc) return itemLevel[state.bags[loc.bag][loc.slot]] end,
	GetItemCount = function(id) for _, bag in pairs(state.bags) do for _, i in pairs(bag) do if i == id then return 1 end end end return 0 end,
	GetItemIconByID = inert,
}
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot } end }
C_Container = {
	GetContainerNumSlots = function(bag) return state.bags[bag] and 4 or 0 end,
	GetContainerItemID = function(bag, slot) return state.bags[bag] and state.bags[bag][slot] end,
}
C_SkillInfo = { GetSkillLineInfoByID = function(id) return id == 356 and { rank = state.rank or 60 } or nil end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() return state.lureOn and {} or nil end }
C_Map = { GetBestMapForUnit = function() return state.map end }

-- Load the addon as the client does: TOC order, shared namespace.
local ns = {}
local function Load()
	for line in io.lines(repo .. "/Tackletron.toc") do
		if line:match("%.lua$") then
			assert(loadfile(repo .. "/" .. line:gsub("\\", "/")))("Tackletron", ns)
		end
	end
	TackletronDB, TackletronCharDB = TackletronDB or {}, TackletronCharDB or {}
	Fire("PLAYER_LOGIN")
	FlushFrame()
end
Load()

local function Press(key)
	local action = KeyAction(key)
	if action == "CLICK TackletronButton:LeftButton" or action == "CLICK TackletronButton" then
		local button = TackletronButton
		button.scripts.PreClick(button)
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

local function EquipPole()
	state.equipped[16], state.equipped[17] = 6256, nil
	Fire("PLAYER_EQUIPMENT_CHANGED", 17)
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	FlushFrame()
end

-- Interact Key routing: what F does in each situation.
do
	local rows = {
		{ "pole off: F interacts as usual", function() end, "INTERACTTARGET" },
		{ "pole on, nothing in reach: F fishes", function() EquipPole() end, "macro" },
		{ "pole on, NPC in reach: F interacts", function() EquipPole(); state.soft = "Creature-0-1-2-3-4-5"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end, "INTERACTTARGET" },
		{ "line out, bobber not targeted: F does nothing", function() EquipPole(); StartChannel() end, "CLICK TackletronGuardButton" },
		{ "line out, bobber targeted: F hooks", function() EquipPole(); StartChannel(); state.soft = "GameObject-0-1-2-3-35591-6"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end, "INTERACTTARGET" },
		{ "line in again: F fishes", function() EquipPole(); StartChannel(); StopChannel() end, "macro" },
	}
	for _, row in ipairs(rows) do
		reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
		row[2]()
		local action = Press("F")
		check(row[1], action == row[3])
	end
end

-- Default F when the Interact Key is unbound (Forever's default) and there is no Tackletron key.
do
	local rows = {
		{ "no keys, pole off: F is left alone", function() end, nil },
		{ "no keys, pole on: F fishes", function() EquipPole() end, "macro" },
		{ "no keys, pole on, NPC in reach: F interacts", function() EquipPole(); state.soft = "Creature-0-1-2-3-4-5"; Fire("PLAYER_SOFT_INTERACT_CHANGED") end, "INTERACTTARGET" },
		{ "own key G bound, pole on: F is left alone", function() state.bindings.G = "CLICK TackletronButton:LeftButton"; EquipPole() end, nil },
	}
	for _, row in ipairs(rows) do
		reset(); state.bindings = {}; TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
		row[2]()
		check(row[1], Press("F") == row[3])
	end
end

-- The next step a press takes.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	state.bindings.G = "CLICK TackletronButton:LeftButton"
	local _, macro = Press("G")
	check("no pole in hand: the key equips the pole from its bag slot", macro == "/equipslot 16 0 1")
	EquipPole()
	_, macro = Press("G")
	check("pole in hand: the key casts", macro == "/cast Fishing")
	Fire("UI_ERROR_MESSAGE", 0, ERR_FISH_ESCAPED)
	_, macro = Press("G")
	check("after a fish got away: the key applies the lure, then the pole", macro == "/use item:6529\n/use 16")
	state.lureOn = true
	_, macro = Press("G")
	check("lure on: the key casts", macro == "/cast Fishing")
	state.map = 1430
	state.lureOn = false
	_, macro = Press("G")
	check("another zone: no lure", macro == "/cast Fishing")
end

-- A press in combat, where the step can't be picked, does nothing.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	state.bindings.G = "CLICK TackletronButton:LeftButton"
	Press("G") -- equips the pole
	TackletronButton.scripts.PostClick(TackletronButton)
	state.combat = true
	local _, macro = Press("G")
	check("in combat after an equip press: the key does nothing", macro == "")
end

-- The close button puts back what was in hand before the pole, however the pole went on.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole() -- by hand: off hand changes first, then main hand
	check("close after a hand equip: sword and shield come back",
		ns.WeaponsMacro() == "/equipslot 16 item:1001\n/equipslot 17 item:1002")
	ns.RefreshButton()
	check("close is ready before any click, for combat",
		TackletronPutBackButton.attributes.macrotext == "/equipslot 16 item:1001\n/equipslot 17 item:1002")
	StartChannel()
	check("close with the line out: the cast stops first",
		ns.WeaponsMacro() == "/stopcasting\n/equipslot 16 item:1001\n/equipslot 17 item:1002")
end

-- Channel CVars: raised for the cast, put back after.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	state.cvars.SoftTargetInteract = "1" -- gamepad only
	EquipPole(); StartChannel()
	local during = GetCVar("SoftTargetInteract") == "3" and GetCVar("SoftTargetIconGameObject") == "1"
	StopChannel()
	local afterCast = GetCVar("SoftTargetInteract") == "3" and GetCVar("SoftTargetIconGameObject") == "0"
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	local poleOff = GetCVar("SoftTargetInteract") == "1" and next(state.temp) == nil
	check("interact on while the pole is on, bobber icon for the cast, all temporary values gone with the pole",
		during and afterCast and poleOff)
end

-- Sound: lower with the pole, back without; a volume the player moved stays; a reload doesn't compound.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole()
	local lowered = tonumber(GetCVar("Sound_MusicVolume")) == 0.1 and GetCVar("Sound_SFXVolume") == "1"
	check("pole on: music, ambience, dialog at 20%, effects untouched", lowered)
	ns = {}; Load() -- /reload with the pole on: temporary values survive
	check("reload with the pole on: still 20% of the saved volume, not 20% of 20%",
		tonumber(GetCVar("Sound_MusicVolume")) == 0.1)
	state.cvars.Sound_AmbienceVolume = "0.3" -- player moves a slider while fishing (saved value)
	state.equipped[16] = 1001
	Fire("PLAYER_EQUIPMENT_CHANGED", 16)
	check("pole off: saved volumes back, the moved slider kept",
		GetCVar("Sound_MusicVolume") == "0.5" and GetCVar("Sound_AmbienceVolume") == "0.3")
end

-- First time with a pole: the tip names F; a click then a key picks another; F is then left alone.
local function Listener()
	for _, f in ipairs(state.frames) do
		if f.scripts.OnKeyDown then return f end
	end
end

do
	reset(); state.bindings = {}; TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	HelpTip.shown = {}
	EquipPole(); ns.RefreshButton(); FlushFrame()
	local tip = next(HelpTip.shown)
	check("first pole: the tip names F", tip ~= nil and tip:find("Press F to fish") ~= nil)
	check("tip showing: F still fishes", Press("F") == "macro")
	TackletronButton.scripts.PreClick(TackletronButton, "RightButton")
	local listener = Listener()
	listener.scripts.OnKeyDown(listener, "LSHIFT") -- ignored
	listener.scripts.OnKeyDown(listener, "H")
	check("right-click then H: H is bound and fishes, F is left alone, the tip is gone",
		state.bindings.H == "CLICK TackletronButton:LeftButton" and Press("H") == "macro" and Press("F") == nil
		and next(HelpTip.shown) == nil)
end

-- Changing the key replaces the old one and says which action lost the new key.
do
	reset(); state.bindings = { G = "CLICK TackletronButton:LeftButton", W = "MOVEFORWARD" }
	TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole()
	TackletronButton.scripts.PreClick(TackletronButton, "RightButton")
	local listener = Listener()
	listener.scripts.OnKeyDown(listener, "W")
	check("change key G to W: G is freed, W fishes, and the lost Move Forward is reported",
		state.bindings.G == nil and state.bindings.W == "CLICK TackletronButton:LeftButton"
		and state.errors and state.errors[1]:find("MOVEFORWARD") ~= nil)
end

-- A key bound in Keybindings after login is picked up at once.
do
	reset(); state.bindings = {}; TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole()
	state.bindings.J = "CLICK TackletronButton:LeftButton"
	Fire("UPDATE_BINDINGS")
	check("bound in Keybindings: F is released right away", Press("F") == nil)
end

do
	reset(); state.bindings = {}; TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	ns.db.useDefaultKey = false
	HelpTip.shown = {}
	EquipPole(); ns.RefreshButton(); FlushFrame()
	local tip = next(HelpTip.shown)
	check("F turned off, no key: the tip asks for one", tip ~= nil and tip:find("press a key") ~= nil)
	ns.db.keyTipDone = true; HelpTip.shown = {}; ns.RefreshButton()
	TackletronButton.scripts.PreClick(TackletronButton)
	check("tip closed, still no key: a click still asks for a key", Listener():IsShown())
end

-- The button's icon: Fishing with the line in, the Interact Key's icon while it is out.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	EquipPole()
	local before = TackletronButton.icon.texture
	StartChannel()
	local during = TackletronButton.icon.texture
	StopChannel()
	check("button icon: Fishing, then Interact while the line is out, then Fishing",
		before == "fishing icon" and during == "Interface\\Cursor\\Interact" and TackletronButton.icon.texture == "fishing icon")
end

-- First login, bar never shown: the button sits on the bar's container, not on the pointless bar.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	check("first login, no cast yet: the button sits on the cast bar's container",
		ns.holder.point and ns.holder.point[2] == "container")
end

-- The button stays where the cast bar shows, whether or not the bar is showing.
do
	reset(); TackletronDB, TackletronCharDB = nil, nil; ns = {}; Load()
	castBar.x, castBar.top = 500, 100
	castBar.hooks.OnShow(PlayerCastingBarFrame) -- cast starts, Blizzard places the bar
	local holder = ns.holder
	local during = holder.point and holder.point[2] == UIParent and holder.point[4] == 500 and holder.point[5] == 112
	castBar.x, castBar.top = 500, 60 -- cast ends, the container lets the bar go
	local after = holder.point and holder.point[2] == UIParent and holder.point[5] == 112
	check("button pinned 12 px above where the cast bar shows, and stays when it hides", during and after)
	ns = {}; Load() -- next login
	check("next login: the button starts at the saved spot", ns.holder.point and ns.holder.point[5] == 112)
end

os.exit(failed and 1 or 0)
