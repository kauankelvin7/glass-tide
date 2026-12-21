--!strict
-- Glass Tide (v0.3) — Server-authoritative tide cycle clock, Vitreous Twilight atmosphere,
-- water height interpolation, bell phase transitions, submersion check, and Phase 2 system startup.

local TideConfig = require("../shared/TideConfig")
local VitreousMaterials = require("../systems/VitreousMaterials.server")
local PlayerData = require("../systems/PlayerData.server")
local Beacons = require("../systems/Beacons.server")
local LootCarry = require("../systems/LootCarry.server")
local SentinelAI = require("../systems/SentinelAI.server")
local Tools = require("../systems/Tools.server")
local Shop = require("../systems/Shop.server")

-- Configure Moody Overcast Twilight & Dense Coastal Fog (calibrated EV100, zero whiteout)
World.Sun = {
	Azimuth = 218,
	Elevation = 8,
	Tint = Color.new(0.86, 0.74, 0.62),
	Intensity = 0.48,
}
World.Ambient = {
	Source = "Color",
	Tint = Color.new(0.10, 0.17, 0.24),
	Contribution = 0.40,
	Intensity = 0.25,
}
World.Fog = {
	Color = Color.new(0.035, 0.065, 0.095),
	Mode = "Linear",
	Start = 22,
	End = 128,
	Density = 0.0,
}
World.Clouds = {
	Coverage = 0.76,
	Density = 0.72,
	Color = Color.new(0.24, 0.30, 0.38),
	BottomDarkening = 0.68,
	ShadowStrength = 0.55,
}
World.Exposure = {
	MinEV = 1.5,
	MaxEV = 14.0,
}
World.Flare = {
	Intensity = 0.0,
	Scale = 1.0,
	Tint = Color.new(1.0, 0.85, 0.65),
	Ghost = 0.0,
	Rays = 0.0,
}

VitreousMaterials.ApplyArenaMaterials()
PlayerData.Init()
Beacons.Init()
SentinelAI.Init()
Tools.Init()
Shop.Init()

local waterEntity: Entity? = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
if not waterEntity then
	warn("[GlassTide] Water plane not found in world: " .. TideConfig.WATER_ENTITY_NAME)
end

local waterBaseX = 0
local waterBaseZ = 0
if waterEntity and waterEntity.Position then
	waterBaseX = waterEntity.Position.X
	waterBaseZ = waterEntity.Position.Z
end

local dockBellLight: Entity? = World.FindDescendant(TideConfig.DOCK_BELL_LIGHT_NAME)
local dockBell: Entity? = World.FindDescendant(TideConfig.DOCK_BELL_NAME)

local cycleElapsed = 0
local lastPhase: TideConfig.TidePhaseId? = nil
local submergedSeconds: { [Entity]: number } = {}
local broadcastAccum = 0
local lastSubmergeWarning: { [Entity]: number } = {}

local function broadcastAlert(text: string, kind: string)
	Net.SendAll(TideConfig.Net.Alert, {
		text = text,
		kind = kind,
	})
end

local function flashDockBell(bellNumber: number)
	Net.SendAll(TideConfig.Net.BellStrike, { bell = bellNumber })
	task.spawn(function()
		for _ = 1, 3 do
			local light = dockBellLight
			local bell = dockBell
			if light and light:IsAlive() then
				light.Light = { LightColor = Color.fromRGB(255, 178, 52), Intensity = 4.2, Range = 30 }
			end
			if bell and bell:IsAlive() then
				bell.Color = Color.fromRGB(255, 200, 74)
			end
			task.wait(0.32)
			local light2 = dockBellLight
			local bell2 = dockBell
			if light2 and light2:IsAlive() then
				light2.Light = { LightColor = Color.fromRGB(250, 178, 64), Intensity = 1.6, Range = 24 }
			end
			if bell2 and bell2:IsAlive() then
				bell2.Color = Color.fromRGB(214, 158, 62)
			end
			task.wait(0.24)
		end
	end)
end

local function onPhaseChanged(newPhase: TideConfig.TidePhaseId)
	SentinelAI.SetTidePhase(newPhase)

	if newPhase == "EBB" then
		if lastPhase ~= nil then
			LootCarry.RespawnAllRelics()
			Beacons.ResetAllBeacons()
		end
		broadcastAlert("EBB — DEEP VAULTS OPENING", "info")
	elseif newPhase == "LOW_FLOOR" then
		broadcastAlert("LOW FLOOR — VAULTS EXPOSED", "info")
	elseif newPhase == "RISING_TIDE" then
		broadcastAlert("1ST BELL — THE GLASS TIDE IS RISING", "bell1")
		flashDockBell(1)
	elseif newPhase == "GLASS_SURGE" then
		broadcastAlert("3RD BELL — GLASS SURGE! RETURN TO DOCK", "bell3")
		flashDockBell(3)
	end
end

local function checkSubmersion(phase: TideConfig.TidePhaseId, waterY: number, dt: number)
	local hazardActive = (phase == "RISING_TIDE" or phase == "GLASS_SURGE")
	if not hazardActive then
		table.clear(submergedSeconds)
		return
	end

	for _, player in Players.All() do
		local char = player.Avatar
		if not player:IsAlive() or not char or not char:IsAlive() or not char.Position then
			submergedSeconds[player] = nil
			continue
		end

		local pos = char.Position
		if pos.Y < waterY then
			local nextSub = (submergedSeconds[player] or 0) + dt
			submergedSeconds[player] = nextSub
			if nextSub <= dt and os.clock() - (lastSubmergeWarning[player] or -math.huge) > 5 then
				lastSubmergeWarning[player] = os.clock()
				Net.SendTo(player, TideConfig.Net.Alert, {
					text = string.format("UNDERWATER — CLIMB WITHIN %ds", TideConfig.SUBMERGE_TIMEOUT_SECONDS),
					kind = "danger",
				})
			end
			if nextSub >= TideConfig.SUBMERGE_TIMEOUT_SECONDS then
				submergedSeconds[player] = 0
				local dropped = LootCarry.ForceDrop(player)
				char:MoveTo(TideConfig.DOCK_SPAWN_POS)
				print(string.format("[GlassTide] Submerged: %s returned to dock (dropped=%s)", player.Name, tostring(dropped)))
				Net.SendTo(player, TideConfig.Net.Alert, {
					text = if dropped
						then "SUBMERGED — RELIC DROPPED"
						else "SUBMERGED — RETURNED TO DOCK",
					kind = "danger",
				})
			end
		else
			submergedSeconds[player] = 0
		end
	end
end

local fogStart = TideConfig.PHASE_FOG.EBB.Start
local fogEnd = TideConfig.PHASE_FOG.EBB.End
local fogAccum = 0

local function updateFog(phase: TideConfig.TidePhaseId, dt: number)
	local target = TideConfig.PHASE_FOG[phase]
	local alpha = math.min(1, dt * 0.5)
	fogStart += (target.Start - fogStart) * alpha
	fogEnd += (target.End - fogEnd) * alpha
	fogAccum += dt
	if fogAccum >= 0.2 then
		fogAccum = 0
		World.Fog = { Start = fogStart, End = fogEnd }
	end
end

task.spawn(function()
	local duration = TideConfig.GetCycleDuration()
	print(string.format("[GlassTide] TideController started (cycle = %ds, fast=%s)", duration, tostring(TideConfig.DEBUG_FAST_CYCLE)))

	while true do
		local dt = task.wait(0.05)
		if dt <= 0 then
			continue
		end

		duration = TideConfig.GetCycleDuration()
		cycleElapsed = (cycleElapsed + dt) % duration

		local phase, label, waterY, phaseRemaining = TideConfig.SampleCycle(cycleElapsed)

		local w = waterEntity
		if not w or not w:IsAlive() then
			w = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
			waterEntity = w
			if w then
				local wp = w.Position
				if wp then
					waterBaseX = wp.X
					waterBaseZ = wp.Z
				end
			end
		end

		-- Position the 44-unit volumetric water block so its TOP SURFACE sits at exact surfaceY
		local surfaceY = waterY
		if w and w:IsAlive() then
			w.Position = Vector3.new(waterBaseX, surfaceY - TideConfig.WATER_HALF_HEIGHT, waterBaseZ)
		end

		if phase ~= lastPhase then
			onPhaseChanged(phase)
			lastPhase = phase
			broadcastAccum = 1
		end

		checkSubmersion(phase, surfaceY, dt)
		updateFog(phase, dt)

		broadcastAccum += dt
		if broadcastAccum >= 0.1 then
			broadcastAccum = 0
			Net.SendAll(TideConfig.Net.TideState, {
				phase = phase,
				label = label,
				timeRemaining = phaseRemaining,
				waterY = surfaceY,
				cycleDuration = duration,
			})
		end
	end
end)
