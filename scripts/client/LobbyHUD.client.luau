--!strict
-- Glass Tide (v1.0 M4) — Client Title Overlay (scenic archipelago camera), Modifier Banner,
-- 6s Expedition Report Modal, D7 per-player Museum trophy visibility, and shared input gate.
-- Note: UIVector.new uses (scaleX, scaleY, pointsX, pointsY).

local TideConfig = require("../shared/TideConfig")

local LobbyHUD = {}

-- Palette
local OBSIDIAN_BG = Color.fromRGB(13, 16, 20, 1)       -- #0D1014
local CARD_BG = Color.fromRGB(19, 25, 33, 1)
local CYAN_ACCENT = Color.fromRGB(56, 217, 200, 1)     -- #38D9C8
local AMBER_ACCENT = Color.fromRGB(245, 176, 65, 1)    -- #F5B041
local EXTRACT_ACCENT = Color.fromRGB(72, 229, 181, 1)  -- #48E5B5
local TEXT_PRIMARY = Color.fromRGB(242, 245, 249, 1)   -- #F2F5F9
local TEXT_SECONDARY = Color.fromRGB(200, 210, 223, 1) -- #C8D2DF
local TEXT_MUTED = Color.fromRGB(143, 160, 181, 1)     -- #8FA0B5

local currentMatchState: string = "LOBBY"
local inExpedition = false
local shopModalOpen = false
local playerReady = false
local scenicCam: Entity? = nil
local savedDefaultCam: Entity? = nil
local savedMouseBehavior: MouseBehavior? = nil
local modalInputLocked = false
local lastStartPressTime = -10.0

function LobbyHUD.IsTitleOpen(): boolean
	return currentMatchState == "LOBBY" and not inExpedition
end

function LobbyHUD.IsReportOpen(): boolean
	return currentMatchState == "REPORT"
end

local function isAnyModalOpen(): boolean
	return LobbyHUD.IsTitleOpen() or shopModalOpen or (LobbyHUD.IsReportOpen() and not shopModalOpen)
end

-- Ensures the mouse cursor is ALWAYS free & clickable whenever Title, Report, or Shop modal is open,
-- and prevents character movement behind UI overlays.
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
		-- Restore gameplay camera mouse mode if it was locked before the modal opened
		if savedMouseBehavior ~= nil then
			Input.MouseBehavior = savedMouseBehavior
		end
		savedMouseBehavior = nil
	end
end

function LobbyHUD.SetShopOpen(open: boolean)
	shopModalOpen = open
	syncModalInputState()
end

function LobbyHUD.IsShopOpen(): boolean
	return shopModalOpen
end

function LobbyHUD.IsGameplayBlocked(): boolean
	return LobbyHUD.IsTitleOpen() or shopModalOpen
end

-- Apply cursor unlock immediately on script startup while Title Overlay is visible
syncModalInputState()

-- Clean up any existing LobbyHUD on hot-reload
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
-- 2. Title Overlay (LOBBY)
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
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.56 },
	UIOrder = { ZIndex = 41 },
})

local titleCard = World.Spawn({
	Name = "TitleCard",
	Parent = titleOverlay,
	UIRect = {
		Position = UIVector.new(0.5, 0.5, 0, 32),
		Size = UIVector.fromPoints(520, 384),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.92 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.6, Opacity = 0.85 },
	UICornerRadii = { Radii = Insets.all(10) },
	UIOrder = { ZIndex = 42 },
})

World.Spawn({
	Name = "TitleAccentBar",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 0),
		Size = UIVector.fromPoints(480, 3),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = CYAN_ACCENT, Opacity = 0.95 },
})

World.Spawn({
	Name = "TitleHeading",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 24),
		Size = UIVector.fromPoints(480, 44),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "GLASS TIDE" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 36,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

World.Spawn({
	Name = "TitleSubtitle",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 72),
		Size = UIVector.fromPoints(480, 24),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "Descend on the Ebb. Return before the Third Bell." },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 600,
		Size = 14,
		Color = CYAN_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

-- Saved Stats Grid (Shards, Runs, Best Haul, Relics Discovered)
local statsPanel = World.Spawn({
	Name = "TitleStatsPanel",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 112),
		Size = UIVector.fromPoints(484, 72),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = CARD_BG, Opacity = 0.92 },
	UIBorder = { Color = Color.fromRGB(48, 59, 74, 1), Width = 1.0, Opacity = 0.9 },
	UICornerRadii = { Radii = Insets.all(7) },
})

local statLabels: { [string]: Entity } = {}
local statDefs = {
	{ key = "shards", title = "SHARDS", x = 16 },
	{ key = "runs", title = "RUNS", x = 136 },
	{ key = "best", title = "BEST HAUL", x = 248 },
	{ key = "relics", title = "RELICS", x = 374 },
}
for _, sd in statDefs do
	World.Spawn({
		Name = "StatTitle_" .. sd.key,
		Parent = statsPanel,
		UIRect = {
			Position = UIVector.new(0, 0, sd.x, 12),
			Size = UIVector.fromPoints(102, 16),
			AnchorPoint = Vector2.new(0, 0),
		},
		UITextSource = { Text = sd.title },
		UITextStyle = {
			FontFamily = "Montserrat",
			FontWeight = 700,
			Size = 11,
			Color = TEXT_MUTED,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
	})
	statLabels[sd.key] = World.Spawn({
		Name = "StatVal_" .. sd.key,
		Parent = statsPanel,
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
			Color = TEXT_PRIMARY,
			HAlign = "Center",
			VAlign = "Center",
			NoTranslate = true,
		},
	})
end

-- Start Expedition / Ready Button
local BTN_BG_IDLE = Color.fromRGB(22, 54, 58, 1)
local BTN_BG_HOVER = Color.fromRGB(32, 82, 86, 1)
local startBtn = World.Spawn({
	Name = "StartExpeditionBtn",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 204),
		Size = UIVector.fromPoints(320, 48),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = BTN_BG_IDLE, Opacity = 0.98 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.6, Opacity = 0.95 },
	UICornerRadii = { Radii = Insets.all(8) },
	UICursor = { Shape = "Pointer" },
	UIOrder = { ZIndex = 43 },
	UIButton = true,
})

local startBtnLabel = World.Spawn({
	Name = "StartExpeditionLabel",
	Parent = startBtn,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(300, 32),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "[ START EXPEDITION ]" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 15,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 44 },
})

local readyStatusLabel = World.Spawn({
	Name = "ReadyStatusLabel",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 260),
		Size = UIVector.fromPoints(460, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "SOLO DIVE — CLICK OR PRESS [ENTER]" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 12,
		Color = AMBER_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

-- How to Dive footer
local howToPanel = World.Spawn({
	Name = "HowToDivePanel",
	Parent = titleCard,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 294),
		Size = UIVector.fromPoints(484, 72),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = CARD_BG, Opacity = 0.85 },
	UICornerRadii = { Radii = Insets.all(6) },
})

World.Spawn({
	Name = "HowToDiveText",
	Parent = howToPanel,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(460, 56),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = {
		Text = "[E] Carry relics & light beacons  ·  [F] Lantern (reveals & attracts)\n[R] Resonance Pulse (stuns Sentinels)  ·  [G] Brass Grapple",
	},
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 600,
		Size = 12,
		Color = TEXT_SECONDARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local function triggerStartOrReady()
	if currentMatchState ~= "LOBBY" then
		return
	end
	local now = os.clock()
	if now - lastStartPressTime < 0.25 then
		return
	end
	lastStartPressTime = now
	print("[GlassTide] LobbyHUD: Start/Ready triggered -> sending LobbyAction(ready)")
	Net.Send(TideConfig.Net.LobbyAction, { action = "ready" })
end

startBtn:On(Component.UIButton.HoverChanged, function(hovered: boolean)
	startBtn.UIPanel = { Color = if hovered then BTN_BG_HOVER else BTN_BG_IDLE, Opacity = 0.98 }
end)

startBtn:On(Component.UIButton.Clicked, function()
	triggerStartOrReady()
end)

--------------------------------------------------------------------------------
-- 3. Top Modifier Banner (visible during EXPEDITION)
--------------------------------------------------------------------------------
local modBanner = World.Spawn({
	Name = "ModifierBanner",
	Parent = root,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 76),
		Size = UIVector.fromPoints(396, 26),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.80 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.0, Opacity = 0.65 },
	UICornerRadii = { Radii = Insets.all(5) },
	UIOrder = { ZIndex = 24 },
})

local modBannerLabel = World.Spawn({
	Name = "ModifierBannerLabel",
	Parent = modBanner,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(380, 20),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "CALM EBB  ·  STANDARD TIDE" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 11,
		Color = CYAN_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

--------------------------------------------------------------------------------
-- 4. Expedition Report Modal (6s between cycles; DockUpgradeBench remains accessible)
--------------------------------------------------------------------------------
local reportModal = World.Spawn({
	Name = "ExpeditionReportModal",
	Parent = root,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 0.5, 0, -24),
		Size = UIVector.fromPoints(440, 316),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.93 },
	UIBorder = { Color = AMBER_ACCENT, Width = 1.6, Opacity = 0.90 },
	UICornerRadii = { Radii = Insets.all(10) },
	UIOrder = { ZIndex = 44 },
})

World.Spawn({
	Name = "ReportTitle",
	Parent = reportModal,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 18),
		Size = UIVector.fromPoints(400, 30),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "EXPEDITION REPORT" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 20,
		Color = AMBER_ACCENT,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local reportModLabel = World.Spawn({
	Name = "ReportModLabel",
	Parent = reportModal,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 48),
		Size = UIVector.fromPoints(400, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "MODIFIER: CALM EBB" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 12,
		Color = TEXT_MUTED,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
})

local reportRows: { [string]: Entity } = {}
local reportRowDefs = {
	{ key = "relics", label = "RELICS DELIVERED", y = 82 },
	{ key = "beacons", label = "BEACONS LIT", y = 114 },
	{ key = "bonus", label = "MODIFIER BONUS", y = 146 },
	{ key = "earned", label = "SHARDS EARNED", y = 178 },
	{ key = "total", label = "TOTAL GLASS SHARDS", y = 210 },
}
for _, rd in reportRowDefs do
	World.Spawn({
		Name = "RepKey_" .. rd.key,
		Parent = reportModal,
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
			Color = TEXT_SECONDARY,
			HAlign = "Left",
			VAlign = "Center",
			NoTranslate = true,
		},
	})
	reportRows[rd.key] = World.Spawn({
		Name = "RepVal_" .. rd.key,
		Parent = reportModal,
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
			Color = if rd.key == "earned" then EXTRACT_ACCENT elseif rd.key == "total" then CYAN_ACCENT else TEXT_PRIMARY,
			HAlign = "Right",
			VAlign = "Center",
			NoTranslate = true,
		},
	})
end

local continueBtn = World.Spawn({
	Name = "ReportContinueBtn",
	Parent = reportModal,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -22),
		Size = UIVector.fromPoints(280, 40),
		AnchorPoint = Vector2.new(0.5, 1),
	},
	UIPanel = { Color = BTN_BG_IDLE, Opacity = 0.98 },
	UIBorder = { Color = CYAN_ACCENT, Width = 1.4, Opacity = 0.92 },
	UICornerRadii = { Radii = Insets.all(7) },
	UICursor = { Shape = "Pointer" },
	UIOrder = { ZIndex = 45 },
	UIButton = true,
})

local continueBtnLabel = World.Spawn({
	Name = "ReportContinueLabel",
	Parent = continueBtn,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(260, 26),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "[ CONTINUE ON DOCK ] (6s)" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 13,
		Color = TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 46 },
})

local function triggerReportContinue()
	if currentMatchState == "REPORT" then
		reportModal.Visible = false
		print("[GlassTide] LobbyHUD: Report continue triggered")
		Net.Send(TideConfig.Net.LobbyAction, { action = "continue" })
	end
end

continueBtn:On(Component.UIButton.HoverChanged, function(hovered: boolean)
	continueBtn.UIPanel = { Color = if hovered then BTN_BG_HOVER else BTN_BG_IDLE, Opacity = 0.98 }
end)

continueBtn:On(Component.UIButton.Clicked, function()
	triggerReportContinue()
end)

-- Keyboard shortcuts for Start/Ready (Title Overlay) and Continue (Report Modal)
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

-- Keep cursor unlocked while any modal (Title, Report, or Shop) is open even if another script resets it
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

-- Initialize trophies hidden locally until ProfileSync confirms unlocks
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
end)

Net.On(TideConfig.Net.MatchState, function(data)
	currentMatchState = data.state
	inExpedition = data.inExpedition
	playerReady = data.playerReady

	local showTitle = LobbyHUD.IsTitleOpen()
	titleOverlay.Visible = showTitle
	setScenicCamera(showTitle)
	syncModalInputState()

	if showTitle then
		if data.playerCount <= 1 then
			startBtnLabel.UITextSource = { Text = "[ START EXPEDITION ]" }
			readyStatusLabel.UITextSource = { Text = "SOLO DIVE — CLICK OR PRESS [ENTER]" }
		else
			startBtnLabel.UITextSource = { Text = if playerReady then "[ READY ✓ ]" else "[ READY ]" }
			if data.countdown >= 0 then
				readyStatusLabel.UITextSource = {
					Text = string.format("CREW READY: %d / %d  ·  DEPARTING IN %ds", data.readyCount, data.playerCount, math.ceil(data.countdown)),
				}
			else
				readyStatusLabel.UITextSource = {
					Text = string.format("CREW READY: %d / %d  ·  CLICK OR PRESS [ENTER]", data.readyCount, data.playerCount),
				}
			end
		end
	end

	local showMod = (currentMatchState == "EXPEDITION")
	modBanner.Visible = showMod
	if showMod then
		local col = if data.modifierId == "FlashSurge"
			then AMBER_ACCENT
			elseif data.modifierId == "MurkyTide" then Color.fromRGB(130, 198, 224, 1)
			else CYAN_ACCENT
		modBanner.UIBorder = { Color = col, Width = 1.0, Opacity = 0.72 }
		modBannerLabel.UITextStyle = { Color = col }
		modBannerLabel.UITextSource = { Text = string.format("%s  ·  %s", data.modifierLabel, data.modifierDesc) }
	end

	if currentMatchState ~= "REPORT" then
		reportModal.Visible = false
	end
end)

Net.On(TideConfig.Net.ReportSync, function(data)
	reportModLabel.UITextSource = { Text = "MODIFIER: " .. tostring(data.modifierLabel) }
	reportRows.relics.UITextSource = { Text = tostring(data.relics) }
	reportRows.beacons.UITextSource = { Text = tostring(data.beacons) }
	reportRows.bonus.UITextSource = { Text = "+" .. tostring(data.modifierBonus) }
	reportRows.earned.UITextSource = { Text = "+" .. tostring(data.shardsEarned) }
	reportRows.total.UITextSource = { Text = tostring(data.totalShards) }
	continueBtnLabel.UITextSource = { Text = string.format("[ CONTINUE ON DOCK ] (%ds)", math.max(0, data.countdown)) }
	if currentMatchState == "REPORT" and not shopModalOpen then
		reportModal.Visible = true
		syncModalInputState()
	end
end)

return LobbyHUD
