--!strict
-- Glass Tide (v1.2.0) — Stage 2 Client HUD, Pickaxe & Interact Bindings,
-- Stage 2 Objective Tracker, Dock Portal Prompt, and Stage 2 Cleared Pixel-Art Overlay.
-- 100% Pixel-Art (CornerRadius = 0), 100% English, 100% isolated from Stage 1 HUD!

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")
local PixelUI = require("./PixelUI.client")
local PixelIcons = require("./PixelIcons.client")

local Stage2HUD = {}
local P = PixelUI.Palette
local WHITE = Color.new(1, 1, 1, 1)
local HORROR_BG = Color.fromRGB(0x05, 0x05, 0x07, 255)
local HORROR_RED_HI = Color.fromRGB(0xFF, 0x1C, 0x1C, 255)
local HORROR_RED_LO = Color.fromRGB(0x8B, 0x0E, 0x14, 255)

local currentStage = "STAGE_1"
local s2Phase = "MINE_CRYSTALS"
local s2CartCount = 0
local s2CarryingKind = ""
local s2ChaseActive = false
local s2ToolsLocked = false
local s2LightCycle = "CAVERN_LIT"
local s2LightRemaining = 20
local clearedOpen = false
local sprinting = false
local mouseUnlocked = false
local portalUnlocked = false
local portalDelivered = 0
local portalRequired = #TideConfig.RELIC_SPECS
local stageListeners: { (inStage2: boolean) -> () } = {}

local glitchTimer = 0.0
local glitchClock = 0.0
local jumpscareTimer = 0.0
local jumpscareClock = 0.0
local eyesTimer = 0.0
local eyesIndex = 0
local baseFovY: number? = nil
local fovOverridden = false
local lastCamPunchApplied = false

function Stage2HUD.IsStage2(): boolean
	return currentStage == "STAGE_2"
end

function Stage2HUD.IsChaseActive(): boolean
	return currentStage == "STAGE_2" and s2ChaseActive and not clearedOpen
end

function Stage2HUD.IsToolsLocked(): boolean
	return currentStage == "STAGE_2" and s2ToolsLocked
end

function Stage2HUD.IsMouseUnlocked(): boolean
	return mouseUnlocked
end

function Stage2HUD.SetMouseUnlocked(unlocked: boolean)
	mouseUnlocked = unlocked
end

function Stage2HUD.GetGlitchRemaining(): number
	return glitchTimer
end

function Stage2HUD.IsClearedOpen(): boolean
	return clearedOpen
end

function Stage2HUD.OnStageChanged(fn: (inStage2: boolean) -> ())
	table.insert(stageListeners, fn)
end

local existing = World.FindDescendant("GlassTideStage2HUD")
if existing and existing:IsAlive() then
	existing:Destroy()
end

local root = World.Spawn({
	Name = "GlassTideStage2HUD",
	UIRoot = true,
	UIScreenInsets = { Mode = "TopbarSafeInsets" },
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 23 },
})

--------------------------------------------------------------------------------
-- 1. Compact Pixel-Art Top-Center Stage 2 Objective Tracker (490 x 48)
--------------------------------------------------------------------------------
local objPanel = PixelUI.CreateFrame({
	Name = "Stage2ObjectivePanel",
	Parent = root,
	Visible = false,
	Position = UIVector.new(0.5, 0, 0, 12),
	Size = Vector2.new(548, 52),
	AnchorPoint = Vector2.new(0.5, 0),
	ZIndex = 24,
	FillColor = HORROR_BG,
	FillOpacity = 0.96,
	OutlineWidth = 3,
	BevelWidth = 2,
	BevelHi = HORROR_RED_HI,
	BevelLo = HORROR_RED_LO,
	Rivets = true,
	RivetColor = HORROR_RED_HI,
})

local objEyesLeft = World.Spawn({
	Name = "Stage2HorrorEyesL",
	Parent = objPanel.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 14, 0),
		Size = UIVector.fromPoints(50, 18),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIImage = { Asset = PixelIcons.GetAsset("hud_eyes_0"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 28 },
})

local objEyesRight = World.Spawn({
	Name = "Stage2HorrorEyesR",
	Parent = objPanel.root,
	UIRect = {
		Position = UIVector.new(1, 0.5, -14, 0),
		Size = UIVector.fromPoints(50, 18),
		AnchorPoint = Vector2.new(1, 0.5),
	},
	UIImage = { Asset = PixelIcons.GetAsset("hud_eyes_0"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 28 },
})

local objHeader = World.Spawn({
	Name = "Stage2Header",
	Parent = objPanel.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 6),
		Size = UIVector.fromPoints(410, 14),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "STAGE 2 · LIGHTS ON 00:20" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = HORROR_RED_HI,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 27 },
})

local objText = World.Spawn({
	Name = "Stage2ObjText",
	Parent = objPanel.root,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 23),
		Size = UIVector.fromPoints(420, 20),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UITextSource = { Text = "MINE WALL CRYSTALS & LOAD MINECART (0 / 10)" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 800,
		Size = 12,
		Color = P.TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 27 },
})

-- Fullscreen 10s Red Glitch Overlay (static chromatic tear strips — click-through)
local oldGlitch = World.FindDescendant("GlassTideGlitchOverlay")
if oldGlitch and oldGlitch:IsAlive() then oldGlitch:Destroy() end
local glitchRoot = World.Spawn({
	Name = "GlassTideGlitchOverlay",
	UIRoot = true,
	UIScreenInsets = { Mode = "None" },
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIOrder = { ZIndex = 60 },
})
glitchRoot.Visible = false

local glitchWash = World.Spawn({
	Name = "GlitchRedWash",
	Parent = glitchRoot,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = HORROR_RED_HI, Opacity = 0.22 },
	UIOrder = { ZIndex = 60 },
})

local glitchBars: { Entity } = {}
for i = 1, 14 do
	local col = if i % 3 == 0 then HORROR_BG elseif i % 2 == 0 then HORROR_RED_HI else HORROR_RED_LO
	local bar = World.Spawn({
		Name = "GlitchBar_" .. tostring(i),
		Parent = glitchRoot,
		UIRect = { Position = UIVector.fromScale(0, (i - 1) / 14), Size = UIVector.fromScale(1, 0.04), AnchorPoint = Vector2.new(0, 0) },
		UIPanel = { Color = col, Opacity = 0.62 },
		UIOrder = { ZIndex = 61 },
	})
	table.insert(glitchBars, bar)
end

-- Fullscreen Pixel-Art Jumpscare Overlay (0.75s violent flash when caught by a Shadow Stalker!)
local oldJump = World.FindDescendant("GlassTideJumpscareOverlay")
if oldJump and oldJump:IsAlive() then oldJump:Destroy() end
local jumpscareRoot = World.Spawn({
	Name = "GlassTideJumpscareOverlay",
	UIRoot = true,
	UIScreenInsets = { Mode = "None" },
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIOrder = { ZIndex = 90 },
})
jumpscareRoot.Visible = false

World.Spawn({
	Name = "JumpscareBlackBg",
	Parent = jumpscareRoot,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = HORROR_BG, Opacity = 1.0 },
	UIOrder = { ZIndex = 90 },
})

local jumpscareImg = World.Spawn({
	Name = "JumpscareFace",
	Parent = jumpscareRoot,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromScale(1.08, 1.08), AnchorPoint = Vector2.new(0.5, 0.5) },
	UIImage = { Asset = PixelIcons.GetAsset("jumpscare_stalker"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Stretch" },
	UIOrder = { ZIndex = 91 },
})

--------------------------------------------------------------------------------
-- 2. Bottom-Center Stage 2 & Dock Portal Contextual Prompt
--------------------------------------------------------------------------------
local s2Prompt = PixelUI.CreateFrame({
	Name = "Stage2PromptPanel",
	Parent = root,
	Visible = false,
	Position = UIVector.new(0.5, 1, 0, -18),
	Size = Vector2.new(348, 38),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 24,
	FillColor = HORROR_BG,
	FillOpacity = 0.95,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = HORROR_RED_HI,
	BevelLo = HORROR_RED_LO,
})

local s2PromptLabel = World.Spawn({
	Name = "Stage2PromptText",
	Parent = s2Prompt.root,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(330, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UITextSource = { Text = "[E] / LMB  MINE WALL CRYSTAL" },
	UITextStyle = {
		FontFamily = "Montserrat",
		FontWeight = 700,
		Size = 12,
		Color = P.TEXT_PRIMARY,
		HAlign = "Center",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 27 },
})

-- Tiny unobtrusive Stage 2 FPS Mouse Lock Toggle Hint (bottom-left above Shards)
local cursorHintPanel = PixelUI.CreateFrame({
	Name = "Stage2CursorHint",
	Parent = root,
	Visible = false,
	Position = UIVector.new(0, 1, 16, -68),
	Size = Vector2.new(138, 24),
	AnchorPoint = Vector2.new(0, 1),
	ZIndex = 22,
	FillColor = HORROR_BG,
	FillOpacity = 0.88,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = HORROR_RED_LO,
	BevelLo = HORROR_RED_LO,
})
local cursorHintLabel = World.Spawn({
	Name = "Stage2CursorHintText",
	Parent = cursorHintPanel.root,
	UIRect = { Position = UIVector.fromScale(0.5, 0.5), Size = UIVector.fromPoints(126, 16), AnchorPoint = Vector2.new(0.5, 0.5) },
	UITextSource = { Text = "[ALT] CURSOR" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 700, Size = 10, Color = P.TEXT_SECONDARY, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 26 },
})

--------------------------------------------------------------------------------
-- 3. Pixel-Art "STAGE 2 CLEARED — STAGE 3 COMING SOON" Overlay
--------------------------------------------------------------------------------
local clearBackdrop = World.Spawn({
	Name = "Stage2ClearedBackdrop",
	Parent = root,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = P.BG, Opacity = 0.78 },
	UIOrder = { ZIndex = 44 },
})

local clearCard = PixelUI.CreateFrame({
	Name = "Stage2ClearedCard",
	Parent = clearBackdrop,
	Visible = true,
	Position = UIVector.fromScale(0.5, 0.5),
	Size = Vector2.new(520, 310),
	AnchorPoint = Vector2.new(0.5, 0.5),
	ZIndex = 45,
	FillColor = P.BG,
	FillOpacity = 0.96,
	OutlineWidth = 4,
	BevelWidth = 3,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	Rivets = true,
	RivetColor = P.BRASS_HI,
})

World.Spawn({
	Name = "ClearShardIcon",
	Parent = clearCard.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 24), Size = UIVector.fromPoints(34, 34), AnchorPoint = Vector2.new(0.5, 0) },
	UIImage = { Asset = PixelIcons.GetAsset("icon_shard"), Color = WHITE, Opacity = 1 },
	UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" },
	UIOrder = { ZIndex = 48 },
})

World.Spawn({
	Name = "ClearHeading",
	Parent = clearCard.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 68), Size = UIVector.fromPoints(480, 34), AnchorPoint = Vector2.new(0.5, 0) },
	UITextSource = { Text = "STAGE 2 CLEARED" },
	UITextStyle = { FontFamily = "Montserrat", FontWeight = 800, Size = 28, Color = P.TEXT_PRIMARY, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 48 },
})

World.Spawn({
	Name = "ClearSubheading",
	Parent = clearCard.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 108), Size = UIVector.fromPoints(480, 24), AnchorPoint = Vector2.new(0.5, 0) },
	UITextSource = { Text = "STAGE 3 COMING SOON" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 700, Size = 15, Color = P.AMBER_HI, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 48 },
})

local clearBonusLabel = World.Spawn({
	Name = "ClearBonusLabel",
	Parent = clearCard.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 150), Size = UIVector.fromPoints(460, 28), AnchorPoint = Vector2.new(0.5, 0) },
	UITextSource = { Text = "+250 GLASS SHARDS  ·  SAVED TO CLOUD" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 700, Size = 14, Color = P.EXTRACT_HI, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 48 },
})

local clearTotalLabel = World.Spawn({
	Name = "ClearTotalLabel",
	Parent = clearCard.root,
	UIRect = { Position = UIVector.new(0.5, 0, 0, 182), Size = UIVector.fromPoints(460, 22), AnchorPoint = Vector2.new(0.5, 0) },
	UITextSource = { Text = "TOTAL SHARDS: 250" },
	UITextStyle = { FontFamily = "RobotoMono", FontWeight = 600, Size = 13, Color = P.TEXT_SECONDARY, HAlign = "Center", VAlign = "Center", NoTranslate = true },
	UIOrder = { ZIndex = 48 },
})

local returnDockBtn = PixelUI.CreateButton({
	Name = "ReturnToDockBtn",
	Parent = clearCard.root,
	Position = UIVector.new(0.5, 1, 0, -28),
	Size = Vector2.new(310, 50),
	AnchorPoint = Vector2.new(0.5, 1),
	ZIndex = 48,
	Text = "[ RETURN TO KEEPER'S DOCK ]",
	FontSize = 14,
	BgColor = P.BTN_TEAL,
	HoverBgColor = P.BTN_TEAL_HOVER,
	BevelHi = P.CYAN_HI,
	BevelLo = P.CYAN_LO,
	TextColor = P.TEXT_PRIMARY,
})

returnDockBtn.onClick(function()
	clearedOpen = false
	clearBackdrop.Visible = false
	LobbyHUD.SetStage2ClearedOpen(false)
	Net.Send(TideConfig.Net.StageRequest, { action = "return_stage1" })
end)

--------------------------------------------------------------------------------
-- Proximity Prompts (Stage 2 objectives + Stage 1 DockStage2Portal)
--------------------------------------------------------------------------------
local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local nearDockPortal = false

task.spawn(function()
	while true do
		task.wait(0.1)
		local lp = Players.Local
		local av = lp and lp.Avatar
		local pos = if av and av:IsAlive() then av.Position else nil

		if not pos or LobbyHUD.IsTitleOpen() or LobbyHUD.IsShopOpen() or clearedOpen then
			nearDockPortal = false
			s2Prompt.setVisible(false)
			continue
		end

		if currentStage == "STAGE_1" then
			local portal = World.FindDescendant(TideConfig.DOCK_STAGE2_PORTAL_NAME)
			if portal and portal:IsAlive() and portal.Position and distance3(pos, portal.Position) <= 9.5 then
				if portalUnlocked then
					nearDockPortal = true
					s2Prompt.setAccent(P.CYAN_HI, P.CYAN_LO)
					s2PromptLabel.UITextSource = { Text = "[E] ENTER STAGE 2: OBSIDIAN CAVERN" }
					s2PromptLabel.UITextStyle = { Color = P.CYAN_HI }
				else
					nearDockPortal = false
					s2Prompt.setAccent(HORROR_RED_HI, HORROR_RED_LO)
					s2PromptLabel.UITextSource = { Text = string.format("PORTAL LOCK: %d / %d CRYSTALS", portalDelivered, portalRequired) }
					s2PromptLabel.UITextStyle = { Color = HORROR_RED_HI }
				end
				s2Prompt.setVisible(true)
			else
				nearDockPortal = false
				s2Prompt.setVisible(false)
			end
		else
			nearDockPortal = false
			local promptStr: string? = nil
			local accentHi, accentLo = P.CYAN_HI, P.CYAN_LO

			if s2CarryingKind == "RawCrystal" then
				local cart = World.FindDescendant("CavernMinecart")
				if cart and cart.Position and distance3(pos, cart.Position) <= 10.5 then
					promptStr = "[E] DEPOSIT CRYSTAL IN MINECART"
				else
					promptStr = "CARRYING RAW CRYSTAL · [Q] DROP"
					accentHi, accentLo = P.AMBER_HI, P.AMBER_LO
				end
			elseif s2CarryingKind == "DoorKey" then
				local gate = World.FindDescendant("CavernExitGate")
				if gate and gate.Position and distance3(pos, gate.Position) <= 11.0 then
					promptStr = "[E] UNLOCK CAVERN GATE"
					accentHi, accentLo = P.DANGER_HI, P.DANGER_LO
				else
					promptStr = "CARRYING DOOR KEY CRYSTAL · [Q] DROP"
					accentHi, accentLo = P.AMBER_HI, P.AMBER_LO
				end
			elseif s2Phase == "MINE_CRYSTALS" then
				for _, cname in TideConfig.STAGE2_WALL_CRYSTALS do
					local c = World.FindDescendant(cname)
					if c and c:IsAlive() and c.Visible and c.Position and distance3(pos, c.Position) <= 9.8 then
						promptStr = "[E] / LMB  MINE WALL CRYSTAL"
						break
					end
				end
			elseif s2Phase == "SMELT_CRYSTALS" then
				local sm = World.FindDescendant("CavernSmelter")
				if sm and sm.Position and distance3(pos, sm.Position) <= 11.0 then
					promptStr = "[E] HEAT CRYSTALS IN SMELTER"
					accentHi, accentLo = P.AMBER_HI, P.AMBER_LO
				end
			elseif s2Phase == "POUR_MOLD" then
				local md = World.FindDescendant("CavernMoldVessel")
				if md and md.Position and distance3(pos, md.Position) <= 10.5 then
					promptStr = "[E] POUR MOLTEN LAVA INTO MOLD"
					accentHi, accentLo = P.AMBER_HI, P.AMBER_LO
				end
			elseif s2Phase == "UNLOCK_GATE" then
				local dk = World.FindDescendant("CavernDoorKey")
				if dk and dk:IsAlive() and dk.Visible and dk.Position and distance3(pos, dk.Position) <= 10.0 then
					promptStr = "[E] PICK UP FORGED KEY CRYSTAL"
					accentHi, accentLo = P.EXTRACT_HI, P.EXTRACT_LO
				end
			end

			if promptStr == nil and s2Phase ~= "ESCAPE_CHASE" and s2Phase ~= "CLEARED" then
				local gate = World.FindDescendant("CavernExitGate")
				if gate and gate.Position and distance3(pos, gate.Position) <= 13.5 then
					promptStr = "LOCKED — COLLECT ALL 10 CRYSTALS & FORGE KEY"
					accentHi, accentLo = HORROR_RED_HI, HORROR_RED_LO
				end
			end

			if promptStr then
				s2Prompt.setAccent(accentHi, accentLo)
				s2PromptLabel.UITextSource = { Text = promptStr :: string }
				s2PromptLabel.UITextStyle = { Color = accentHi }
				s2Prompt.setVisible(true)
			else
				s2Prompt.setVisible(false)
			end
		end
	end
end)

--------------------------------------------------------------------------------
-- Network Listeners & Input Bindings
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.PortalLockState, function(data)
	portalUnlocked = data.unlocked == true
	portalDelivered = data.delivered or 0
	portalRequired = data.required or #TideConfig.RELIC_SPECS
end)

Net.On(TideConfig.Net.StageState, function(data)
	currentStage = data.stage
	local in2 = (currentStage == "STAGE_2")
	objPanel.setVisible(in2 and not clearedOpen)
	cursorHintPanel.setVisible(in2 and not clearedOpen)
	if not in2 then
		mouseUnlocked = false
		s2ChaseActive = false
		s2ToolsLocked = false
		glitchTimer = 0
		jumpscareTimer = 0
		glitchRoot.Visible = false
		jumpscareRoot.Visible = false
		if Input.MouseBehavior ~= "Default" then
			Input.MouseBehavior = "Default"
		end
		if Input.MouseCursor ~= "Arrow" then
			Input.MouseCursor = "Auto"
		end
		if sprinting then
			sprinting = false
			Net.Send(TideConfig.Net.SprintState, { sprinting = false })
		end
		clearedOpen = false
		clearBackdrop.Visible = false
		LobbyHUD.SetStage2ClearedOpen(false)
	else
		mouseUnlocked = false
		cursorHintLabel.UITextSource = { Text = "[ALT] CURSOR" }
		Input.MouseBehavior = "LockCenter"
		Input.MouseCursor = "Hidden"
		print("[GlassTide] Stage 2 FPS Mouse LOCKED (LockCenter + Hidden) — press [ALT] to toggle")
	end
	for _, fn in stageListeners do
		fn(in2)
	end
end)

Net.On(TideConfig.Net.Stage2State, function(data)
	s2Phase = data.phase
	s2CartCount = data.cartCount
	s2CarryingKind = data.carryingKind
	s2ChaseActive = data.chaseActive == true
	s2ToolsLocked = data.toolsLocked == true
	s2LightCycle = data.lightCycle or "CAVERN_LIT"
	local rem: number = if type(data.lightRemaining) == "number" then data.lightRemaining else 0
	s2LightRemaining = math.max(0, math.floor(rem + 0.5))

	local mins = math.floor(s2LightRemaining / 60)
	local secs = s2LightRemaining % 60
	local clockStr = string.format("%02d:%02d", mins, secs)

	objText.UITextSource = { Text = data.objective }
	if s2ChaseActive then
		objPanel.setFillColor(HORROR_BG, 0.98)
		objPanel.setAccent(HORROR_RED_HI, HORROR_RED_LO, HORROR_RED_HI)
		objHeader.UITextSource = { Text = "THE SHADOWS CANNOT BE STOPPED — SPRINT [SHIFT]!" }
		objHeader.UITextStyle = { Color = HORROR_RED_HI }
		objText.UITextStyle = { Color = HORROR_RED_HI }
	elseif s2LightCycle == "CAVERN_BLACKOUT" then
		objPanel.setFillColor(HORROR_BG, 0.98)
		objPanel.setAccent(HORROR_RED_HI, HORROR_RED_LO, HORROR_RED_HI)
		objHeader.UITextSource = { Text = string.format("BLACKOUT %s — HIDE BEHIND CRATES!", clockStr) }
		objHeader.UITextStyle = { Color = HORROR_RED_HI }
		objText.UITextStyle = { Color = P.TEXT_PRIMARY }
	else
		objPanel.setFillColor(HORROR_BG, 0.95)
		objPanel.setAccent(HORROR_RED_LO, HORROR_RED_LO, HORROR_RED_HI)
		objHeader.UITextSource = { Text = string.format("STAGE 2 · LIGHTS ON %s · %d/%d", clockStr, s2CartCount, data.cartRequired) }
		objHeader.UITextStyle = { Color = HORROR_RED_HI }
		objText.UITextStyle = { Color = P.TEXT_PRIMARY }
	end
	objPanel.setVisible(currentStage == "STAGE_2" and not clearedOpen)
end)

Net.On(TideConfig.Net.Stage2Glitch, function(data)
	glitchTimer = math.max(glitchTimer, data.duration or 10.0)
	glitchClock = 0.0
	glitchRoot.Visible = true
	-- Spawn blood-red reflected pulse beam back toward the player!
	local av = Players.Local and Players.Local.Avatar
	if av and av:IsAlive() and av.Position then
		local fromPos = Vector3.new(data.fromX, data.fromY, data.fromZ)
		local toPos = av.Position + Vector3.new(0, 1.4, 0)
		local delta = toPos - fromPos
		local len = math.max(0.5, delta.Magnitude)
		local beam = World.Spawn({
			Name = "ReflectedRedPulse",
			Shape = "Box",
			Size = Vector3.new(0.42, 0.42, len),
			Position = (fromPos + toPos) * 0.5,
			Rotation = Rotation.lookAt(delta / len, Vector3.YAxis),
			Anchored = true,
			Trigger = true,
			ShadowOff = true,
			Color = HORROR_RED_HI,
			Material = "StalkerRedEye",
		})
		task.spawn(function()
			task.wait(0.32)
			if beam:IsAlive() then beam:Destroy() end
		end)
	end
	print(string.format("[GlassTide] Client RED GLITCH + CAMERA CONTORTION ACTIVE (%.1fs)!", glitchTimer))
end)

Net.On(TideConfig.Net.Stage2Jumpscare, function(data)
	jumpscareTimer = math.max(0.5, data.duration or 0.75)
	jumpscareClock = 0.0
	glitchTimer = 0.0
	glitchRoot.Visible = false
	jumpscareRoot.Visible = true
	print(string.format("[GlassTide] Client JUMPSCARE triggered (%.2fs)!", jumpscareTimer))
end)

Net.On(TideConfig.Net.Stage2Cleared, function(data)
	clearedOpen = true
	s2ChaseActive = false
	s2ToolsLocked = false
	glitchTimer = 0.0
	jumpscareTimer = 0.0
	glitchRoot.Visible = false
	jumpscareRoot.Visible = false
	objPanel.setVisible(false)
	s2Prompt.setVisible(false)
	clearBonusLabel.UITextSource = { Text = string.format("+%d GLASS SHARDS  ·  SAVED TO CLOUD", data.bonusShards) }
	clearTotalLabel.UITextSource = { Text = string.format("TOTAL SHARDS: %d", data.totalShards) }
	clearBackdrop.Visible = true
	LobbyHUD.SetStage2ClearedOpen(true)
	print(string.format("[GlassTide] Client displaying STAGE 2 CLEARED overlay (+%d Shards, total=%d)", data.bonusShards, data.totalShards))
end)

local EYE_SEQUENCE = { 0, 0, 3, 0, 4, 1, 2, 0, 1, 2 }

function Stage2HUD.UpdateFX(dt: number)
	-- 0. Maintain Stage 2 True FPS Mouse Lock (unless [Alt]/[Tab] unlocked or modal open)
	if currentStage == "STAGE_2" and not clearedOpen and not LobbyHUD.IsGameplayBlocked() then
		cursorHintPanel.setVisible(true)
		if mouseUnlocked then
			if Input.MouseBehavior ~= "Default" then Input.MouseBehavior = "Default" end
			if Input.MouseCursor ~= "Arrow" then Input.MouseCursor = "Arrow" end
		else
			if Input.MouseBehavior ~= "LockCenter" then Input.MouseBehavior = "LockCenter" end
			if Input.MouseCursor ~= "Hidden" then Input.MouseCursor = "Hidden" end
		end
	else
		cursorHintPanel.setVisible(false)
	end

	-- 1. Animate blinking/glancing crimson monster eyes on Stage 2 Horror HUD
	if currentStage == "STAGE_2" and not clearedOpen then
		eyesTimer += dt
		local speed = if s2ChaseActive then 0.22 elseif s2LightCycle == "CAVERN_BLACKOUT" then 0.34 else 0.65
		if eyesTimer >= speed then
			eyesTimer = 0.0
			eyesIndex = (eyesIndex % #EYE_SEQUENCE) + 1
			local variant = EYE_SEQUENCE[eyesIndex]
			local asset = PixelIcons.GetAsset("hud_eyes_" .. tostring(variant))
			if objEyesLeft:IsAlive() then
				objEyesLeft.UIImage = { Asset = asset, Color = WHITE, Opacity = 1 }
			end
			if objEyesRight:IsAlive() then
				objEyesRight.UIImage = { Asset = asset, Color = WHITE, Opacity = 1 }
			end
		end
	end

	local cam = World.Viewport.Camera
	if cam and cam:IsAlive() and cam.CameraLens ~= nil then
		if baseFovY == nil then
			baseFovY = cam.CameraLens.FovY
		end
	end

	-- 2. Fullscreen Jumpscare flash + violent shake
	if jumpscareTimer > 0 then
		jumpscareTimer = math.max(0, jumpscareTimer - dt)
		jumpscareClock += dt
		local sx = math.sin(jumpscareClock * 95.0) * 18.0
		local sy = math.cos(jumpscareClock * 112.0) * 14.0
		if jumpscareImg:IsAlive() then
			jumpscareImg.UIRect = { Position = UIVector.new(0.5, 0.5, sx, sy) }
		end
		if cam and cam:IsAlive() and cam.CameraOrbit ~= nil then
			cam.CameraOrbit = {
				Punch = Vector3.new(math.sin(jumpscareClock * 80) * 0.14, math.cos(jumpscareClock * 70) * 0.14, 0.24),
				PunchOffset = Vector3.new(math.sin(jumpscareClock * 90) * 0.28, math.cos(jumpscareClock * 85) * 0.22, 0),
			}
			lastCamPunchApplied = true
		end
		if jumpscareTimer <= 0 then
			jumpscareRoot.Visible = false
		end
	end

	-- 3. 10-Second Red Glitch + Camera Contortion
	if glitchTimer > 0 then
		glitchTimer = math.max(0, glitchTimer - dt)
		glitchClock += dt
		glitchRoot.Visible = true
		local intensity = math.clamp(glitchTimer / 2.0, 0.25, 1.0)
		local washOp = (0.10 + 0.16 * math.abs(math.sin(glitchClock * 14.0))) * intensity
		glitchWash.UIPanel = { Color = HORROR_RED_HI, Opacity = washOp }
		for idx, bar in glitchBars do
			if bar:IsAlive() then
				local seed = math.floor(glitchClock * 20.0) + idx * 17
				local show = (seed % 3 == 0)
				bar.Visible = show
				if show then
					local yPos = ((seed * 37) % 100) / 100.0
					local h = 0.015 + ((seed * 13) % 5) * 0.012
					local xOff = (((seed * 29) % 40) - 20)
					bar.UIRect = { Position = UIVector.new(0, yPos, xOff, 0), Size = UIVector.fromScale(1.06, h) }
					bar.UIPanel = { Color = if idx % 3 == 0 then HORROR_BG else HORROR_RED_HI, Opacity = (0.45 + ((seed % 4) * 0.12)) * intensity }
				end
			end
		end
		if cam and cam:IsAlive() and cam.CameraOrbit ~= nil then
			local roll = math.sin(glitchClock * 7.5) * 0.24 * intensity -- ~±14 deg Dutch-angle contortion!
			local pitchWob = math.cos(glitchClock * 11.2) * 0.09 * intensity
			local yawJit = math.sin(glitchClock * 19.3) * 0.06 * intensity
			cam.CameraOrbit = {
				Punch = Vector3.new(pitchWob, yawJit, roll),
				PunchOffset = Vector3.new(math.sin(glitchClock * 27.0) * 0.18 * intensity, math.cos(glitchClock * 23.0) * 0.14 * intensity, 0),
			}
			lastCamPunchApplied = true
		end
		if glitchTimer <= 0 then
			glitchRoot.Visible = false
			print("[GlassTide] Client RED GLITCH ended -> camera cleanly restored")
		end
	elseif jumpscareTimer <= 0 and lastCamPunchApplied then
		lastCamPunchApplied = false
		if cam and cam:IsAlive() and cam.CameraOrbit ~= nil then
			cam.CameraOrbit = { Punch = Vector3.Zero, PunchOffset = Vector3.Zero }
		end
	end

	-- 4. Smooth FOV (Sprint +5 deg, Glitch ±8 deg pulse)
	if cam and cam:IsAlive() and cam.CameraLens ~= nil and baseFovY ~= nil then
		local base = baseFovY :: number
		local deltaDeg = 0.0
		if sprinting and currentStage == "STAGE_2" then
			deltaDeg += 5.0
		end
		if glitchTimer > 0 then
			deltaDeg += math.sin(glitchClock * 9.0) * 8.0
		end
		if math.abs(deltaDeg) > 0.05 then
			cam.CameraLens = { FovY = base + math.rad(deltaDeg) }
			fovOverridden = true
		elseif fovOverridden then
			cam.CameraLens = { FovY = base }
			fovOverridden = false
		end
	end
end

Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText or LobbyHUD.IsGameplayBlocked() then
		return
	end
	if currentStage == "STAGE_1" then
		if inputName == "E" and nearDockPortal then
			Net.Send(TideConfig.Net.StageRequest, { action = "enter_stage2_portal" })
		elseif inputName == "LeftShift" or inputName == "RightShift" then
			if not sprinting then
				sprinting = true
				Net.Send(TideConfig.Net.SprintState, { sprinting = true })
			end
		end
		return
	end
	if inputName == "LeftAlt" or inputName == "RightAlt" or inputName == "Tab" then
		mouseUnlocked = not mouseUnlocked
		cursorHintLabel.UITextSource = { Text = if mouseUnlocked then "[ALT] LOCK FPS" else "[ALT] CURSOR" }
		if mouseUnlocked then
			Input.MouseBehavior = "Default"
			Input.MouseCursor = "Arrow"
		else
			Input.MouseBehavior = "LockCenter"
			Input.MouseCursor = "Hidden"
		end
		print(string.format("[GlassTide] Stage 2 FPS Mouse %s", if mouseUnlocked then "UNLOCKED (cursor free)" else "LOCKED (FPS look)"))
	elseif inputName == "LeftShift" or inputName == "RightShift" then
		if not sprinting then
			sprinting = true
			Net.Send(TideConfig.Net.SprintState, { sprinting = true })
		end
	elseif inputName == "MouseLeft" then
		Net.Send(TideConfig.Net.Stage2Action, { action = "mine" })
	elseif inputName == "E" then
		Net.Send(TideConfig.Net.Stage2Action, { action = "interact" })
	elseif inputName == "Q" then
		Net.Send(TideConfig.Net.Stage2Action, { action = "drop" })
	end
end)

Input.Released:Connect(function(inputName)
	if inputName == "LeftAlt" or inputName == "RightAlt" or inputName == "Tab" then
		mouseUnlocked = not mouseUnlocked
		cursorHintLabel.UITextSource = { Text = if mouseUnlocked then "[ALT] LOCK FPS" else "[ALT] CURSOR" }
		if mouseUnlocked then
			Input.MouseBehavior = "Default"
			Input.MouseCursor = "Arrow"
		else
			Input.MouseBehavior = "LockCenter"
			Input.MouseCursor = "Hidden"
		end
		print(string.format("[GlassTide] Stage 2 FPS Mouse %s", if mouseUnlocked then "UNLOCKED (cursor free)" else "LOCKED (FPS look)"))
	elseif inputName == "LeftShift" or inputName == "RightShift" then
		if sprinting then
			sprinting = false
			Net.Send(TideConfig.Net.SprintState, { sprinting = false })
		end
	end
end)

return Stage2HUD
