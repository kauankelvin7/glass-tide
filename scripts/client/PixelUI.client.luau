--!strict
-- Glass Tide (v1.0.5) — Reusable Blocky 2D Pixel-Art UI Frame, Button, Keycap & Pip System.
-- ZERO smooth rounded corners (no UICornerRadii anywhere), ZERO thin smooth vector borders.
-- Every panel uses:
--   1. Stepped 1-notch outer dark pixel outline (#1E1424, missing corner pixels)
--   2. Solid fill (#0D1014 / card tint)
--   3. Directional 2px inner pixel bevel (bright top/left, dark bottom/right)
--   4. Optional 4x4px inset corner rivets (for Lobby, Upgrade Bench, Report, Top Tide Bar)

local PixelUI = {}

PixelUI.Palette = {
	OUTLINE = Color.fromRGB(0x1E, 0x14, 0x24, 255),     -- #1E1424 dark plum-obsidian pixel outline
	BG = Color.fromRGB(0x0D, 0x10, 0x14, 255),          -- #0D1014 obsidian fill
	CARD_BG = Color.fromRGB(0x13, 0x19, 0x21, 255),     -- #131921 inner row card
	KEYCAP_BG = Color.fromRGB(0x1A, 0x24, 0x30, 255),   -- #1A2430 square keycap face
	SHADOW_LIP = Color.fromRGB(0x09, 0x0B, 0x0F, 255),  -- chunky button bottom shadow lip
	CYAN_HI = Color.fromRGB(0x38, 0xD9, 0xC8, 255),     -- #38D9C8 bright cyan bevel
	CYAN_GLINT = Color.fromRGB(0xA6, 0xFF, 0xF5, 255),  -- #A6FFF5 bright pip highlight
	CYAN_LO = Color.fromRGB(0x1B, 0x56, 0x6E, 255),     -- #1B566E dark cyan-slate bevel
	BRASS_HI = Color.fromRGB(0xF5, 0xC7, 0x8E, 255),    -- #F5C78E brass highlight
	BRASS_MID = Color.fromRGB(0xC8, 0x7A, 0x4B, 255),   -- #C87A4B weathered brass
	BRASS_LO = Color.fromRGB(0x7A, 0x3F, 0x32, 255),    -- #7A3F32 brass shadow
	AMBER_HI = Color.fromRGB(0xF5, 0xB0, 0x41, 255),    -- #F5B041 amber alert highlight
	AMBER_LO = Color.fromRGB(0x7A, 0x4A, 0x18, 255),    -- #7A4A18 amber shadow
	DANGER_HI = Color.fromRGB(0xF0, 0x62, 0x5D, 255),   -- #F0625D coral red
	DANGER_LO = Color.fromRGB(0x74, 0x24, 0x27, 255),
	EXTRACT_HI = Color.fromRGB(0x48, 0xE5, 0xB5, 255),  -- #48E5B5 mint extract
	EXTRACT_LO = Color.fromRGB(0x19, 0x5C, 0x49, 255),
	SLATE_HI = Color.fromRGB(0x4A, 0x5C, 0x70, 255),    -- #4A5C70 muted slate bevel
	SLATE_LO = Color.fromRGB(0x21, 0x29, 0x34, 255),    -- #212934 dark slate bevel
	ICE_HI = Color.fromRGB(0x82, 0xC6, 0xE0, 255),      -- #82C6E0 murky tide accent
	ICE_LO = Color.fromRGB(0x2B, 0x4E, 0x60, 255),
	TEXT_PRIMARY = Color.fromRGB(0xF2, 0xF5, 0xF9, 255),
	TEXT_SECONDARY = Color.fromRGB(0xC8, 0xD2, 0xDF, 255),
	TEXT_MUTED = Color.fromRGB(0x8F, 0xA0, 0xB5, 255),
	BTN_TEAL = Color.fromRGB(0x16, 0x3A, 0x42, 255),
	BTN_TEAL_HOVER = Color.fromRGB(0x20, 0x55, 0x60, 255),
	BTN_BRASS = Color.fromRGB(0x46, 0x2C, 0x1E, 255),
	BTN_BRASS_HOVER = Color.fromRGB(0x62, 0x3E, 0x28, 255),
	BTN_DIM = Color.fromRGB(0x17, 0x1D, 0x25, 255),
}

export type FrameOptions = {
	Name: string,
	Parent: Entity,
	Position: UIVector,
	Size: Vector2,
	AnchorPoint: Vector2?,
	ZIndex: number?,
	FillColor: Color?,
	FillOpacity: number?,
	OutlineWidth: number?,
	BevelWidth: number?,
	BevelHi: Color?,
	BevelLo: Color?,
	Rivets: boolean?,
	RivetColor: Color?,
	Visible: boolean?,
}

export type PixelFrame = {
	root: Entity,
	body: Entity,
	topBevel: Entity,
	leftBevel: Entity,
	bottomBevel: Entity,
	rightBevel: Entity,
	rivets: { Entity },
	setAccent: (hi: Color, lo: Color, rivetCol: Color?) -> (),
	setFillColor: (col: Color, opacity: number?) -> (),
	setVisible: (visible: boolean) -> (),
}

local function spawnRect(
	name: string,
	parent: Entity,
	pos: UIVector,
	size: Vector2,
	anchor: Vector2,
	color: Color,
	opacity: number,
	zIndex: number
): Entity
	return World.Spawn({
		Name = name,
		Parent = parent,
		UIRect = {
			Position = pos,
			Size = UIVector.fromPoints(size.X, size.Y),
			AnchorPoint = anchor,
		},
		UIPanel = { Color = color, Opacity = opacity },
		UIOrder = { ZIndex = zIndex },
	})
end

function PixelUI.CreateFrame(opts: FrameOptions): PixelFrame
	local w = math.floor(opts.Size.X + 0.5)
	local h = math.floor(opts.Size.Y + 0.5)
	local o = math.floor(opts.OutlineWidth or 3)
	local b = math.floor(opts.BevelWidth or 2)
	local z = opts.ZIndex or 20
	local fillCol = opts.FillColor or PixelUI.Palette.BG
	local fillOp = if opts.FillOpacity ~= nil then opts.FillOpacity else 0.90
	local hi = opts.BevelHi or PixelUI.Palette.CYAN_HI
	local lo = opts.BevelLo or PixelUI.Palette.CYAN_LO
	local rCol = opts.RivetColor or hi

	local root = World.Spawn({
		Name = opts.Name,
		Parent = opts.Parent,
		UIRect = {
			Position = opts.Position,
			Size = UIVector.fromPoints(w, h),
			AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		},
		UIOrder = { ZIndex = z },
	})
	if opts.Visible == false then
		root.Visible = false
	end

	-- Stepped 1-notch retro pixel outline (missing o x o corner pixels — zero smooth arcs!)
	local out = PixelUI.Palette.OUTLINE
	local outOp = math.clamp(fillOp + 0.08, 0.92, 1.0)
	spawnRect(opts.Name .. "_OutH", root, UIVector.new(0, 0, o, 0), Vector2.new(w - o * 2, h), Vector2.new(0, 0), out, outOp, z)
	spawnRect(opts.Name .. "_OutV", root, UIVector.new(0, 0, 0, o), Vector2.new(w, h - o * 2), Vector2.new(0, 0), out, outOp, z)

	-- Inner fill (inset cleanly inside the dark pixel outline)
	local body = spawnRect(
		opts.Name .. "_Fill",
		root,
		UIVector.new(0, 0, o, o),
		Vector2.new(w - o * 2, h - o * 2),
		Vector2.new(0, 0),
		fillCol,
		fillOp,
		z + 1
	)

	-- Directional inner pixel bevel (bright top & left, dark bottom & right)
	local topBevel = spawnRect(opts.Name .. "_BevT", root, UIVector.new(0, 0, o, o), Vector2.new(w - o * 2, b), Vector2.new(0, 0), hi, 0.96, z + 2)
	local leftBevel = spawnRect(opts.Name .. "_BevL", root, UIVector.new(0, 0, o, o), Vector2.new(b, h - o * 2), Vector2.new(0, 0), hi, 0.96, z + 2)
	local bottomBevel = spawnRect(opts.Name .. "_BevB", root, UIVector.new(0, 0, o, h - o - b), Vector2.new(w - o * 2, b), Vector2.new(0, 0), lo, 0.98, z + 2)
	local rightBevel = spawnRect(opts.Name .. "_BevR", root, UIVector.new(0, 0, w - o - b, o), Vector2.new(b, h - o * 2), Vector2.new(0, 0), lo, 0.98, z + 2)

	-- Optional 4x4px inset corner rivets (major modals & top tide bar)
	local rivets: { Entity } = {}
	if opts.Rivets then
		local inset = o + b + 3
		local rs = 4
		local coords = {
			Vector2.new(inset, inset),
			Vector2.new(w - inset - rs, inset),
			Vector2.new(inset, h - inset - rs),
			Vector2.new(w - inset - rs, h - inset - rs),
		}
		for i, c in coords do
			local rv = spawnRect(opts.Name .. "_Rivet" .. tostring(i), root, UIVector.new(0, 0, c.X, c.Y), Vector2.new(rs, rs), Vector2.new(0, 0), rCol, 0.95, z + 3)
			table.insert(rivets, rv)
		end
	end

	local frame: PixelFrame
	frame = {
		root = root,
		body = body,
		topBevel = topBevel,
		leftBevel = leftBevel,
		bottomBevel = bottomBevel,
		rightBevel = rightBevel,
		rivets = rivets,
		setAccent = function(newHi: Color, newLo: Color, rivetCol: Color?)
			topBevel.UIPanel = { Color = newHi, Opacity = 0.96 }
			leftBevel.UIPanel = { Color = newHi, Opacity = 0.96 }
			bottomBevel.UIPanel = { Color = newLo, Opacity = 0.98 }
			rightBevel.UIPanel = { Color = newLo, Opacity = 0.98 }
			local rc = rivetCol or newHi
			for _, rv in rivets do
				if rv:IsAlive() then
					rv.UIPanel = { Color = rc, Opacity = 0.95 }
				end
			end
		end,
		setFillColor = function(col: Color, opacity: number?)
			if body:IsAlive() then
				body.UIPanel = { Color = col, Opacity = opacity or fillOp }
			end
		end,
		setVisible = function(visible: boolean)
			if root:IsAlive() then
				root.Visible = visible
			end
		end,
	}
	return frame
end

export type ButtonOptions = {
	Name: string,
	Parent: Entity,
	Position: UIVector,
	Size: Vector2,
	AnchorPoint: Vector2?,
	ZIndex: number?,
	Text: string,
	FontSize: number?,
	FontFamily: ("Montserrat" | "RobotoMono" | "PressStart2P")?,
	BgColor: Color?,
	HoverBgColor: Color?,
	BevelHi: Color?,
	BevelLo: Color?,
	TextColor: Color?,
}

export type PixelButton = {
	root: Entity,
	label: Entity,
	setText: (text: string) -> (),
	setColors: (bg: Color, hoverBg: Color, hi: Color, lo: Color, textCol: Color) -> (),
	onClick: (fn: () -> ()) -> (),
	onHover: (fn: (hovered: boolean) -> ()) -> (),
}

function PixelUI.CreateButton(opts: ButtonOptions): PixelButton
	local w = math.floor(opts.Size.X + 0.5)
	local h = math.floor(opts.Size.Y + 0.5)
	local z = opts.ZIndex or 32
	local lip = 3
	local o = 3
	local b = 2
	local faceH = h - lip

	local bg = opts.BgColor or PixelUI.Palette.BTN_TEAL
	local hoverBg = opts.HoverBgColor or PixelUI.Palette.BTN_TEAL_HOVER
	local hi = opts.BevelHi or PixelUI.Palette.CYAN_HI
	local lo = opts.BevelLo or PixelUI.Palette.CYAN_LO
	local textCol = opts.TextColor or PixelUI.Palette.TEXT_PRIMARY
	local isHovered = false
	local isPressed = false
	local hoverListeners: { (hovered: boolean) -> () } = {}

	local root = World.Spawn({
		Name = opts.Name,
		Parent = opts.Parent,
		UIButton = true,
		UICursor = { Shape = "Pointer" },
		UIRect = {
			Position = opts.Position,
			Size = UIVector.fromPoints(w, h),
			AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		},
		UIOrder = { ZIndex = z },
	})

	-- Bottom dark pixel shadow lip (gives raised chunky arcade feel)
	spawnRect(opts.Name .. "_Lip", root, UIVector.new(0, 0, o, h - lip - 2), Vector2.new(w - o * 2, lip + 2), Vector2.new(0, 0), PixelUI.Palette.SHADOW_LIP, 0.98, z)

	-- Stepped outer pixel outline around button face
	local outH = spawnRect(opts.Name .. "_OutH", root, UIVector.new(0, 0, o, 0), Vector2.new(w - o * 2, faceH), Vector2.new(0, 0), PixelUI.Palette.OUTLINE, 1.0, z + 1)
	local outV = spawnRect(opts.Name .. "_OutV", root, UIVector.new(0, 0, 0, o), Vector2.new(w, faceH - o * 2), Vector2.new(0, 0), PixelUI.Palette.OUTLINE, 1.0, z + 1)
	local face = spawnRect(opts.Name .. "_Face", root, UIVector.new(0, 0, o, o), Vector2.new(w - o * 2, faceH - o * 2), Vector2.new(0, 0), bg, 1.0, z + 2)

	local bevT = spawnRect(opts.Name .. "_BevT", root, UIVector.new(0, 0, o, o), Vector2.new(w - o * 2, b), Vector2.new(0, 0), hi, 1.0, z + 3)
	local bevL = spawnRect(opts.Name .. "_BevL", root, UIVector.new(0, 0, o, o), Vector2.new(b, faceH - o * 2), Vector2.new(0, 0), hi, 1.0, z + 3)
	local bevB = spawnRect(opts.Name .. "_BevB", root, UIVector.new(0, 0, o, faceH - o - b), Vector2.new(w - o * 2, b), Vector2.new(0, 0), lo, 1.0, z + 3)
	local bevR = spawnRect(opts.Name .. "_BevR", root, UIVector.new(0, 0, w - o - b, o), Vector2.new(b, faceH - o * 2), Vector2.new(0, 0), lo, 1.0, z + 3)

	local label = World.Spawn({
		Name = opts.Name .. "_Text",
		Parent = root,
		UIRect = {
			Position = UIVector.new(0.5, 0, 0, math.floor(faceH * 0.5)),
			Size = UIVector.fromPoints(w - 14, faceH - 8),
			AnchorPoint = Vector2.new(0.5, 0.5),
		},
		UITextSource = { Text = opts.Text },
		UITextStyle = {
			FontFamily = opts.FontFamily or "Montserrat",
			FontWeight = 800,
			Size = opts.FontSize or 14,
			Color = textCol,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = z + 4 },
	})

	local function refreshVisual()
		local dy = if isPressed then 2 else 0
		outH.UIRect = { Position = UIVector.new(0, 0, o, dy) }
		outV.UIRect = { Position = UIVector.new(0, 0, 0, o + dy) }
		face.UIRect = { Position = UIVector.new(0, 0, o, o + dy) }
		face.UIPanel = { Color = if isHovered then hoverBg else bg, Opacity = 1.0 }
		bevT.UIRect = { Position = UIVector.new(0, 0, o, o + dy) }
		bevL.UIRect = { Position = UIVector.new(0, 0, o, o + dy) }
		bevB.UIRect = { Position = UIVector.new(0, 0, o, faceH - o - b + dy) }
		bevR.UIRect = { Position = UIVector.new(0, 0, w - o - b, o + dy) }
		label.UIRect = { Position = UIVector.new(0.5, 0, 0, math.floor(faceH * 0.5) + dy) }
		-- Invert bevel when pressed for tactile click feedback
		bevT.UIPanel = { Color = if isPressed then lo else hi, Opacity = 1.0 }
		bevL.UIPanel = { Color = if isPressed then lo else hi, Opacity = 1.0 }
		bevB.UIPanel = { Color = if isPressed then hi else lo, Opacity = 1.0 }
		bevR.UIPanel = { Color = if isPressed then hi else lo, Opacity = 1.0 }
	end

	root:On(Component.UIButton.HoverChanged, function(hovered: boolean)
		isHovered = hovered
		refreshVisual()
		for _, fn in hoverListeners do
			fn(hovered)
		end
	end)
	root:On(Component.UIButton.Pressed, function()
		isPressed = true
		refreshVisual()
	end)
	root:On(Component.UIButton.Released, function()
		isPressed = false
		refreshVisual()
	end)

	return {
		root = root,
		label = label,
		setText = function(text: string)
			label.UITextSource = { Text = text }
		end,
		setColors = function(newBg: Color, newHover: Color, newHi: Color, newLo: Color, newText: Color)
			bg = newBg
			hoverBg = newHover
			hi = newHi
			lo = newLo
			textCol = newText
			label.UITextStyle = { Color = textCol }
			refreshVisual()
		end,
		onClick = function(fn: () -> ())
			root:On(Component.UIButton.Clicked, function()
				fn()
			end)
		end,
		onHover = function(fn: (hovered: boolean) -> ())
			table.insert(hoverListeners, fn)
		end,
	}
end

export type PixelKeycap = {
	root: Entity,
	setAccent: (hi: Color, lo: Color) -> (),
}

function PixelUI.CreateKeycap(
	parent: Entity,
	name: string,
	keyChar: string,
	position: UIVector,
	size: Vector2,
	anchor: Vector2,
	zIndex: number?
): PixelKeycap
	local w = math.floor(size.X + 0.5)
	local h = math.floor(size.Y + 0.5)
	local z = zIndex or 23
	local root = World.Spawn({
		Name = name,
		Parent = parent,
		UIRect = {
			Position = position,
			Size = UIVector.fromPoints(w, h),
			AnchorPoint = anchor,
		},
		UIOrder = { ZIndex = z },
	})

	-- Chunky square pixel keycap with bottom shadow lip
	spawnRect(name .. "_Out", root, UIVector.new(0, 0, 0, 0), Vector2.new(w, h), Vector2.new(0, 0), PixelUI.Palette.OUTLINE, 1.0, z)
	spawnRect(name .. "_Face", root, UIVector.new(0, 0, 2, 2), Vector2.new(w - 4, h - 6), Vector2.new(0, 0), PixelUI.Palette.KEYCAP_BG, 1.0, z + 1)
	local bevT = spawnRect(name .. "_BevT", root, UIVector.new(0, 0, 2, 2), Vector2.new(w - 4, 2), Vector2.new(0, 0), PixelUI.Palette.CYAN_HI, 0.96, z + 2)
	local lip = spawnRect(name .. "_Lip", root, UIVector.new(0, 0, 2, h - 4), Vector2.new(w - 4, 2), Vector2.new(0, 0), PixelUI.Palette.CYAN_LO, 0.98, z + 2)

	World.Spawn({
		Name = name .. "_Text",
		Parent = root,
		UIRect = {
			Position = UIVector.new(0.5, 0.5, 0, -1),
			Size = UIVector.fromPoints(w - 4, h - 6),
			AnchorPoint = Vector2.new(0.5, 0.5),
		},
		UITextSource = { Text = keyChar },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 13,
			Color = PixelUI.Palette.TEXT_PRIMARY,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = z + 3 },
	})

	return {
		root = root,
		setAccent = function(hi: Color, lo: Color)
			bevT.UIPanel = { Color = hi, Opacity = 0.96 }
			lip.UIPanel = { Color = lo, Opacity = 0.98 }
		end,
	}
end

export type PixelPips = {
	setLevel: (level: number) -> (),
}

function PixelUI.CreatePips(parent: Entity, name: string, position: UIVector, count: number, zIndex: number?): PixelPips
	local z = zIndex or 32
	local fills: { Entity } = {}
	local glints: { Entity } = {}
	for i = 1, count do
		local xOff = (i - 1) * 16
		local pip = World.Spawn({
			Name = name .. "_" .. tostring(i),
			Parent = parent,
			UIRect = {
				Position = position + UIVector.fromPoints(xOff, 0),
				Size = UIVector.fromPoints(12, 12),
				AnchorPoint = Vector2.new(0, 0),
			},
			UIOrder = { ZIndex = z },
		})
		local pipOut = spawnRect(name .. "_Out" .. tostring(i), pip, UIVector.new(0, 0, 0, 0), Vector2.new(12, 12), Vector2.new(0, 0), PixelUI.Palette.SLATE_HI, 1.0, z)
		local fill = spawnRect(name .. "_Fill" .. tostring(i), pip, UIVector.new(0, 0, 2, 2), Vector2.new(8, 8), Vector2.new(0, 0), PixelUI.Palette.BTN_DIM, 1.0, z + 1)
		local glint = spawnRect(name .. "_Glint" .. tostring(i), pip, UIVector.new(0, 0, 2, 2), Vector2.new(3, 3), Vector2.new(0, 0), PixelUI.Palette.CYAN_GLINT, 0.0, z + 2)
		table.insert(fills, fill)
		table.insert(glints, glint)
		local _ = pipOut
	end

	return {
		setLevel = function(level: number)
			for i = 1, count do
				local on = i <= level
				fills[i].UIPanel = {
					Color = if on then PixelUI.Palette.CYAN_HI else PixelUI.Palette.BTN_DIM,
					Opacity = 1.0,
				}
				glints[i].UIPanel = {
					Color = PixelUI.Palette.CYAN_GLINT,
					Opacity = if on then 1.0 else 0.0,
				}
			end
		end,
	}
end

return PixelUI
