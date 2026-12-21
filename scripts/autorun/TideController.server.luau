--!strict
-- Glass Tide (v0.1) — Server-authoritative tide cycle clock, water height interpolation,
-- bell phase transitions, and submersion hazard check.

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("../systems/LootCarry.server")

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

local cycleElapsed = 0
local lastPhase: TideConfig.TidePhaseId? = nil
local submergedSeconds: { [Entity]: number } = {}
local broadcastAccum = 0

local function broadcastAlert(text: string, kind: string)
	Net.SendAll(TideConfig.Net.Alert, {
		text = text,
		kind = kind,
	})
end

local function onPhaseChanged(newPhase: TideConfig.TidePhaseId)
	if newPhase == "EBB" then
		-- Respawn delivered/lost Quartz Cores at the start of each new cycle
		if lastPhase ~= nil then
			LootCarry.RespawnAllRelics()
		end
		broadcastAlert("EBB — DEEP VAULTS OPENING", "info")
	elseif newPhase == "LOW_FLOOR" then
		broadcastAlert("LOW FLOOR — VAULTS EXPOSED", "info")
	elseif newPhase == "RISING_TIDE" then
		broadcastAlert("1ST BELL — THE GLASS TIDE IS RISING", "bell1")
	elseif newPhase == "GLASS_SURGE" then
		broadcastAlert("3RD BELL — GLASS SURGE! RETURN TO DOCK", "bell3")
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
			if nextSub >= TideConfig.SUBMERGE_TIMEOUT_SECONDS then
				submergedSeconds[player] = 0
				local dropped = LootCarry.ForceDrop(player)
				char:MoveTo(TideConfig.DOCK_SPAWN_POS)
				print(string.format("[GlassTide] Submerged: %s returned to dock (dropped=%s)", player.Name, tostring(dropped)))
				Net.SendTo(player, TideConfig.Net.Alert, {
					text = if dropped
						then "SUBMERGED — RELIC LOST"
						else "SUBMERGED — RETURNED TO DOCK",
					kind = "danger",
				})
			end
		else
			submergedSeconds[player] = 0
		end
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

		-- Lazy lookup if the water entity appeared slightly after startup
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

		if w and w:IsAlive() then
			w.Position = Vector3.new(waterBaseX, waterY, waterBaseZ)
		end

		if phase ~= lastPhase then
			onPhaseChanged(phase)
			lastPhase = phase
			broadcastAccum = 1 -- force immediate broadcast
		end

		checkSubmersion(phase, waterY, dt)

		broadcastAccum += dt
		if broadcastAccum >= 0.1 then
			broadcastAccum = 0
			Net.SendAll(TideConfig.Net.TideState, {
				phase = phase,
				label = label,
				timeRemaining = phaseRemaining,
				waterY = waterY,
				cycleDuration = duration,
			})
		end
	end
end)
