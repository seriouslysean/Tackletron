-- Lets a frame of the addon's own be dragged and sized in Edit Mode, which has no way in for one. The box and its settings are the
-- game's look on frames of the addon's: they are never registered with Edit Mode, so no code of the game's runs over them, and
-- their scripts that reach Edit Mode's manager are replaced. Nothing here knows what the frame shows or where it stands by default.
local addonName, ns = ...

-- An action bar's icon size, in percent (EditModeSettingDisplayInfo.lua).
local SIZE_MIN, SIZE_MAX, SIZE_STEP, SIZE_START = 50, 200, 10, 100
-- Over the settings of the game's own selected frame, which can be open in the same place with a close button at 510.
local SETTINGS_LEVEL = 600

-- what.frame is moved, by its center. what.Key() names the spot in use, what.Load(key) returns it as saved and
-- what.Save(key, spot) keeps it, nil for none. what.Changed() shows and places the frame again, at once.
function ns.EditModeMover(what)
	local frame, mover = what.frame, {}
	local open, fighting = false, false
	-- Which spot a drag or a size change under way is for, as the device can change in the middle of one.
	local dragging, sizing
	-- By spot, what was saved before its first change since Edit Mode opened.
	local before = {}
	local width, height, below = 1, 1, 0
	local box, presses, settings, slider, revert, reset
	local filling = false

	frame:SetMovable(true)
	frame:SetDontSavePosition(true)

	-- The place, nil for the default one, and the size. A saved file can be damaged or edited by hand.
	local function Read(key)
		local spot = what.Load(key)
		if type(spot) ~= "table" then
			return nil, nil, SIZE_START
		end
		local x, y, size = spot.x, spot.y, spot.size
		if type(x) ~= "number" or type(y) ~= "number" then
			x, y = nil, nil
		end
		if type(size) ~= "number" or not (size >= SIZE_MIN and size <= SIZE_MAX) then
			size = SIZE_START
		end
		return x, y, size
	end

	local function SizeOf(key)
		local _, _, size = Read(key)
		return size
	end

	local function Keep(key, x, y, size)
		before[key] = before[key] or { saved = what.Load(key) }
		size = size ~= SIZE_START and size or nil
		what.Save(key, (x or size) and { x = x, y = y, size = size } or nil)
	end

	local function Fit()
		box:ClearAllPoints()
		box:SetPoint("TOPLEFT", frame, "CENTER", -width / 2, height / 2)
		box:SetPoint("BOTTOMRIGHT", frame, "CENTER", width / 2, -height / 2 - below)
	end

	local function FillSettings()
		local key = what.Key()
		local x, _, size = Read(key)
		revert:SetEnabled(before[key] ~= nil)
		reset:SetEnabled(x ~= nil)
		if not sizing then
			filling = true
			slider:SetValue(size)
			filling = false
		end
	end

	-- The size follows the slider at once, and is logged as the slider is let go.
	local function EndSizing()
		if not sizing then
			return
		end
		ns.module.log.working("row sized", "device", sizing, "size_pct", (SizeOf(sizing)))
		sizing = nil
		FillSettings()
	end

	local function Select(selected)
		if selected then
			box:ShowSelected()
			presses:RegisterEvent("GLOBAL_MOUSE_DOWN")
			if not settings:IsShown() then
				settings:ClearAllPoints()
				settings:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -250, 200) -- EditModeSystemTemplates.lua
			end
		else
			EndSizing()
			box:ShowHighlighted()
			presses:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		end
		settings:SetShown(selected)
	end

	-- StopMovingOrSizing is blocked in a fight, so a drag ends as one starts.
	local function EndDrag(keep)
		local key = dragging
		if not key then
			return
		end
		dragging = nil
		frame:StopMovingOrSizing()
		if keep then
			-- The frame answers in its own scale.
			local scale = frame:GetScale()
			local x, y = frame:GetCenter()
			local midX, midY = UIParent:GetCenter()
			x, y = (x * scale - midX) / UIParent:GetWidth(), (y * scale - midY) / UIParent:GetHeight()
			Keep(key, x, y, SizeOf(key))
			ns.module.log.working("row moved", "device", key, "x_pct", x * 100, "y_pct", y * 100)
		end
		what.Changed()
	end

	-- The game's settings of a selected frame (EditModeDialogs.xml), whose sizes and places these are.
	local function BuildSettings()
		settings = CreateFrame("Frame", nil, UIParent, "ResizeLayoutFrame")
		settings:Hide()
		settings.widthPadding, settings.heightPadding = 40, 40
		settings:SetFrameStrata("DIALOG")
		settings:SetFrameLevel(SETTINGS_LEVEL)
		settings:SetClampedToScreen(true)
		settings:SetMovable(true)
		settings:SetDontSavePosition(true)
		settings:EnableMouse(true)
		settings:RegisterForDrag("LeftButton")
		settings:SetScript("OnDragStart", function() settings:StartMoving() end)
		settings:SetScript("OnDragStop", function() settings:StopMovingOrSizing() end)
		local border = CreateFrame("Frame", nil, settings, "DialogBorderTranslucentTemplate")
		border.ignoreInLayout = true
		local title = settings:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
		title:SetPoint("TOP", 0, -15)
		title:SetText(addonName)
		local close = CreateFrame("Button", nil, settings, "UIPanelCloseButton")
		close.ignoreInLayout = true
		close:SetPoint("TOPRIGHT")
		close:SetFrameLevel(SETTINGS_LEVEL + 10)
		-- The template's own hides through the game's panels.
		close:SetScript("OnClick", function() Select(false) end)

		-- The game's slider row (EditModeTemplates.xml) reports to Edit Mode's own settings, so this one is made of its parts.
		local row = CreateFrame("Frame", nil, settings)
		row:SetSize(343, 32)
		row:SetPoint("TOP", title, "BOTTOM", 0, -12)
		local label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightMedium")
		label:SetJustifyH("LEFT")
		label:SetSize(100, 32)
		label:SetPoint("LEFT")
		label:SetText(HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE)
		slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
		slider:SetSize(200, 32)
		slider:SetPoint("LEFT", label, "RIGHT", 5, 0)
		local right = MinimalSliderWithSteppersMixin.Label.Right
		slider:Init(SIZE_START, SIZE_MIN, SIZE_MAX, (SIZE_MAX - SIZE_MIN) / SIZE_STEP, {
			[right] = CreateMinimalSliderFormatter(right, function(value) return FormatPercentage(value / 100, true) end),
		})
		slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, size)
			if filling then
				return
			end
			sizing = sizing or what.Key()
			local x, y = Read(sizing)
			Keep(sizing, x, y, size)
			what.Changed()
		end, mover)
		slider.Slider:HookScript("OnMouseUp", EndSizing)
		slider.Back:HookScript("OnClick", EndSizing)
		slider.Forward:HookScript("OnClick", EndSizing)

		revert = CreateFrame("Button", nil, settings, "EditModeSystemSettingsDialogButtonTemplate")
		revert:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, -12)
		revert:SetText(HUD_EDIT_MODE_REVERT_CHANGES)
		revert:SetOnClickHandler(function()
			local key = what.Key()
			local was = before[key]
			if not was then
				return
			end
			before[key] = nil
			what.Save(key, was.saved)
			local x, y, size = Read(key)
			ns.module.log.working("row reverted", "device", key, "x_pct", x and x * 100, "y_pct", y and y * 100, "size_pct", size)
			what.Changed()
		end)
		local divider = settings:CreateTexture(nil, "ARTWORK")
		divider:SetTexture("Interface\\FriendsFrame\\UI-FriendsFrame-OnlineDivider")
		divider:SetSize(330, 16)
		divider:SetPoint("TOPLEFT", revert, "BOTTOMLEFT", 0, -2)
		reset = CreateFrame("Button", nil, settings, "EditModeSystemSettingsDialogButtonTemplate")
		reset:SetSize(330, 28)
		reset:SetPoint("TOPLEFT", divider, "BOTTOMLEFT", 0, -2)
		reset:SetText(HUD_EDIT_MODE_RESET_POSITION)
		reset:SetOnClickHandler(function()
			local key = what.Key()
			Keep(key, nil, nil, SizeOf(key))
			ns.module.log.working("row reset", "device", key)
			what.Changed()
		end)
	end

	-- Made as Edit Mode first opens. The template names itself on its parent, so that has to be the addon's own.
	local function Build()
		box = CreateFrame("Frame", nil, frame, "EditModeSystemSelectionTemplate")
		-- The game's boxes rise over each other as they are pressed, all at MEDIUM. Above them this one can always be grabbed,
		-- and at the bottom of HIGH it covers no window.
		box:SetFrameStrata("HIGH")
		box:SetFrameLevel(0)
		box:SetToplevel(false)
		box:SetSystem({ GetSystemName = function() return addonName end })
		box:SetScript("OnMouseDown", function() Select(true) end)
		box:SetScript("OnDragStart", function()
			dragging = what.Key()
			frame:SetClampedToScreen(true)
			frame:StartMoving()
		end)
		box:SetScript("OnDragStop", function() EndDrag(true) end)
		-- A press elsewhere ends the selection, as choosing another of Edit Mode's frames does for the game's.
		presses = ns.toolkit:EventFrame(ns.module, {
			GLOBAL_MOUSE_DOWN = function()
				if not box:IsMouseOver() and not settings:IsMouseOver() then
					Select(false)
				end
			end,
		}, { later = { GLOBAL_MOUSE_DOWN = true } })
		BuildSettings()
		Fit()
	end

	local function Update()
		if mover:IsEditing() then
			if not box then
				Build()
			end
			Select(false)
		elseif box then
			EndDrag(false)
			Select(false)
			box:Hide()
		end
	end

	-- Whether the frame can be moved now, and so is to be shown.
	function mover:IsEditing()
		return open and not fighting
	end

	function mover:IsDragging()
		return dragging ~= nil
	end

	-- Told as PLAYER_REGEN_DISABLED fires, while frames can still be moved, and again as the fight ends.
	function mover:SetFighting(on)
		fighting = on
		Update()
	end

	-- What the box covers and the screen's edge stops: the size around the frame's center, and more below it. Out of combat only.
	function mover:SetBounds(newWidth, newHeight, newBelow)
		width, height, below = newWidth, newHeight, newBelow
		local side, over = (width - frame:GetWidth()) / 2, (height - frame:GetHeight()) / 2
		frame:SetClampRectInsets(-side, side, over, -over - below)
		if box then
			Fit()
		end
	end

	-- Sizes the frame, places it at its saved spot, if it has one, and returns whether it did. Shares of the screen, so a
	-- change of its size or scale keeps the place. Out of combat only, with the frame's points cleared.
	function mover:Place()
		local x, y, size = Read(what.Key())
		local scale = size / 100
		frame:SetScale(scale)
		frame:SetClampedToScreen(x ~= nil)
		if x then
			-- Offsets are in the frame's own scale.
			frame:SetPoint("CENTER", UIParent, "CENTER", x * UIParent:GetWidth() / scale, y * UIParent:GetHeight() / scale)
		end
		if settings then
			FillSettings()
		end
		return x ~= nil
	end

	local function SetOpen(isOpen)
		-- After a reload in a fight no event has told of it.
		open, fighting = isOpen, fighting or InCombatLockdown()
		before = {}
		Update()
		what.Changed()
	end
	EventRegistry:RegisterCallback("EditMode.Enter", function() SetOpen(true) end, mover)
	EventRegistry:RegisterCallback("EditMode.Exit", function() SetOpen(false) end, mover)
	return mover
end
