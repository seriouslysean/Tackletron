-- One key to fish. The key is bound to a secure button. Before each press, the button picks the next
-- step: equip a pole, apply a lure, or cast Fishing (Gear.lua). While the Fishing channel runs, the
-- same key is overridden to Blizzard's Interact Key action, which hooks the soft-targeted bobber.
-- Same approach as another addon, another addon and another addon; every step is a key press.
local _, ns = ...

ns.BUTTON_NAME = "TackletronButton"
ns.BINDING = "CLICK " .. ns.BUTTON_NAME .. ":LeftButton"
-- Fishing's spell ID on Forever (another addon's and another addon's tables); the name casts the highest
-- rank known.
ns.FISHING_SPELL_ID = 7620

_G["BINDING_NAME_" .. ns.BINDING] = "Tackletron: cast and hook"

-- Secure button the binding presses. "AnyDown", "AnyUp" lets SecureActionButton follow the player's
-- Cast on Key Down setting (ActionButtonUseKeyDown, SecureTemplates.lua). Every step is a macro:
-- another addon notes the spell attribute may not cast Fishing on this client, and Forever blocks
-- equipping from addon code (another addon Gear.lua), so equip and lure go through /equipslot and /use.
-- It is also the visible button above the cast bar (UI.lua), so it carries Blizzard's action button
-- look; a CheckButton because ActionButtonTemplate is one. SecureActionButtonTemplate comes last:
-- templates apply in order, and ActionButtonTemplate's FlyoutButtonTemplate sets its own OnClick
-- (Flyout.xml), which would replace the secure click and make the button do nothing. Blizzard names
-- this "barebones combo of ActionButtonTemplate + SecureActionButtonTemplate" (ActionButton.lua:1668).
ns.holder = CreateFrame("Frame", nil, UIParent)
local button = CreateFrame("CheckButton", ns.BUTTON_NAME, ns.holder, "ActionButtonTemplate, SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetAttribute("type", "macro")
ns.button = button

local fishingName

function ns.FishingName()
	return fishingName
end

function ns.CastMacro()
	return fishingName and (SLASH_CAST1 or "/cast") .. " " .. fishingName
end

-- Insecure code may change a secure button's attributes out of combat, so PreClick picks the step
-- (another addon Cast.lua). In combat the last macro stands.
button:SetScript("PreClick", function(self, mouseButton)
	if InCombatLockdown() then
		return
	end
	-- Right-click picks a key (UI.lua); so does any click while there is no key yet. Key bindings
	-- always arrive as LeftButton (CLICK TackletronButton:LeftButton), so a key press never lands here.
	-- A key bound in Keybindings since the last check counts.
	if not ns.fishingKey then
		ns.ApplyBindings()
	end
	if mouseButton == "RightButton" or not ns.fishingKey then
		self:SetAttribute("macrotext", "")
		ns.ChooseKey()
		return
	end
	self:SetAttribute("macrotext", ns.NextStep() or "")
end)

-- An inert button for the key while the line is out but the bobber isn't soft-targeted yet. The
-- Interact Key acts on the current target when nothing is soft-targeted, so an early press could
-- talk to an NPC or attack a mob (another addon Cast.lua warns of it; another addon guards the same way).
local guard = CreateFrame("Button", "TackletronGuardButton", UIParent)

-- Owns the hook override. Combat clears it in the restricted environment, where insecure code cannot
-- (another addon's double-click owner does the same).
local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("_onstate-combat", [[if newstate == "combat" then self:ClearBindings() end]])
RegisterStateDriver(owner, "combat", "[combat]combat;peace")

function ns.IsHooking()
	return ns.hooking or false
end

local function IsFishingChannel()
	local _, _, _, _, _, _, _, spellID = UnitChannelInfo("player")
	return spellID ~= nil and C_Spell.GetSpellName(spellID) == fishingName
end

-- The bobber is a game object. Its GUID can be secret in restricted areas; then we can't tell, so
-- the key stays inert.
function ns.BobberTargeted()
	local guid = UnitGUID("softinteract")
	return guid ~= nil and not (issecretvalue and issecretvalue(guid)) and guid:find("^GameObject") ~= nil
end

-- Temporary CVars, never saved (C_CVar.SetTempCVar), undone with RemoveTempCVar as Blizzard's gamepad
-- code does (Blizzard_Gamepad/Core.lua), so players need not change a setting:
-- while a pole is equipped, soft interact for keyboard and mouse, so the Interact Key action reaches the
-- bobber and an NPC or object in reach (Enable Interact Key is off by default, Controls.lua);
-- while the line is out, Blizzard's interact icon for game objects (Accessibility's Interact Key Icons),
-- which marks the bobber.
local function WantedCVars()
	local wanted = {}
	if ns.PoleEquipped() then
		local interact = tonumber(GetCVar("SoftTargetInteract")) or 0
		wanted.SoftTargetInteract = bit.bor(interact, Enum.SoftTargetEnableFlags.Kbm)
	end
	if ns.hooking then
		wanted.SoftTargetIconGameObject = 1
	end
	return wanted
end
-- Names of the CVars Tackletron holds a temporary value for.
local raised = {}

local function UpdateCVars()
	local wanted = WantedCVars()
	for name in pairs(raised) do
		if not wanted[name] then
			C_CVar.RemoveTempCVar(name)
			raised[name] = nil
		end
	end
	for name, value in pairs(wanted) do
		if not raised[name] and tonumber(GetCVar(name)) ~= value then
			C_CVar.SetTempCVar(name, tostring(value))
			raised[name] = true
		end
	end
end

function ns.RemoveTempCVars()
	for name in pairs(raised) do
		C_CVar.RemoveTempCVar(name)
		raised[name] = nil
	end
end

-- Forever leaves the Interact Key unbound, so with no Tackletron key of their own, players fish with
-- this key while a pole is equipped, as another addon does with F (owner chose F, 2026-11-23).
ns.DEFAULT_KEY = "F"

-- The keys that fish: Tackletron's own binding; while a pole is equipped, also the player's Interact
-- Key (owner, 2026-11-23) and, with no own key, the default key. Read with Tackletron's overrides
-- cleared, since an override hides a key from GetBindingKey's action.
local function FishingKeys()
	local own = { GetBindingKey(ns.BINDING) }
	local borrowed = {}
	if ns.db and ns.PoleEquipped() then
		if ns.db.useInteractKey then
			borrowed = { GetBindingKey("INTERACTTARGET") }
		end
		if ns.db.useDefaultKey and #own == 0 and not tContains(borrowed, ns.DEFAULT_KEY) then
			table.insert(borrowed, ns.DEFAULT_KEY)
		end
	end
	return own, borrowed
end

local function SomethingToInteract()
	return UnitGUID("softinteract") ~= nil
end

-- Points every fishing key at the right action, out of combat:
-- line out: the Interact Key action when the bobber is targeted, otherwise the inert guard;
-- otherwise a borrowed key interacts while an NPC or object is in reach and presses Tackletron's
-- button when nothing is. Own keys are bound to the button already.
-- In combat the secure owner has dropped every override, so the Interact Key works as usual.
local function ApplyBindings()
	if InCombatLockdown() then
		return
	end
	ClearOverrideBindings(owner)
	UpdateCVars()
	local own, borrowed = FishingKeys()
	ns.ownKeys = table.concat(own, " ")
	-- The key shown on the button and checked for the first-time tip, kept while overrides hide it.
	ns.fishingKey = own[1] or borrowed[1]
	if ns.hooking then
		local onBobber = ns.BobberTargeted()
		for _, keys in ipairs({ own, borrowed }) do
			for _, key in ipairs(keys) do
				if onBobber then
					SetOverrideBinding(owner, true, key, "INTERACTTARGET")
				else
					SetOverrideBindingClick(owner, true, key, guard:GetName())
				end
			end
		end
	else
		-- With something in reach, a borrowed key interacts (the default key too, so F works like an
		-- Interact Key while fishing); with nothing in reach, it presses the button.
		local inReach = SomethingToInteract()
		for _, key in ipairs(borrowed) do
			if inReach then
				SetOverrideBinding(owner, true, key, "INTERACTTARGET")
			else
				SetOverrideBindingClick(owner, true, key, ns.BUTTON_NAME)
			end
		end
	end
end
ns.ApplyBindings = ApplyBindings

-- Measurement for the range question (owner: "Measure first"): casts this session, and casts whose
-- bobber never became the soft target, i.e. landed out of Interact Key range.
ns.casts = { total = 0, outOfRange = 0 }
local bobberSeen

local function StartHook()
	bobberSeen = ns.BobberTargeted()
	ns.hooking = true
	ApplyBindings()
	ns.RefreshButton()
end

local function StopHook()
	if ns.hooking then
		ns.casts.total = ns.casts.total + 1
		if not bobberSeen then
			ns.casts.outOfRange = ns.casts.outOfRange + 1
		end
	end
	ns.hooking = false
	ApplyBindings()
	ns.RefreshButton()
end

local function Refresh()
	if IsFishingChannel() then
		StartHook()
	else
		StopHook()
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "PLAYER_SOFT_INTERACT_CHANGED" then
		if ns.hooking then
			bobberSeen = bobberSeen or ns.BobberTargeted()
		end
		-- Soft targets change constantly while moving; only a pole in hand makes them matter.
		if ns.hooking or ns.PoleEquipped() then
			ApplyBindings()
		end
		return
	end
	if event == "PLAYER_LOGOUT" then
		ns.RemoveTempCVars()
		return
	end
	-- A key bound in Keybindings: reapply when Tackletron's own keys changed. Overrides may fire this
	-- event too, so it is acted on only when the own keys differ (and never while the line is out, when
	-- the overrides hide them).
	if event == "UPDATE_BINDINGS" then
		local own = table.concat({ GetBindingKey(ns.BINDING) }, " ")
		if not ns.hooking and own ~= ns.ownKeys then
			ApplyBindings()
			ns.RefreshButton()
		end
		return
	end
	if event == "PLAYER_EQUIPMENT_CHANGED" then
		if arg1 == INVSLOT_MAINHAND then
			ApplyBindings()
			ns.RefreshButton()
		end
		return
	end
	if event == "PLAYER_LOGIN" then
		-- A reload keeps temporary values; start from the saved ones.
		C_CVar.RemoveTempCVar("SoftTargetInteract")
		C_CVar.RemoveTempCVar("SoftTargetIconGameObject")
		fishingName = C_Spell.GetSpellName(ns.FISHING_SPELL_ID)
		ns.InitSettings()
	end
	-- After combat, the secure owner has dropped the overrides; put them back.
	Refresh()
end)
