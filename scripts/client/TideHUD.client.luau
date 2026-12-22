--!strict
-- Glass Tide (v0.7) — Polished Client HUD (English only).
-- Deep obsidian panels (#0D1014), cyan/amber accents (#38D9C8 / #F5B041),
-- Top-Center Tide Bar, Top-Left First-Run Onboarding (auto-hides after 1st extraction),
-- Alert Toast, Bottom-Left Glass Shards, Bottom-Center smart [E] Prompt,
-- Bottom-Right Tool Bar, Upgrade Bench Modal UI, and Underwater Screen Tint.
-- Note: UIVector.new uses (scaleX, scaleY, pointsX, pointsY).

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")

-- Palette
local OBSIDIAN_BG = Color.fromRGB(13, 16, 20, 1)         -- #0D1014
local ROW_BG = Color.fromRGB(19, 25, 33, 1)              -- subtle row card
local KEYCAP_BG = Color.fromRGB(24, 32, 41, 1)           -- #182029
local DIVIDER_COL = Color.fromRGB(48, 59, 74, 1)         -- subtle hairline
local CYAN_ACCENT = Color.fromRGB(56, 217, 200, 1)       -- #38D9C8
local AMBER_ACCENT = Color.fromRGB(245, 176, 65, 1)      -- #F5B041
local DANGER_ACCENT = Color.fromRGB(240, 98, 93, 1)      -- #F0625D
local EXTRACT_ACCENT = Color.fromRGB(72, 229, 181, 1)    -- #48E5B5
local TEXT_PRIMARY = Color.fromRGB(242, 245, 249, 1)     -- #F2F5F9
local TEXT_SECONDARY = Color.fromRGB(200, 210, 223, 1)   -- #C8D2DF
local TEXT_MUTED = Color.fromRGB(143, 160, 181, 1)       -- #8FA0B5
local UNDERWATER_TINT = Color.fromRGB(16, 114, 128, 1)   -- coastal glass-water tint

local function formatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds + 0.5))
	local m = math.floor(s / 60)
	local rem = s % 60
	return string.format("%02d:%02d", m, rem)
end

local function phaseColor(phase: string): Color
	if phase == "RISING_TIDE" or phase == "GLASS_SURGE" then
		return AMBER_ACCENT
	end
	return CYAN_ACCENT
end

local function alertColor(kind: string): Color
	if kind == "bell1" then
		return AMBER_ACCENT
	elseif kind == "bell3" or kind == "danger" then
		return DANGER_ACCENT
	elseif kind == "extract" then
		return EXTRACT_ACCENT
	end
	return CYAN_ACCENT
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Remove previous HUD if hot-reloading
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
-- 0. Underwater Immersion Tint Overlay
--------------------------------------------------------------------------------
local underwaterOverlay = World.Spawn({
	Name = "UnderwaterTintOverlay",
	Parent = hudRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = UNDERWATER_TINT, Opacity = 0.0 },
	UIOrder = { ZIndex = 5 },
})

--------------------------------------------------------------------------------
-- 1. Top-Center Tide Bar (Phase | Countdown | Water Level)
--------------------------------------------------------------------------------
local topPanel = World.Spawn({
	Name = "TideTopBar",
	Parent = hudRoot,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 14),
		Size = UIVector.fromPoints(396, 58),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.84 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.78 },
	UICornerRadii = { Radii = Insets.all(8) },
	UIOrder = { ZIndex = 21 },
})

local topAccentBar = World.Spawn({
	Name = "TopAccentStrip",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 0),
		Size = UIVector.fromPoints(364, 2),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = CYAN_ACCENT, Opacity = 0.9 },
	UICornerRadii = { Radii = Insets.all(1) },
	UIOrder = { ZIndex = 22 },
})

local phaseLabel = World.Spawn({
	Name = "PhaseLabel",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 16, 0),
		Size = UIVector.fromPoints(122, 34),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "EBB" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 14,
		Color = CYAN_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

World.Spawn({
	Name = "DividerLeft",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 144, 0),
		Size = UIVector.fromPoints(1, 30),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.9 },
})

local timerLabel = World.Spawn({
	Name = "TimerLabel",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 152, 0),
		Size = UIVector.fromPoints(98, 40),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "00:00" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 24,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

World.Spawn({
	Name = "DividerRight",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 258, 0),
		Size = UIVector.fromPoints(1, 30),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.9 },
})

local waterLabel = World.Spawn({
	Name = "WaterLabel",
	Parent = topPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 266, 0),
		Size = UIVector.fromPoints(114, 34),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "WATER 20.0m" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 600,
		Size = 14,
		Color = TEXT_SECONDARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

--------------------------------------------------------------------------------
-- 2. Top-Left Minimalist Onboarding Strip (auto-hides once TotalExtractions >= 1)
--------------------------------------------------------------------------------
local onboardingPanel = World.Spawn({
	Name = "OnboardingStrip",
	Parent = hudRoot,
	Visible = true,
	UIRect = {
		Position = UIVector.new(0, 1, 20, -112),
		Size = UIVector.fromPoints(346, 86),
		AnchorPoint = Vector2.new(0, 1),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.78 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.2, Opacity = 0.55 },
	UICornerRadii = { Radii = Insets.all(7) },
	UIOrder = { ZIndex = 19 },
})

World.Spawn({
	Name = "OnboardingAccent",
	Parent = onboardingPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 0, 0),
		Size = UIVector.fromPoints(3, 66),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIPanel = { Color = CYAN_ACCENT, Opacity = 0.9 },
	UICornerRadii = { Radii = Insets.all(2) },
})

local onboardLines = {
	"1. Descend during EBB",
	"2. Collect Relics [E] · Stun [R] · Grapple [G]",
	"3. Deliver to Cyan Pad before 3rd Bell",
}
for i, line in onboardLines do
	World.Spawn({
		Name = "OnboardLine_" .. tostring(i),
		Parent = onboardingPanel,
		UIRect = {
			Position = UIVector.new(0, 0, 14, 10 + (i - 1) * 23),
			Size = UIVector.fromPoints(320, 20),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = line },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 600,
			Size = 13,
			Color = if i == 1 then TEXT_PRIMARY else TEXT_SECONDARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})
end

--------------------------------------------------------------------------------
-- 3. Center-Top Bell / Action Toast (Smooth fade in/out banner)
--------------------------------------------------------------------------------
local toastPanel = World.Spawn({
	Name = "AlertToast",
	Parent = hudRoot,
	Visible = false,
	UIGroupOpacity = 0,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 110),
		Size = UIVector.fromPoints(468, 44),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.9 },
	UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.85 },
	UICornerRadii = { Radii = Insets.all(7) },
	UIOrder = { ZIndex = 26 },
})

local toastStripe = World.Spawn({
	Name = "AlertToastStripe",
	Parent = toastPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 0, 0),
		Size = UIVector.fromPoints(4, 32),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIPanel = { Color = AMBER_ACCENT, Opacity = 1 },
	UICornerRadii = { Radii = Insets.all(2) },
	UIOrder = { ZIndex = 27 },
})

local toastLabel = World.Spawn({
	Name = "AlertToastText",
	Parent = toastPanel,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(432, 32),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 14,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

--------------------------------------------------------------------------------
-- 4. Bottom-Left Status Block (GLASS SHARDS)
--------------------------------------------------------------------------------
local bottomPanel = World.Spawn({
	Name = "LootStatusPanel",
	Parent = hudRoot,
	UIRect = {
		Position = UIVector.new(0, 1, 20, -20),
		Size = UIVector.fromPoints(196, 74),
		AnchorPoint = Vector2.new(0, 1),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.84 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.65 },
	UICornerRadii = { Radii = Insets.all(8) },
	UIOrder = { ZIndex = 21 },
})

World.Spawn({
	Name = "StatusAccentBar",
	Parent = bottomPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 0, 0),
		Size = UIVector.fromPoints(3, 50),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIPanel = { Color = CYAN_ACCENT, Opacity = 0.95 },
	UICornerRadii = { Radii = Insets.all(2) },
	UIOrder = { ZIndex = 22 },
})

World.Spawn({
	Name = "ShardsTitle",
	Parent = bottomPanel,
	UIRect = {
		Position = UIVector.new(0, 0, 16, 12),
		Size = UIVector.fromPoints(164, 18),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "GLASS SHARDS" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 13,
		Color = TEXT_MUTED,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local shardsValueLabel = World.Spawn({
	Name = "ShardsValue",
	Parent = bottomPanel,
	UIRect = {
		Position = UIVector.new(0, 0, 16, 32),
		Size = UIVector.fromPoints(164, 32),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "0" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 26,
		Color = TEXT_PRIMARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
})

--------------------------------------------------------------------------------
-- 5. Bottom-Center Smart Contextual Prompt ([E] keycap badge + action text)
--------------------------------------------------------------------------------
local promptPanel = World.Spawn({
	Name = "ActionPrompt",
	Parent = hudRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -24),
		Size = UIVector.fromPoints(300, 48),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.88 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.85 },
	UICornerRadii = { Radii = Insets.all(8) },
	UIOrder = { ZIndex = 22 },
})

local promptKeycap = World.Spawn({
	Name = "PromptKeycap",
	Parent = promptPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 12, 0),
		Size = UIVector.fromPoints(30, 28),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIPanel = { Color = KEYCAP_BG, Opacity = 0.98 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.95 },
	UICornerRadii = { Radii = Insets.all(5) },
	UIOrder = { ZIndex = 23 },
})

World.Spawn({
	Name = "PromptKeyText",
	Parent = promptKeycap,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(26, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "E" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 14,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local promptTextLabel = World.Spawn({
	Name = "PromptText",
	Parent = promptPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 52, 0),
		Size = UIVector.fromPoints(236, 30),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "PICK UP QUARTZ CORE" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 14,
		Color = TEXT_PRIMARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
})

--------------------------------------------------------------------------------
-- 6. Bottom-Right Tool Bar (shifted up above Studio FPS overlay)
--------------------------------------------------------------------------------
local toolBarPanel = World.Spawn({
	Name = "ToolBarPanel",
	Parent = hudRoot,
	UIRect = {
		Position = UIVector.new(1, 1, -20, -96),
		Size = UIVector.fromPoints(356, 74),
		AnchorPoint = Vector2.new(1, 1),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.84 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.65 },
	UICornerRadii = { Radii = Insets.all(8) },
	UIOrder = { ZIndex = 21 },
})

local function createToolSlot(name: string, keyChar: string, title: string, initialStatus: string, offsetX: number)
	local slot = World.Spawn({
		Name = name,
		Parent = toolBarPanel,
		UIRect = {
			Position = UIVector.new(0, 0, offsetX, 0),
			Size = UIVector.fromPoints(112, 74),
			AnchorPoint = Vector2.new(0, 0),
		},
		UIOrder = { ZIndex = 22 },
	})

	local keycap = World.Spawn({
		Name = name .. "_Keycap",
		Parent = slot,
		UIRect = {
			Position = UIVector.new(0, 0, 12, 12),
			Size = UIVector.fromPoints(24, 22),
			AnchorPoint = Vector2.new(0, 0),
		},
		UIPanel = { Color = KEYCAP_BG, Opacity = 0.96 },
		UIBorder = { Color = CYAN_ACCENT, Width = 1.2, Opacity = 0.85 },
		UICornerRadii = { Radii = Insets.all(4) },
		UIOrder = { ZIndex = 23 },
	})

	World.Spawn({
		Name = name .. "_KeyText",
		Parent = keycap,
		UIRect = {
			Position = UIVector.fromScale(0.5, 0.5),
			Size = UIVector.fromPoints(20, 20),
			AnchorPoint = Vector2.new(0.5, 0.5),
		},
		UITextSource = { Text = keyChar },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 800,
			Size = 13,
			Color = TEXT_PRIMARY,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	World.Spawn({
		Name = name .. "_Title",
		Parent = slot,
		UIRect = {
			Position = UIVector.new(0, 0, 42, 13),
			Size = UIVector.fromPoints(66, 20),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = title },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 700,
			Size = 13,
			Color = TEXT_SECONDARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	local statusLbl = World.Spawn({
		Name = name .. "_Status",
		Parent = slot,
		UIRect = {
			Position = UIVector.new(0, 0, 12, 42),
			Size = UIVector.fromPoints(92, 22),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = initialStatus },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 14,
			Color = if initialStatus == "OFF" then TEXT_MUTED else CYAN_ACCENT,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	return keycap, statusLbl
end

local lanternKeycap, lanternStatus = createToolSlot("LanternSlot", "F", "LANTERN", "OFF", 4)
World.Spawn({
	Name = "ToolDivider1",
	Parent = toolBarPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 118, 0),
		Size = UIVector.fromPoints(1, 44),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.9 },
})
local pulseKeycap, pulseStatus = createToolSlot("PulseSlot", "R", "PULSE", "READY", 122)
World.Spawn({
	Name = "ToolDivider2",
	Parent = toolBarPanel,
	UIRect = {
		Position = UIVector.new(0, 0.5, 236, 0),
		Size = UIVector.fromPoints(1, 44),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.9 },
})
local grappleKeycap, grappleStatus = createToolSlot("GrappleSlot", "G", "GRAPPLE", "READY", 240)

--------------------------------------------------------------------------------
-- 7. Upgrade Bench Modal UI (centered, zero overlap with bars)
--------------------------------------------------------------------------------
local benchModal = World.Spawn({
	Name = "UpgradeBenchModal",
	Parent = hudRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 0.5, 0, -32),
		Size = UIVector.fromPoints(612, 372),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.92 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.6, Opacity = 0.88 },
	UICornerRadii = { Radii = Insets.all(10) },
	UIOrder = { ZIndex = 30 },
})

World.Spawn({
	Name = "BenchTitle",
	Parent = benchModal,
	UIRect = {
		Position = UIVector.new(0, 0, 22, 16),
		Size = UIVector.fromPoints(240, 28),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "UPGRADE BENCH" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 18,
		Color = CYAN_ACCENT,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local benchShardsLabel = World.Spawn({
	Name = "BenchShardsLabel",
	Parent = benchModal,
	UIRect = {
		Position = UIVector.new(0, 0, 260, 16),
		Size = UIVector.fromPoints(220, 28),
		AnchorPoint = Vector2.new(0, 0),
	},
	UITextSource = { Text = "SHARDS: 0" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 15,
		Color = AMBER_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local benchCloseBtn = World.Spawn({
	Name = "BenchCloseBtn",
	Parent = benchModal,
	UIButton = true,
	UIRect = {
		Position = UIVector.new(1, 0, -20, 15),
		Size = UIVector.fromPoints(102, 30),
		AnchorPoint = Vector2.new(1, 0),
	},
	UIPanel = { Color = KEYCAP_BG, Opacity = 0.96 },
	UIBorder = { Color = DIVIDER_COL, Width = 1.2, Opacity = 0.95 },
	UICornerRadii = { Radii = Insets.all(6) },
	UIOrder = { ZIndex = 32 },
})

World.Spawn({
	Name = "BenchCloseText",
	Parent = benchCloseBtn,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(92, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "CLOSE [E]" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 13,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

World.Spawn({
	Name = "BenchHeaderLine",
	Parent = benchModal,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 56),
		Size = UIVector.fromPoints(572, 1),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = DIVIDER_COL, Opacity = 0.9 },
})

type UpgradeRowUI = {
	id: TideConfig.UpgradeId,
	pipsLabel: Entity,
	statLabel: Entity,
	buyBtn: Entity,
	buyText: Entity,
}

local upgradeRows: { [string]: UpgradeRowUI } = {}
local benchFeedbackLabel = World.Spawn({
	Name = "BenchFeedback",
	Parent = benchModal,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -14),
		Size = UIVector.fromPoints(560, 22),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UITextSource = { Text = "PRESS [E] OR [ESC] TO CLOSE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 600,
		Size = 13,
		Color = TEXT_MUTED,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local upgradeDefs: { TideConfig.UpgradeDef } = {
	TideConfig.UPGRADES.Harness,
	TideConfig.UPGRADES.Grapple,
	TideConfig.UPGRADES.Pulse,
	TideConfig.UPGRADES.Lantern,
}

for idx, def in upgradeDefs do
	local rowY = 68 + (idx - 1) * 66
	local row = World.Spawn({
		Name = "UpgradeRow_" .. def.id,
		Parent = benchModal,
		UIRect = {
			Position = UIVector.new(0.5, 0, 0, rowY),
			Size = UIVector.fromPoints(572, 56),
			AnchorPoint = Vector2.new(0.5, 0),
		},
		UIPanel = { Color = ROW_BG, Opacity = 0.92 },
		UIBorder = { Color = DIVIDER_COL, Width = 1.0, Opacity = 0.85 },
		UICornerRadii = { Radii = Insets.all(7) },
		UIOrder = { ZIndex = 31 },
	})

	World.Spawn({
		Name = "RowName_" .. def.id,
		Parent = row,
		UIRect = {
			Position = UIVector.new(0, 0, 14, 8),
			Size = UIVector.fromPoints(260, 20),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = def.name },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 700,
			Size = 14,
			Color = TEXT_PRIMARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	local pipsLbl = World.Spawn({
		Name = "RowPips_" .. def.id,
		Parent = row,
		UIRect = {
			Position = UIVector.new(0, 0, 290, 8),
			Size = UIVector.fromPoints(90, 20),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = "○ ○ ○" },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 700,
			Size = 14,
			Color = CYAN_ACCENT,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	local statLbl = World.Spawn({
		Name = "RowStat_" .. def.id,
		Parent = row,
		UIRect = {
			Position = UIVector.new(0, 0, 14, 30),
			Size = UIVector.fromPoints(390, 18),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = def.statLabels[1] .. "  ->  " .. def.statLabels[2] },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 500,
			Size = 13,
			Color = TEXT_SECONDARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	local buyBtn = World.Spawn({
		Name = "RowBuyBtn_" .. def.id,
		Parent = row,
		UIButton = true,
		UICursor = { Shape = "Pointer" },
		UIRect = {
			Position = UIVector.new(1, 0.5, -12, 0),
			Size = UIVector.fromPoints(128, 36),
			AnchorPoint = Vector2.new(1, 0.5),
		},
		UIPanel = { Color = KEYCAP_BG, Opacity = 0.98 },
		UIBorder = { Color = CYAN_ACCENT, Width = 1.4, Opacity = 0.9 },
		UICornerRadii = { Radii = Insets.all(6) },
		UIOrder = { ZIndex = 32 },
	})

	local buyText = World.Spawn({
		Name = "RowBuyText_" .. def.id,
		Parent = buyBtn,
		UIRect = {
			Position = UIVector.fromScale(0.5, 0.5),
			Size = UIVector.fromPoints(118, 28),
			AnchorPoint = Vector2.new(0.5, 0.5),
		},
		UITextSource = { Text = string.format("BUY  %d", def.costs[1]) },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 13,
			Color = CYAN_ACCENT,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
	})

	buyBtn:On(Component.UIButton.Clicked, function()
		Net.Send(TideConfig.Net.ShopRequest, { upgradeId = def.id })
	end)

	upgradeRows[def.id] = {
		id = def.id,
		pipsLabel = pipsLbl,
		statLabel = statLbl,
		buyBtn = buyBtn,
		buyText = buyText,
	}
end

--------------------------------------------------------------------------------
-- State Management
--------------------------------------------------------------------------------
local activeToastId = 0
local serverCarrying = false
local serverCarryingName = ""
local serverNearRelic = false
local serverNearRelicName = ""
local serverNearRelicValue = 0
local currentWaterY = 20.0
local currentUnderwaterOpacity = 0.0

local profileShards = 0
local profileExtractions = 0
local profileLevels: { [string]: number } = { Harness = 0, Grapple = 0, Pulse = 0, Lantern = 0 }
local beaconLitState: { [string]: boolean } = { Beacon_Mid = false, Beacon_Vault = false }
local benchOpen = false
local localNearRelic = false
local localNearBeacon = false
local localNearBench = false

local function formatPips(lv: number): string
	local filled = math.clamp(lv, 0, TideConfig.MAX_UPGRADE_LEVEL)
	local parts: { string } = {}
	for i = 1, TideConfig.MAX_UPGRADE_LEVEL do
		table.insert(parts, if i <= filled then "●" else "○")
	end
	return table.concat(parts, " ")
end

local function refreshBenchUI()
	benchShardsLabel.UITextSource = { Text = string.format("SHARDS: %d", profileShards) }
	for _, def in upgradeDefs do
		local ui = upgradeRows[def.id]
		if not ui then
			continue
		end
		local lv = profileLevels[def.id] or 0
		ui.pipsLabel.UITextSource = { Text = formatPips(lv) }
		if lv >= TideConfig.MAX_UPGRADE_LEVEL then
			ui.statLabel.UITextSource = { Text = def.statLabels[4] .. "  (MAX)" }
			ui.buyText.UITextSource = { Text = "MAX LEVEL" }
			ui.buyText.UITextStyle = { Color = TEXT_MUTED }
			ui.buyBtn.UIBorder = { Color = DIVIDER_COL, Width = 1.2, Opacity = 0.8 }
		else
			local cost = def.costs[lv + 1]
			local canAfford = profileShards >= cost
			ui.statLabel.UITextSource = { Text = def.statLabels[lv + 1] .. "  ->  " .. def.statLabels[lv + 2] }
			ui.buyText.UITextSource = { Text = string.format("BUY  %d", cost) }
			ui.buyText.UITextStyle = { Color = if canAfford then CYAN_ACCENT else AMBER_ACCENT }
			ui.buyBtn.UIBorder = { Color = if canAfford then CYAN_ACCENT else AMBER_ACCENT, Width = 1.4, Opacity = if canAfford then 0.95 else 0.55 }
		end
	end
end

local function setBenchOpen(open: boolean)
	benchOpen = open
	benchModal.Visible = open
	LobbyHUD.SetShopOpen(open)
	Net.Send(TideConfig.Net.ShopModalState, { open = open })
	if open then
		benchFeedbackLabel.UITextSource = { Text = "PRESS [E] OR [ESC] TO CLOSE" }
		benchFeedbackLabel.UITextStyle = { Color = TEXT_MUTED }
		refreshBenchUI()
	end
end

benchCloseBtn:On(Component.UIButton.Clicked, function()
	setBenchOpen(false)
end)

local function showToast(text: string, kind: string)
	activeToastId += 1
	local myId = activeToastId
	local col = alertColor(kind)

	toastLabel.UITextSource = { Text = text }
	toastLabel.UITextStyle = { Color = col }
	toastStripe.UIPanel = { Color = col, Opacity = 1 }
	toastPanel.UIBorder = { Color = col, Width = 1.5, Opacity = 0.88 }
	toastPanel.UIGroupOpacity = 0
	toastPanel.Visible = true

	task.spawn(function()
		local fadeIn = 0
		while fadeIn < 0.2 do
			if activeToastId ~= myId or not toastPanel:IsAlive() then
				return
			end
			fadeIn += task.wait(0.03)
			toastPanel.UIGroupOpacity = math.clamp(fadeIn / 0.2, 0, 1)
		end
		toastPanel.UIGroupOpacity = 1

		local held = 0
		while held < 3.6 do
			if activeToastId ~= myId or not toastPanel:IsAlive() then
				return
			end
			held += task.wait(0.05)
		end

		local fadeOut = 0
		while fadeOut < 0.45 do
			if activeToastId ~= myId or not toastPanel:IsAlive() then
				return
			end
			fadeOut += task.wait(0.03)
			toastPanel.UIGroupOpacity = math.clamp(1 - (fadeOut / 0.45), 0, 1)
		end
		if activeToastId == myId and toastPanel:IsAlive() then
			toastPanel.UIGroupOpacity = 0
			toastPanel.Visible = false
		end
	end)
end

local function updatePromptDisplay()
	if benchOpen or LobbyHUD.IsTitleOpen() then
		promptPanel.Visible = false
		return
	end
	if serverCarrying then
		local display = if serverCarryingName ~= "" then serverCarryingName else "RELIC"
		promptPanel.UIRect = { Size = UIVector.fromPoints(446, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(382, 30) }
		promptPanel.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.9 }
		promptKeycap.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = {
			Text = string.format("CARRYING %s (HEAVY)  •  [E] DROP", display),
		}
		promptTextLabel.UITextStyle = { Color = AMBER_ACCENT }
		promptPanel.Visible = true
	elseif serverNearRelic or localNearRelic then
		local display = if serverNearRelicName ~= "" then serverNearRelicName else "RELIC"
		local valText = if serverNearRelicValue > 0 then string.format(" (+%d)", serverNearRelicValue) else ""
		promptPanel.UIRect = { Size = UIVector.fromPoints(336, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(272, 30) }
		promptPanel.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.85 }
		promptKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = {
			Text = string.format("PICK UP %s%s", display, valText),
		}
		promptTextLabel.UITextStyle = { Color = TEXT_PRIMARY }
		promptPanel.Visible = true
	elseif localNearBeacon then
		promptPanel.UIRect = { Size = UIVector.fromPoints(366, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(302, 30) }
		promptPanel.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.85 }
		promptKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = {
			Text = string.format("IGNITE RESONANCE BEACON (+%d)", TideConfig.BEACON_REWARD_SHARDS),
		}
		promptTextLabel.UITextStyle = { Color = CYAN_ACCENT }
		promptPanel.Visible = true
	elseif localNearBench then
		promptPanel.UIRect = { Size = UIVector.fromPoints(294, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(230, 30) }
		promptPanel.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.88 }
		promptKeycap.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = { Text = "OPEN UPGRADE BENCH" }
		promptTextLabel.UITextStyle = { Color = AMBER_ACCENT }
		promptPanel.Visible = true
	else
		promptPanel.Visible = false
	end
end

-- Local proximity watcher for relics, beacons, upgrade bench, and underwater tint
local cachedRelics: { Entity } = {}
local cachedBeacons: { { name: string, entity: Entity } } = {}
local cachedBench: Entity? = nil

local function refreshWorldCaches()
	if #cachedRelics ~= #TideConfig.RELIC_NAMES then
		table.clear(cachedRelics)
		for _, name in TideConfig.RELIC_NAMES do
			local ent = World.FindDescendant(name)
			if ent then
				table.insert(cachedRelics, ent)
			end
		end
	end
	if #cachedBeacons ~= #TideConfig.BEACON_NAMES then
		table.clear(cachedBeacons)
		for _, name in TideConfig.BEACON_NAMES do
			local ent = World.FindDescendant(name)
			if ent then
				table.insert(cachedBeacons, { name = name, entity = ent })
			end
		end
	end
	if not cachedBench or not cachedBench:IsAlive() then
		cachedBench = World.FindDescendant(TideConfig.UPGRADE_BENCH_NAME)
	end
end

task.spawn(function()
	while true do
		local dt = task.wait(0.08)
		local lp = Players.Local
		local avatar = lp and lp.Avatar
		local nearRelic = false
		local nearBeacon = false
		local nearBench = false
		local underwater = false

		if avatar and avatar:IsAlive() and avatar.Position then
			local p = avatar.Position
			if (p.Y + 1.4) < currentWaterY then
				underwater = true
			end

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

		-- Auto-close bench if player walks away
		if benchOpen and not nearBench then
			setBenchOpen(false)
		end

		updatePromptDisplay()

		-- Native volumetric Pipeline="Water" handles real underwater depth fade & caustics;
		-- keep the flat 2D cyan overlay disabled so it doesn't muddy volumetric optics.
		underwaterOverlay.Visible = false
		currentUnderwaterOpacity = 0.0
		local _ = underwater
		local _dt = dt
	end
end)

--------------------------------------------------------------------------------
-- Network Listeners
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.TideState, function(data)
	currentWaterY = data.waterY
	local col = phaseColor(data.phase)
	phaseLabel.UITextSource = { Text = data.label }
	phaseLabel.UITextStyle = { Color = col }
	topPanel.UIBorder = { Color = col, Width = 1.5, Opacity = 0.78 }
	topAccentBar.UIPanel = { Color = col, Opacity = 0.9 }
	timerLabel.UITextSource = { Text = formatTime(data.timeRemaining) }
	waterLabel.UITextSource = { Text = string.format("WATER %.1fm", data.waterY) }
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
	-- Zero-wall onboarding auto-hides after the player's first extraction or while Title Overlay is open
	onboardingPanel.Visible = (profileExtractions < 1) and not LobbyHUD.IsTitleOpen()

	if benchOpen then
		refreshBenchUI()
	end
end)

Net.On(TideConfig.Net.MatchState, function(_data)
	local titleOpen = LobbyHUD.IsTitleOpen()
	topPanel.Visible = not titleOpen
	bottomPanel.Visible = not titleOpen
	toolBarPanel.Visible = not titleOpen
	onboardingPanel.Visible = (profileExtractions < 1) and not titleOpen
	if titleOpen then
		promptPanel.Visible = false
		if benchOpen then
			setBenchOpen(false)
		end
	end
end)

-- Hide gameplay HUD bars initially while Title Overlay is visible
if LobbyHUD.IsTitleOpen() then
	topPanel.Visible = false
	bottomPanel.Visible = false
	toolBarPanel.Visible = false
	onboardingPanel.Visible = false
end

Net.On(TideConfig.Net.ShopResult, function(data)
	benchFeedbackLabel.UITextSource = { Text = data.message }
	benchFeedbackLabel.UITextStyle = { Color = if data.ok then EXTRACT_ACCENT else DANGER_ACCENT }
	if benchOpen then
		refreshBenchUI()
	end
end)

Net.On(TideConfig.Net.BeaconState, function(data)
	beaconLitState.Beacon_Mid = data.midLit
	beaconLitState.Beacon_Vault = data.vaultLit
end)

Net.On(TideConfig.Net.ToolState, function(data)
	if data.lanternOn then
		lanternStatus.UITextSource = { Text = "ON" }
		lanternStatus.UITextStyle = { Color = CYAN_ACCENT }
		lanternKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 1.0 }
	else
		lanternStatus.UITextSource = { Text = "OFF" }
		lanternStatus.UITextStyle = { Color = TEXT_MUTED }
		lanternKeycap.UIBorder = { Color = DIVIDER_COL, Width = 1.2, Opacity = 0.9 }
	end

	if data.pulseCooldown > 0.05 then
		pulseStatus.UITextSource = { Text = string.format("%.1fs", data.pulseCooldown) }
		pulseStatus.UITextStyle = { Color = AMBER_ACCENT }
		pulseKeycap.UIBorder = { Color = AMBER_ACCENT, Width = 1.2, Opacity = 0.9 }
	else
		pulseStatus.UITextSource = { Text = "READY" }
		pulseStatus.UITextStyle = { Color = CYAN_ACCENT }
		pulseKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.2, Opacity = 0.85 }
	end

	if data.grappleCooldown > 0.05 then
		grappleStatus.UITextSource = { Text = string.format("%.1fs", data.grappleCooldown) }
		grappleStatus.UITextStyle = { Color = AMBER_ACCENT }
		grappleKeycap.UIBorder = { Color = AMBER_ACCENT, Width = 1.2, Opacity = 0.9 }
	else
		grappleStatus.UITextSource = { Text = "READY" }
		grappleStatus.UITextStyle = { Color = CYAN_ACCENT }
		grappleKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.2, Opacity = 0.85 }
	end
end)

--------------------------------------------------------------------------------
-- Input Bindings ([E] context interact / bench toggle, [Q] drop, [Esc] close UI)
--------------------------------------------------------------------------------
Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText then
		return
	end
	-- Ignore all gameplay input while Title Overlay is open
	if LobbyHUD.IsTitleOpen() then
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

return true
