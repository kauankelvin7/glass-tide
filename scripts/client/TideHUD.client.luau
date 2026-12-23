--!strict
-- Glass Tide (v1.0.7) — Compact, Decluttered 100% Pixel-Art Client HUD + Vertical Ability Stack
-- + Rising-Tide Red Flashing Danger Vignette + Upgrade Bench Modal (English only).
-- ZERO smooth rounded corners, ZERO thin smooth vector borders.

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")
local Stage2HUD = require("./Stage2HUD.client")
local PixelIcons = require("./PixelIcons.client")
local PixelUI = require("./PixelUI.client")

PixelIcons.Prewarm()

local TideHUD = {}
local P = PixelUI.Palette
local WHITE = Color.new(1, 1, 1, 1)
local DIVIDER_COL = Color.fromRGB(48, 59, 74, 255)
local DANGER_OUTER = Color.fromRGB(224, 34, 42, 255)
local DANGER_INNER = Color.fromRGB(168, 18, 28, 255)

local function makePixelIcon(
	parent: Entity,
	name: string,
	spriteName: string,
	position: UIVector,
	size: Vector2,
	anchor: Vector2,
	zIndex: number?
): Entity
	return World.Spawn({
		Name = name,
		Parent = parent,
		UIRect = {
			Position = position,
			Size = UIVector.fromPoints(size.X, size.Y),
			AnchorPoint = anchor,
		},
		UIImage = {
			Asset = PixelIcons.GetAsset(spriteName),
			Color = WHITE,
			Opacity = 1,
		},
		UIImageScale = {
			ResampleMode = "Pixelated",
			ScaleType = "Fit",
		},
		UIOrder = { ZIndex = zIndex or 25 },
	})
end

local function formatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds + 0.5))
	local m = math.floor(s / 60)
	local rem = s % 60
	return string.format("%02d:%02d", m, rem)
end

local function phaseAccent(phase: string): (Color, Color)
	if phase == "RISING_TIDE" or phase == "GLASS_SURGE" then
		return P.DANGER_HI, P.DANGER_LO
	end
	return P.CYAN_HI, P.CYAN_LO
end

local function alertAccent(kind: string): (Color, Color)
	if kind == "bell1" then
		return P.AMBER_HI, P.AMBER_LO
	elseif kind == "bell3" or kind == "danger" then
		return P.DANGER_HI, P.DANGER_LO
	elseif kind == "extract" then
		return P.EXTRACT_HI, P.EXTRACT_LO
	end
	return P.CYAN_HI, P.CYAN_LO
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local existing = World.FindDescendant("GlassTideHUD")
if existing and existing:IsAlive() then
	existing:Destroy()
end

local hudRoot = World.Spawn({
	Name = "GlassTideHUD",
	UIRoot = true,
	UIScreenInsets = { Mode = "TopbarSafeInsets" },
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 20 },
})

--------------------------------------------------------------------------------
-- 0. Full-Screen Non-Blocking Red Glow Pulse + 4-Corner Pixel-Art Panic Veins
--    Active during RISING_TIDE / GLASS_SURGE (and close Sentinel chase) + Death Flash.
--    Strictly click-through, hidden in LOBBY / REPORT / EBB / LOW_FLOOR.
--------------------------------------------------------------------------------
local oldDanger = World.FindDescendant("GlassTideDangerVignette")
if oldDanger and oldDanger:IsAlive() then
	oldDanger:Destroy()
end

local dangerRoot = World.Spawn({
	Name = "GlassTideDangerVignette",
	UIRoot = true,
	UIScreenInsets = { Mode = "None" },
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 15 },
})
dangerRoot.Visible = false

local DANGER_GLOW_FULL = Color.fromRGB(214, 18, 28, 255)

-- Full-screen pulsing red danger wash (1.0 x 1.0, click-through)
local dangerWash = World.Spawn({
	Name = "DangerWash",
	Parent = dangerRoot,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = DANGER_GLOW_FULL, Opacity = 0.0 },
	UIOrder = { ZIndex = 12 },
})

local dangerOuterEdges: { Entity } = {}
local dangerInnerEdges: { Entity } = {}

local function addVignetteEdge(name: string, pos: UIVector, size: UIVector, anchor: Vector2, col: Color, targetList: { Entity }, z: number)
	local e = World.Spawn({
		Name = name,
		Parent = dangerRoot,
		UIRect = { Position = pos, Size = size, AnchorPoint = anchor },
		UIPanel = { Color = col, Opacity = 0.0 },
		UIOrder = { ZIndex = z },
	})
	table.insert(targetList, e)
end

-- Stepped crimson pixel rim edges framing the full-screen red glow
addVignetteEdge("DangerTopOut", UIVector.new(0, 0, 0, 0), UIVector.new(1, 0, 0, 10), Vector2.new(0, 0), DANGER_OUTER, dangerOuterEdges, 14)
addVignetteEdge("DangerBotOut", UIVector.new(0, 1, 0, 0), UIVector.new(1, 0, 0, 10), Vector2.new(0, 1), DANGER_OUTER, dangerOuterEdges, 14)
addVignetteEdge("DangerLeftOut", UIVector.new(0, 0, 0, 10), UIVector.new(0, 1, 10, -20), Vector2.new(0, 0), DANGER_OUTER, dangerOuterEdges, 14)
addVignetteEdge("DangerRightOut", UIVector.new(1, 0, 0, 10), UIVector.new(0, 1, 10, -20), Vector2.new(1, 0), DANGER_OUTER, dangerOuterEdges, 14)
addVignetteEdge("DangerTopIn", UIVector.new(0, 0, 10, 10), UIVector.new(1, 0, -20, 12), Vector2.new(0, 0), DANGER_INNER, dangerInnerEdges, 13)
addVignetteEdge("DangerBotIn", UIVector.new(0, 1, 10, -10), UIVector.new(1, 0, -20, 12), Vector2.new(0, 1), DANGER_INNER, dangerInnerEdges, 13)
addVignetteEdge("DangerLeftIn", UIVector.new(0, 0, 10, 22), UIVector.new(0, 1, 12, -44), Vector2.new(0, 0), DANGER_INNER, dangerInnerEdges, 13)
addVignetteEdge("DangerRightIn", UIVector.new(1, 0, -10, 22), UIVector.new(0, 1, 12, -44), Vector2.new(1, 0), DANGER_INNER, dangerInnerEdges, 13)

-- 4-Corner Pixel-Art Adrenaline / Panic Veins (nearest-neighbor Pixelated, click-through)
local panicVeinImages: { Entity } = {}
local function addCornerVein(name: string, spriteName: string, pos: UIVector, anchor: Vector2)
	local img = World.Spawn({
		Name = name,
		Parent = dangerRoot,
		UIRect = {
			Position = pos,
			Size = UIVector.fromPoints(240, 240),
			AnchorPoint = anchor,
		},
		UIImage = {
			Asset = PixelIcons.GetAsset(spriteName),
			Color = WHITE,
			Opacity = 0.0,
		},
		UIImageScale = {
			ResampleMode = "Pixelated",
			ScaleType = "Fit",
		},
		UIOrder = { ZIndex = 16 },
	})
	table.insert(panicVeinImages, img)
end

addCornerVein("PanicVeins_TL", "veins_tl", UIVector.fromScale(0, 0), Vector2.new(0, 0))
addCornerVein("PanicVeins_TR", "veins_tr", UIVector.fromScale(1, 0), Vector2.new(1, 0))
addCornerVein("PanicVeins_BL", "veins_bl", UIVector.fromScale(0, 1), Vector2.new(0, 1))
addCornerVein("PanicVeins_BR", "veins_br", UIVector.fromScale(1, 1), Vector2.new(1, 1))

--------------------------------------------------------------------------------
-- 1. Compact Pixel-Art Top-Center Tide Bar (340 x 42)
--------------------------------------------------------------------------------
local topPanel = PixelUI.CreateFrame({
	Name = "TideTopBar",
	Parent = hudRoot,
	Position = UIVector.new(0.5, 0, 0, 12),
	Size = Vector2.new(340, 42),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 21,
	FillColor = P.BG,
	FillOpacity = 0.90,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	Rivets = true,
	RivetColor = P.BRASS_MID,
})

local hourglassIcon = makePixelIcon(
	topPanel.root,
	"HourglassIcon",
	"hourglass_0",
	UIVector.new(0, 0.5, 14, 0),
	Vector2.new(18, 22),
	Vector2.new(0, 0.5),
	26
)

local phaseLabel = World.Spawn({
	Name = "PhaseLabel",
	Parent = topPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 38, 0),
		Size = UIVector.fromPoints(92, 24),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "EBB" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 12,
		Color = P.CYAN_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 26 },
})

World.Spawn({
	Name = "DividerLeft",
	Parent = topPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 134, 0),
		Size = UIVector.fromPoints(2, 22),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.95 },
	UIOrder = { ZIndex = 25 },
})

local timerLabel = World.Spawn({
	Name = "TimerLabel",
	Parent = topPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 142, 0),
		Size = UIVector.fromPoints(72, 26),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "00:00" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 18,
		Color = P.TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 26 },
})

World.Spawn({
	Name = "DividerRight",
	Parent = topPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 220, 0),
		Size = UIVector.fromPoints(2, 22),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.95 },
	UIOrder = { ZIndex = 25 },
})

makePixelIcon(
	topPanel.root,
	"WaterWaveIcon",
	"icon_wave",
	UIVector.new(0, 0.5, 232, 0),
	Vector2.new(16, 16),
	Vector2.new(0, 0.5),
	26
)

local waterLabel = World.Spawn({
	Name = "WaterLabel",
	Parent = topPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 254, 0),
		Size = UIVector.fromPoints(72, 24),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "20.0m" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 13,
		Color = P.TEXT_SECONDARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 26 },
})

--------------------------------------------------------------------------------
-- 2. Ultra-Compact 1-Line Onboarding Pill (auto-hides after 1st extraction)
--------------------------------------------------------------------------------
local onboardingPanel = PixelUI.CreateFrame({
	Name = "OnboardingStrip",
	Parent = hudRoot,
	Visible = true,
	Position = UIVector.new(0, 1, 16, -68),
	Size = Vector2.new(262, 26),
	AnchorPoint = Vector2.new(0, 1),
	ZIndex = 19,
	FillColor = P.BG,
	FillOpacity = 0.84,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.SLATE_HI,
	BevelLo = P.SLATE_LO,
})

World.Spawn({
	Name = "OnboardLine_1",
	Parent = onboardingPanel.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(246, 18),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "[E] Loot · [R] Shock · [G] Wall Grapple" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 600,
		Size = 10,
		Color = P.TEXT_SECONDARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 23 },
})

--------------------------------------------------------------------------------
-- 3. Compact Pixel-Art Alert Toast
--------------------------------------------------------------------------------
local toastPanel = PixelUI.CreateFrame({
	Name = "AlertToast",
	Parent = hudRoot,
	Visible = false,
	Position = UIVector.new(0.5, 0, 0, 86),
	Size = Vector2.new(410, 38),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 26,
	FillColor = P.BG,
	FillOpacity = 0.92,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.AMBER_HI,
	BevelLo = P.AMBER_LO,
})
toastPanel.root.UIGroupOpacity = 0

local toastStripe = World.Spawn({
	Name = "AlertToastStripe",
	Parent = toastPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 4, 0),
		Size = UIVector.fromPoints(4, 24),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIPanel = { Color = P.AMBER_HI, Opacity = 1 },
	UIOrder = { ZIndex = 30 },
})

local toastBellIcon = makePixelIcon(
	toastPanel.root,
	"AlertBellIcon",
	"icon_bell",
	UIVector.new(0, 0.5, 14, 0),
	Vector2.new(18, 18),
	Vector2.new(0, 0.5),
	30
)
toastBellIcon.Visible = false

local toastLabel = World.Spawn({
	Name = "AlertToastText",
	Parent = toastPanel.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(340, 26),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 13,
		Color = P.TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 30 },
})

--------------------------------------------------------------------------------
-- 4. Compact Bottom-Left Shards Pill (138 x 44)
--------------------------------------------------------------------------------
local bottomPanel = PixelUI.CreateFrame({
	Name = "LootStatusPanel",
	Parent = hudRoot,
	Position = UIVector.new(0, 1, 16, -16),
	Size = Vector2.new(138, 44),
	AnchorPoint = Vector2.new(0, 1),
	ZIndex = 21,
	FillColor = P.BG,
	FillOpacity = 0.90,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})

makePixelIcon(
	bottomPanel.root,
	"ShardIcon",
	"icon_shard",
	UIVector.new(0, 0.5, 10, 0),
	Vector2.new(20, 20),
	Vector2.new(0, 0.5),
	25
)

World.Spawn({
	Name = "ShardsTitle",
	Parent = bottomPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0, 36, 5),
		Size = UIVector.fromPoints(92, 13),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "SHARDS" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 10,
		Color = P.TEXT_MUTED,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 25 },
})

local shardsValueLabel = World.Spawn({
	Name = "ShardsValue",
	Parent = bottomPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0, 36, 17),
		Size = UIVector.fromPoints(92, 22),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "0" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 18,
		Color = P.TEXT_PRIMARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 25 },
})

--------------------------------------------------------------------------------
-- 5. Compact Bottom-Center Contextual Prompt ([E] Square Keycap + Action)
--------------------------------------------------------------------------------
local promptContainer = World.Spawn({
	Name = "ActionPrompt",
	Parent = hudRoot,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -18),
		Size = UIVector.fromPoints(290, 40),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UIOrder = { ZIndex = 22 },
})
promptContainer.Visible = false

local promptFrame = PixelUI.CreateFrame({
	Name = "ActionPromptFrame",
	Parent = promptContainer,
	Position = UIVector.fromScale(0, 0),
	Size = Vector2.new(290, 40),
	AnchorPoint = Vector2.new(0, 0),
	ZIndex = 22,
	FillColor = P.BG,
	FillOpacity = 0.92,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})

local promptKeycap = PixelUI.CreateKeycap(
	promptContainer,
	"PromptKeycap",
	"E",
	UIVector.new(0, 0.5, 10, 0),
	Vector2.new(24, 24),
	Vector2.new(0, 0.5),
	26
)

local promptTextLabel = World.Spawn({
	Name = "PromptText",
	Parent = promptContainer,
	UIRect = {
		Position = UIVector.new(0, 0.5, 42, 0),
		Size = UIVector.fromPoints(238, 24),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "PICK UP QUARTZ CORE" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 12,
		Color = P.TEXT_PRIMARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 26 },
})

local function rebuildPromptWidth(w: number)
	promptContainer.UIRect = { Size = UIVector.fromPoints(w, 40) }
	promptTextLabel.UIRect = { Size = UIVector.fromPoints(w - 52, 24) }
	promptFrame.root.UIRect = { Size = UIVector.fromPoints(w, 40) }
	local outH = promptFrame.root:FindDescendant("ActionPromptFrame_OutH")
	local outV = promptFrame.root:FindDescendant("ActionPromptFrame_OutV")
	if outH then outH.UIRect = { Size = UIVector.fromPoints(w - 4, 40) } end
	if outV then outV.UIRect = { Size = UIVector.fromPoints(w, 36) } end
	promptFrame.body.UIRect = { Size = UIVector.fromPoints(w - 4, 36) }
	promptFrame.topBevel.UIRect = { Size = UIVector.fromPoints(w - 4, 2) }
	promptFrame.bottomBevel.UIRect = { Size = UIVector.fromPoints(w - 4, 2) }
	promptFrame.rightBevel.UIRect = { Position = UIVector.new(0, 0, w - 4, 2) }
end

--------------------------------------------------------------------------------
-- 6. Compact VERTICAL Ability Stack (Bottom-Right, 86 x 166, stacked upward!)
--    Top: [G] Grapple  |  Middle: [R] Pulse  |  Bottom: [F] Lantern
--------------------------------------------------------------------------------
local toolBarPanel = PixelUI.CreateFrame({
	Name = "ToolBarPanel",
	Parent = hudRoot,
	Position = UIVector.new(1, 1, -14, -76),
	Size = Vector2.new(86, 166),
	AnchorPoint = Vector2.new(1, 1),
	ZIndex = 21,
	FillColor = P.BG,
	FillOpacity = 0.90,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})

local function createVerticalToolSlot(
	name: string,
	keyChar: string,
	initialStatus: string,
	spriteName: string,
	offsetY: number
)
	local slot = World.Spawn({
		Name = name,
		Parent = toolBarPanel.root,
		UIRect = {
			Position = UIVector.new(0, 0, 4, offsetY),
			Size = UIVector.fromPoints(78, 50),
			AnchorPoint = Vector2.new(0, 0),
		},
		UIOrder = { ZIndex = 24 },
	})

	local keycap = PixelUI.CreateKeycap(
		slot,
		name .. "_Keycap",
		keyChar,
		UIVector.new(0, 0, 8, 6),
		Vector2.new(20, 20),
		Vector2.new(0, 0),
		25
	)

	local icon = makePixelIcon(
		slot,
		name .. "_Icon",
		spriteName,
		UIVector.new(1, 0, -10, 6),
		Vector2.new(20, 20),
		Vector2.new(1, 0),
		25
	)

	local statusLbl = World.Spawn({
		Name = name .. "_Status",
		Parent = slot,
		UIRect = {
			Position = UIVector.new(0.5, 0, 0, 30),
			Size = UIVector.fromPoints(72, 16),
			AnchorPoint = Vector2.new(0.5, 0),
		},
		UITextSource = { Text = initialStatus },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 11,
			Color = if initialStatus == "OFF" then P.TEXT_MUTED else P.CYAN_HI,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 25 },
	})

	return keycap, statusLbl, icon
end

local grappleKeycap, grappleStatus, _grappleIcon = createVerticalToolSlot("GrappleSlot", "G", "RDY", "icon_grapple", 4)
World.Spawn({
	Name = "ToolDivider1",
	Parent = toolBarPanel.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 56), Size = UIVector.fromPoints(66, 2), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.95 },
	UIOrder = { ZIndex = 24 },
})
local pulseKeycap, pulseStatus, _pulseIcon = createVerticalToolSlot("PulseSlot", "R", "RDY", "icon_pulse", 58)
World.Spawn({
	Name = "ToolDivider2",
	Parent = toolBarPanel.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 110), Size = UIVector.fromPoints(66, 2), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.95 },
	UIOrder = { ZIndex = 24 },
})
local lanternKeycap, lanternStatus, lanternIcon = createVerticalToolSlot("LanternSlot", "F", "OFF", "icon_helmet_off", 112)

--------------------------------------------------------------------------------
-- 7. Pixel-Art Upgrade Bench Modal (full dim backdrop, zero overlap!)
--------------------------------------------------------------------------------
local benchBackdrop = World.Spawn({
	Name = "UpgradeBenchBackdrop",
	Parent = hudRoot,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.BG, Opacity = 0.65 },
	UIOrder = { ZIndex = 29 },
})
benchBackdrop.Visible = false

local benchModal = PixelUI.CreateFrame({
	Name = "UpgradeBenchModal",
	Parent = hudRoot,
	Visible = false,
	Position = UIVector.new(0.5, 0.5, 0, -10),
	Size = Vector2.new(632, 392),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 30,
	FillColor = P.BG,
	FillOpacity = 0.96,
	OutlineWidth = 4,
	BevelWidth = 3,
	BevelHi = P.BRASS_HI,
	BevelLo = P.BRASS_LO,
	Rivets = true,
	RivetColor = P.BRASS_MID,
})

World.Spawn({
	Name = "BenchTitle",
	Parent = benchModal.root,
	UIRect = { Position = UIVector.new(0, 0, 24, 18), Size = UIVector.fromPoints(240, 28), AnchorPoint = Vector2.new(0, 0) },
	UITextSource = { Text = "UPGRADE BENCH" },
	UITextStyle = { FontFamily = "Montserrat", FontWeight = 800, Size = 18, Color = P.BRASS_HI, HAlign = "Left", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 34 },
})

local benchShardsLabel = World.Spawn({
	Name = "BenchShardsLabel",
	Parent = benchModal.root,
	UIRect = { Position = UIVector.new(0, 0, 268, 18), Size = UIVector.fromPoints(210, 28), AnchorPoint = Vector2.new(0, 0) },
	UITextSource = { Text = "SHARDS: 0" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 700, Size = 15, Color = P.CYAN_HI, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 34 },
})

local benchCloseBtn = PixelUI.CreateButton({
	Name = "BenchCloseBtn",
	Parent = benchModal.root,
	Position = UIVector.new(1, 0, -20, 14),
	Size = Vector2.new(112, 36),
	AnchorPoint = Vector2.new(1, 0),
	ZIndex = 34,
	Text = "CLOSE [E]",
	FontSize = 12,
	BgColor = P.BTN_BRASS,
	HoverBgColor = P.BTN_BRASS_HOVER,
	BevelHi = P.BRASS_HI,
	BevelLo = P.BRASS_LO,
	TextColor = P.TEXT_PRIMARY,
})

World.Spawn({
	Name = "BenchHeaderLine",
	Parent = benchModal.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 60), Size = UIVector.fromPoints(584, 2), AnchorPoint = Vector2.new(0.5, 0) },
	UIPanel = { Color = P.BRASS_LO, Opacity = 0.95 },
	UIOrder = { ZIndex = 33 },
})

type UpgradeRowUI = {
	id: TideConfig.UpgradeId,
	pips: PixelUI.PixelPips,
	statLabel: Entity,
	buyBtn: PixelUI.PixelButton,
}

local upgradeRows: { [string]: UpgradeRowUI } = {}
local benchFeedbackLabel = World.Spawn({
	Name = "BenchFeedback",
	Parent = benchModal.root,
	UIRect = { Position = UIVector.new(0.5, 1, 0, -16), Size = UIVector.fromPoints(560, 22), AnchorPoint = Vector2.new(0.5, 1) },
	UITextSource = { Text = "PRESS [E] OR [ESC] TO CLOSE" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 600, Size = 12, Color = P.TEXT_MUTED, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 34 },
})

local upgradeDefs: { TideConfig.UpgradeDef } = {
	TideConfig.UPGRADES.Harness,
	TideConfig.UPGRADES.Grapple,
	TideConfig.UPGRADES.Pulse,
	TideConfig.UPGRADES.Lantern,
}

for idx, def in upgradeDefs do
	local rowY = 74 + (idx - 1) * 68
	local row = PixelUI.CreateFrame({
		Name = "UpgradeRow_" .. def.id,
		Parent = benchModal.root,
		Position = UIVector.new(0.5, 0, 0, rowY),
		Size = Vector2.new(584, 60),
		AnchorPoint = Vector2.new(0.5, 0),
		ZIndex = 31,
		FillColor = P.CARD_BG,
		FillOpacity = 0.96,
		OutlineWidth = 3,
		BevelWidth = 2,
		BevelHi = P.SLATE_HI,
		BevelLo = P.SLATE_LO,
	})

	World.Spawn({
		Name = "RowName_" .. def.id,
		Parent = row.root,
		UIRect = { Position = UIVector.new(0, 0, 14, 10), Size = UIVector.fromPoints(260, 20), AnchorPoint = Vector2.new(0, 0) },
		UITextSource = { Text = def.name },
		UITextStyle = { FontFamily = "Montserrat", FontWeight = 700, Size = 14, Color = P.TEXT_PRIMARY, HAlign = "Left", VAlign = "Center", NoTranslate = true },
		UIOrder = { ZIndex = 34 },
	})

	local pips = PixelUI.CreatePips(row.root, "RowPips_" .. def.id, UIVector.new(0, 0, 294, 13), TideConfig.MAX_UPGRADE_LEVEL, 34)

	local statLbl = World.Spawn({
		Name = "RowStat_" .. def.id,
		Parent = row.root,
		UIRect = { Position = UIVector.new(0, 0, 14, 32), Size = UIVector.fromPoints(390, 18), AnchorPoint = Vector2.new(0, 0) },
		UITextSource = { Text = def.statLabels[1] .. "  ->  " .. def.statLabels[2] },
		UITextStyle = { FontFamily = "RobotoMono", FontWeight = 500, Size = 13, Color = P.TEXT_SECONDARY, HAlign = "Left", VAlign = "Center", NoTranslate = true },
		UIOrder = { ZIndex = 34 },
	})

	local buyBtn = PixelUI.CreateButton({
		Name = "RowBuyBtn_" .. def.id,
		Parent = row.root,
		Position = UIVector.new(1, 0.5, -12, 0),
		Size = Vector2.new(132, 40),
		AnchorPoint = Vector2.new(1, 0.5),
		ZIndex = 34,
		Text = string.format("BUY  %d", def.costs[1]),
		FontSize = 13,
		FontFamily = "RobotoMono",
		BgColor = P.BTN_TEAL,
		HoverBgColor = P.BTN_TEAL_HOVER,
		BevelHi = P.CYAN_HI,
		BevelLo = P.CYAN_LO,
		TextColor = P.TEXT_PRIMARY,
	})

	buyBtn.onClick(function()
		Net.Send(TideConfig.Net.ShopRequest, { upgradeId = def.id })
	end)

	upgradeRows[def.id] = { id = def.id, pips = pips, statLabel = statLbl, buyBtn = buyBtn }
end

--------------------------------------------------------------------------------
-- State Management + Hourglass & Red Danger Vignette Update(dt)
--------------------------------------------------------------------------------
local activeToastId = 0
local serverCarrying = false
local serverCarryingName = ""
local serverNearRelic = false
local serverNearRelicName = ""
local serverNearRelicValue = 0
local currentWaterY = 20.0
local currentPhase = "EBB"
local currentMatchState = "LOBBY"

local hourglassFrameIdx = 1
local hourglassAccum = 0.0
local hourglassLastFast = false
local hourglassLoopsLogged = 0

local dangerPulseClock = 0.0
local deathFlashTimer = 0.0
local dangerActiveLogged = false
local sentinelChased = false

local function setDangerVisuals(outerAlpha: number, innerAlpha: number, washAlpha: number, veinsAlpha: number)
	dangerWash.UIPanel = { Color = DANGER_GLOW_FULL, Opacity = washAlpha }
	for _, e in dangerOuterEdges do
		if e:IsAlive() then e.UIPanel = { Color = DANGER_OUTER, Opacity = outerAlpha } end
	end
	for _, e in dangerInnerEdges do
		if e:IsAlive() then e.UIPanel = { Color = DANGER_INNER, Opacity = innerAlpha } end
	end
	for _, v in panicVeinImages do
		if v:IsAlive() then
			v.UIImage = { Color = WHITE, Opacity = veinsAlpha }
		end
	end
end

local tickStaminaPulseFn: ((dt: number) -> ())? = nil

function TideHUD.UpdateHourglass(dt: number)
	-- 1. Animated pixel hourglass (2x faster during RISING_TIDE / GLASS_SURGE)
	if tickStaminaPulseFn then
		tickStaminaPulseFn(dt)
	end
	if hourglassIcon:IsAlive() and topPanel.root.Visible then
		local fast = (currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE")
		local frameInterval = if fast then 0.22 else 0.45
		if fast ~= hourglassLastFast then
			hourglassLastFast = fast
			print(string.format("[GlassTide] Hourglass speed: %s (%.2fs/frame, phase=%s)", if fast then "2x FAST" else "NORMAL", frameInterval, currentPhase))
		end
		hourglassAccum += dt
		if hourglassAccum >= frameInterval then
			hourglassAccum -= frameInterval
			hourglassFrameIdx = (hourglassFrameIdx % #PixelIcons.HOURGLASS_FRAMES) + 1
			local frameName = PixelIcons.HOURGLASS_FRAMES[hourglassFrameIdx]
			hourglassIcon.UIImage = { Asset = PixelIcons.GetAsset(frameName), Color = WHITE, Opacity = 1 }
			if hourglassFrameIdx == 1 and hourglassLoopsLogged < 3 then
				hourglassLoopsLogged += 1
				print(string.format("[GlassTide] Hourglass looped 8 frames -> %s (phase=%s)", frameName, currentPhase))
			end
		end
	end

	-- 2. Full-Screen Red Glow Pulse + 4-Corner Panic Veins (Stage 1 RISING/SURGE/Chase OR Stage 2 ESCAPE_CHASE + Death)
	if not dangerRoot:IsAlive() then
		return
	end
	local inStage2 = Stage2HUD.IsStage2()
	local stage2Chase = Stage2HUD.IsChaseActive()
	local inGameplay = (not inStage2) and (currentMatchState == "EXPEDITION") and (not LobbyHUD.IsTitleOpen()) and (not LobbyHUD.IsReportOpen())
	local tideDanger = inGameplay and (currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE")
	local chaseDanger = inGameplay and sentinelChased
	if deathFlashTimer > 0 then
		deathFlashTimer = math.max(0, deathFlashTimer - dt)
	end

	if deathFlashTimer > 0 then
		dangerRoot.Visible = true
		local k = math.clamp(deathFlashTimer / 1.0, 0, 1)
		setDangerVisuals(0.95 * k, 0.72 * k, 0.44 * k, 0.98 * k)
	elseif stage2Chase then
		if not dangerActiveLogged then
			dangerActiveLogged = true
			print("[GlassTide] Stage 2 ESCAPE_CHASE Red Glow + Panic Veins ACTIVE")
		end
		dangerRoot.Visible = true
		dangerPulseClock += dt * 2.2 * math.pi * 2.0
		local wave = 0.5 + 0.5 * math.sin(dangerPulseClock)
		local throb = math.pow(wave, 1.35)
		setDangerVisuals(0.36 + 0.46 * wave, 0.20 + 0.30 * wave, 0.12 + 0.16 * wave, 0.55 + 0.40 * throb)
	elseif tideDanger then
		if not dangerActiveLogged then
			dangerActiveLogged = true
			print(string.format("[GlassTide] Full-Screen Red Glow + Panic Veins ACTIVE (phase=%s)", currentPhase))
		end
		dangerRoot.Visible = true
		local isSurge = (currentPhase == "GLASS_SURGE")
		local freq = if isSurge then 2.5 else 1.3
		dangerPulseClock += dt * freq * math.pi * 2.0
		local wave = 0.5 + 0.5 * math.sin(dangerPulseClock)
		-- Heartbeat throb curve (sharp lub-dub accent on veins synced with red glow)
		local throb = math.pow(wave, 1.35)
		if isSurge then
			-- Full-screen red glow 0.16 <-> 0.34, panic veins 0.55 <-> 0.95
			setDangerVisuals(0.42 + 0.50 * wave, 0.22 + 0.34 * wave, 0.16 + 0.18 * wave, 0.55 + 0.40 * throb)
		else
			-- Full-screen red glow 0.08 <-> 0.22, panic veins 0.45 <-> 0.90
			setDangerVisuals(0.24 + 0.42 * wave, 0.12 + 0.24 * wave, 0.08 + 0.14 * wave, 0.45 + 0.45 * throb)
		end
	elseif chaseDanger then
		if not dangerActiveLogged then
			dangerActiveLogged = true
			print("[GlassTide] Panic Veins ACTIVE (Sentinel close chase)")
		end
		dangerRoot.Visible = true
		dangerPulseClock += dt * 1.9 * math.pi * 2.0
		local wave = 0.5 + 0.5 * math.sin(dangerPulseClock)
		local throb = math.pow(wave, 1.4)
		setDangerVisuals(0.16 + 0.24 * wave, 0.08 + 0.14 * wave, 0.04 + 0.08 * wave, 0.45 + 0.45 * throb)
	else
		if dangerActiveLogged then
			dangerActiveLogged = false
			print(string.format("[GlassTide] Full-Screen Red Glow + Panic Veins HIDDEN (state=%s, phase=%s)", currentMatchState, currentPhase))
		end
		dangerRoot.Visible = false
	end
end

local profileShards = 0
local profileExtractions = 0
local profileLevels: { [string]: number } = { Harness = 0, Grapple = 0, Pulse = 0, Lantern = 0 }
local beaconLitState: { [string]: boolean } = { Beacon_Mid = false, Beacon_Vault = false }
local benchOpen = false
local localNearRelic = false
local localNearBeacon = false
local localNearBench = false

local function refreshBenchUI()
	benchShardsLabel.UITextSource = { Text = string.format("SHARDS: %d", profileShards) }
	for _, def in upgradeDefs do
		local ui = upgradeRows[def.id]
		if not ui then continue end
		local lv = profileLevels[def.id] or 0
		ui.pips.setLevel(lv)
		if lv >= TideConfig.MAX_UPGRADE_LEVEL then
			ui.statLabel.UITextSource = { Text = def.statLabels[4] .. "  (MAX)" }
			ui.buyBtn.setText("MAX LEVEL")
			ui.buyBtn.setColors(P.BTN_DIM, P.BTN_DIM, P.SLATE_HI, P.SLATE_LO, P.TEXT_MUTED)
		else
			local cost = def.costs[lv + 1]
			local canAfford = profileShards >= cost
			ui.statLabel.UITextSource = { Text = def.statLabels[lv + 1] .. "  ->  " .. def.statLabels[lv + 2] }
			ui.buyBtn.setText(string.format("BUY  %d", cost))
			if canAfford then
				ui.buyBtn.setColors(P.BTN_TEAL, P.BTN_TEAL_HOVER, P.CYAN_HI, P.CYAN_LO, P.TEXT_PRIMARY)
			else
				ui.buyBtn.setColors(P.BTN_BRASS, P.BTN_BRASS_HOVER, P.AMBER_HI, P.AMBER_LO, P.AMBER_HI)
			end
		end
	end
end

local HORROR_BG = Color.fromRGB(0x05, 0x05, 0x07, 255)
local HORROR_RED_HI = Color.fromRGB(0xFF, 0x1C, 0x1C, 255)
local HORROR_RED_LO = Color.fromRGB(0x8B, 0x0E, 0x14, 255)

local function syncHudVisibility()
	local inStage2 = Stage2HUD.IsStage2()
	local titleOpen = LobbyHUD.IsTitleOpen()
	local showStage1Hud = (not inStage2) and (not titleOpen) and (not benchOpen)
	local showCommonHud = (not titleOpen) and (not benchOpen) and (not Stage2HUD.IsClearedOpen())
	topPanel.setVisible(showStage1Hud)
	bottomPanel.setVisible(showCommonHud)
	toolBarPanel.setVisible(showCommonHud)
	onboardingPanel.setVisible(showStage1Hud and (profileExtractions < 1))
	if inStage2 then
		bottomPanel.setFillColor(HORROR_BG, 0.96)
		bottomPanel.setAccent(HORROR_RED_HI, HORROR_RED_LO)
		toolBarPanel.setFillColor(HORROR_BG, 0.96)
		toolBarPanel.setAccent(HORROR_RED_HI, HORROR_RED_LO)
	else
		bottomPanel.setFillColor(P.BG, 0.90)
		bottomPanel.setAccent(P.CYAN_HI, P.CYAN_LO)
		toolBarPanel.setFillColor(P.BG, 0.90)
		toolBarPanel.setAccent(P.CYAN_HI, P.CYAN_LO)
	end
	if not showStage1Hud then
		promptContainer.Visible = false
	end
	if not showCommonHud then
		toastPanel.setVisible(false)
	end
end

-- v1.4.3 Compact 10-Segment Pixel-Art Stamina Bar (140x14, CornerRadius = 0, low-center)
-- Auto-hides at 100% when not sprinting; shows pulsing crimson "∞ ADRENALINE" pill in Stage 2 Final Chase!
local STAMINA_SEGMENTS = 10
local curStamina = 100.0
local curMaxStamina = 100.0
local curStaminaSprinting = false
local curStaminaExhausted = false
local curStaminaInfinite = false
local staminaPulseClock = 0.0

local staminaFrame = PixelUI.CreateFrame({
	Name = "StaminaBarFrame",
	Parent = hudRoot,
	Visible = false,
	Position = UIVector.new(0.5, 1, 0, -64),
	Size = Vector2.new(140, 14),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 24,
	FillColor = Color.fromRGB(0x0A, 0x0E, 0x16, 255),
	FillOpacity = 0.90,
	OutlineWidth = 2,
	BevelWidth = 1,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})
local staminaSegs: { Entity } = {}
for s = 1, STAMINA_SEGMENTS do
	local seg = World.Spawn({
		Name = "StaminaSeg_" .. tostring(s),
		Parent = staminaFrame.root,
		UIRect = {
			Position = UIVector.new(0, 0.5, 5 + (s - 1) * 13, 0),
			Size = UIVector.fromPoints(11, 8),
			AnchorPoint = Vector2.new(0, 0.5),
		},
		UIPanel = { Color = P.CYAN_HI, Opacity = 1.0 },
		UIOrder = { ZIndex = 27 },
	})
	table.insert(staminaSegs, seg)
end

local adrenalinePill = PixelUI.CreateFrame({
	Name = "StaminaAdrenalinePill",
	Parent = hudRoot,
	Visible = false,
	Position = UIVector.new(0.5, 1, 0, -62),
	Size = Vector2.new(136, 18),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 24,
	FillColor = HORROR_BG,
	FillOpacity = 0.92,
	OutlineWidth = 2,
	BevelWidth = 1,
	BevelHi = HORROR_RED_HI,
	BevelLo = HORROR_RED_LO,
})
local adrenalineLabel = World.Spawn({
	Name = "StaminaAdrenalineLabel",
	Parent = adrenalinePill.root,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromPoints(128, 16), AnchorPoint = Vector2.new(0.5, 0.5) },
	UITextSource = { Text = "∞ ADRENALINE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = HORROR_RED_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 28 },
})

local function refreshStaminaBar()
	local blocked = LobbyHUD.IsTitleOpen() or benchOpen or LobbyHUD.IsGameOverOpen() or Stage2HUD.IsClearedOpen()
	if blocked then
		staminaFrame.setVisible(false)
		adrenalinePill.setVisible(false)
		return
	end
	local inS2 = Stage2HUD.IsStage2()
	local isInf = curStaminaInfinite or (inS2 and Stage2HUD.IsChaseActive())
	if isInf then
		staminaFrame.setVisible(false)
		adrenalinePill.setVisible(true)
		return
	end
	adrenalinePill.setVisible(false)
	local pct = math.clamp(curStamina / math.max(1, curMaxStamina), 0, 1)
	local shouldShow = (pct < 0.995) or curStaminaSprinting or curStaminaExhausted
	staminaFrame.setVisible(shouldShow)
	if not shouldShow then
		return
	end

	local filled = math.ceil(pct * STAMINA_SEGMENTS - 0.001)
	if inS2 then
		staminaFrame.setFillColor(HORROR_BG, 0.95)
		staminaFrame.setAccent(HORROR_RED_HI, HORROR_RED_LO)
	elseif curStaminaExhausted then
		staminaFrame.setFillColor(Color.fromRGB(0x18, 0x09, 0x0B, 255), 0.92)
		staminaFrame.setAccent(P.DANGER_HI, P.AMBER_LO)
	else
		staminaFrame.setFillColor(Color.fromRGB(0x0A, 0x0E, 0x16, 255), 0.90)
		staminaFrame.setAccent(if pct < 0.30 then P.AMBER_HI else P.CYAN_HI, if pct < 0.30 then P.AMBER_LO else P.CYAN_LO)
	end

	local blinkOn = (math.floor(staminaPulseClock * 10) % 2 == 0)
	local fillCol: Color
	if inS2 then
		fillCol = if curStaminaExhausted and blinkOn then Color.fromRGB(0x90, 0x12, 0x18, 255) else HORROR_RED_HI
	elseif curStaminaExhausted then
		fillCol = if blinkOn then P.DANGER_HI else P.AMBER_HI
	elseif pct < 0.30 then
		fillCol = P.AMBER_HI
	else
		fillCol = P.CYAN_HI
	end
	local emptyCol = Color.fromRGB(0x1E, 0x24, 0x30, 255)
	for s = 1, STAMINA_SEGMENTS do
		local seg = staminaSegs[s]
		if seg:IsAlive() then
			seg.UIPanel = {
				Color = if s <= filled then fillCol else emptyCol,
				Opacity = if s <= filled then 0.98 else 0.45,
			}
		end
	end
end

Net.On(TideConfig.Net.StaminaState, function(data)
	curStamina = data.stamina
	curMaxStamina = data.maxStamina
	curStaminaSprinting = data.sprinting == true
	curStaminaExhausted = data.exhausted == true
	curStaminaInfinite = data.infinite == true
	refreshStaminaBar()
end)

tickStaminaPulseFn = function(dt: number)
	staminaPulseClock += dt
	local inS2 = Stage2HUD.IsStage2()
	local isInf = curStaminaInfinite or (inS2 and Stage2HUD.IsChaseActive())
	if isInf and adrenalinePill.root.Visible and adrenalineLabel:IsAlive() then
		local pulse = (math.floor(staminaPulseClock * 6) % 2 == 0)
		adrenalineLabel.UITextStyle = { Color = if pulse then HORROR_RED_HI else Color.fromRGB(0xFF, 0xB8, 0xB8, 255) }
	elseif curStaminaExhausted then
		refreshStaminaBar()
	end
end

function TideHUD.GetStaminaBarState(): string
	return string.format("vis=%s infPill=%s val=%.1f/%d sprinting=%s exh=%s inf=%s",
		tostring(staminaFrame.root.Visible), tostring(adrenalinePill.root.Visible),
		curStamina, curMaxStamina, tostring(curStaminaSprinting), tostring(curStaminaExhausted), tostring(curStaminaInfinite))
end

local function setBenchOpen(open: boolean)
	benchOpen = open
	benchBackdrop.Visible = open
	benchModal.setVisible(open)
	LobbyHUD.SetShopOpen(open)
	syncHudVisibility()
	Net.Send(TideConfig.Net.ShopModalState, { open = open })
	if open then
		benchFeedbackLabel.UITextSource = { Text = "PRESS [E] OR [ESC] TO CLOSE" }
		benchFeedbackLabel.UITextStyle = { Color = P.TEXT_MUTED }
		refreshBenchUI()
	end
end

benchCloseBtn.onClick(function()
	setBenchOpen(false)
end)

Stage2HUD.OnStageChanged(function(_inStage2: boolean)
	if Stage2HUD.IsStage2() and benchOpen then
		setBenchOpen(false)
	end
	syncHudVisibility()
end)

local function showToast(text: string, kind: string)
	activeToastId += 1
	local myId = activeToastId
	local hi, lo = alertAccent(kind)

	toastLabel.UITextSource = { Text = text }
	toastLabel.UITextStyle = { Color = hi }
	toastBellIcon.Visible = (kind == "bell1" or kind == "bell3")
	toastStripe.UIPanel = { Color = hi, Opacity = 1 }
	toastPanel.setAccent(hi, lo)
	toastPanel.root.UIGroupOpacity = 0
	toastPanel.setVisible(true)

	task.spawn(function()
		local fadeIn = 0
		while fadeIn < 0.2 do
			if activeToastId ~= myId or not toastPanel.root:IsAlive() then return end
			fadeIn += task.wait(0.03)
			toastPanel.root.UIGroupOpacity = math.clamp(fadeIn / 0.2, 0, 1)
		end
		toastPanel.root.UIGroupOpacity = 1

		local held = 0
		while held < 3.4 do
			if activeToastId ~= myId or not toastPanel.root:IsAlive() then return end
			held += task.wait(0.05)
		end

		local fadeOut = 0
		while fadeOut < 0.45 do
			if activeToastId ~= myId or not toastPanel.root:IsAlive() then return end
			fadeOut += task.wait(0.03)
			toastPanel.root.UIGroupOpacity = math.clamp(1 - (fadeOut / 0.45), 0, 1)
		end
		if activeToastId == myId and toastPanel.root:IsAlive() then
			toastPanel.root.UIGroupOpacity = 0
			toastPanel.setVisible(false)
		end
	end)
end

local function updatePromptDisplay()
	if Stage2HUD.IsStage2() or benchOpen or LobbyHUD.IsTitleOpen() then
		promptContainer.Visible = false
		return
	end
	if serverCarrying then
		local display = if serverCarryingName ~= "" then serverCarryingName else "RELIC"
		rebuildPromptWidth(354)
		promptFrame.setAccent(P.AMBER_HI, P.AMBER_LO)
		promptKeycap.setAccent(P.AMBER_HI, P.AMBER_LO)
		promptTextLabel.UITextSource = { Text = string.format("%s (HEAVY) · [E] DROP", display) }
		promptTextLabel.UITextStyle = { Color = P.AMBER_HI }
		promptContainer.Visible = true
	elseif serverNearRelic or localNearRelic then
		local display = if serverNearRelicName ~= "" then serverNearRelicName else "RELIC"
		local valText = if serverNearRelicValue > 0 then string.format(" (+%d)", serverNearRelicValue) else ""
		rebuildPromptWidth(296)
		promptFrame.setAccent(P.CYAN_HI, P.CYAN_LO)
		promptKeycap.setAccent(P.CYAN_HI, P.CYAN_LO)
		promptTextLabel.UITextSource = { Text = string.format("PICK UP %s%s", display, valText) }
		promptTextLabel.UITextStyle = { Color = P.TEXT_PRIMARY }
		promptContainer.Visible = true
	elseif localNearBeacon then
		rebuildPromptWidth(298)
		promptFrame.setAccent(P.CYAN_HI, P.CYAN_LO)
		promptKeycap.setAccent(P.CYAN_HI, P.CYAN_LO)
		promptTextLabel.UITextSource = { Text = string.format("IGNITE BEACON (+%d)", TideConfig.BEACON_REWARD_SHARDS) }
		promptTextLabel.UITextStyle = { Color = P.CYAN_HI }
		promptContainer.Visible = true
	elseif localNearBench then
		rebuildPromptWidth(248)
		promptFrame.setAccent(P.AMBER_HI, P.AMBER_LO)
		promptKeycap.setAccent(P.AMBER_HI, P.AMBER_LO)
		promptTextLabel.UITextSource = { Text = "UPGRADE BENCH" }
		promptTextLabel.UITextStyle = { Color = P.AMBER_HI }
		promptContainer.Visible = true
	else
		promptContainer.Visible = false
	end
end

local cachedRelics: { Entity } = {}
local cachedBeacons: { { name: string, entity: Entity } } = {}
local cachedBench: Entity? = nil

local function refreshWorldCaches()
	if #cachedRelics ~= #TideConfig.RELIC_NAMES then
		table.clear(cachedRelics)
		for _, name in TideConfig.RELIC_NAMES do
			local ent = World.FindDescendant(name)
			if ent then table.insert(cachedRelics, ent) end
		end
	end
	if #cachedBeacons ~= #TideConfig.BEACON_NAMES then
		table.clear(cachedBeacons)
		for _, name in TideConfig.BEACON_NAMES do
			local ent = World.FindDescendant(name)
			if ent then table.insert(cachedBeacons, { name = name, entity = ent }) end
		end
	end
	if not cachedBench or not cachedBench:IsAlive() then
		cachedBench = World.FindDescendant(TideConfig.UPGRADE_BENCH_NAME)
	end
end

task.spawn(function()
	while true do
		task.wait(0.08)
		local lp = Players.Local
		local avatar = lp and lp.Avatar
		local nearRelic = false
		local nearBeacon = false
		local nearBench = false

		if avatar and avatar:IsAlive() and avatar.Position then
			local p = avatar.Position
			refreshWorldCaches()
			if not serverCarrying then
				for _, relic in cachedRelics do
					if relic:IsAlive() and relic.Visible and relic.Position then
						if distance3(p, relic.Position) <= TideConfig.QUARTZ_CORE.PromptRange then
							nearRelic = true
							break
						end
					end
				end
				if not nearRelic then
					for _, b in cachedBeacons do
						if not beaconLitState[b.name] and b.entity:IsAlive() and b.entity.Position then
							if distance3(p, b.entity.Position) <= TideConfig.BEACON_INTERACT_RANGE then
								nearBeacon = true
								break
							end
						end
					end
				end
				local bench = cachedBench
				if not nearRelic and not nearBeacon and bench and bench:IsAlive() and bench.Position then
					if distance3(p, bench.Position) <= TideConfig.BENCH_INTERACT_RANGE then
						nearBench = true
					end
				end
			end
		end

		localNearRelic = nearRelic
		localNearBeacon = nearBeacon
		localNearBench = nearBench

		if benchOpen and not nearBench then
			setBenchOpen(false)
		end
		updatePromptDisplay()
	end
end)

--------------------------------------------------------------------------------
-- Network Listeners
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.TideState, function(data)
	currentWaterY = data.waterY
	currentPhase = data.phase
	local hi, lo = phaseAccent(data.phase)
	phaseLabel.UITextSource = { Text = data.label }
	phaseLabel.UITextStyle = { Color = hi }
	topPanel.setAccent(hi, lo, P.BRASS_MID)
	timerLabel.UITextSource = { Text = formatTime(data.timeRemaining) }
	waterLabel.UITextSource = { Text = string.format("%.1fm", data.waterY) }
end)

Net.On(TideConfig.Net.PlayerDeath, function(data)
	deathFlashTimer = 0.0
	sentinelChased = false
	print(string.format("[GlassTide] Client PlayerDeath received -> handing off to GAME OVER screen (reason=%s)", tostring(data.reason)))
end)

-- v1.3.9 Non-lethal Electric Shock & Slow Debuff badge + cyan border flash
local shockBadge = PixelUI.CreateFrame({
	Name = "ShockedSlowBadge",
	Parent = hudRoot,
	Visible = false,
	Position = UIVector.new(0.5, 0, 0, 88),
	Size = Vector2.new(258, 30),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 36,
	FillColor = Color.fromRGB(0x0B, 0x22, 0x2C, 255),
	FillOpacity = 0.94,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = Color.fromRGB(0x4C, 0xF2, 0xFF, 255),
	BevelLo = P.CYAN_LO,
})
local shockLabel = World.Spawn({
	Name = "ShockedSlowLabel",
	Parent = shockBadge.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(242, 22),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "SHOCKED — SLOWED (3.0s)" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 11,
		Color = Color.fromRGB(0x8E, 0xFA, 0xFF, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 39 },
})
local shockFlash = World.Spawn({
	Name = "ShockedEdgeFlash",
	Parent = dangerRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = Color.fromRGB(76, 242, 255, 255), Opacity = 0.0 },
	UIOrder = { ZIndex = 16 },
})
local shockRemaining = 0.0

Net.On(TideConfig.Net.PlayerShocked, function(data)
	shockRemaining = math.max(shockRemaining, data.duration or 3.0)
	shockBadge.setVisible(true)
	shockFlash.Visible = true
	print(string.format("[GlassTide] Client SHOCKED — SLOWED (%.1fs)", shockRemaining))
end)

task.spawn(function()
	while true do
		local dt = task.wait(0.05)
		if shockRemaining > 0 then
			shockRemaining = math.max(0, shockRemaining - dt)
			if LobbyHUD.IsGameOverOpen() or shockRemaining <= 0 then
				shockRemaining = 0
				shockBadge.setVisible(false)
				shockFlash.Visible = false
			else
				shockLabel.UITextSource = { Text = string.format("SHOCKED — SLOWED (%.1fs)", shockRemaining) }
				local pulse = 0.14 * (shockRemaining / 3.0) * (0.5 + 0.5 * math.sin(shockRemaining * 22.0))
				shockFlash.UIPanel = { Color = Color.fromRGB(76, 242, 255, 255), Opacity = pulse }
			end
		end
	end
end)

Net.On(TideConfig.Net.SentinelChase, function(data)
	sentinelChased = data.chased == true
end)

Net.On(TideConfig.Net.Alert, function(data)
	if data.text ~= "" then
		showToast(data.text, data.kind)
	end
end)

Net.On(TideConfig.Net.LootState, function(data)
	profileShards = data.shards
	shardsValueLabel.UITextSource = { Text = tostring(data.shards) }
	serverCarrying = data.carrying
	serverCarryingName = data.carryingName
	serverNearRelic = data.nearRelic
	serverNearRelicName = data.nearRelicName
	serverNearRelicValue = data.nearRelicValue
	if benchOpen then
		refreshBenchUI()
	end
	updatePromptDisplay()
end)

Net.On(TideConfig.Net.ProfileSync, function(data)
	profileShards = data.shards
	profileExtractions = data.totalExtractions
	profileLevels.Harness = data.harness
	profileLevels.Grapple = data.grapple
	profileLevels.Pulse = data.pulse
	profileLevels.Lantern = data.lantern

	shardsValueLabel.UITextSource = { Text = tostring(profileShards) }
	syncHudVisibility()
	if benchOpen then
		refreshBenchUI()
	end
end)

Net.On(TideConfig.Net.MatchState, function(data)
	currentMatchState = data.state
	if LobbyHUD.IsTitleOpen() and benchOpen then
		setBenchOpen(false)
	end
	syncHudVisibility()
end)

syncHudVisibility()

Net.On(TideConfig.Net.ShopResult, function(data)
	benchFeedbackLabel.UITextSource = { Text = data.message }
	benchFeedbackLabel.UITextStyle = { Color = if data.ok then P.EXTRACT_HI else P.DANGER_HI }
	if benchOpen then
		refreshBenchUI()
	end
end)

Net.On(TideConfig.Net.BeaconState, function(data)
	beaconLitState.Beacon_Mid = data.midLit
	beaconLitState.Beacon_Vault = data.vaultLit
end)

local lastToolLanternOn = false
local lastToolLanternOverheat = 0.0
local lastToolPulseCd = 0.0
local lastToolGrappleCd = 0.0

local function refreshToolSlots()
	local inS2 = Stage2HUD.IsStage2()
	local locked = Stage2HUD.IsToolsLocked()
	local readyHi = if inS2 then HORROR_RED_HI else P.CYAN_HI
	local readyLo = if inS2 then HORROR_RED_LO else P.CYAN_LO

	if lastToolLanternOverheat > 0.05 then
		lanternStatus.UITextSource = { Text = string.format("%ds", math.ceil(lastToolLanternOverheat)) }
		lanternStatus.UITextStyle = { Color = HORROR_RED_HI }
		lanternKeycap.setAccent(HORROR_RED_HI, HORROR_RED_LO)
		lanternIcon.UIImage = { Asset = PixelIcons.GetAsset("icon_helmet_off"), Color = WHITE, Opacity = 0.55 }
	elseif lastToolLanternOn then
		lanternStatus.UITextSource = { Text = "ON" }
		lanternStatus.UITextStyle = { Color = readyHi }
		lanternKeycap.setAccent(readyHi, readyLo)
		lanternIcon.UIImage = { Asset = PixelIcons.GetAsset("icon_helmet_on"), Color = WHITE, Opacity = 1 }
	else
		lanternStatus.UITextSource = { Text = "OFF" }
		lanternStatus.UITextStyle = { Color = P.TEXT_MUTED }
		lanternKeycap.setAccent(P.SLATE_HI, P.SLATE_LO)
		lanternIcon.UIImage = { Asset = PixelIcons.GetAsset("icon_helmet_off"), Color = WHITE, Opacity = 1 }
	end

	if locked then
		pulseStatus.UITextSource = { Text = "DEAD" }
		pulseStatus.UITextStyle = { Color = HORROR_RED_HI }
		pulseKeycap.setAccent(HORROR_RED_LO, HORROR_RED_LO)
	elseif lastToolPulseCd > 0.05 then
		pulseStatus.UITextSource = { Text = string.format("%.1fs", lastToolPulseCd) }
		pulseStatus.UITextStyle = { Color = P.AMBER_HI }
		pulseKeycap.setAccent(P.AMBER_HI, P.AMBER_LO)
	else
		pulseStatus.UITextSource = { Text = "RDY" }
		pulseStatus.UITextStyle = { Color = readyHi }
		pulseKeycap.setAccent(readyHi, readyLo)
	end

	if lastToolGrappleCd > 0.05 then
		grappleStatus.UITextSource = { Text = string.format("%.1fs", lastToolGrappleCd) }
		grappleStatus.UITextStyle = { Color = P.AMBER_HI }
		grappleKeycap.setAccent(P.AMBER_HI, P.AMBER_LO)
	else
		grappleStatus.UITextSource = { Text = "RDY" }
		grappleStatus.UITextStyle = { Color = readyHi }
		grappleKeycap.setAccent(readyHi, readyLo)
	end
end

Net.On(TideConfig.Net.ToolState, function(data)
	lastToolLanternOn = data.lanternOn == true
	lastToolLanternOverheat = data.lanternOverheat or 0.0
	lastToolPulseCd = data.pulseCooldown
	lastToolGrappleCd = data.grappleCooldown
	refreshToolSlots()
end)

Net.On(TideConfig.Net.Stage2State, function(_data)
	refreshToolSlots()
end)

--------------------------------------------------------------------------------
-- Input Bindings
--------------------------------------------------------------------------------
Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText or LobbyHUD.IsTitleOpen() or Stage2HUD.IsStage2() then
		return
	end
	if inputName == "Escape" then
		if benchOpen then
			setBenchOpen(false)
		end
	elseif inputName == "E" then
		if benchOpen then
			setBenchOpen(false)
		elseif serverCarrying then
			print("[GlassTide] Client key pressed: E -> sending Interact(toggle)")
			Net.Send(TideConfig.Net.Interact, { action = "toggle" })
		elseif localNearRelic or serverNearRelic then
			print("[GlassTide] Client key pressed: E -> sending Interact(toggle)")
			Net.Send(TideConfig.Net.Interact, { action = "toggle" })
		elseif localNearBeacon then
			print("[GlassTide] Client key pressed: E -> sending Interact(beacon)")
			Net.Send(TideConfig.Net.Interact, { action = "beacon" })
		elseif localNearBench then
			setBenchOpen(true)
			print("[GlassTide] Upgrade Bench opened")
		else
			print("[GlassTide] Client key pressed: E -> sending Interact(toggle)")
			Net.Send(TideConfig.Net.Interact, { action = "toggle" })
		end
	elseif inputName == "Q" then
		if benchOpen then
			return
		end
		print("[GlassTide] Client key pressed: Q -> sending Interact(drop)")
		Net.Send(TideConfig.Net.Interact, { action = "drop" })
	end
end)

return TideHUD
