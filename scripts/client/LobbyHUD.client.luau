--!strict
-- Glass Tide (v1.0.5) — 100% Pixel-Art Lobby Title Overlay (scenic archipelago camera),
-- Modifier Banner, 6s Expedition Report Modal, D7 per-player Museum trophy visibility,
-- and shared modal/cursor/shop-visibility gate. ZERO smooth rounded borders.

local TideConfig = require("../shared/TideConfig")
local PixelIcons = require("./PixelIcons.client")
local PixelUI = require("./PixelUI.client")
local SunsetBackdrop = require("./SunsetBackdrop.client")
local CavernBackdrop = require("./CavernBackdrop.client")
local ArcadeDeckSprites = require("./ArcadeDeckSprites.client")
SunsetBackdrop.Prewarm()
CavernBackdrop.Prewarm()

type ArcadeTheme = {
	id: number,
	subtitle: string,
	heroColor: Color,
	subtitleColor: Color,
	trimHi: Color,
	trimLo: Color,
	getFrameAsset: (idx: number) -> string,
	getFrameCount: () -> number,
}

local P = PixelUI.Palette
local WHITE = Color.new(1, 1, 1, 1)

local STAGE_ARCADE_THEMES: { [number]: ArcadeTheme } = {
	[1] = {
		id = 1,
		subtitle = "Descend on the Ebb. Return before the Third Bell.",
		heroColor = Color.fromRGB(0xFF, 0xF3, 0xB8, 255),
		subtitleColor = Color.fromRGB(0xFF, 0xE6, 0xB8, 255),
		trimHi = P.BRASS_HI,
		trimLo = P.CYAN_LO,
		getFrameAsset = SunsetBackdrop.GetFrameAsset,
		getFrameCount = SunsetBackdrop.GetFrameCount,
	},
	[2] = {
		id = 2,
		subtitle = "Do not blink. Keep your light moving.",
		heroColor = Color.fromRGB(0xFF, 0x38, 0x3E, 255),
		subtitleColor = Color.fromRGB(0xFF, 0xA8, 0xA8, 255),
		trimHi = Color.fromRGB(0xFF, 0x24, 0x2C, 255),
		trimLo = Color.fromRGB(0x6E, 0x0C, 0x12, 255),
		getFrameAsset = CavernBackdrop.GetFrameAsset,
		getFrameCount = CavernBackdrop.GetFrameCount,
	},
}

local lobbyPreviewAudioCb: ((stageNum: number?, playStinger: boolean?) -> ())? = nil
local arcadeSfxCb: ((kind: "hover" | "click" | "start" | "back" | "poweron") -> ())? = nil

local function playArcade(kind: "hover" | "click" | "start" | "back" | "poweron")
	if arcadeSfxCb then
		arcadeSfxCb(kind)
	end
end

local CAB_BODY = Color.fromRGB(0x0D, 0x0B, 0x12, 255)      -- #0D0B12 fullscreen arcade cabinet casing
local CAB_PANEL = Color.fromRGB(0x14, 0x11, 0x1B, 255)     -- subtle stepped bezel plate
local CAB_VENT = Color.fromRGB(0x04, 0x03, 0x06, 255)      -- recessed speaker grille slot
local CRT_BG = Color.fromRGB(0x06, 0x09, 0x0F, 255)        -- #06090F deep CRT dark-obsidian screen
local MARQUEE_BG = Color.fromRGB(0x10, 0x18, 0x26, 255)    -- deep marquee backlight box
local COIN_SLOT_RED = Color.fromRGB(0xB8, 0x28, 0x24, 255) -- classic arcade glowing coin-return slot

local LobbyHUD = {}

local currentMatchState: string = "LOBBY"
local currentStage: string = "STAGE_1"
local maxUnlockedStage: number = 1
local selectedLobbyStage: number = 1
local lastPlayerCount: number = 1
local lastReadyCount: number = 0
local lastCountdown: number = -1
local stage2ClearedOpen = false
local gameOverOpen = false
local gameOverMusicCb: ((active: boolean) -> ())? = nil
local inExpedition = false
local shopModalOpen = false
local playerReady = false
local scenicCam: Entity? = nil
local savedDefaultCam: Entity? = nil
local savedMouseBehavior: MouseBehavior? = nil
local modalInputLocked = false
local lastStartPressTime = -10.0
local shopListeners: { (open: boolean) -> () } = {}

function LobbyHUD.IsTitleOpen(): boolean
	return currentStage == "STAGE_1" and currentMatchState == "LOBBY" and not inExpedition
end

function LobbyHUD.IsReportOpen(): boolean
	return currentStage == "STAGE_1" and currentMatchState == "REPORT"
end

function LobbyHUD.IsGameOverOpen(): boolean
	return gameOverOpen
end

local function isAnyModalOpen(): boolean
	return LobbyHUD.IsTitleOpen() or shopModalOpen or stage2ClearedOpen or gameOverOpen or (LobbyHUD.IsReportOpen() and not shopModalOpen)
end

local function syncModalInputState()
	local wantsFreeCursor = isAnyModalOpen()
	if wantsFreeCursor then
		if not modalInputLocked then
			savedMouseBehavior = Input.MouseBehavior
			modalInputLocked = true
		end
		if Input.MouseBehavior ~= "Default" then
			Input.MouseBehavior = "Default"
		end
		if Input.MouseCursor ~= "Arrow" then
			Input.MouseCursor = "Arrow"
		end
		if Input.MoveCharacter ~= false then
			Input.MoveCharacter = false
		end
	elseif modalInputLocked then
		modalInputLocked = false
		Input.MoveCharacter = true
		Input.MouseCursor = "Auto"
		if savedMouseBehavior ~= nil then
			Input.MouseBehavior = savedMouseBehavior
		end
		savedMouseBehavior = nil
	end
end

function LobbyHUD.OnShopChanged(fn: (open: boolean) -> ())
	table.insert(shopListeners, fn)
end

function LobbyHUD.BindArcadeSFX(fn: (kind: "hover" | "click" | "start" | "back" | "poweron") -> ())
	arcadeSfxCb = fn
end

function LobbyHUD.BindLobbyPreviewAudio(fn: (stageNum: number?, playStinger: boolean?) -> ())
	lobbyPreviewAudioCb = fn
end

function LobbyHUD.BindGameOverMusic(fn: (active: boolean) -> ())
	gameOverMusicCb = fn
end

local modBannerRef: PixelUI.PixelFrame? = nil

local function updateModBannerVisibility()
	if modBannerRef then
		modBannerRef.setVisible(currentStage == "STAGE_1" and currentMatchState == "EXPEDITION" and not shopModalOpen)
	end
end

function LobbyHUD.SetShopOpen(open: boolean)
	shopModalOpen = open
	syncModalInputState()
	updateModBannerVisibility()
	for _, fn in shopListeners do
		fn(open)
	end
end

function LobbyHUD.SetStage2ClearedOpen(open: boolean)
	stage2ClearedOpen = open
	syncModalInputState()
end

function LobbyHUD.IsShopOpen(): boolean
	return shopModalOpen
end

function LobbyHUD.IsGameplayBlocked(): boolean
	return LobbyHUD.IsTitleOpen() or shopModalOpen or stage2ClearedOpen or gameOverOpen
end

syncModalInputState()

local existing = World.FindDescendant("GlassTideLobbyHUD")
if existing and existing:IsAlive() then
	existing:Destroy()
end

local root = World.Spawn({
	Name = "GlassTideLobbyHUD",
	UIRoot = true,
	UIScreenInsets = { Mode = "None" },
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 40 },
})

--------------------------------------------------------------------------------
-- 1. Scenic Title Camera (Lobby only; includes CameraOrbit so ShiftLock never errors)
--------------------------------------------------------------------------------
local function setScenicCamera(active: boolean)
	if active then
		if savedDefaultCam == nil then
			savedDefaultCam = World.Viewport.Camera
		end
		if not scenicCam or not scenicCam:IsAlive() then
			local pos = Vector3.new(28, 38, -24)
			local lookTarget = Vector3.new(0, 18, 48)
			local dir = lookTarget - pos
			local cam = World.Spawn({
				Name = "GlassTideTitleCamera",
				Position = pos,
				Rotation = Rotation.lookAt(dir, Vector3.YAxis),
				CameraLens = {},
				CameraOrbit = { Distance = 0, Sensitivity = 0 },
			})
			scenicCam = cam
		end
		if scenicCam and scenicCam:IsAlive() then
			World.Viewport.Camera = scenicCam
		end
	else
		if savedDefaultCam and savedDefaultCam:IsAlive() then
			World.Viewport.Camera = savedDefaultCam
		else
			World.Viewport.Camera = nil
		end
		if scenicCam and scenicCam:IsAlive() then
			scenicCam:Destroy()
		end
		scenicCam = nil
	end
end

--------------------------------------------------------------------------------
-- 2. Fullscreen 1.0 x 1.0 Pixel-Art Arcade Cabinet ("Fliperama") CRT Frame
--------------------------------------------------------------------------------
local TOP_BEZEL_H = 74
local BOT_BEZEL_H = 88
local SIDE_BEZEL_W = 68

local titleOverlay = World.Spawn({
	Name = "TitleOverlay",
	Parent = root,
	Visible = true,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = CAB_BODY, Opacity = 1.0 },
	UIOrder = { ZIndex = 41 },
})

-- Inner Recessed CRT Monitor Glass (fills 100% of interior seamlessly at any resolution!)
local crtViewport = World.Spawn({
	Name = "ArcadeCRTScreen",
	Parent = titleOverlay,
	UIRect = {
		Position = UIVector.new(0, 0, SIDE_BEZEL_W, TOP_BEZEL_H),
		Size = UIVector.new(1, 1, -SIDE_BEZEL_W * 2, -(TOP_BEZEL_H + BOT_BEZEL_H)),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = CRT_BG, Opacity = 1.0 },
	UIOrder = { ZIndex = 42 },
})

-- Inner stepped CRT brass/cyan trim borders framing the recessed screen glass
local crtTrimTop = World.Spawn({
	Name = "CabinetTrimTop", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(0, 0, SIDE_BEZEL_W - 4, TOP_BEZEL_H - 4), Size = UIVector.new(1, 0, -(SIDE_BEZEL_W * 2 - 8), 4), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.BRASS_HI, Opacity = 1.0 }, UIOrder = { ZIndex = 44 },
})
local crtTrimBot = World.Spawn({
	Name = "CabinetTrimBot", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(0, 1, SIDE_BEZEL_W - 4, -BOT_BEZEL_H), Size = UIVector.new(1, 0, -(SIDE_BEZEL_W * 2 - 8), 4), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.BRASS_LO, Opacity = 1.0 }, UIOrder = { ZIndex = 44 },
})
local crtTrimLeft = World.Spawn({
	Name = "CabinetTrimLeft", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(0, 0, SIDE_BEZEL_W - 4, TOP_BEZEL_H - 4), Size = UIVector.new(0, 1, 4, -(TOP_BEZEL_H + BOT_BEZEL_H - 8)), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.CYAN_LO, Opacity = 1.0 }, UIOrder = { ZIndex = 44 },
})
local crtTrimRight = World.Spawn({
	Name = "CabinetTrimRight", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(1, 0, -SIDE_BEZEL_W, TOP_BEZEL_H - 4), Size = UIVector.new(0, 1, 4, -(TOP_BEZEL_H + BOT_BEZEL_H - 8)), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.CYAN_LO, Opacity = 1.0 }, UIOrder = { ZIndex = 44 },
})

-- Outer Opaque Arcade Cabinet Side Panels (Left & Right speaker grille vents + corner rivets)
local leftPanel = World.Spawn({
	Name = "CabinetSideLeft", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(0, 0, 0, 0), Size = UIVector.new(0, 1, SIDE_BEZEL_W - 4, 0), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = CAB_BODY, Opacity = 1.0 }, UIOrder = { ZIndex = 43 },
})
local rightPanel = World.Spawn({
	Name = "CabinetSideRight", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(1, 0, 0, 0), Size = UIVector.new(0, 1, SIDE_BEZEL_W - 4, 0), AnchorPoint = Vector2.new(1, 0) },
	UIPanel = { Color = CAB_BODY, Opacity = 1.0 }, UIOrder = { ZIndex = 43 },
})

for sIdx, sideParent in { leftPanel, rightPanel } do
	-- Recessed trim plate
	World.Spawn({
		Name = "CabinetSideStrip_" .. sIdx, Parent = sideParent,
		UIRect = { Position = UIVector.new(0.5, 0.5, 0, 0), Size = UIVector.fromPoints(34, 340), AnchorPoint = Vector2.new(0.5, 0.5) },
		UIPanel = { Color = CAB_PANEL, Opacity = 1.0 }, UIOrder = { ZIndex = 44 },
	})
	-- Speaker grille vents (12 crisp dark slots)
	for row = 0, 11 do
		World.Spawn({
			Name = string.format("CabinetVent_%d_%d", sIdx, row),
			Parent = sideParent,
			UIRect = {
				Position = UIVector.new(0.5, 0.5, 0, -138 + row * 25),
				Size = UIVector.fromPoints(24, 9),
				AnchorPoint = Vector2.new(0.5, 0.5),
			},
			UIPanel = { Color = CAB_VENT, Opacity = 1.0 },
			UIOrder = { ZIndex = 45 },
		})
	end
	-- Top & bottom pixel rivets on each cabinet pillar
	for _, ry in { 20, -20 } do
		World.Spawn({
			Name = string.format("CabinetRivet_%d_%d", sIdx, ry),
			Parent = sideParent,
			UIRect = {
				Position = UIVector.new(0.5, if ry > 0 then 0 else 1, 0, ry),
				Size = UIVector.fromPoints(8, 8),
				AnchorPoint = Vector2.new(0.5, 0.5),
			},
			UIPanel = { Color = P.BRASS_MID, Opacity = 1.0 },
			UIOrder = { ZIndex = 46 },
		})
	end
end

-- Top Fullscreen Arcade Marquee Banner
local topBar = World.Spawn({
	Name = "CabinetTopBezel", Parent = titleOverlay,
	UIRect = { Position = UIVector.new(0, 0, 0, 0), Size = UIVector.new(1, 0, 0, TOP_BEZEL_H - 4), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = CAB_BODY, Opacity = 1.0 }, UIOrder = { ZIndex = 43 },
})

local marqueeFrame = PixelUI.CreateFrame({
	Name = "ArcadeMarquee",
	Parent = topBar,
	Position = UIVector.new(0.5, 0.5, 0, 0),
	Size = Vector2.new(620, 52),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 44,
	FillColor = MARQUEE_BG,
	FillOpacity = 1.0,
	OutlineWidth = 3,
	BevelWidth = 3,
	BevelHi = P.BRASS_HI,
	BevelLo = P.CYAN_LO,
	Rivets = true,
	RivetColor = P.CYAN_HI,
})

World.Spawn({
	Name = "TitleBellIcon",
	Parent = marqueeFrame.root,
	UIRect = { Position = UIVector.new(0, 0.5, 36, 0), Size = UIVector.fromPoints(30, 30), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIImage = { Asset = PixelIcons.GetAsset("icon_bell"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 49 },
})

World.Spawn({
	Name = "TitleShardIcon",
	Parent = marqueeFrame.root,
	UIRect = { Position = UIVector.new(1, 0.5, -36, 0), Size = UIVector.fromPoints(30, 30), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIImage = { Asset = PixelIcons.GetAsset("icon_shard"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 49 },
})

local marqueeTitle = World.Spawn({
	Name = "TitleHeading",
	Parent = marqueeFrame.root,
	UIRect = { Position = UIVector.new(0.5, 0.5, 0, 0), Size = UIVector.fromPoints(480, 36), AnchorPoint = Vector2.new(0.5, 0.5) },
	UITextSource = { Text = "★ GLASS TIDE ★" },
	UITextStyle = {
		FontFamily = "PressStart2P",
		FontWeight = 400,
		Size = 20,
		Color = P.CYAN_GLINT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})

-- 4 Stepped Pixel-Art CRT Corner-Mask Bezels + Glass Glint
local crtCorners = {
	{ name = "CRTCornerTL", asset = "crt_corner_tl", px = 0, py = 0, ax = 0, ay = 0 },
	{ name = "CRTCornerTR", asset = "crt_corner_tr", px = 1, py = 0, ax = 1, ay = 0 },
	{ name = "CRTCornerBL", asset = "crt_corner_bl", px = 0, py = 1, ax = 0, ay = 1 },
	{ name = "CRTCornerBR", asset = "crt_corner_br", px = 1, py = 1, ax = 1, ay = 1 },
}
for _, cc in crtCorners do
	World.Spawn({
		Name = cc.name,
		Parent = crtViewport,
		UIRect = {
			Position = UIVector.fromScale(cc.px, cc.py),
			Size = UIVector.fromPoints(96, 96),
			AnchorPoint = Vector2.new(cc.ax, cc.ay),
		},
		UIImage = { Asset = PixelIcons.GetAsset(cc.asset), Color = WHITE, Opacity = 1.0 },
		UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
		UIOrder = { ZIndex = 56 },
	})
end

-- Full-CRT subtle horizontal pixel scanline overlay (non-blocking)
World.Spawn({
	Name = "CRTScanlines",
	Parent = crtViewport,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIImage = { Asset = PixelIcons.GetAsset("crt_scanlines"), Color = WHITE, Opacity = 0.30 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Tile" },
	UIOrder = { ZIndex = 55 },
})

-- Animated 16-bit Pixel-Art Stage Backdrop (Stage 1 sunset / Stage 2 horror cavern, ~6 FPS!)
local sunsetImg = World.Spawn({
	Name = "CRTSunsetBackdrop",
	Parent = crtViewport,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIImage = { Asset = SunsetBackdrop.GetFrameAsset(1), Color = WHITE, Opacity = 1.0 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Stretch" },
	UIOrder = { ZIndex = 45 },
})

-- Subtle diagonal top-left CRT glass reflection highlight
World.Spawn({
	Name = "CRTGlassGlintA",
	Parent = crtViewport,
	UIRect = { Position = UIVector.new(0, 0, 28, 18), Size = UIVector.fromPoints(120, 4), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = WHITE, Opacity = 0.08 },
	UIOrder = { ZIndex = 57 },
})
World.Spawn({
	Name = "CRTGlassGlintB",
	Parent = crtViewport,
	UIRect = { Position = UIVector.new(0, 0, 20, 26), Size = UIVector.fromPoints(56, 3), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = WHITE, Opacity = 0.06 },
	UIOrder = { ZIndex = 57 },
})

-- Crisp 0.12s retro CRT static flash overlay when switching between Stage 1 & Stage 2!
local crtStaticFlash = World.Spawn({
	Name = "CRTStaticFlash",
	Parent = crtViewport,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = Color.fromRGB(0xEC, 0xF8, 0xFF, 255), Opacity = 0.85 },
	UIOrder = { ZIndex = 58 },
})

-- Fullscreen interactive CRT content layer (clean, minimalist — lets sunset ocean breathe!)
local crtContent = World.Spawn({
	Name = "ArcadeCRTContent",
	Parent = crtViewport,
	Visible = false, -- revealed at end of CRT power-on boot sequence!
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 47 },
})

-- CRT Power-On Boot Sequence overlays (BLACK -> BEAM_EXPAND -> ROM_BOOT -> TITLE_READY)
local bootBlackCover = World.Spawn({
	Name = "CRTBootBlackCover",
	Parent = crtViewport,
	Visible = true,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 1.0 },
	UIOrder = { ZIndex = 52 },
})

local bootBeam = World.Spawn({
	Name = "CRTBootBeam",
	Parent = crtViewport,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.new(1, 0, 0, 4),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = Color.fromRGB(0xDC, 0xFF, 0xFF, 255), Opacity = 1.0 },
	UIOrder = { ZIndex = 54 },
})

local bootRomPanel = World.Spawn({
	Name = "CRTBootRomPanel",
	Parent = crtViewport,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(560, 120),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIOrder = { ZIndex = 54 },
})

local bootLines = {
	"VITREOUS ARCADE SYSTEM  //  ROM CHECK: OK",
	"PRESSURE & TIDE SENSORS: ONLINE",
	"LOADING GLASS TIDE...",
}
local bootLineEnts: { Entity } = {}
for i, text in bootLines do
	local ent = World.Spawn({
		Name = "CRTBootLine_" .. i,
		Parent = bootRomPanel,
		Visible = false,
		UIRect = {
			Position = UIVector.new(0, 0, 24, (i - 1) * 32),
			Size = UIVector.fromPoints(520, 24),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = text },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 14,
			Color = if i == 3 then P.AMBER_HI else P.CYAN_GLINT,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 54 },
	})
	table.insert(bootLineEnts, ent)
end

-- Use crtContent as the parent for the interactive Title/Stats/StageSelect/Start elements
local crtFrame = { root = crtContent }

-- Minimalist top score strip (single ultra-compact monospace line, zero bulky multi-box card!)
local statsStrip = World.Spawn({
	Name = "TitleStatsLineBg",
	Parent = crtFrame.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 14),
		Size = UIVector.fromPoints(480, 22),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = Color.fromRGB(0x0B, 0x09, 0x16, 255), Opacity = 0.62 },
	UIOrder = { ZIndex = 48 },
})
local statsLineLabel = World.Spawn({
	Name = "TitleStatsLine",
	Parent = statsStrip,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(466, 18),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "SHARDS 0   •   RUNS 0   •   BEST 0   •   RELICS 0/4" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = Color.fromRGB(0xFF, 0xE6, 0xB8, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})

-- Clean floating pixel title in upper sky (well above the setting sun!) with crisp drop-shadow
World.Spawn({
	Name = "TitleHeroShadow",
	Parent = crtFrame.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 57),
		Size = UIVector.fromPoints(520, 42),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "GLASS TIDE" },
	UITextStyle = {
		FontFamily = "PressStart2P",
		FontWeight = 400,
		Size = 28,
		Color = Color.fromRGB(0x16, 0x0C, 0x1E, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 48 },
})
local titleHeroText = World.Spawn({
	Name = "TitleHeroText",
	Parent = crtFrame.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 54),
		Size = UIVector.fromPoints(520, 42),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "GLASS TIDE" },
	UITextStyle = {
		FontFamily = "PressStart2P",
		FontWeight = 400,
		Size = 28,
		Color = Color.fromRGB(0xFF, 0xF3, 0xB8, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})
local subtitleBg = World.Spawn({
	Name = "TitleSubtitleBg",
	Parent = crtFrame.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 96),
		Size = UIVector.fromPoints(432, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = Color.fromRGB(0x0B, 0x09, 0x16, 255), Opacity = 0.68 },
	UIOrder = { ZIndex = 48 },
})
local titleSubtitleText = World.Spawn({
	Name = "TitleSubtitle",
	Parent = subtitleBg,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(424, 18),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "Descend on the Ebb. Return before the Third Bell." },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 11,
		Color = Color.fromRGB(0xFF, 0xE6, 0xB8, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})

-- Compact Locked Stage 1 Pill (lower-center over dark foreground water; Stage 2 STRICTLY HIDDEN!)
local lockedStageBadge = PixelUI.CreateFrame({
	Name = "LockedStage1Badge",
	Parent = crtFrame.root,
	Visible = true,
	Position = UIVector.new(0.5, 1, 0, -90),
	Size = Vector2.new(236, 24),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 48,
	FillColor = Color.fromRGB(0x0B, 0x18, 0x26, 255),
	FillOpacity = 0.86,
	OutlineWidth = 2,
	BevelWidth = 1,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})
local lockedStageLabel = World.Spawn({
	Name = "LockedStage1Label",
	Parent = lockedStageBadge.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(224, 18),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "► STAGE 1: SUNKEN RUINS" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = P.CYAN_GLINT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 50 },
})

-- Compact Progressive Stage Select Pills (ONLY shown when maxUnlockedStage >= 2!)
local stageSelector = World.Spawn({
	Name = "LobbyStageSelector",
	Parent = crtFrame.root,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -88),
		Size = UIVector.fromPoints(332, 28),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UIOrder = { ZIndex = 48 },
})

local stage1SelectBtn = PixelUI.CreateButton({
	Name = "StageSelect1Btn",
	Parent = stageSelector,
	Position = UIVector.new(0, 0, 0, 0),
	Size = Vector2.new(160, 28),
	AnchorPoint = Vector2.new(0, 0),
	ZIndex = 49,
	Text = "► STAGE 1",
	FontFamily = "PressStart2P",
	FontSize = 8,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

local stage2SelectBtn = PixelUI.CreateButton({
	Name = "StageSelect2Btn",
	Parent = stageSelector,
	Position = UIVector.new(1, 0, 0, 0),
	Size = Vector2.new(160, 28),
	AnchorPoint = Vector2.new(1, 0),
	ZIndex = 49,
	Text = "STAGE 2",
	FontFamily = "PressStart2P",
	FontSize = 8,
	BgColor = P.CARD_BG,
	HoverBgColor = P.BTN_BRASS,
	BevelHi = P.SLATE_HI,
	BevelLo = P.SLATE_LO,
	TextColor = P.TEXT_MUTED,
})

-- Sleek compact [ START EXPEDITION ] button (~38% smaller, lower-center over foreground ocean)
local startBtn = PixelUI.CreateButton({
	Name = "StartExpeditionBtn",
	Parent = crtFrame.root,
	Position = UIVector.new(0.5, 1, 0, -44),
	Size = Vector2.new(252, 36),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 49,
	Text = "[ START EXPEDITION ]",
	FontFamily = "PressStart2P",
	FontSize = 9,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

local readyPill = World.Spawn({
	Name = "ReadyStatusBg",
	Parent = crtFrame.root,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -16),
		Size = UIVector.fromPoints(244, 20),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UIPanel = { Color = Color.fromRGB(0x0B, 0x09, 0x16, 255), Opacity = 0.88 },
	UIOrder = { ZIndex = 48 },
})
local readyStatusLabel = World.Spawn({
	Name = "ReadyStatusLabel",
	Parent = readyPill,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(236, 16),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "PRESS START · [ENTER]" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = P.AMBER_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})

-- Bottom Fullscreen Authentic Pixel-Art Arcade Control Deck (Joystick + INSERT COIN + Push-Buttons!)
local coinBar = World.Spawn({
	Name = "ArcadeCoinBezel",
	Parent = titleOverlay,
	UIRect = {
		Position = UIVector.new(0, 1, 0, 0),
		Size = UIVector.new(1, 0, 0, BOT_BEZEL_H),
		AnchorPoint = Vector2.new(0, 1),
	},
	UIPanel = { Color = Color.fromRGB(0x14, 0x11, 0x1C, 255), Opacity = 1.0 },
	UIOrder = { ZIndex = 43 },
})
-- Top stepped brass edge molding separating CRT screen from angled control deck
World.Spawn({
	Name = "ControlDeckLip",
	Parent = coinBar,
	UIRect = { Position = UIVector.new(0, 0, 0, 0), Size = UIVector.new(1, 0, 0, 3), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = Color.fromRGB(0x2A, 0x24, 0x36, 255), Opacity = 1.0 },
	UIOrder = { ZIndex = 44 },
})

local coinBezel = { root = coinBar }

-- Left: Classic Red Ball-Top Pixel-Art Arcade Joystick
local joyPlate = PixelUI.CreateFrame({
	Name = "ArcadeJoystickPlate",
	Parent = coinBar,
	Position = UIVector.new(0, 0.5, 118, 2),
	Size = Vector2.new(112, 74),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 45,
	FillColor = Color.fromRGB(0x0D, 0x0B, 0x14, 255),
	FillOpacity = 1.0,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.SLATE_HI,
	BevelLo = Color.fromRGB(0x06, 0x05, 0x09, 255),
})
World.Spawn({
	Name = "ArcadeJoystickImg",
	Parent = joyPlate.root,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromPoints(84, 66), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIImage = { Asset = ArcadeDeckSprites.GetAsset("arcade_joystick"), Color = WHITE, Opacity = 1.0 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 49 },
})

-- Center: Glowing red-amber pixel [ ¢ INSERT COIN ] slot + tiny 1P-5P FREE PLAY plate
local slot = PixelUI.CreateFrame({
	Name = "CoinReturnSlot_1",
	Parent = coinBar,
	Position = UIVector.new(0.5, 0.5, 0, -10),
	Size = Vector2.new(164, 34),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 46,
	FillColor = COIN_SLOT_RED,
	FillOpacity = 0.96,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.AMBER_HI,
	BevelLo = Color.fromRGB(0x4A, 0x0C, 0x0C, 255),
})
World.Spawn({
	Name = "CoinSlotText_1",
	Parent = slot.root,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromPoints(150, 20), AnchorPoint = Vector2.new(0.5, 0.5) },
	UITextSource = { Text = "¢  INSERT COIN" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 11,
		Color = P.AMBER_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 50 },
})
World.Spawn({
	Name = "CoinBezelFooterText",
	Parent = coinBar,
	UIRect = { Position = UIVector.new(0.5, 1, 0, -14), Size = UIVector.fromPoints(420, 18), AnchorPoint = Vector2.new(0.5, 0.5) },
	UITextSource = { Text = "1P–5P CO-OP  •  FREE PLAY  •  [ENTER] START" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = P.BRASS_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 48 },
})

-- Right: 4 Chunky Colorful Convex Arcade Push-Buttons (cyan, amber, crimson, emerald)
local btnPlate = PixelUI.CreateFrame({
	Name = "ArcadeButtonsPlate",
	Parent = coinBar,
	Position = UIVector.new(1, 0.5, -144, 2),
	Size = Vector2.new(212, 54),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 45,
	FillColor = Color.fromRGB(0x0D, 0x0B, 0x14, 255),
	FillOpacity = 1.0,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.SLATE_HI,
	BevelLo = Color.fromRGB(0x06, 0x05, 0x09, 255),
})
local arcadeButtonsImg = World.Spawn({
	Name = "ArcadeButtonsImg",
	Parent = btnPlate.root,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromPoints(192, 28), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIImage = { Asset = ArcadeDeckSprites.GetAsset("arcade_buttons"), Color = WHITE, Opacity = 1.0 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 49 },
})

local function flashArcadeButtons()
	if not arcadeButtonsImg:IsAlive() then
		return
	end
	arcadeButtonsImg.UIImage = { Color = Color.fromRGB(255, 255, 220, 255), Opacity = 1.0 }
	task.spawn(function()
		task.wait(0.09)
		if arcadeButtonsImg:IsAlive() then
			arcadeButtonsImg.UIImage = { Color = WHITE, Opacity = 1.0 }
		end
	end)
end

-- CRT Power-On Boot Sequence State Machine (BLACK -> BEAM_EXPAND -> ROM_BOOT -> TITLE_READY)
local bootState: "BLACK" | "BEAM_EXPAND" | "ROM_BOOT" | "TITLE_READY" = "BLACK"
local bootElapsed = 0.0
local bootSoundPlayed = false
local bootHistory: { string } = {}
local sunsetAnimAccum = 0.0
local sunsetFrameIdx = 1
local SUNSET_FRAME_INTERVAL = 1.0 / 6.0 -- ~6 FPS crisp 16-bit retro seascape animation

local function logBootState(nextState: "BLACK" | "BEAM_EXPAND" | "ROM_BOOT" | "TITLE_READY")
	if bootState ~= nextState then
		bootState = nextState
		table.insert(bootHistory, nextState)
		print(string.format("[GlassTide] CRTBoot: %s (t=%.2fs)", nextState, bootElapsed))
	end
end

local function getActiveTheme(): ArcadeTheme
	return STAGE_ARCADE_THEMES[selectedLobbyStage] or STAGE_ARCADE_THEMES[1]
end

local lastAppliedThemeId = 0

local function applyArcadeTheme(stageNum: number, withStaticFlash: boolean, playStinger: boolean)
	local theme = STAGE_ARCADE_THEMES[stageNum] or STAGE_ARCADE_THEMES[1]
	if lastAppliedThemeId == theme.id and not withStaticFlash then
		return
	end
	lastAppliedThemeId = theme.id
	sunsetFrameIdx = 1
	titleHeroText.UITextStyle = { Color = theme.heroColor }
	titleSubtitleText.UITextSource = { Text = theme.subtitle }
	titleSubtitleText.UITextStyle = { Color = theme.subtitleColor }
	crtTrimTop.UIPanel = { Color = theme.trimHi, Opacity = 1.0 }
	crtTrimBot.UIPanel = { Color = theme.trimLo, Opacity = 1.0 }
	crtTrimLeft.UIPanel = { Color = theme.trimLo, Opacity = 1.0 }
	crtTrimRight.UIPanel = { Color = theme.trimLo, Opacity = 1.0 }
	if sunsetImg:IsAlive() then
		sunsetImg.UIOrder = { ZIndex = 45 }
		sunsetImg.UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Stretch" }
		sunsetImg.UIImage = { Asset = theme.getFrameAsset(1), Color = WHITE, Opacity = 1.0 }
	end
	if withStaticFlash and crtStaticFlash:IsAlive() then
		crtStaticFlash.Visible = true
		crtStaticFlash.UIPanel = {
			Color = if stageNum == 2 then Color.fromRGB(0xFF, 0x38, 0x3E, 255) else Color.fromRGB(0xDC, 0xFF, 0xFA, 255),
			Opacity = 0.72,
		}
		task.spawn(function()
			task.wait(0.12)
			if crtStaticFlash:IsAlive() then
				crtStaticFlash.Visible = false
			end
		end)
	end
	if lobbyPreviewAudioCb and LobbyHUD.IsTitleOpen() then
		lobbyPreviewAudioCb(theme.id, playStinger)
	end
end

local function applyBootVisuals(t: number)
	if t < 0.25 then
		logBootState("BLACK")
		bootBlackCover.Visible = true
		bootBlackCover.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 1.0 }
		bootBeam.Visible = false
		bootRomPanel.Visible = false
		crtContent.Visible = false
	elseif t < 0.65 then
		logBootState("BEAM_EXPAND")
		local u = math.clamp((t - 0.25) / 0.40, 0, 1)
		local expand = u * u * (3 - 2 * u)
		bootBlackCover.Visible = true
		bootBlackCover.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 1.0 - expand * 0.92 }
		bootBeam.Visible = true
		-- First flash crisp 4px cyan-white horizontal beam -> expand vertically to 100%!
		if u < 0.28 then
			bootBeam.UIRect = { Size = UIVector.new(1, 0, 0, 4) }
			bootBeam.UIPanel = { Color = Color.fromRGB(0xDC, 0xFF, 0xFF, 255), Opacity = 1.0 }
		else
			local e2 = (u - 0.28) / 0.72
			bootBeam.UIRect = { Size = UIVector.new(1, e2, 0, 4) }
			bootBeam.UIPanel = {
				Color = Color.fromRGB(0xB8, 0xFF, 0xFA, 255),
				Opacity = math.clamp(1.0 - e2 * 0.85, 0.14, 1.0),
			}
		end
		bootRomPanel.Visible = false
		crtContent.Visible = false
	elseif t < 1.35 then
		logBootState("ROM_BOOT")
		bootBlackCover.Visible = false
		bootBeam.Visible = false
		bootRomPanel.Visible = true
		crtContent.Visible = false
		local ru = t - 0.65
		bootLineEnts[1].Visible = (ru >= 0.00)
		bootLineEnts[2].Visible = (ru >= 0.22)
		bootLineEnts[3].Visible = (ru >= 0.42)
	else
		local enteringReady = (bootState ~= "TITLE_READY")
		logBootState("TITLE_READY")
		bootBlackCover.Visible = false
		bootBeam.Visible = false
		bootRomPanel.Visible = false
		crtContent.Visible = true
		if enteringReady and sunsetImg:IsAlive() then
			-- Re-bind active theme & start stage preview audio cleanly on boot completion
			applyArcadeTheme(selectedLobbyStage, false, false)
		end
	end
end

local function skipBootToReady()
	if bootState ~= "TITLE_READY" then
		bootElapsed = 1.40
		applyBootVisuals(bootElapsed)
	end
end

function LobbyHUD.UpdateBoot(rawDt: number)
	if not LobbyHUD.IsTitleOpen() or rawDt <= 0 then
		return
	end
	local dt = math.min(rawDt, 0.05)
	if not bootSoundPlayed then
		bootSoundPlayed = true
		table.insert(bootHistory, "BLACK")
		playArcade("poweron")
		print("[GlassTide] CRTBoot: BLACK (t=0.00s) -> arcade_poweron.ogg")
	end
	if bootState ~= "TITLE_READY" then
		bootElapsed += dt
		applyBootVisuals(bootElapsed)
	else
		sunsetAnimAccum += dt
		if sunsetAnimAccum >= SUNSET_FRAME_INTERVAL then
			sunsetAnimAccum -= SUNSET_FRAME_INTERVAL
			local theme = getActiveTheme()
			local count = math.max(1, theme.getFrameCount())
			sunsetFrameIdx = (sunsetFrameIdx % count) + 1
			if sunsetImg:IsAlive() then
				sunsetImg.UIImage = {
					Asset = theme.getFrameAsset(sunsetFrameIdx),
					Color = WHITE,
					Opacity = 1.0,
				}
			end
		end
	end
end

function LobbyHUD.GetSunsetFrame(): number
	return sunsetFrameIdx
end

function LobbyHUD.GetBootState(): string
	return bootState
end

function LobbyHUD.GetBootHistory(): string
	return table.concat(bootHistory, " -> ")
end

function LobbyHUD.SetBootElapsedForTest(t: number)
	bootElapsed = t
	applyBootVisuals(t)
end

local blinkArrowOn = true

local function refreshStageSelector()
	if selectedLobbyStage > maxUnlockedStage then
		selectedLobbyStage = 1
	end
	local showSelector = maxUnlockedStage >= 2
	stageSelector.Visible = showSelector
	lockedStageBadge.setVisible(not showSelector)

	local arrow = if blinkArrowOn then "► " else "  "
	lockedStageLabel.UITextSource = { Text = arrow .. "STAGE 1: SUNKEN RUINS" }

	if selectedLobbyStage == 1 then
		stage1SelectBtn.setText(arrow .. "STAGE 1")
		stage2SelectBtn.setText("STAGE 2")
		stage1SelectBtn.setColors(P.BTN_TEAL, P.BTN_TEAL_HOVER, P.CYAN_HI, P.CYAN_LO, P.TEXT_PRIMARY)
		stage2SelectBtn.setColors(P.CARD_BG, P.BTN_BRASS, P.SLATE_HI, P.SLATE_LO, P.TEXT_MUTED)
		startBtn.setColors(P.BTN_TEAL, P.BTN_TEAL_HOVER, P.CYAN_HI, P.CYAN_LO, P.TEXT_PRIMARY)
	else
		stage1SelectBtn.setText("STAGE 1")
		stage2SelectBtn.setText(arrow .. "STAGE 2")
		stage1SelectBtn.setColors(P.CARD_BG, P.BTN_TEAL, P.SLATE_HI, P.SLATE_LO, P.TEXT_MUTED)
		stage2SelectBtn.setColors(P.BTN_BRASS, P.BTN_BRASS_HOVER, P.DANGER_HI, P.DANGER_LO, P.TEXT_PRIMARY)
		startBtn.setColors(P.BTN_BRASS, P.BTN_BRASS_HOVER, P.AMBER_HI, P.BRASS_LO, P.TEXT_PRIMARY)
	end

	if selectedLobbyStage == 2 and maxUnlockedStage >= 2 then
		startBtn.setText("[ ENTER STAGE 2 ]")
		readyStatusLabel.UITextSource = { Text = "FIRST-PERSON HORROR · [ENTER]" }
	elseif lastPlayerCount <= 1 then
		startBtn.setText("[ START EXPEDITION ]")
		readyStatusLabel.UITextSource = { Text = "PRESS START · [ENTER]" }
	else
		startBtn.setText(if playerReady then "[ READY ✓ ]" else "[ READY ]")
		if lastCountdown >= 0 then
			readyStatusLabel.UITextSource = {
				Text = string.format("CREW READY: %d/%d · %ds", lastReadyCount, lastPlayerCount, math.ceil(lastCountdown)),
			}
		else
			readyStatusLabel.UITextSource = {
				Text = string.format("CREW READY: %d/%d · [ENTER]", lastReadyCount, lastPlayerCount),
			}
		end
	end
end

stage1SelectBtn.onHover(function(hovered)
	if hovered then
		playArcade("hover")
	end
end)
stage2SelectBtn.onHover(function(hovered)
	if hovered and maxUnlockedStage >= 2 then
		playArcade("hover")
	end
end)
startBtn.onHover(function(hovered)
	if hovered then
		playArcade("hover")
	end
end)

stage1SelectBtn.onClick(function()
	playArcade("click")
	flashArcadeButtons()
	local changed = (selectedLobbyStage ~= 1)
	selectedLobbyStage = 1
	refreshStageSelector()
	if changed then
		applyArcadeTheme(1, true, false)
	end
end)

stage2SelectBtn.onClick(function()
	if maxUnlockedStage >= 2 then
		playArcade("click")
		flashArcadeButtons()
		local changed = (selectedLobbyStage ~= 2)
		selectedLobbyStage = 2
		refreshStageSelector()
		if changed then
			applyArcadeTheme(2, true, true)
		end
	end
end)

local function triggerStartOrReady()
	if currentMatchState ~= "LOBBY" then
		return
	end
	local now = os.clock()
	if now - lastStartPressTime < 0.25 then
		return
	end
	lastStartPressTime = now
	playArcade("start")
	flashArcadeButtons()
	if lobbyPreviewAudioCb then
		lobbyPreviewAudioCb(nil, false)
	end
	if selectedLobbyStage == 2 and maxUnlockedStage >= 2 then
		print("[GlassTide] LobbyHUD: Launching unlocked Stage 2 -> StageRequest(enter_stage2)")
		Net.Send(TideConfig.Net.StageRequest, { action = "enter_stage2" })
	else
		print("[GlassTide] LobbyHUD: Start/Ready triggered -> sending LobbyAction(ready)")
		Net.Send(TideConfig.Net.LobbyAction, { action = "ready" })
	end
end

startBtn.onClick(triggerStartOrReady)
refreshStageSelector()

function LobbyHUD.PreviewStageTheme(stageNum: number)
	selectedLobbyStage = if stageNum == 2 then 2 else 1
	refreshStageSelector()
	applyArcadeTheme(selectedLobbyStage, true, selectedLobbyStage == 2)
end

-- Retro ~1.5 Hz marquee light alternation, blinking ► cursor arrow & PRESS START pulse
task.spawn(function()
	local tickIdx = 0
	while true do
		task.wait(0.34)
		if not LobbyHUD.IsTitleOpen() then
			continue
		end
		tickIdx += 1
		local phaseA = (tickIdx % 2 == 0)
		blinkArrowOn = phaseA
		-- Alternating retro marquee header glow + CRT trim accent
		local theme = getActiveTheme()
		marqueeFrame.setAccent(
			if phaseA then theme.trimHi else P.CYAN_HI,
			if phaseA then theme.trimLo else P.BRASS_LO,
			if phaseA then (if theme.id == 2 then theme.trimHi else P.CYAN_HI) else P.AMBER_HI
		)
		crtTrimTop.UIPanel = { Color = if phaseA then theme.trimHi else (if theme.id == 2 then Color.fromRGB(0xA0, 0x16, 0x1C, 255) else P.CYAN_HI), Opacity = 1.0 }
		crtTrimBot.UIPanel = { Color = if phaseA then theme.trimLo else (if theme.id == 2 then Color.fromRGB(0xFF, 0x24, 0x2C, 255) else P.BRASS_LO), Opacity = 1.0 }
		marqueeTitle.UITextStyle = {
			Color = if theme.id == 2 then (if phaseA then theme.trimHi else P.AMBER_HI) else (if phaseA then P.CYAN_GLINT else P.AMBER_HI),
		}
		-- Blinking PRESS START pulse (~1.5 Hz, stays high-contrast over golden sunset reflection)
		readyStatusLabel.UITextStyle = {
			Color = if phaseA then Color.fromRGB(0xFF, 0xF3, 0xB8, 255) else P.AMBER_HI,
		}
		refreshStageSelector()
	end
end)

--------------------------------------------------------------------------------
-- 3. Pixel-Art Top Modifier Banner (hidden automatically whenever Shop is open)
--------------------------------------------------------------------------------
local modBanner = PixelUI.CreateFrame({
	Name = "ModifierBanner",
	Parent = root,
	Visible = false,
	Position = UIVector.new(0.5, 0, 0, 58),
	Size = Vector2.new(340, 22),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 24,
	FillColor = P.BG,
	FillOpacity = 0.88,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
})
modBannerRef = modBanner

World.Spawn({
	Name = "ModifierBannerBell",
	Parent = modBanner.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 8, 0),
		Size = UIVector.fromPoints(14, 14),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIImage = { Asset = PixelIcons.GetAsset("icon_bell"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 28 },
})

local modBannerLabel = World.Spawn({
	Name = "ModifierBannerLabel",
	Parent = modBanner.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(292, 16),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "CALM EBB  ·  STANDARD TIDE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = P.CYAN_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 28 },
})

--------------------------------------------------------------------------------
-- 4. Pixel-Art Expedition Report Modal (6s between cycles)
--------------------------------------------------------------------------------
local reportModal = PixelUI.CreateFrame({
	Name = "ExpeditionReportModal",
	Parent = root,
	Visible = false,
	Position = UIVector.new(0.5, 0.5, 0, -24),
	Size = Vector2.new(448, 326),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 44,
	FillColor = P.BG,
	FillOpacity = 0.95,
	OutlineWidth = 4,
	BevelWidth = 3,
	BevelHi = P.BRASS_HI,
	BevelLo = P.BRASS_LO,
	Rivets = true,
	RivetColor = P.AMBER_HI,
})

World.Spawn({
	Name = "ReportTitle",
	Parent = reportModal.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 20),
		Size = UIVector.fromPoints(400, 30),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "EXPEDITION REPORT" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 20,
		Color = P.AMBER_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 48 },
})

local reportModLabel = World.Spawn({
	Name = "ReportModLabel",
	Parent = reportModal.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 50),
		Size = UIVector.fromPoints(400, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "MODIFIER: CALM EBB" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 12,
		Color = P.TEXT_MUTED,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 48 },
})

local reportRows: { [string]: Entity } = {}
local reportRowDefs = {
	{ key = "relics", label = "RELICS DELIVERED", y = 84 },
	{ key = "beacons", label = "BEACONS LIT", y = 116 },
	{ key = "bonus", label = "MODIFIER BONUS", y = 148 },
	{ key = "earned", label = "SHARDS EARNED", y = 180 },
	{ key = "total", label = "TOTAL GLASS SHARDS", y = 212 },
}
for _, rd in reportRowDefs do
	World.Spawn({
		Name = "RepKey_" .. rd.key,
		Parent = reportModal.root,
		UIRect = {
			Position = UIVector.new(0, 0, 28, rd.y),
			Size = UIVector.fromPoints(220, 24),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = rd.label },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 700,
			Size = 13,
			Color = P.TEXT_SECONDARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 48 },
	})
	reportRows[rd.key] = World.Spawn({
		Name = "RepVal_" .. rd.key,
		Parent = reportModal.root,
		UIRect = {
			Position = UIVector.new(1, 0, -28, rd.y),
			Size = UIVector.fromPoints(140, 24),
			AnchorPoint = Vector2.new(1, 0),
		},
		UITextSource = { Text = "0" },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 15,
			Color = if rd.key == "earned" then P.EXTRACT_HI elseif rd.key == "total" then P.CYAN_HI else P.TEXT_PRIMARY,
			HAlign = "Right",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 48 },
	})
end

local continueBtn = PixelUI.CreateButton({
	Name = "ReportContinueBtn",
	Parent = reportModal.root,
	Position = UIVector.new(0.5, 1, 0, -22),
	Size = Vector2.new(290, 44),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 48,
	Text = "[ CONTINUE ON DOCK ] (6s)",
	FontSize = 13,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

local function triggerReportContinue()
	if currentMatchState == "REPORT" then
		playArcade("back")
		reportModal.setVisible(false)
		print("[GlassTide] LobbyHUD: Report continue triggered")
		Net.Send(TideConfig.Net.LobbyAction, { action = "continue" })
	end
end

continueBtn.onHover(function(hovered)
	if hovered then
		playArcade("hover")
	end
end)
continueBtn.onClick(triggerReportContinue)

--------------------------------------------------------------------------------
-- 4B. Full Pitch-Black Pixel-Art GAME OVER Screen (Stage 1 & Stage 2 Deaths)
--------------------------------------------------------------------------------
local goRoot = World.Spawn({
	Name = "GlassTideGameOverRoot",
	UIRoot = true,
	UIScreenInsets = { Mode = "None" },
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 80 },
})

local goBackdrop = World.Spawn({
	Name = "GameOverBackdrop",
	Parent = goRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 0.0 },
	UIOrder = { ZIndex = 80 },
})

local goCard = PixelUI.CreateFrame({
	Name = "GameOverCard",
	Parent = goBackdrop,
	Visible = false,
	Position = UIVector.new(0.5, 0.5, 0, 0),
	Size = Vector2.new(520, 270),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 82,
	FillColor = Color.fromRGB(0x07, 0x05, 0x08, 255),
	FillOpacity = 0.98,
	OutlineWidth = 4,
	BevelWidth = 3,
	BevelHi = Color.fromRGB(0xA8, 0x26, 0x2E, 255),
	BevelLo = Color.fromRGB(0x46, 0x10, 0x16, 255),
	Rivets = true,
	RivetColor = P.AMBER_HI,
})

local goTitle = World.Spawn({
	Name = "GameOverTitle",
	Parent = goCard.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 42),
		Size = UIVector.fromPoints(480, 56),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "GAME OVER" },
	UITextStyle = {
		FontFamily = "PressStart2P",
		FontWeight = 400,
		Size = 36,
		Color = Color.fromRGB(0xE0, 0x38, 0x3E, 255),
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 86 },
})

local goCauseLabel = World.Spawn({
	Name = "GameOverCause",
	Parent = goCard.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 114),
		Size = UIVector.fromPoints(480, 28),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "CONSUMED BY THE GLASS TIDE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 14,
		Color = P.BRASS_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 86 },
})

local restartBtn = PixelUI.CreateButton({
	Name = "GameOverRestartBtn",
	Parent = goCard.root,
	Position = UIVector.new(0.5, 0, 0, 174),
	Size = Vector2.new(280, 50),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 86,
	Text = "[ RESTART ]",
	FontFamily = "PressStart2P",
	FontSize = 13,
	BgColor = Color.fromRGB(0x4A, 0x16, 0x1B, 255),
	HoverBgColor = Color.fromRGB(0x72, 0x22, 0x2A, 255),
	BevelHi = P.DANGER_HI,
	BevelLo = P.DANGER_LO,
	TextColor = P.TEXT_PRIMARY,
})

local function causeTextFor(reason: string): string
	if reason == "sentinel" then
		return "SLAIN BY CORAL SENTINEL"
	elseif reason == "stalker" then
		return "TAKEN BY THE SHADOWS"
	end
	return "CONSUMED BY THE GLASS TIDE"
end

local gameOverTransitioning = false

local function triggerRestart()
	if not gameOverOpen or gameOverTransitioning then
		return
	end
	gameOverTransitioning = true
	if gameOverMusicCb then
		gameOverMusicCb(false)
	end
	playArcade("start")
	Net.Send(TideConfig.Net.RestartRequest)
	print("[GlassTide] GameOver: [ RESTART ] triggered -> RestartRequest sent")
	goCard.setVisible(false)
	task.spawn(function()
		local elapsed = 0.0
		local dur = 0.35
		while elapsed < dur do
			elapsed += task.wait(0.025)
			local a = 1.0 - math.clamp(elapsed / dur, 0, 1)
			goBackdrop.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = a }
		end
		goBackdrop.Visible = false
		gameOverOpen = false
		gameOverTransitioning = false
		syncModalInputState()
	end)
end

restartBtn.onHover(function(hovered)
	if hovered and gameOverOpen then
		playArcade("hover")
	end
end)
restartBtn.onClick(triggerRestart)

Net.On(TideConfig.Net.PlayerDeath, function(data)
	if gameOverOpen then
		return
	end
	local reason = tostring(data.reason or "water")
	gameOverOpen = true
	gameOverTransitioning = true
	goCauseLabel.UITextSource = { Text = causeTextFor(reason) }
	syncModalInputState()

	task.spawn(function()
		-- Let Stage 2 Stalker 0.75s jumpscare finish cleanly before fading to pitch black!
		if reason == "stalker" then
			task.wait(TideConfig.STAGE2_JUMPSCARE_SECONDS)
		end
		if gameOverMusicCb then
			gameOverMusicCb(true)
		end
		goBackdrop.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 0.0 }
		goBackdrop.Visible = true
		goCard.setVisible(false)
		local elapsed = 0.0
		local dur = 0.45
		while elapsed < dur do
			elapsed += task.wait(0.025)
			local a = math.clamp(elapsed / dur, 0, 1)
			goBackdrop.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = a }
		end
		goBackdrop.UIPanel = { Color = Color.fromRGB(0, 0, 0, 255), Opacity = 1.0 }
		goCard.setVisible(true)
		gameOverTransitioning = false
		syncModalInputState()
		print(string.format("[GlassTide] GameOver OPEN (reason=%s, cause='%s', cursor=Arrow)", reason, causeTextFor(reason)))
	end)
end)

Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText then
		return
	end
	if inputName == "Enter" or inputName == "Space" then
		if gameOverOpen and not gameOverTransitioning then
			triggerRestart()
		elseif LobbyHUD.IsTitleOpen() then
			if bootState ~= "TITLE_READY" then
				skipBootToReady()
			else
				triggerStartOrReady()
			end
		elseif LobbyHUD.IsReportOpen() and not shopModalOpen then
			triggerReportContinue()
		end
	elseif inputName == "MouseLeft" and LobbyHUD.IsTitleOpen() and bootState ~= "TITLE_READY" then
		skipBootToReady()
	end
end)

task.spawn(function()
	while true do
		task.wait(0.1)
		if isAnyModalOpen() then
			syncModalInputState()
		end
	end
end)

--------------------------------------------------------------------------------
-- 5. D7 Per-Player Museum Trophy Visibility (client-side Entity:Override)
--------------------------------------------------------------------------------
local function updateMuseumTrophies(discQuartz: boolean, discAstrolabe: boolean, discHeart: boolean, discAbyssal: boolean)
	local map: { [string]: boolean } = {
		MuseumTrophy_QuartzCore = discQuartz,
		MuseumTrophy_BrassAstrolabe = discAstrolabe,
		MuseumTrophy_HorologistHeart = discHeart,
		MuseumTrophy_AbyssalCore = discAbyssal,
	}
	for name, unlocked in map do
		local ent = World.FindDescendant(name)
		if ent and ent:IsAlive() then
			ent:Override(Entity.Visible, unlocked)
		end
	end
end

task.spawn(function()
	task.wait(0.2)
	updateMuseumTrophies(false, false, false, false)
	if LobbyHUD.IsTitleOpen() then
		setScenicCamera(true)
	end
end)

--------------------------------------------------------------------------------
-- Network Handlers
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.ProfileSync, function(data)
	local count = 0
	if data.discQuartz then count += 1 end
	if data.discAstrolabe then count += 1 end
	if data.discHeart then count += 1 end
	if data.discAbyssal then count += 1 end
	statsLineLabel.UITextSource = {
		Text = string.format(
			"SHARDS %d   •   RUNS %d   •   BEST %d   •   RELICS %d/4",
			data.shards,
			data.runsCompleted,
			data.bestHaul,
			count
		),
	}

	updateMuseumTrophies(data.discQuartz, data.discAstrolabe, data.discHeart, data.discAbyssal)

	maxUnlockedStage = math.max(1, math.floor(data.maxUnlockedStage or 1))
	refreshStageSelector()
end)

Net.On(TideConfig.Net.StageState, function(data)
	currentStage = data.stage
	if currentStage == "STAGE_2" then
		titleOverlay.Visible = false
		reportModal.setVisible(false)
		setScenicCamera(false)
	else
		stage2ClearedOpen = false
		local showTitle = LobbyHUD.IsTitleOpen()
		titleOverlay.Visible = showTitle
		setScenicCamera(showTitle)
	end
	updateModBannerVisibility()
	syncModalInputState()
end)

Net.On(TideConfig.Net.MatchState, function(data)
	currentMatchState = data.state
	inExpedition = data.inExpedition
	playerReady = data.playerReady
	lastPlayerCount = data.playerCount
	lastReadyCount = data.readyCount
	lastCountdown = data.countdown

	local showTitle = LobbyHUD.IsTitleOpen()
	titleOverlay.Visible = showTitle
	setScenicCamera(showTitle)
	syncModalInputState()

	if showTitle then
		refreshStageSelector()
	elseif lobbyPreviewAudioCb then
		lobbyPreviewAudioCb(nil, false)
	end

	updateModBannerVisibility()
	if currentMatchState == "EXPEDITION" then
		local hi, lo = P.CYAN_HI, P.CYAN_LO
		if data.modifierId == "FlashSurge" then
			hi, lo = P.AMBER_HI, P.AMBER_LO
		elseif data.modifierId == "MurkyTide" then
			hi, lo = P.ICE_HI, P.ICE_LO
		end
		modBanner.setAccent(hi, lo)
		modBannerLabel.UITextStyle = { Color = hi }
		modBannerLabel.UITextSource = { Text = string.format("%s  ·  %s", data.modifierLabel, data.modifierDesc) }
	end

	if currentMatchState ~= "REPORT" then
		reportModal.setVisible(false)
	end
end)

Net.On(TideConfig.Net.ReportSync, function(data)
	reportModLabel.UITextSource = { Text = "MODIFIER: " .. tostring(data.modifierLabel) }
	reportRows.relics.UITextSource = { Text = tostring(data.relics) }
	reportRows.beacons.UITextSource = { Text = tostring(data.beacons) }
	reportRows.bonus.UITextSource = { Text = "+" .. tostring(data.modifierBonus) }
	reportRows.earned.UITextSource = { Text = "+" .. tostring(data.shardsEarned) }
	reportRows.total.UITextSource = { Text = tostring(data.totalShards) }
	continueBtn.setText(string.format("[ CONTINUE ON DOCK ] (%ds)", math.max(0, data.countdown)))
	if currentStage == "STAGE_1" and currentMatchState == "REPORT" and not shopModalOpen then
		reportModal.setVisible(true)
		syncModalInputState()
	end
end)

return LobbyHUD
