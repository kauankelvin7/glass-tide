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
}

local function playSfx(id: string, volume: number, speed: number?, bus: SoundBus?)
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

local SURFACE_OCEAN_VOL = 0.32
local SUBMERGED_OCEAN_VOL = 0.14

local ambientEnt = World.Spawn({
	Name = "GlassTideOceanAmbient",
	Sound = {
		SoundId = SOUNDS.ocean_ambient,
		Volume = SURFACE_OCEAN_VOL,
		PlaybackSpeed = 1.0,
		Looped = true,
	},
})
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
					Volume = if submerged then SUBMERGED_OCEAN_VOL else SURFACE_OCEAN_VOL,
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

Net.On(TideConfig.Net.BellStrike, function(_data)
	playSfx(SOUNDS.bell_strike, 0.76, 0.96, "SFX")
end)

Net.On(TideConfig.Net.PulseFX, function(_data)
	playSfx(SOUNDS.pulse_blast, 0.80, 1.0, "SFX")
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
		playSfx(SOUNDS.relic_extract, 0.70, 1.0, "SFX")
	elseif string.find(text, "SHARDS — BEACON LIT", 1, true) then
		playSfx(SOUNDS.beacon_ignite, 0.68, 1.0, "SFX")
	elseif string.find(text, "SENTINEL STUNNED", 1, true) then
		playSfx(SOUNDS.sentinel_hit, 0.55, 1.5, "SFX")
	elseif string.find(text, "SENTINEL SEES", 1, true) or string.find(text, "SENTINEL HAS", 1, true) then
		playSfx(SOUNDS.sentinel_hit, 0.45, 0.6, "SFX")
	elseif string.find(text, "BEACON LIT BY", 1, true) then
		playSfx(SOUNDS.beacon_ignite, 0.35, 1.0, "SFX")
	elseif string.find(text, "CORAL SENTINEL", 1, true) then
		playSfx(SOUNDS.sentinel_hit, 0.72, 1.0, "SFX")
	end
end)

print("[GlassTide] SoundFX initialized (10 procedural DSP OGG assets + audible 12s ocean waves)")

return true
