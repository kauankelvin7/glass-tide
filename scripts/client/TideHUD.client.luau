--!strict
-- Glass Tide (v0.1) — Polished Client HUD (English only).
-- Deep obsidian panels (#0D1014), cyan/amber accents (#38D9C8 / #F5B041),
-- crisp hierarchy, smooth toast fades, and contextual [E] keycap prompt.
-- Note: UIVector.new uses (scaleX, scaleY, pointsX, pointsY).

local TideConfig = require("../shared/TideConfig")

-- Palette
local OBSIDIAN_BG = Color.fromRGB(13, 16, 20, 1)         -- #0D1014
local KEYCAP_BG = Color.fromRGB(24, 32, 41, 1)           -- #182029
local DIVIDER_COL = Color.fromRGB(48, 59, 74, 1)         -- subtle hairline
local CYAN_ACCENT = Color.fromRGB(56, 217, 200, 1)       -- #38D9C8
local AMBER_ACCENT = Color.fromRGB(245, 176, 65, 1)      -- #F5B041
local DANGER_ACCENT = Color.fromRGB(240, 98, 93, 1)      -- #F0625D
local EXTRACT_ACCENT = Color.fromRGB(72, 229, 181, 1)    -- #48E5B5
local TEXT_PRIMARY = Color.fromRGB(242, 245, 249, 1)     -- #F2F5F9
local TEXT_SECONDARY = Color.fromRGB(200, 210, 223, 1)   -- #C8D2DF
local TEXT_MUTED = Color.fromRGB(143, 160, 181, 1)       -- #8FA0B5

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
-- 1. Top-Center Tide Bar (Pill layout: Phase | Countdown | Water Level)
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

-- Subtle glowing top accent strip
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
-- 2. Center-Top Bell / Action Toast (Smooth fade in/out banner)
--------------------------------------------------------------------------------
local toastPanel = World.Spawn({
	Name = "AlertToast",
	Parent = hudRoot,
	Visible = false,
	UIGroupOpacity = 0,
	UIRect = {
		Position = UIVector.new(0.5, 0, 0, 84),
		Size = UIVector.fromPoints(460, 44),
		AnchorPoint = Vector2.new(0.5, 0),
	},
	UIPanel = { Color = OBSIDIAN_BG, Opacity = 0.9 },
	UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.85 },
	UICornerRadii = { Radii = Insets.all(7) },
	UIOrder = { ZIndex = 23 },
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
	UIOrder = { ZIndex = 24 },
})

local toastLabel = World.Spawn({
	Name = "AlertToastText",
	Parent = toastPanel,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(424, 32),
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
-- 3. Bottom-Left Status Block (GLASS SHARDS label + bold numeric counter)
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

local bottomAccent = World.Spawn({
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
-- 4. Bottom-Center Contextual Action Prompt ([E] keycap badge + action text)
--------------------------------------------------------------------------------
local promptPanel = World.Spawn({
	Name = "ActionPrompt",
	Parent = hudRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.new(0.5, 1, 0, -24),
		Size = UIVector.fromPoints(280, 48),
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
		Size = UIVector.fromPoints(216, 30),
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
-- State & Toast Fade Logic
--------------------------------------------------------------------------------
local activeToastId = 0
local serverCarrying = false
local serverCarryingName = ""
local serverNearRelic = false
local serverNearRelicName = ""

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
		-- Smooth fade in (0.2s)
		local fadeIn = 0
		while fadeIn < 0.2 do
			if activeToastId ~= myId or not toastPanel:IsAlive() then
				return
			end
			fadeIn += task.wait(0.03)
			toastPanel.UIGroupOpacity = math.clamp(fadeIn / 0.2, 0, 1)
		end
		toastPanel.UIGroupOpacity = 1

		-- Hold visible (3.6s)
		local held = 0
		while held < 3.6 do
			if activeToastId ~= myId or not toastPanel:IsAlive() then
				return
			end
			held += task.wait(0.05)
		end

		-- Smooth fade out (0.45s)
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

local function updatePromptDisplay(localNear: boolean)
	if serverCarrying then
		local display = if serverCarryingName ~= "" then serverCarryingName else TideConfig.QUARTZ_CORE.DisplayName
		promptPanel.UIRect = { Size = UIVector.fromPoints(426, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(360, 30) }
		promptPanel.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.9 }
		promptKeycap.UIBorder = { Color = AMBER_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = {
			Text = string.format("CARRYING %s (HEAVY)  •  [E] DROP", display),
		}
		promptTextLabel.UITextStyle = { Color = AMBER_ACCENT }
		promptPanel.Visible = true
	elseif serverNearRelic or localNear then
		local display = if serverNearRelicName ~= "" then serverNearRelicName else TideConfig.QUARTZ_CORE.DisplayName
		promptPanel.UIRect = { Size = UIVector.fromPoints(282, 48) }
		promptTextLabel.UIRect = { Size = UIVector.fromPoints(218, 30) }
		promptPanel.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.85 }
		promptKeycap.UIBorder = { Color = CYAN_ACCENT, Width = 1.5, Opacity = 0.95 }
		promptTextLabel.UITextSource = {
			Text = string.format("PICK UP %s", display),
		}
		promptTextLabel.UITextStyle = { Color = TEXT_PRIMARY }
		promptPanel.Visible = true
	else
		promptPanel.Visible = false
	end
end

-- Local proximity watcher for instant contextual prompt feedback
local cachedRelics: { Entity } = {}
local function refreshRelicCache()
	if #cachedRelics == #TideConfig.RELIC_NAMES then
		local allAlive = true
		for _, r in cachedRelics do
			if not r:IsAlive() then
				allAlive = false
				break
			end
		end
		if allAlive then
			return
		end
	end
	table.clear(cachedRelics)
	for _, name in TideConfig.RELIC_NAMES do
		local ent = World.FindDescendant(name)
		if ent then
			table.insert(cachedRelics, ent)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(0.1)
		local lp = Players.Local
		local avatar = lp and lp.Avatar
		local near = false
		if not serverCarrying and avatar and avatar:IsAlive() and avatar.Position then
			refreshRelicCache()
			local p = avatar.Position
			for _, relic in cachedRelics do
				if relic:IsAlive() and relic.Visible and relic.Position then
					if distance3(p, relic.Position) <= TideConfig.QUARTZ_CORE.PromptRange then
						near = true
						break
					end
				end
			end
		end
		updatePromptDisplay(near)
	end
end)

--------------------------------------------------------------------------------
-- Network Listeners
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.TideState, function(data)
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
	shardsValueLabel.UITextSource = { Text = tostring(data.shards) }
	serverCarrying = data.carrying
	serverCarryingName = data.carryingName
	serverNearRelic = data.nearRelic
	serverNearRelicName = data.nearRelicName
	updatePromptDisplay(serverNearRelic)
end)

--------------------------------------------------------------------------------
-- Input Bindings (E = pickup/drop toggle, Q = drop)
--------------------------------------------------------------------------------
Input.Pressed:Connect(function(inputName, _isRepeat)
	if Input.CaptureText then
		return
	end
	if inputName == "E" then
		print("[GlassTide] Client key pressed: E -> sending Interact(toggle)")
		Net.Send(TideConfig.Net.Interact, { action = "toggle" })
	elseif inputName == "Q" then
		print("[GlassTide] Client key pressed: Q -> sending Interact(drop)")
		Net.Send(TideConfig.Net.Interact, { action = "drop" })
	end
end)

return true
