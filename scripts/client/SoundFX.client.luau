--!strict
-- Glass Tide (v1.0.7) — Procedural DSP + Real Electric Shock Audio System.
-- Plays:
--   - Seamless 12s ocean waves (with subtle underwater muffling)
--   - Looping Rising-Tide / Glass-Surge Alarm Siren (tide_alarm.ogg, auto-stops on EBB/LOW_FLOOR/LOBBY/REPORT)
--   - Real high-voltage electric shock burst (pulse_blast.ogg from eletricity.mp3) on [R] Pulse
--   - Continuous spatial electric crackling loop (sentinel_stun_loop.ogg from eletricity.mp3)
--     on any stunned Coral Sentinel for the FULL duration of paralysis (never leaks!)
--   - Compact 86x24 pixel-art [M] mute toggle aligned directly above the vertical ability stack.

local TideConfig = require("../shared/TideConfig")
local PixelIcons = require("./PixelIcons.client")
local PixelUI = require("./PixelUI.client")
local LobbyHUD = require("./LobbyHUD.client")

local WHITE = Color.new(1, 1, 1, 1)

-- Imported 64-bit asset IDs (matching project.json)
local SOUNDS = {
	bell_strike = "2449958197289549838",
	relic_pickup = "2449958197289549839",
	relic_extract = "2449958197289549840",
	pulse_blast = "2449958197289549841", -- derived from eletricity.mp3
	grapple_fire = "2449958197289549842",
	lantern_toggle = "2449958197289549843",
	beacon_ignite = "2449958197289549844",
	upgrade_buy = "2449958197289549845",
	sentinel_hit = "2449958197289549846",
	ocean_ambient = "2449958197289549847",
	bell_1st = "2449958197289549852",
	bell_3rd = "2449958197289549853",
	relic_drop = "2449958197289549854",
	relic_deliver = "2449958197289549855",
	sentinel_alert = "2449958197289549856",
	sentinel_stun = "2449958197289549857",
	ui_click = "2449958197289549858",
	tide_alarm = "2449958197289549887",
	sentinel_stun_loop = "2449958197289549888", -- derived from eletricity.mp3
	pickaxe_hit = "2449958197289549904",
	smelter_lava = "2449958197289549905",
	mold_cool = "2449958197289549906",
	gate_open = "2449958197289549907",
	stalker_hiss = "2449958197289549908",
	stage2_chase = "2449958197289549909",
	stage2_escape = "2449958197289549910",
	cavern_ambient = "2449958197289549912",
	stalker_roar = "2449958197289549913",
	stalker_footsteps = "2449958197289549914",
	stalker_jumpscare = "2449958197289549915",
	pulse_reflect_glitch = "2449958197289549916",
}

local muted = false
local ambientEntRef: Entity? = nil
local cavernAmbientEntRef: Entity? = nil
local cavernAmbientPlaying = false
local alarmEntRef: Entity? = nil
local alarmPlaying = false
local stage2ChaseEntRef: Entity? = nil
local stage2ChasePlaying = false
local currentStage = "STAGE_1"
local stage2ChaseActive = false
local stunLoops: { [string]: Entity } = {}

local SURFACE_OCEAN_VOL = 0.95
local SUBMERGED_OCEAN_VOL = 0.30
local CAVERN_AMBIENT_VOL = 0.85
local ALARM_RISING_VOL = 0.62
local ALARM_SURGE_VOL = 0.78
local STUN_LOOP_VOL = 0.82
local STAGE2_CHASE_VOL = 0.78

-- Compact 86x24 pixel-art [M] mute indicator aligned flush above the 86px vertical ability bar
local oldMute = World.FindDescendant("GlassTideMuteHUD")
if oldMute and oldMute:IsAlive() then
	oldMute:Destroy()
end
local muteRoot = World.Spawn({
	Name = "GlassTideMuteHUD",
	UIRoot = true,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 22 },
})
local muteFrame = PixelUI.CreateFrame({
	Name = "MuteFrame",
	Parent = muteRoot,
	Position = UIVector.new(1, 1, -14, -248),
	Size = Vector2.new(86, 24),
	AnchorPoint = Vector2.new(1, 1),
	ZIndex = 22,
	FillColor = PixelUI.Palette.BG,
	FillOpacity = 0.88,
	OutlineWidth = 2,
	BevelWidth = 2,
	BevelHi = PixelUI.Palette.SLATE_HI,
	BevelLo = PixelUI.Palette.SLATE_LO,
})
local muteIcon = World.Spawn({
	Name = "MuteIcon",
	Parent = muteFrame.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 7, 0),
		Size = UIVector.fromPoints(14, 14),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UIImage = {
		Asset = PixelIcons.GetAsset("icon_mute_on"),
		Color = WHITE,
		Opacity = 1,
	},
	UIImageScale = {
		ResampleMode = "Pixelated",
		ScaleType = "Fit",
	},
	UIOrder = { ZIndex = 25 },
})
local muteLabel = World.Spawn({
	Name = "MuteLabel",
	Parent = muteFrame.root,
	UIRect = {
		Position = UIVector.new(0, 0.5, 25, 0),
		Size = UIVector.fromPoints(56, 16),
		AnchorPoint = Vector2.new(0, 0.5),
	},
	UITextSource = { Text = "[M] ON" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 10,
		Color = PixelUI.Palette.TEXT_SECONDARY,
		HAlign = "Left",
		VAlign = "Center",
		NoTranslate = true,
	},
	UIOrder = { ZIndex = 25 },
})
LobbyHUD.OnShopChanged(function(shopOpen: boolean)
	muteFrame.setVisible(not shopOpen)
end)

local function playSfx(id: string, volume: number, speed: number?, bus: SoundBus?)
	if muted then
		return
	end
	Audio.Play(id, {
		Volume = volume,
		PlaybackSpeed = speed or 1.0,
		Bus = bus or "SFX",
	})
end

-- Continuous looping ocean wave ambience
local existingAmb = World.FindDescendant("GlassTideOceanAmbient")
if existingAmb and existingAmb:IsAlive() then
	existingAmb:Destroy()
end
local ambientEnt = World.Spawn({
	Name = "GlassTideOceanAmbient",
	Sound = {
		SoundId = SOUNDS.ocean_ambient,
		Volume = SURFACE_OCEAN_VOL,
		PlaybackSpeed = 1.0,
		Looped = true,
	},
})
ambientEntRef = ambientEnt
if ambientEnt.Sound then
	ambientEnt.Sound:Play()
	print("[GlassTide] Ocean ambient started")
end

-- Rising-Tide / Glass-Surge looping alarm siren (starts ONLY during active rising/surge expedition)
local existingAlarm = World.FindDescendant("GlassTideAlarmLoop")
if existingAlarm and existingAlarm:IsAlive() then
	existingAlarm:Destroy()
end
local alarmEnt = World.Spawn({
	Name = "GlassTideAlarmLoop",
	Sound = {
		SoundId = SOUNDS.tide_alarm,
		Volume = 0,
		PlaybackSpeed = 1.0,
		Looped = true,
	},
})
alarmEntRef = alarmEnt

-- Stage 2 relentless chase heartbeat/drone loop (ONLY plays in STAGE_2 ESCAPE_CHASE!)
local existingS2Chase = World.FindDescendant("GlassTideStage2ChaseLoop")
if existingS2Chase and existingS2Chase:IsAlive() then
	existingS2Chase:Destroy()
end
local s2ChaseEnt = World.Spawn({
	Name = "GlassTideStage2ChaseLoop",
	Sound = {
		SoundId = SOUNDS.stage2_chase,
		Volume = 0,
		PlaybackSpeed = 1.0,
		Looped = true,
	},
})
stage2ChaseEntRef = s2ChaseEnt

-- Stage 2 subterranean rock-cracking cavern ambient loop (ONLY plays in STAGE_2!)
local existingCavAmb = World.FindDescendant("GlassTideCavernAmbient")
if existingCavAmb and existingCavAmb:IsAlive() then
	existingCavAmb:Destroy()
end
local cavAmbEnt = World.Spawn({
	Name = "GlassTideCavernAmbient",
	Sound = {
		SoundId = SOUNDS.cavern_ambient,
		Volume = 0,
		PlaybackSpeed = 1.0,
		Looped = true,
	},
})
cavernAmbientEntRef = cavAmbEnt

local currentWaterY = 20.0
local lastSubmerged = false
local currentPhase = "EBB"
local currentMatchState = "LOBBY"

local function stopAllStunLoops()
	for id, ent in table.clone(stunLoops) do
		if ent and ent:IsAlive() then
			if ent.Sound then
				ent.Sound:Stop()
			end
			ent:Destroy()
		end
		stunLoops[id] = nil
	end
end

local function updateCavernAmbientLoop()
	local ent = cavernAmbientEntRef
	if not ent or not ent:IsAlive() or not ent.Sound then
		return
	end
	local shouldPlay = (currentStage == "STAGE_2")
	if shouldPlay then
		ent.Sound = { Volume = if muted then 0 else CAVERN_AMBIENT_VOL, PlaybackSpeed = 1.0 }
		if not cavernAmbientPlaying then
			cavernAmbientPlaying = true
			ent.Sound:Play()
			print("[GlassTide] Stage 2 rock-cracking cavern_ambient.ogg STARTED")
		end
	else
		if cavernAmbientPlaying then
			cavernAmbientPlaying = false
			ent.Sound:Stop()
			ent.Sound = { Volume = 0 }
			print("[GlassTide] Stage 2 cavern_ambient.ogg STOPPED")
		end
	end
end

local function updateStage2ChaseLoop()
	local ent = stage2ChaseEntRef
	if not ent or not ent:IsAlive() or not ent.Sound then
		return
	end
	local shouldPlay = (currentStage == "STAGE_2") and stage2ChaseActive
	if shouldPlay then
		ent.Sound = { Volume = if muted then 0 else STAGE2_CHASE_VOL, PlaybackSpeed = 1.0 }
		if not stage2ChasePlaying then
			stage2ChasePlaying = true
			ent.Sound:Play()
			print("[GlassTide] Stage 2 chase audio STARTED (stage2_chase.ogg)")
		end
	else
		if stage2ChasePlaying then
			stage2ChasePlaying = false
			ent.Sound:Stop()
			ent.Sound = { Volume = 0 }
			print("[GlassTide] Stage 2 chase audio STOPPED")
		end
	end
end

local function updateAlarmState()
	local ent = alarmEntRef
	if not ent or not ent:IsAlive() or not ent.Sound then
		return
	end
	local shouldRing = (currentStage == "STAGE_1")
		and (currentMatchState == "EXPEDITION")
		and (currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE")
	if shouldRing then
		local isSurge = (currentPhase == "GLASS_SURGE")
		local vol = if muted then 0 elseif isSurge then ALARM_SURGE_VOL else ALARM_RISING_VOL
		local spd = if isSurge then 1.14 else 1.0
		ent.Sound = { Volume = vol, PlaybackSpeed = spd }
		if not alarmPlaying then
			alarmPlaying = true
			ent.Sound:Play()
			print(string.format("[GlassTide] Tide alarm STARTED (phase=%s, speed=%.2f)", currentPhase, spd))
		end
	else
		if alarmPlaying then
			alarmPlaying = false
			ent.Sound:Stop()
			ent.Sound = { Volume = 0 }
			print(string.format("[GlassTide] Tide alarm STOPPED (stage=%s, state=%s, phase=%s)", currentStage, currentMatchState, currentPhase))
		end
	end
end

local function updateMuteVolumes()
	if ambientEntRef and ambientEntRef:IsAlive() and ambientEntRef.Sound then
		local oceanVol = if muted or currentStage ~= "STAGE_1"
			then 0
			elseif lastSubmerged then SUBMERGED_OCEAN_VOL
			else SURFACE_OCEAN_VOL
		ambientEntRef.Sound = { Volume = oceanVol }
	end
	updateAlarmState()
	updateStage2ChaseLoop()
	updateCavernAmbientLoop()
	for _, ent in stunLoops do
		if ent and ent:IsAlive() and ent.Sound then
			ent.Sound = { Volume = if muted then 0 else STUN_LOOP_VOL }
		end
	end
end

Net.On(TideConfig.Net.StageState, function(data)
	currentStage = data.stage
	if currentStage ~= "STAGE_2" then
		stage2ChaseActive = false
	else
		stopAllStunLoops()
	end
	updateMuteVolumes()
end)

Net.On(TideConfig.Net.Stage2State, function(data)
	stage2ChaseActive = data.chaseActive == true
	updateStage2ChaseLoop()
end)

Net.On(TideConfig.Net.Stage2SFX, function(data)
	if muted then
		return
	end
	local id = SOUNDS[data.sfx]
	if not id then
		return
	end
	local vol = if data.sfx == "gate_open" then 0.85
		elseif data.sfx == "stalker_jumpscare" then 0.96
		elseif data.sfx == "stalker_roar" then 0.90
		elseif data.sfx == "pulse_reflect_glitch" then 0.90
		elseif data.sfx == "stalker_footsteps" then 0.72
		elseif data.sfx == "stage2_escape" then 0.80
		elseif data.sfx == "stalker_hiss" then 0.72
		else 0.68
	if data.hasPos then
		Audio.PlayAt(id, Vector3.new(data.x, data.y, data.z), { Volume = vol, Bus = "SFX" })
	else
		Audio.Play(id, { Volume = vol, Bus = "SFX" })
	end
end)

Net.On(TideConfig.Net.TideState, function(data)
	currentWaterY = data.waterY
	currentPhase = data.phase
	updateAlarmState()
end)

Net.On(TideConfig.Net.MatchState, function(data)
	currentMatchState = data.state
	if currentMatchState ~= "EXPEDITION" then
		stopAllStunLoops()
	end
	updateAlarmState()
end)

-- Continuous electric crackling loop on any stunned Coral Sentinel (never leaks!)
Net.On(TideConfig.Net.SentinelStunState, function(data)
	local id: string = data.sentinelId
	if id == "" then
		return
	end
	if data.stunned then
		local prev = stunLoops[id]
		if prev and prev:IsAlive() then
			if prev.Sound then prev.Sound:Stop() end
			prev:Destroy()
		end
		local pos = Vector3.new(data.x, data.y, data.z)
		local ent = World.Spawn({
			Name = "SentinelElectricStun_" .. id,
			Position = pos,
			Sound = {
				SoundId = SOUNDS.sentinel_stun_loop,
				Volume = if muted then 0 else STUN_LOOP_VOL,
				PlaybackSpeed = 1.0,
				Looped = true,
			},
		})
		stunLoops[id] = ent
		if ent.Sound then
			ent.Sound:Play()
		end
		print(string.format("[GlassTide] Electric stun loop STARTED for %s at (%.1f, %.1f, %.1f)", id, pos.X, pos.Y, pos.Z))
	else
		local prev = stunLoops[id]
		if prev and prev:IsAlive() then
			if prev.Sound then prev.Sound:Stop() end
			prev:Destroy()
			print(string.format("[GlassTide] Electric stun loop STOPPED for %s", id))
		end
		stunLoops[id] = nil
	end
end)

-- Underwater ocean muffling (STAGE_1 only!)
task.spawn(function()
	while true do
		task.wait(0.15)
		if currentStage ~= "STAGE_1" then
			continue
		end
		local lp = Players.Local
		local av = lp and lp.Avatar
		if av and av:IsAlive() and av.Position and ambientEnt:IsAlive() and ambientEnt.Sound then
			local submerged = (av.Position.Y + 1.4) < currentWaterY
			if submerged ~= lastSubmerged then
				lastSubmerged = submerged
				ambientEnt.Sound = {
					Volume = if muted then 0 elseif submerged then SUBMERGED_OCEAN_VOL else SURFACE_OCEAN_VOL,
					PlaybackSpeed = if submerged then 0.72 else 1.0,
				}
			end
		end
	end
end)

-- Distant drowned bells while the ruins are exposed (STAGE_1 only!)
task.spawn(function()
	while true do
		task.wait(14 + math.random() * 14)
		if currentStage == "STAGE_1" and currentMatchState == "EXPEDITION" and (currentPhase == "EBB" or currentPhase == "LOW_FLOOR") then
			playSfx(SOUNDS.bell_strike, 0.10, 0.45 + math.random() * 0.1, "SFX")
		end
	end
end)

local lastLanternOn = false
local lastCarrying = false

Net.On(TideConfig.Net.BellStrike, function(data)
	if currentStage ~= "STAGE_1" then
		return
	end
	local bell: number = data.bell
	playSfx(if bell >= 3 then SOUNDS.bell_3rd else SOUNDS.bell_1st, 0.76, 1.0, "SFX")
end)

Net.On(TideConfig.Net.PlayerDeath, function(data)
	if data.reason == "sentinel" then
		playSfx(SOUNDS.sentinel_hit, 0.85, 0.92, "SFX")
	else
		playSfx(SOUNDS.bell_3rd, 0.72, 0.65, "SFX")
	end
end)

Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText then
		return
	end
	if inputName == "M" then
		muted = not muted
		updateMuteVolumes()
		muteLabel.UITextSource = { Text = if muted then "[M] OFF" else "[M] ON" }
		muteIcon.UIImage = {
			Asset = PixelIcons.GetAsset(if muted then "icon_mute_off" else "icon_mute_on"),
			Color = WHITE,
			Opacity = 1,
		}
		print("[GlassTide] Audio " .. (if muted then "MUTED" else "UNMUTED") .. " ([M])")
	end
end)

Net.On(TideConfig.Net.PulseFX, function(data)
	if muted then
		return
	end
	local ox: number = data.originX
	local oy: number = data.originY
	local oz: number = data.originZ
	-- Real high-voltage electric shock burst derived from eletricity.mp3
	Audio.PlayAt(SOUNDS.pulse_blast, Vector3.new(ox, oy, oz), { Volume = 0.90, Bus = "SFX" })
end)

Net.On(TideConfig.Net.GrappleFX, function(_data)
	playSfx(SOUNDS.grapple_fire, 0.58, 1.0, "SFX")
end)

Net.On(TideConfig.Net.ToolState, function(data)
	local on: boolean = data.lanternOn
	if on ~= lastLanternOn then
		lastLanternOn = on
		playSfx(SOUNDS.lantern_toggle, 0.52, if on then 1.08 else 0.92, "UI")
	end
end)

Net.On(TideConfig.Net.LootState, function(data)
	local carrying: boolean = data.carrying
	if carrying and not lastCarrying then
		playSfx(SOUNDS.relic_pickup, 0.62, 1.0, "SFX")
	elseif lastCarrying and not carrying then
		playSfx(SOUNDS.relic_drop, 0.60, 1.0, "SFX")
	end
	lastCarrying = carrying
end)

Net.On(TideConfig.Net.ShopResult, function(data)
	if data.ok then
		playSfx(SOUNDS.upgrade_buy, 0.65, 1.0, "UI")
	end
end)

Net.On(TideConfig.Net.Alert, function(data)
	local text: string = data.text
	if string.find(text, "EXTRACTED", 1, true) then
		playSfx(SOUNDS.relic_deliver, 0.70, 1.0, "SFX")
	elseif string.find(text, "CREW SHARE", 1, true) then
		playSfx(SOUNDS.relic_deliver, 0.40, 1.1, "SFX")
	elseif string.find(text, "SHARDS — BEACON LIT", 1, true) then
		playSfx(SOUNDS.beacon_ignite, 0.68, 1.0, "SFX")
	elseif string.find(text, "SENTINEL STUNNED", 1, true) then
		playSfx(SOUNDS.sentinel_stun, 0.52, 1.0, "SFX")
	elseif string.find(text, "SENTINEL SEES", 1, true) or string.find(text, "SENTINEL HAS", 1, true) then
		playSfx(SOUNDS.sentinel_alert, 0.50, 1.0, "SFX")
	elseif string.find(text, "BEACON LIT BY", 1, true) then
		playSfx(SOUNDS.beacon_ignite, 0.35, 1.0, "SFX")
	elseif string.find(text, "CORAL SENTINEL", 1, true) then
		playSfx(SOUNDS.sentinel_hit, 0.72, 1.0, "SFX")
	end
end)

print("[GlassTide] SoundFX v1.2.2 initialized (27 OGG assets: Stage 1 + Stage 2 rock-cracking cavern_ambient + chase SFX)")

return true
