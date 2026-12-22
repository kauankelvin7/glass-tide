--!strict
-- Glass Tide (v0.7.3) — Procedural DSP Sound System (pure-math OGG assets).
-- Plays audible seamless 12s ocean waves (with subtle underwater muffling),
-- heavy shockwave Resonance Pulse, resonant Brass Bell, and gameplay cues.

local TideConfig = require("../shared/TideConfig")

-- Imported 64-bit asset IDs (matching project.json)
local SOUNDS = {
	bell_strike = "2449958197289549838",
	relic_pickup = "2449958197289549839",
	relic_extract = "2449958197289549840",
	pulse_blast = "2449958197289549841",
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
}

-- [M] mute toggle (D16)
local muted = false
local ambientEntRef: Entity? = nil


-- Small HUD [M] mute indicator (bottom-right, above tool bar)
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
local muteLabel = World.Spawn({
	Name = "MuteLabel",
	Parent = muteRoot,
	UIRect = {
		Position = UIVector.new(1, 1, -20, -178),
		Size = UIVector.fromPoints(120, 20),
		AnchorPoint = Vector2.new(1, 1),
	},
	UITextSource = { Text = "[M] SOUND ON" },
	UITextStyle = {
		FontFamily = "RobotoMono",
		FontWeight = 700,
		Size = 12,
		Color = Color.fromRGB(143, 160, 181, 1),
		HAlign = "Right",
		VAlign = "Center",
		NoTranslate = true,
	},
})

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

-- Continuous looping ocean wave ambience (clearly audible, muffles subtly underwater)
local existingAmb = World.FindDescendant("GlassTideOceanAmbient")
if existingAmb and existingAmb:IsAlive() then
	existingAmb:Destroy()
end

local SURFACE_OCEAN_VOL = 0.95 -- ocean_ambient.ogg RMS ~ -17.5 dBFS
local SUBMERGED_OCEAN_VOL = 0.30 -- -10 dB duck underwater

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

-- Track water height to muffle/deepen ocean waves when submerged
local currentWaterY = 20.0
local lastSubmerged = false
local currentPhase = "EBB"

Net.On(TideConfig.Net.TideState, function(data)
	local wy: number = data.waterY
	currentWaterY = wy
	currentPhase = data.phase
end)

task.spawn(function()
	while true do
		task.wait(0.15)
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

-- Distant drowned bells while the ruins are exposed (reuses bell_strike, slowed)
task.spawn(function()
	while true do
		task.wait(14 + math.random() * 14)
		if currentPhase == "EBB" or currentPhase == "LOW_FLOOR" then
			playSfx(SOUNDS.bell_strike, 0.10, 0.45 + math.random() * 0.1, "SFX")
		end
	end
end)

-- Gameplay SFX hooks
local lastLanternOn = false
local lastCarrying = false

Net.On(TideConfig.Net.BellStrike, function(data)
	local bell: number = data.bell
	playSfx(if bell >= 3 then SOUNDS.bell_3rd else SOUNDS.bell_1st, 0.76, 1.0, "SFX")
end)

Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText then
		return
	end
	if inputName == "M" then
		muted = not muted
		if ambientEntRef and ambientEntRef:IsAlive() and ambientEntRef.Sound then
			ambientEntRef.Sound = { Volume = if muted then 0 else (if lastSubmerged then SUBMERGED_OCEAN_VOL else SURFACE_OCEAN_VOL) }
		end
		muteLabel.UITextSource = { Text = if muted then "[M] SOUND OFF" else "[M] SOUND ON" }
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
	Audio.PlayAt(SOUNDS.pulse_blast, Vector3.new(ox, oy, oz), { Volume = 0.85, Bus = "SFX" })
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
		playSfx(SOUNDS.sentinel_stun, 0.60, 1.0, "SFX")
	elseif string.find(text, "SENTINEL SEES", 1, true) or string.find(text, "SENTINEL HAS", 1, true) then
		playSfx(SOUNDS.sentinel_alert, 0.50, 1.0, "SFX")
	elseif string.find(text, "BEACON LIT BY", 1, true) then
		playSfx(SOUNDS.beacon_ignite, 0.35, 1.0, "SFX")
	elseif string.find(text, "CORAL SENTINEL", 1, true) then
		playSfx(SOUNDS.sentinel_hit, 0.72, 1.0, "SFX")
	end
end)

print("[GlassTide] SoundFX initialized (17 procedural DSP OGG assets + audible 12s ocean waves)")

return true
