--!strict
-- Glass Tide (v1.0.5) — 100% Pixel-Art Lobby Title Overlay (scenic archipelago camera),
-- Modifier Banner, 6s Expedition Report Modal, D7 per-player Museum trophy visibility,
-- and shared modal/cursor/shop-visibility gate. ZERO smooth rounded borders.

local TideConfig = require("../shared/TideConfig")
local PixelIcons = require("./PixelIcons.client")
local PixelUI = require("./PixelUI.client")

local P = PixelUI.Palette
local WHITE = Color.new(1, 1, 1, 1)

local LobbyHUD = {}

local currentMatchState: string = "LOBBY"
local currentStage: string = "STAGE_1"
local maxUnlockedStage: number = 1
local selectedLobbyStage: number = 1
local lastPlayerCount: number = 1
local lastReadyCount: number = 0
local lastCountdown: number = -1
local stage2ClearedOpen = false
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

local function isAnyModalOpen(): boolean
	return LobbyHUD.IsTitleOpen() or shopModalOpen or stage2ClearedOpen or (LobbyHUD.IsReportOpen() and not shopModalOpen)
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
	return LobbyHUD.IsTitleOpen() or shopModalOpen or stage2ClearedOpen
end

syncModalInputState()

local existing = World.FindDescendant("GlassTideLobbyHUD")
if existing and existing:IsAlive() then
	existing:Destroy()
end

local root = World.Spawn({
	Name = "GlassTideLobbyHUD",
	UIRoot = true,
	UIScreenInsets = { Mode = "TopbarSafeInsets" },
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
-- 2. Pixel-Art Title Overlay (LOBBY)
--------------------------------------------------------------------------------
local titleOverlay = World.Spawn({
	Name = "TitleOverlay",
	Parent = root,
	Visible = true,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIPanel = { Color = P.BG, Opacity = 0.62 },
	UIOrder = { ZIndex = 41 },
})

local titleCard = PixelUI.CreateFrame({
	Name = "TitleCard",
	Parent = titleOverlay,
	Position = UIVector.new(0.5, 0.5, 0, 24),
	Size = Vector2.new(548, 434),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 42,
	FillColor = P.BG,
	FillOpacity = 0.94,
	OutlineWidth = 4,
	BevelWidth = 3,
	BevelHi = P.BRASS_HI,
	BevelLo = P.BRASS_LO,
	Rivets = true,
	RivetColor = P.BRASS_MID,
})

World.Spawn({
	Name = "TitleBellIcon",
	Parent = titleCard.root,
	UIRect = {
		Position = UIVector.new(0, 0, 96, 30),
		Size = UIVector.fromPoints(30, 30),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIImage = { Asset = PixelIcons.GetAsset("icon_bell"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 46 },
})

World.Spawn({
	Name = "TitleShardIcon",
	Parent = titleCard.root,
	UIRect = {
		Position = UIVector.new(1, 0, -96, 30),
		Size = UIVector.fromPoints(30, 30),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIImage = { Asset = PixelIcons.GetAsset("icon_shard"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 46 },
})

World.Spawn({
	Name = "TitleHeading",
	Parent = titleCard.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 24),
		Size = UIVector.fromPoints(300, 44),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "GLASS TIDE" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 36,
		Color = P.TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 46 },
})

World.Spawn({
	Name = "TitleSubtitle",
	Parent = titleCard.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 74),
		Size = UIVector.fromPoints(480, 22),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "Descend on the Ebb. Return before the Third Bell." },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 600,
		Size = 14,
		Color = P.CYAN_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 46 },
})

-- Pixel-Art Saved Stats Box
local statsPanel = PixelUI.CreateFrame({
	Name = "TitleStatsPanel",
	Parent = titleCard.root,
	Position = UIVector.new(0.5, 0, 0, 104),
	Size = Vector2.new(488, 72),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 45,
	FillColor = P.CARD_BG,
	FillOpacity = 0.96,
	OutlineWidth = 3,
	BevelWidth = 2,
	BevelHi = P.SLATE_HI,
	BevelLo = P.SLATE_LO,
})

local statLabels: { [string]: Entity } = {}
local statDefs = {
	{ key = "shards", title = "SHARDS", x = 16 },
	{ key = "runs", title = "RUNS", x = 136 },
	{ key = "best", title = "BEST HAUL", x = 250 },
	{ key = "relics", title = "RELICS", x = 374 },
}
for _, sd in statDefs do
	World.Spawn({
		Name = "StatTitle_" .. sd.key,
		Parent = statsPanel.root,
		UIRect = {
			Position = UIVector.new(0, 0, sd.x, 12),
			Size = UIVector.fromPoints(102, 16),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = sd.title },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 11,
			Color = P.TEXT_MUTED,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 49 },
	})
	statLabels[sd.key] = World.Spawn({
		Name = "StatVal_" .. sd.key,
		Parent = statsPanel.root,
		UIRect = {
			Position = UIVector.new(0, 0, sd.x, 32),
			Size = UIVector.fromPoints(102, 28),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = if sd.key == "relics" then "0 / 4" else "0" },
		UITextStyle = {
			FontFamily = "RobotoMono",
			FontWeight = 700,
			Size = 20,
			Color = if sd.key == "shards" then P.CYAN_HI else P.TEXT_PRIMARY,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
		UIOrder = { ZIndex = 49 },
	})
end

-- Progressive Stage Selector (STRICTLY HIDDEN when maxUnlockedStage == 1)
local stageSelector = World.Spawn({
	Name = "LobbyStageSelector",
	Parent = titleCard.root,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 186),
		Size = UIVector.fromPoints(488, 58),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIOrder = { ZIndex = 46 },
})

World.Spawn({
	Name = "StageSelectorTitle",
	Parent = stageSelector,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 0),
		Size = UIVector.fromPoints(300, 14),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "SELECT UNLOCKED STAGE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = P.BRASS_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 47 },
})

local stage1SelectBtn = PixelUI.CreateButton({
	Name = "StageSelect1Btn",
	Parent = stageSelector,
	Position = UIVector.new(0, 0, 0, 16),
	Size = Vector2.new(238, 40),
	AnchorPoint = Vector2.new(0, 0),
	ZIndex = 47,
	Text = "STAGE 1: SUNKEN RUINS",
	FontSize = 11,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

local stage2SelectBtn = PixelUI.CreateButton({
	Name = "StageSelect2Btn",
	Parent = stageSelector,
	Position = UIVector.new(1, 0, 0, 16),
	Size = Vector2.new(238, 40),
	AnchorPoint = Vector2.new(1, 0),
	ZIndex = 47,
	Text = "STAGE 2: OBSIDIAN CAVERN",
	FontSize = 11,
	BgColor = P.CARD_BG,
	HoverBgColor = P.BTN_BRASS,
	BevelHi = P.SLATE_HI,
	BevelLo = P.SLATE_LO,
	TextColor = P.TEXT_MUTED,
})

-- Single Centered Chunky Raised Pixel-Art Start Expedition Button
local startBtn = PixelUI.CreateButton({
	Name = "StartExpeditionBtn",
	Parent = titleCard.root,
	Position = UIVector.new(0.5, 0, 0, 214),
	Size = Vector2.new(340, 50),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 46,
	Text = "[ START EXPEDITION ]",
	FontSize = 15,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

local readyStatusLabel = World.Spawn({
	Name = "ReadyStatusLabel",
	Parent = titleCard.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 276),
		Size = UIVector.fromPoints(460, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "SOLO DIVE — CLICK OR PRESS [ENTER]" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 12,
		Color = P.AMBER_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 46 },
})

-- Pixel-Art How to Dive Footer
local howToPanel = PixelUI.CreateFrame({
	Name = "HowToDivePanel",
	Parent = titleCard.root,
	Position = UIVector.new(0.5, 0, 0, 344),
	Size = Vector2.new(488, 70),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 45,
	FillColor = P.CARD_BG,
	FillOpacity = 0.90,
	OutlineWidth = 3,
	BevelWidth = 2,
	BevelHi = P.SLATE_HI,
	BevelLo = P.SLATE_LO,
})

World.Spawn({
	Name = "HowToDiveText",
	Parent = howToPanel.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(462, 54),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = {
		Text = "[E] Carry relics & light beacons  ·  [F] Helmet Light (reveals & attracts)\n[R] Resonance Pulse (stuns Sentinels)  ·  [G] Grapple (walls only)",
	},
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 600,
		Size = 12,
		Color = P.TEXT_SECONDARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 49 },
})

local function refreshStageSelector()
	if selectedLobbyStage > maxUnlockedStage then
		selectedLobbyStage = 1
	end
	local showSelector = maxUnlockedStage >= 2
	stageSelector.Visible = showSelector

	if showSelector then
		startBtn.root.UIRect = { Position = UIVector.new(0.5, 0, 0, 256) }
		readyStatusLabel.UIRect = { Position = UIVector.new(0.5, 0, 0, 314) }
	else
		startBtn.root.UIRect = { Position = UIVector.new(0.5, 0, 0, 214) }
		readyStatusLabel.UIRect = { Position = UIVector.new(0.5, 0, 0, 276) }
	end

	if selectedLobbyStage == 1 then
		stage1SelectBtn.setColors(P.BTN_TEAL, P.BTN_TEAL_HOVER, P.CYAN_HI, P.CYAN_LO, P.TEXT_PRIMARY)
		stage2SelectBtn.setColors(P.CARD_BG, P.BTN_BRASS, P.SLATE_HI, P.SLATE_LO, P.TEXT_MUTED)
		startBtn.setColors(P.BTN_TEAL, P.BTN_TEAL_HOVER, P.CYAN_HI, P.CYAN_LO, P.TEXT_PRIMARY)
	else
		stage1SelectBtn.setColors(P.CARD_BG, P.BTN_TEAL, P.SLATE_HI, P.SLATE_LO, P.TEXT_MUTED)
		stage2SelectBtn.setColors(P.BTN_BRASS, P.BTN_BRASS_HOVER, P.DANGER_HI, P.DANGER_LO, P.TEXT_PRIMARY)
		startBtn.setColors(P.BTN_BRASS, P.BTN_BRASS_HOVER, P.AMBER_HI, P.BRASS_LO, P.TEXT_PRIMARY)
	end

	if selectedLobbyStage == 2 and maxUnlockedStage >= 2 then
		startBtn.setText("[ ENTER STAGE 2: CAVERN ]")
		readyStatusLabel.UITextSource = { Text = "FIRST-PERSON HORROR — CLICK OR PRESS [ENTER]" }
	elseif lastPlayerCount <= 1 then
		startBtn.setText("[ START EXPEDITION ]")
		readyStatusLabel.UITextSource = { Text = "SOLO DIVE — CLICK OR PRESS [ENTER]" }
	else
		startBtn.setText(if playerReady then "[ READY ✓ ]" else "[ READY ]")
		if lastCountdown >= 0 then
			readyStatusLabel.UITextSource = {
				Text = string.format("CREW READY: %d / %d  ·  DEPARTING IN %ds", lastReadyCount, lastPlayerCount, math.ceil(lastCountdown)),
			}
		else
			readyStatusLabel.UITextSource = {
				Text = string.format("CREW READY: %d / %d  ·  CLICK OR PRESS [ENTER]", lastReadyCount, lastPlayerCount),
			}
		end
	end
end

stage1SelectBtn.onClick(function()
	selectedLobbyStage = 1
	refreshStageSelector()
end)

stage2SelectBtn.onClick(function()
	if maxUnlockedStage >= 2 then
		selectedLobbyStage = 2
		refreshStageSelector()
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
		reportModal.setVisible(false)
		print("[GlassTide] LobbyHUD: Report continue triggered")
		Net.Send(TideConfig.Net.LobbyAction, { action = "continue" })
	end
end

continueBtn.onClick(triggerReportContinue)

Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText then
		return
	end
	if inputName == "Enter" or inputName == "Space" then
		if LobbyHUD.IsTitleOpen() then
			triggerStartOrReady()
		elseif LobbyHUD.IsReportOpen() and not shopModalOpen then
			triggerReportContinue()
		end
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
	statLabels.shards.UITextSource = { Text = tostring(data.shards) }
	statLabels.runs.UITextSource = { Text = tostring(data.runsCompleted) }
	statLabels.best.UITextSource = { Text = tostring(data.bestHaul) }

	local count = 0
	if data.discQuartz then count += 1 end
	if data.discAstrolabe then count += 1 end
	if data.discHeart then count += 1 end
	if data.discAbyssal then count += 1 end
	statLabels.relics.UITextSource = { Text = string.format("%d / 4", count) }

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
