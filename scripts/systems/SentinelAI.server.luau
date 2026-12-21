--!strict
-- Glass Tide (v0.3) — Server-authoritative Coral Sentinel AI (PATROL, CHASE, STUNNED, STRIKE).
-- Uses player.Avatar for all player position checks and knockback.

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")

local SentinelAI = {}

export type SentinelState = "PATROL" | "CHASE" | "STUNNED"

local started = false
local sentinel: Entity? = nil
local sentinelLight: Entity? = nil
local sentinelAura: Entity? = nil
local sentinelHead: Entity? = nil

local state: SentinelState = "PATROL"
local stunRemaining = 0
local currentPhase: TideConfig.TidePhaseId = "EBB"
local targetPlayer: Entity? = nil
local lanternByPlayer: { [Entity]: boolean } = {}
local lanternLevelByPlayer: { [Entity]: number } = {}
local strikeCooldownByPlayer: { [Entity]: number } = {}

-- Patrol loop across Mid Courtyard (Y=8 -> hover 12.2) and Deep Vault (Y=2 -> hover 6.2)
-- Traverses cleanly along the Mid-to-Vault ramp center (X=0, Z=112..128)
local PATROL_WAYPOINTS: { Vector3 } = {
	Vector3.new(-12, 12.2, 92),
	Vector3.new(12, 12.2, 94),
	Vector3.new(0, 12.2, 110),
	Vector3.new(0, 6.2, 130),
	Vector3.new(-11, 6.2, 148),
	Vector3.new(11, 6.2, 150),
	Vector3.new(0, 6.2, 130),
	Vector3.new(0, 12.2, 110),
}
local waypointIndex = 1

local CYAN_NORMAL = Color.fromRGB(40, 224, 220)
local CYAN_LIGHT = Color.fromRGB(52, 240, 235)
local AMBER_STUN = Color.fromRGB(245, 185, 92)

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function applyVisualMood(stunned: boolean)
	local s = sentinel
	if not s or not s:IsAlive() then
		return
	end
	if stunned then
		s.Color = AMBER_STUN
		if sentinelHead and sentinelHead:IsAlive() then
			sentinelHead.Color = AMBER_STUN
		end
		if sentinelAura and sentinelAura:IsAlive() then
			sentinelAura.Color = AMBER_STUN
		end
		if sentinelLight and sentinelLight:IsAlive() then
			sentinelLight.Light = { LightColor = AMBER_STUN, Intensity = 1.4, Range = 12 }
		end
	else
		s.Color = CYAN_NORMAL
		if sentinelHead and sentinelHead:IsAlive() then
			sentinelHead.Color = Color.fromRGB(72, 250, 240)
		end
		if sentinelAura and sentinelAura:IsAlive() then
			sentinelAura.Color = Color.fromRGB(66, 250, 242)
		end
		if sentinelLight and sentinelLight:IsAlive() then
			sentinelLight.Light = { LightColor = CYAN_LIGHT, Intensity = 3.8, Range = 20 }
		end
	end
end

local function setState(nextState: SentinelState)
	if state ~= nextState then
		print(string.format("[GlassTide] CoralSentinel_1 state: %s -> %s", state, nextState))
		state = nextState
		applyVisualMood(nextState == "STUNNED")
	end
end

function SentinelAI.SetTidePhase(phase: TideConfig.TidePhaseId)
	currentPhase = phase
end

function SentinelAI.SetPlayerLantern(player: Entity, isOn: boolean, lanternLevel: number?)
	lanternByPlayer[player] = isOn
	if lanternLevel ~= nil then
		lanternLevelByPlayer[player] = lanternLevel
	end
end

function SentinelAI.GetPosition(): Vector3?
	local s = sentinel
	if s and s:IsAlive() then
		return s.Position
	end
	return nil
end

function SentinelAI.IsStunned(): boolean
	return state == "STUNNED"
end

function SentinelAI.Stun(duration: number, sourcePlayer: Entity?): boolean
	local s = sentinel
	if not s or not s:IsAlive() then
		return false
	end
	stunRemaining = math.max(stunRemaining, duration)
	targetPlayer = nil
	setState("STUNNED")
	local by = if sourcePlayer then sourcePlayer.Name else "unknown"
	print(string.format("[GlassTide] CoralSentinel_1 STUNNED for %.1fs by %s", duration, by))
	return true
end

local function getPlayerAvatar(player: Entity): Entity?
	if not player:IsAlive() then
		return nil
	end
	local av = player.Avatar
	if av and av:IsAlive() and av.Position ~= nil then
		return av
	end
	return nil
end

local function isInSentinelArena(pos: Vector3): boolean
	-- Sentinel patrols ruins only; never invades Keeper's Dock (Y >= 23.5)
	return pos.Y < TideConfig.SAFE_DOCK_MIN_Y and pos.Z > 32
end

local function findChaseTarget(sentinelPos: Vector3): Entity?
	local bestPlayer: Entity? = nil
	local bestDist = math.huge
	for _, player in Players.All() do
		local av = getPlayerAvatar(player)
		if av and av.Position and isInSentinelArena(av.Position) then
			local grace = strikeCooldownByPlayer[player] or 0
			if grace <= 0 then
				local detectRadius = TideConfig.SENTINEL.DetectRadius
				if lanternByPlayer[player] then
					local lv = lanternLevelByPlayer[player] or 0
					local _, aggroBonus = TideConfig.GetLanternStats(lv)
					detectRadius = TideConfig.SENTINEL.DetectRadius + aggroBonus
				end
				local d = distance3(sentinelPos, av.Position)
				if d <= detectRadius and d < bestDist then
					bestDist = d
					bestPlayer = player
				end
			end
		end
	end
	return bestPlayer
end

local SPOTTED_ALERT_COOLDOWN = 8.0
local lastSpottedAlert: { [Entity]: number } = {}

local function warnSpotted(player: Entity)
	local now = os.clock()
	if now - (lastSpottedAlert[player] or -math.huge) < SPOTTED_ALERT_COOLDOWN then
		return
	end
	lastSpottedAlert[player] = now
	Net.SendTo(player, TideConfig.Net.Alert, {
		text = if lanternByPlayer[player]
			then "THE SENTINEL SEES YOUR LIGHT"
			else "THE SENTINEL HAS FOUND YOU",
		kind = "danger",
	})
end

local function performStrike(player: Entity, sentinelPos: Vector3)
	local av = getPlayerAvatar(player)
	if not av or not av.Position then
		return
	end
	local p = av.Position
	local dx = p.X - sentinelPos.X
	local dz = p.Z - sentinelPos.Z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 0.01 then
		dx, dz, len = 0, -1, 1
	end
	local nx = dx / len
	local nz = dz / len

	-- Apply fair knockback away from Sentinel, snapped safely above ground
	local desired = Vector3.new(
		p.X + nx * TideConfig.SENTINEL.KnockbackDistance,
		p.Y + 2.5,
		p.Z + nz * TideConfig.SENTINEL.KnockbackDistance
	)
	local groundHit = Physics.Raycast(desired, Vector3.new(0, -1, 0), 12.0, {
		Exclude = { av },
	})
	local safePos: Vector3
	if groundHit and groundHit.Position then
		safePos = Vector3.new(groundHit.Position.X, groundHit.Position.Y + 3.0, groundHit.Position.Z)
	else
		-- Shorter knockback if near a ledge so player isn't thrown off the map
		safePos = Vector3.new(p.X + nx * 4.5, p.Y + 1.5, p.Z + nz * 4.5)
	end

	av:MoveTo(safePos)
	local dropped = LootCarry.ForceDrop(player)
	strikeCooldownByPlayer[player] = TideConfig.SENTINEL.StrikeGraceCooldown
	targetPlayer = nil
	setState("PATROL")

	print(string.format("[GlassTide] CoralSentinel_1 STRUCK %s (relicDropped=%s)", player.Name, tostring(dropped)))
	Net.SendTo(player, TideConfig.Net.Alert, {
		text = if dropped
			then "STRUCK BY CORAL SENTINEL — RELIC DROPPED"
			else "STRUCK BY CORAL SENTINEL — ESCAPE!",
		kind = "danger",
	})
end

function SentinelAI.Init()
	if started then
		return
	end
	started = true

	sentinel = World.FindDescendant(TideConfig.SENTINEL_ENTITY_NAME)
	local s = sentinel
	if not s then
		warn("[GlassTide] CoralSentinel_1 not found in world")
		return
	end
	sentinelLight = s:FindDescendant("SentinelLight")
	sentinelAura = s:FindDescendant("SentinelAura")
	sentinelHead = s:FindDescendant("SentinelHead")

	print(string.format("[GlassTide] SentinelAI initialized (%s at %s)", s.Name, tostring(s.Position)))

	task.spawn(function()
		local elapsed = 0
		local basePos: Vector3 = s.Position or PATROL_WAYPOINTS[1]

		while true do
			local dt = task.wait(0.05)
			if dt <= 0 then
				continue
			end
			elapsed += dt

			local cur = sentinel
			if not cur or not cur:IsAlive() then
				continue
			end

			-- Decay per-player strike escape grace timers
			for p, rem in table.clone(strikeCooldownByPlayer) do
				local nextRem = rem - dt
				if nextRem <= 0 then
					strikeCooldownByPlayer[p] = nil
				else
					strikeCooldownByPlayer[p] = nextRem
				end
			end

			if state == "STUNNED" then
				stunRemaining -= dt
				-- Subtle shiver while stunned
				local shiver = math.sin(elapsed * 26) * 0.12
				cur.Position = Vector3.new(basePos.X + shiver, basePos.Y, basePos.Z)
				if stunRemaining <= 0 then
					stunRemaining = 0
					setState("PATROL")
				end
				continue
			end

			-- Check chase target
			if state == "PATROL" then
				local found = findChaseTarget(basePos)
				if found then
					targetPlayer = found
					setState("CHASE")
					warnSpotted(found)
				end
			end

			local goalPos: Vector3
			local moveSpeed = TideConfig.SENTINEL.PatrolSpeed

			if state == "CHASE" then
				local tp = targetPlayer
				local av = if tp then getPlayerAvatar(tp) else nil
				if not tp or not av or not av.Position or not isInSentinelArena(av.Position) then
					targetPlayer = nil
					setState("PATROL")
					goalPos = PATROL_WAYPOINTS[waypointIndex]
				else
					local avPos = av.Position
					local dist = distance3(basePos, avPos)
					if dist > TideConfig.SENTINEL.LoseTargetRadius then
						targetPlayer = nil
						setState("PATROL")
						goalPos = PATROL_WAYPOINTS[waypointIndex]
					elseif dist <= TideConfig.SENTINEL.StrikeRadius and (strikeCooldownByPlayer[tp] or 0) <= 0 then
						performStrike(tp, basePos)
						goalPos = PATROL_WAYPOINTS[waypointIndex]
					else
						goalPos = Vector3.new(avPos.X, avPos.Y + 1.5, avPos.Z)
						moveSpeed = if currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE"
							then TideConfig.SENTINEL.SurgeChaseSpeed
							else TideConfig.SENTINEL.ChaseSpeed
					end
				end
			else
				goalPos = PATROL_WAYPOINTS[waypointIndex]
				if distance3(basePos, goalPos) < 1.6 then
					waypointIndex = (waypointIndex % #PATROL_WAYPOINTS) + 1
					goalPos = PATROL_WAYPOINTS[waypointIndex]
				end
			end

			-- Smoothly step basePos toward goalPos
			local dx = goalPos.X - basePos.X
			local dy = goalPos.Y - basePos.Y
			local dz = goalPos.Z - basePos.Z
			local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
			if dist > 0.05 then
				local step = math.min(dist, moveSpeed * dt)
				local inv = step / dist
				basePos = Vector3.new(basePos.X + dx * inv, basePos.Y + dy * inv, basePos.Z + dz * inv)

				-- Face direction of travel (horizontal yaw)
				local horiz = math.sqrt(dx * dx + dz * dz)
				if horiz > 0.05 then
					cur.Rotation = Rotation.lookAt(Vector3.new(dx / horiz, 0, dz / horiz), Vector3.YAxis)
				end
			end

			-- Apply organic floating bob
			local hoverBob = math.sin(elapsed * 2.6) * 0.45
			cur.Position = Vector3.new(basePos.X, basePos.Y + hoverBob, basePos.Z)
		end
	end)
end

return SentinelAI
