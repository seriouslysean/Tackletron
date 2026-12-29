-- Lets a frame of the addon's own be dragged in Edit Mode, which has no way in for one. The box is the game's look on a
-- frame of the addon's: it is never registered as one of Edit Mode's systems, so no code of the game's runs over it, and its scripts
-- that reach Edit Mode's manager are replaced. Nothing here knows what the frame shows or where it stands by default.
local addonName, ns = ...

-- what.frame is moved, by its center. what.Key() names the spot in use, what.Load(key) returns it as saved and
-- what.Save(key, spot) keeps it, nil for none. what.Changed() shows and places the frame again, at once.
function ns.EditModeMover(what)
	local frame, mover = what.frame, {}
	local open, fighting = false, false
	-- Which spot a drag under way is for, as the device can change in the middle of one.
	local dragging
	local width, height, below = 1, 1, 0
	local box, reset, presses

	frame:SetMovable(true)
	frame:SetDontSavePosition(true)

	-- A saved file can be damaged or edited by hand.
	local function Spot()
		local spot = what.Load(what.Key())
		return type(spot) == "table" and type(spot.x) == "number" and type(spot.y) == "number" and spot or nil
	end

	local function Fit()
		box:ClearAllPoints()
		box:SetPoint("TOPLEFT", frame, "CENTER", -width / 2, height / 2)
		box:SetPoint("BOTTOMRIGHT", frame, "CENTER", width / 2, -height / 2 - below)
	end

	local function Select(selected)
		if selected then
			box:ShowSelected()
			presses:RegisterEvent("GLOBAL_MOUSE_DOWN")
		else
			box:ShowHighlighted()
			presses:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		end
		reset:SetShown(selected)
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
			local x, y = frame:GetCenter()
			local midX, midY = UIParent:GetCenter()
			local spot = { x = (x - midX) / UIParent:GetWidth(), y = (y - midY) / UIParent:GetHeight() }
			what.Save(key, spot)
			ns.module.log.working("row moved", "device", key, "x_pct", spot.x * 100, "y_pct", spot.y * 100)
		end
		what.Changed()
	end

	-- Made as Edit Mode first opens. The template names itself on its parent, so that has to be the addon's own.
	local function Build()
		box = CreateFrame("Frame", nil, frame, "EditModeSystemSelectionTemplate")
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
				if not box:IsMouseOver() and not reset:IsMouseOver() then
					Select(false)
				end
			end,
		}, { later = { GLOBAL_MOUSE_DOWN = true } })
		-- The game has this button in the dialog of the frame selected (EditModeSystemTemplates.lua, AddExtraButtons).
		reset = CreateFrame("Button", nil, box, "EditModeSystemSettingsDialogButtonTemplate")
		reset:SetPoint("BOTTOM", box, "TOP", 0, 4)
		reset:SetClampedToScreen(true)
		reset:SetText(HUD_EDIT_MODE_RESET_POSITION)
		reset:SetOnClickHandler(function()
			local key = what.Key()
			what.Save(key, nil)
			ns.module.log.working("row reset", "device", key)
			what.Changed()
		end)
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
			presses:UnregisterEvent("GLOBAL_MOUSE_DOWN")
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

	-- Places the frame at its saved spot, if it has one, and returns whether it did. Shares of the screen, so a change of
	-- its size or scale keeps the place. Out of combat only, with the frame's points cleared.
	function mover:Place()
		local spot = Spot()
		frame:SetClampedToScreen(spot ~= nil)
		if spot then
			frame:SetPoint("CENTER", UIParent, "CENTER", spot.x * UIParent:GetWidth(), spot.y * UIParent:GetHeight())
		end
		if reset then
			reset:SetEnabled(spot ~= nil)
		end
		return spot ~= nil
	end

	local function SetOpen(isOpen)
		-- After a reload in a fight no event has told of it.
		open, fighting = isOpen, fighting or InCombatLockdown()
		Update()
		what.Changed()
	end
	EventRegistry:RegisterCallback("EditMode.Enter", function() SetOpen(true) end, mover)
	EventRegistry:RegisterCallback("EditMode.Exit", function() SetOpen(false) end, mover)
	return mover
end
