-- GPL-3.0 with additional terms under section 7: README.md, "License".

-- What the row's buttons wear: the action button's own art on mouse and keyboard, the gamepad bars' on a
-- controller. Drawn on our own frames, since the bars' templates carry the bars' own code.
local _, ns = ...

-- The template's own art, read back from a button before it wears anything else: which of Blizzard's it has
-- depends on files the client picks. The insets, in from the button's edges, are copied from
-- AutoCastTemplates.xml.
local function Stock(frame)
	local overlay = frame.AutoCastOverlay
	local function Part(region)
		return { region:GetAtlas(), { region:GetSize() } }
	end
	local _, _, _, x, y = overlay:GetPoint(1)
	local cooldown, count = frame.cooldown, frame.Count
	local width, height = frame:GetSize()
	return { size = { width, height }, normal = Part(frame.NormalTexture), pushed = Part(frame.PushedTexture),
		hover = Part(frame.HighlightTexture), checked = Part(frame.CheckedTexture), mark = Part(frame.NewActionTexture),
		slot = frame.SlotArt:GetAtlas(), slotShown = frame.SlotArt:IsShown(), backShown = frame.SlotBackground:IsShown(),
		overlay = { x, y, { overlay:GetSize() } },
		sweep = { { cooldown:GetPoint(1) }, { cooldown:GetPoint(2) } }, count = { count:GetPoint(1) },
		corners = { overlay.Corners:GetAtlas(), 0 }, cornersMask = { overlay.Mask:GetAtlas(), 4 },
		ants = { overlay.Shine:GetAtlas(), -5 } }
end

-- Copied from GamepadActionBars: ActionBarStyles.lua, ActionBarButton.lua and ActionBarButton.xml.
local ANTS = { "gamepad-actionbar-petautocast-ants", 0 }
local CIRCLE = { size = { 38, 38 }, mask = "CircleMask", shadow = "gamepad-actionbar-circleslot-dropshadow",
	normal = { "gamepad-actionbar-circleslot-border-normal" }, pushed = { "gamepad-actionbar-circleslot-border-pressed" },
	hover = { "gamepad-actionbar-circleslot-border-hover" },
	mark = { "gamepad-actionbar-circleslot-border-hover" }, checked = { "gamepad-actionbar-circleslot-border-selected" },
	corners = { "gamepad-actionbar-circleslot-petautocastcorners", 3 },
	cornersMask = { "gamepad-actionbar-circleslot-petautocast-mask", -4 }, ants = ANTS }
local SQUARE = { size = { 40, 40 }, mask = "SquareMask", shadow = "gamepad-actionbar-squareslot-dropshadow",
	normal = { "gamepad-actionbar-squareslot-border-normal" }, pushed = { "gamepad-actionbar-squareslot-border-pressed" },
	hover = { "gamepad-actionbar-squareslot-border-hover" },
	mark = { "gamepad-actionbar-squareslot-border-hover" }, checked = { "gamepad-actionbar-squareslot-border-selected" },
	left = "gamepad-actionbar-squareslot-generic-dpadleft-normal", right = "gamepad-actionbar-squareslot-generic-dpadright-normal",
	corners = { "gamepad-actionbar-squareslot-petautocastcorners", 4 },
	cornersMask = { "gamepad-actionbar-squareslot-petautocast-mask", -4 }, ants = ANTS }
local MASK_INSET, SHADOW_INSET = 3, -4
-- ActionButtonTemplate.xml's, which the pad bars' buttons keep.
local SWEEP_INSET, COUNT_X, COUNT_Y = 3, -5, 5

-- A controller's row: the art of each button, and the room between them. All round is CIRCLE for all three.
ns.PAD_ROW = { fishing = CIRCLE, lure = SQUARE, food = SQUARE, exit = CIRCLE, gap = 8 }
ns.MOUSE_GAP = 6

local function Inset(region, inset)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", inset, -inset)
	region:SetPoint("BOTTOMRIGHT", -inset, inset)
end

local function Fit(region, part)
	region:SetAtlas(part[1])
	if part[2] then
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT")
		region:SetSize(unpack(part[2]))
	else
		Inset(region, 0)
	end
end

-- The wrap modes the templates give their masks, which SetAtlas may reset.
local function SetMask(mask, atlas)
	mask:SetAtlas(atlas, false, nil, nil, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
end

local function AddMask(frame, icon, atlas)
	local mask = frame:CreateMaskTexture()
	SetMask(mask, atlas)
	Inset(mask, MASK_INSET)
	icon:AddMaskTexture(mask)
	return mask
end

local function AddShadow(frame, atlas)
	local shadow = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
	shadow:SetAtlas(atlas)
	Inset(shadow, SHADOW_INSET)
	return shadow
end

local stock, masks, shadows = {}, {}, {}

function ns.ReadStock(frame)
	stock[frame] = Stock(frame)
end

-- With no art, the button goes back to the template's own. side is the D-pad direction drawn in an empty slot.
function ns.Dress(frame, art, side)
	art = art or stock[frame]
	frame:SetSize(unpack(art.size))
	frame.IconMask:SetShown(not art.mask)
	if art.mask and not masks[frame] then
		masks[frame], shadows[frame] = AddMask(frame, frame.icon, art.mask), AddShadow(frame, art.shadow)
	end
	masks[frame]:SetShown(art.mask ~= nil)
	shadows[frame]:SetShown(art.mask ~= nil)
	local slot = art.slot or art[side]
	if slot then
		frame.SlotArt:SetAtlas(slot)
	end
	frame.SlotArt:SetShown(art.slotShown or art[side] ~= nil)
	frame.SlotBackground:SetShown(art.backShown or false)
	Fit(frame.NormalTexture, art.normal)
	Fit(frame.PushedTexture, art.pushed)
	Fit(frame.HighlightTexture, art.hover)
	Fit(frame.CheckedTexture, art.checked)
	Fit(frame.NewActionTexture, art.mark)
	if art.sweep then
		frame.cooldown:ClearAllPoints()
		frame.cooldown:SetPoint(unpack(art.sweep[1]))
		frame.cooldown:SetPoint(unpack(art.sweep[2]))
	else
		Inset(frame.cooldown, SWEEP_INSET)
	end
	frame.Count:ClearAllPoints()
	if art.count then
		frame.Count:SetPoint(unpack(art.count))
	else
		frame.Count:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", COUNT_X, COUNT_Y)
	end
	local overlay = frame.AutoCastOverlay
	overlay:ClearAllPoints()
	if art.overlay then
		overlay:SetPoint("CENTER", art.overlay[1], art.overlay[2])
		overlay:SetSize(unpack(art.overlay[3]))
	else
		overlay:SetAllPoints()
	end
	SetMask(overlay.Mask, art.cornersMask[1])
	Inset(overlay.Mask, art.cornersMask[2])
	for region, part in pairs({ [overlay.Corners] = art.corners, [overlay.Shine] = art.ants }) do
		region:SetAtlas(part[1])
		Inset(region, part[2])
	end
end

-- The pad's Back slot icon (MainActionBarFrame.lua, SetupNonBindableBack).
ns.EXIT_ICON = "128-redbutton-exit"
-- The atlas draws its own frame inside a clear margin; drawn past the button's edges, under the button's
-- mask, the margin and that frame fall outside and the red fills the border. Judged by eye in game.
local EXIT_FILL = { mouse = -4, pad = -6 }

function ns.FillExitIcon(icon, pad)
	Inset(icon, pad and EXIT_FILL.pad or EXIT_FILL.mouse)
end
