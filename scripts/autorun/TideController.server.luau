--!strict
-- Glass Tide (v1.0 M4) — Server-authoritative tide cycle clock, MatchFlow integration (D1/D4/D5/D12),
-- Vitreous Twilight atmosphere, volumetric water height interpolation, bell transitions, and submersion.

local TideConfig = require("../shared/TideConfig")
local VitreousMaterials = require("../systems/VitreousMaterials.server")
local PlayerData = require("../systems/PlayerData.server")
local Beacons = require("../systems/Beacons.server")
local LootCarry = require("../systems/LootCarry.server")
local SentinelAI = require("../systems/SentinelAI.server")
local Tools = require("../systems/Tools.server")
local Shop = require("../systems/Shop.server")
local MatchFlow = require("../systems/MatchFlow.server")
local DiverHelmet = require("../systems/DiverHelmet.server")
local StageFlow = require("../systems/StageFlow.server")
local Stage2Stalkers = require("../systems/Stage2Stalkers.server")
local Stage2Cavern = require("../systems/Stage2Cavern.server")

-- Configure M1 Overcast Coastal Twilight & Fog (calibrated EV100, zero whiteout)
World.Sun = {
	Azimuth = 218,
	Elevation = 12,
	Tint = Color.new(0.84, 0.75, 0.66),
	Intensity = 0.50,
}
World.Ambient = {
	Source = "Color",
	Tint = Color.new(0.08, 0.14, 0.20),
	Contribution = 0.45,
	Intensity = 0.40,
}
World.Fog = {
	Color = Color.new(0.04, 0.08, 0.12),
	Mode = "Linear",
	Start = 24,
	End = 110,
	Density = 0.0,
}
World.Clouds = {
	Coverage = 0.74,
	Density = 0.70,
	Color = Color.new(0.26, 0.32, 0.40),
	BottomDarkening = 0.65,
	ShadowStrength = 0.52,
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
DiverHelmet.Init()
StageFlow.BindCallbacks(
	function(player: Entity)
		Stage2Stalkers.OnPlayerEntered(player)
		Stage2Cavern.OnPlayerEntered(player)
	end,
	function(player: Entity)
		Stage2Cavern.OnPlayerLeft(player)
	end,
	function()
		Stage2Cavern.Reset()
	end,
	function(player: Entity)
		LootCarry.ForceDrop(player)
	end
)
StageFlow.Init()
Stage2Stalkers.Init()
Stage2Cavern.Init()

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
local sirenRotor: Entity? = World.FindDescendant(TideConfig.DOCK_SIREN_ROTOR_NAME)
local sirenDome: Entity? = World.FindDescendant(TideConfig.DOCK_SIREN_DOME_NAME)
local sirenLens: Entity? = World.FindDescendant("DockSirenLens")
local sirenSpot: Entity? = World.FindDescendant(TideConfig.DOCK_SIREN_SPOT_NAME)
local sirenPoint: Entity? = World.FindDescendant(TideConfig.DOCK_SIREN_POINT_NAME)

local sirenAngleDeg = 0.0
local sirenPulseClock = 0.0
local sirenWasActive = false
local sirenCurrentPhase: TideConfig.TidePhaseId = "EBB"
local sirenCurrentMatchState = "LOBBY"

local SIREN_COLOR_RISING = Color.new(1.0, 0.08, 0.10)
local SIREN_COLOR_SURGE = Color.new(1.0, 0.04, 0.07)
local SIREN_DOME_IDLE = Color.new(0.42, 0.05, 0.06)
local SIREN_DOME_ACTIVE = Color.new(1.0, 0.10, 0.12)
local SIREN_SPOT_TILT = Rotation.fromEuler(Vector3.new(72, 0, 0))

local function resolveSirenEntities()
	if not sirenRotor or not sirenRotor:IsAlive() then
		sirenRotor = World.FindDescendant(TideConfig.DOCK_SIREN_ROTOR_NAME)
	end
	if not sirenDome or not sirenDome:IsAlive() then
		sirenDome = World.FindDescendant(TideConfig.DOCK_SIREN_DOME_NAME)
	end
	if not sirenLens or not sirenLens:IsAlive() then
		sirenLens = World.FindDescendant("DockSirenLens")
	end
	if not sirenSpot or not sirenSpot:IsAlive() then
		sirenSpot = World.FindDescendant(TideConfig.DOCK_SIREN_SPOT_NAME)
	end
	if not sirenPoint or not sirenPoint:IsAlive() then
		sirenPoint = World.FindDescendant(TideConfig.DOCK_SIREN_POINT_NAME)
	end
end

function Update(dt: number)
	resolveSirenEntities()
	local active = (sirenCurrentMatchState == "EXPEDITION")
		and (sirenCurrentPhase == "RISING_TIDE" or sirenCurrentPhase == "GLASS_SURGE")

	if active then
		local isSurge = (sirenCurrentPhase == "GLASS_SURGE")
		local rotSpeed = if isSurge then 380.0 else 200.0
		sirenAngleDeg = (sirenAngleDeg + rotSpeed * dt) % 360.0
		sirenPulseClock += dt

		local yawRot = Rotation.fromEuler(Vector3.new(0, sirenAngleDeg, 0))
		if sirenRotor and sirenRotor:IsAlive() then
			sirenRotor.Rotation = yawRot
		end
		if sirenSpot and sirenSpot:IsAlive() then
			sirenSpot.Rotation = yawRot * SIREN_SPOT_TILT
		end

		local pulseFreq = if isSurge then 14.0 else 7.5
		local pulse = 0.70 + 0.30 * math.sin(sirenPulseClock * pulseFreq)
		local col = if isSurge then SIREN_COLOR_SURGE else SIREN_COLOR_RISING
		local spotInt = (if isSurge then 920.0 else 580.0) * pulse
		local pointInt = (if isSurge then 440.0 else 260.0) * pulse

		if sirenSpot and sirenSpot:IsAlive() then
			sirenSpot.Light = {
				LightColor = col,
				Intensity = spotInt,
				Range = if isSurge then 92 else 78,
			}
		end
		if sirenPoint and sirenPoint:IsAlive() then
			sirenPoint.Light = {
				LightColor = col,
				Intensity = pointInt,
				Range = if isSurge then 48 else 38,
			}
		end

		if not sirenWasActive then
			sirenWasActive = true
			if sirenDome and sirenDome:IsAlive() then
				sirenDome.Material = "SirenRubyActive"
				sirenDome.Color = SIREN_DOME_ACTIVE
			end
			if sirenLens and sirenLens:IsAlive() then
				sirenLens.Material = "SirenBeaconCore"
				sirenLens.Color = SIREN_DOME_ACTIVE
			end
			print(string.format("[GlassTide] DockFloodSiren ACTIVE (phase=%s, rotSpeed=%.0f deg/s)", sirenCurrentPhase, rotSpeed))
		end
	elseif sirenWasActive then
		sirenWasActive = false
		if sirenSpot and sirenSpot:IsAlive() then
			sirenSpot.Light = { LightColor = SIREN_COLOR_RISING, Intensity = 0, Range = 75 }
		end
		if sirenPoint and sirenPoint:IsAlive() then
			sirenPoint.Light = { LightColor = SIREN_COLOR_RISING, Intensity = 0, Range = 38 }
		end
		if sirenDome and sirenDome:IsAlive() then
			sirenDome.Material = "SirenRubyIdle"
			sirenDome.Color = SIREN_DOME_IDLE
		end
		if sirenLens and sirenLens:IsAlive() then
			sirenLens.Material = "WeatheredBrassMoving"
			sirenLens.Color = SIREN_DOME_IDLE
		end
		print(string.format("[GlassTide] DockFloodSiren IDLE (state=%s, phase=%s)", sirenCurrentMatchState, sirenCurrentPhase))
	end
end

local cycleElapsed = 0
local lastPhase: TideConfig.TidePhaseId? = nil
local waterRespawning: { [Entity]: boolean } = {}
local waterSpawnProtectUntil: { [Entity]: number } = {}
local broadcastAccum = 0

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
				light.Light = { LightColor = Color.fromRGB(255, 178, 52), Intensity = 18.0, Range = 34 }
			end
			if bell and bell:IsAlive() then
				bell.Color = Color.fromRGB(255, 200, 74)
			end
			task.wait(0.32)
			local light2 = dockBellLight
			local bell2 = dockBell
			if light2 and light2:IsAlive() then
				light2.Light = { LightColor = Color.fromRGB(250, 178, 64), Intensity = 9.0, Range = 28 }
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

-- v1.0.7 Instant-Kill Glass Tide Water (Overrides D5's 3s grace):
-- The exact instant a player off the safe Dock touches the Glass Tide water surface,
-- they are killed immediately, drop any carried relic cleanly in-world, and respawn on the Dock!
local function checkWaterContact(waterY: number)
	local now = os.clock()
	for _, player in Players.All() do
		local char = player.Avatar
		if not player:IsAlive() or not char or not char:IsAlive() or not char.Position then
			continue
		end
		if waterRespawning[player] or StageFlow.IsInStage2(player) then
			continue
		end
		if now < (waterSpawnProtectUntil[player] or 0) then
			continue
		end

		local pos = char.Position
		-- Safe Keeper's Dock (Y >= 23.5) is always dry; anywhere below it, touching water kills instantly
		local avatarBottomY = pos.Y - 3.0
		if pos.Y < TideConfig.SAFE_DOCK_MIN_Y and avatarBottomY <= (waterY + TideConfig.WATER_KILL_SURFACE_MARGIN) then
			waterRespawning[player] = true
			local dropped = LootCarry.ForceDrop(player)
			local respawnDelay = TideConfig.PLAYER_RESPAWN_DELAY
			waterSpawnProtectUntil[player] = now + respawnDelay + TideConfig.SPAWN_PROTECT_SECONDS

			if char.Locomotion ~= nil then
				char.Locomotion = { WalkSpeed = 0 }
			end

			print(string.format(
				"[GlassTide] INSTANT WATER KILL: %s touched water (feetY=%.2f <= waterY=%.2f, dropped=%s)",
				player.Name,
				avatarBottomY,
				waterY,
				tostring(dropped)
			))
			Net.SendTo(player, TideConfig.Net.PlayerDeath, {
				reason = "water",
				duration = respawnDelay,
			})
			Net.SendTo(player, TideConfig.Net.Alert, {
				text = if dropped
					then "CONSUMED BY THE GLASS TIDE — RELIC DROPPED"
					else "CONSUMED BY THE GLASS TIDE",
				kind = "danger",
			})

			task.spawn(function()
				task.wait(respawnDelay)
				waterRespawning[player] = nil
				local liveAv = player.Avatar
				if player:IsAlive() and liveAv and liveAv:IsAlive() then
					liveAv:MoveTo(TideConfig.DOCK_SPAWN_POS)
					if liveAv.Locomotion ~= nil then
						liveAv.Locomotion = { WalkSpeed = 16 }
					end
					print(string.format("[GlassTide] Respawned %s on Keeper's Dock after water kill", player.Name))
				end
			end)
		end
	end
end

local fogStart = TideConfig.PHASE_FOG.EBB.Start
local fogEnd = TideConfig.PHASE_FOG.EBB.End
local fogAccum = 0

local function updateFog(phase: TideConfig.TidePhaseId, fogMult: number, dt: number)
	local target = TideConfig.GetPhaseFog(phase)
	local desiredStart = target.Start * fogMult
	local desiredEnd = target.End * fogMult
	local alpha = math.min(1, dt * 0.5)
	fogStart += (desiredStart - fogStart) * alpha
	fogEnd += (desiredEnd - fogEnd) * alpha
	fogAccum += dt
	if fogAccum >= 0.2 then
		fogAccum = 0
		World.Fog = { Start = fogStart, End = fogEnd }
	end
end

local function returnAllPlayersToDock()
	for _, player in Players.All() do
		if StageFlow.IsInStage2(player) then
			continue
		end
		local av = player.Avatar
		if player:IsAlive() and av and av:IsAlive() and av.Position then
			if av.Position.Y < TideConfig.SAFE_DOCK_MIN_Y or av.Position.Z > 22 then
				av:MoveTo(TideConfig.DOCK_SPAWN_POS)
			end
		end
	end
end

-- Bind MatchFlow callbacks (D1, D12, D15)
MatchFlow.BindCallbacks(
	function(modifierId: TideConfig.ModifierId)
		local modDef = TideConfig.GetModifier(modifierId)
		SentinelAI.SetChaseSpeedMultiplier(modDef.sentinelChaseMult)
		SentinelAI.ClearAllStuns()
		cycleElapsed = 0
		lastPhase = nil
		table.clear(waterRespawning)
	end,
	function()
		LootCarry.RespawnAllRelics()
		Beacons.ResetAllBeacons()
		SentinelAI.ClearAllStuns()
		cycleElapsed = 0
		lastPhase = nil
	end,
	function(player: Entity, locked: boolean)
		Tools.SetShopLocked(player, locked)
	end
)
MatchFlow.Init()

task.spawn(function()
	local duration = TideConfig.GetCycleDuration()
	print(string.format("[GlassTide] TideController started (cycle = %ds, fast=%s, MatchFlow=LOBBY)", duration, tostring(TideConfig.DEBUG_FAST_CYCLE)))

	while true do
		local dt = task.wait(0.05)
		if dt <= 0 then
			continue
		end

		duration = TideConfig.GetCycleDuration()
		local matchState = MatchFlow.GetState()
		local modDef = MatchFlow.GetModifier()

		local phase: TideConfig.TidePhaseId = "EBB"
		local label = "EBB"
		local surfaceY = TideConfig.WATER_EBB_START_Y
		local phaseRemaining = duration * 0.12

		if matchState == "EXPEDITION" then
			cycleElapsed += dt
			if cycleElapsed >= duration then
				-- Cycle completed: drop any carried relics, return players safely to dock, show 6s Report
				LootCarry.ForceDropAll()
				SentinelAI.ClearAllStuns()
				returnAllPlayersToDock()
				MatchFlow.EnterReport()
				surfaceY = TideConfig.WATER_SURGE_PEAK_Y
				phase = "GLASS_SURGE"
				label = "GLASS SURGE"
				phaseRemaining = 0
			else
				phase, label, surfaceY, phaseRemaining = TideConfig.SampleCycle(cycleElapsed, modDef.id)
				if phase ~= lastPhase then
					onPhaseChanged(phase)
					lastPhase = phase
					broadcastAccum = 1
				end
				checkWaterContact(surfaceY)
			end
		elseif matchState == "REPORT" then
			surfaceY = TideConfig.WATER_SURGE_PEAK_Y
			phase = "GLASS_SURGE"
			label = "REPORT"
			phaseRemaining = 0
		else
			-- D1: LOBBY — tide does not advance until expedition begins
			surfaceY = TideConfig.WATER_EBB_START_Y
			phase = "EBB"
			label = "STANDBY"
			phaseRemaining = duration * 0.12
		end

		sirenCurrentPhase = phase
		sirenCurrentMatchState = matchState

		local w = waterEntity
		if not w or not w:IsAlive() then
			w = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
			waterEntity = w
			if w and w.Position then
				waterBaseX = w.Position.X
				waterBaseZ = w.Position.Z
			end
		end

		if w and w:IsAlive() then
			w.Position = Vector3.new(waterBaseX, surfaceY - TideConfig.WATER_HALF_HEIGHT, waterBaseZ)
		end

		updateFog(phase, if matchState == "EXPEDITION" then modDef.fogMult else 1.0, dt)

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
