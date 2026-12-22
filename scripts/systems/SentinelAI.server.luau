--!strict
-- Glass Tide (v1.0 M3) — Multi-instance server-authoritative Coral Sentinel AI.
-- Supports CoralSentinel_1 (Mid Courtyard <-> Deep Vault) and CoralSentinel_2 (Vault South <-> Obsidian Cavern).
-- Implements per-instance PATROL/CHASE/STUNNED/STRIKE, independent Stun by instance or radius,
-- shared per-player 3.5s escape grace (D14), dock safe zone disengage (Z <= 32 or Y >= 23.5, D14),
-- and Flash Surge chase speed multiplier (D12).

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")

local SentinelAI = {}

export type SentinelState = "PATROL" | "CHASE" | "STUNNED"

type SentinelInstance = {
	id: string,
	entity: Entity,
	light: Entity?,
	aura: Entity?,
	head: Entity?,
	state: SentinelState,
	stunRemaining: number,
	targetPlayer: Entity?,
	waypoints: { Vector3 },
	waypointIndex: number,
	basePos: Vector3,
	phaseOffset: number,
}

local started = false
local instances: { [string]: SentinelInstance } = {}
local instanceOrder: { string } = {}
local currentPhase: TideConfig.TidePhaseId = "EBB"
local chaseSpeedMultiplier = 1.0
local lanternByPlayer: { [Entity]: boolean } = {}
local lanternLevelByPlayer: { [Entity]: number } = {}
local strikeCooldownByPlayer: { [Entity]: number } = {}
local lastSpottedAlert: { [Entity]: number } = {}

local SPOTTED_ALERT_COOLDOWN = 8.0

local WAYPOINTS_BY_ID: { [string]: { Vector3 } } = {
	CoralSentinel_1 = {
		Vector3.new(-12, 12.2, 92),
		Vector3.new(12, 12.2, 94),
		Vector3.new(0, 12.2, 110),
		Vector3.new(0, 6.2, 130),
		Vector3.new(-11, 6.2, 148),
		Vector3.new(11, 6.2, 150),
		Vector3.new(0, 6.2, 130),
		Vector3.new(0, 12.2, 110),
	},
	CoralSentinel_2 = {
		Vector3.new(-12, 6.2, 158),
		Vector3.new(12, 6.2, 158),
		Vector3.new(0, 6.2, 168),
		Vector3.new(-8, 6.2, 179),
		Vector3.new(8, 6.2, 179),
		Vector3.new(0, 6.2, 168),
	},
}

local CYAN_NORMAL = Color.fromRGB(40, 224, 220)
local CYAN_LIGHT = Color.fromRGB(52, 240, 235)
local AMBER_STUN = Color.fromRGB(245, 185, 92)

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function applyVisualMood(inst: SentinelInstance, stunned: boolean)
	local s = inst.entity
	if not s or not s:IsAlive() then
		return
	end
	if stunned then
		s.Color = AMBER_STUN
		if inst.head and inst.head:IsAlive() then
			inst.head.Color = AMBER_STUN
		end
		if inst.aura and inst.aura:IsAlive() then
			inst.aura.Color = AMBER_STUN
		end
		if inst.light and inst.light:IsAlive() then
			inst.light.Light = { LightColor = AMBER_STUN, Intensity = 1.4, Range = 12 }
		end
	else
		s.Color = CYAN_NORMAL
		if inst.head and inst.head:IsAlive() then
			inst.head.Color = Color.fromRGB(72, 250, 240)
		end
		if inst.aura and inst.aura:IsAlive() then
			inst.aura.Color = Color.fromRGB(66, 250, 242)
		end
		if inst.light and inst.light:IsAlive() then
			inst.light.Light = { LightColor = CYAN_LIGHT, Intensity = 4.2, Range = 20 }
		end
	end
end

local function setState(inst: SentinelInstance, nextState: SentinelState)
	if inst.state ~= nextState then
		print(string.format("[GlassTide] %s state: %s -> %s", inst.id, inst.state, nextState))
		inst.state = nextState
		applyVisualMood(inst, nextState == "STUNNED")
	end
end

function SentinelAI.SetTidePhase(phase: TideConfig.TidePhaseId)
	currentPhase = phase
end

function SentinelAI.SetChaseSpeedMultiplier(mult: number)
	chaseSpeedMultiplier = math.clamp(mult, 0.5, 2.0)
end

function SentinelAI.SetPlayerLantern(player: Entity, isOn: boolean, lanternLevel: number?)
	lanternByPlayer[player] = isOn
	if lanternLevel ~= nil then
		lanternLevelByPlayer[player] = lanternLevel
	end
end

function SentinelAI.GetNearest(position: Vector3): (string?, Vector3?, number)
	local bestId: string? = nil
	local bestPos: Vector3? = nil
	local bestDist = math.huge
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() and inst.entity.Position then
			local d = distance3(position, inst.entity.Position)
			if d < bestDist then
				bestDist = d
				bestId = id
				bestPos = inst.entity.Position
			end
		end
	end
	return bestId, bestPos, bestDist
end

function SentinelAI.GetNearestActiveDistance(position: Vector3): number
	local bestDist = math.huge
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() and inst.entity.Position and inst.state ~= "STUNNED" then
			local d = distance3(position, inst.entity.Position)
			if d < bestDist then
				bestDist = d
			end
		end
	end
	return bestDist
end

-- Backwards-compatible wrapper returning CoralSentinel_1 position (or first alive sentinel)
function SentinelAI.GetPosition(sentinelId: string?): Vector3?
	if sentinelId then
		local inst = instances[sentinelId]
		if inst and inst.entity:IsAlive() then
			return inst.entity.Position
		end
		return nil
	end
	local first = instances["CoralSentinel_1"]
	if first and first.entity:IsAlive() then
		return first.entity.Position
	end
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() then
			return inst.entity.Position
		end
	end
	return nil
end

function SentinelAI.IsStunned(sentinelId: string?): boolean
	if sentinelId then
		local inst = instances[sentinelId]
		return inst ~= nil and inst.state == "STUNNED"
	end
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.state ~= "STUNNED" then
			return false
		end
	end
	return #instanceOrder > 0
end

function SentinelAI.GetState(sentinelId: string): SentinelState?
	local inst = instances[sentinelId]
	return if inst then inst.state else nil
end

function SentinelAI.Stun(duration: number, sourcePlayer: Entity?, sentinelId: string?): boolean
	local targetInst: SentinelInstance? = nil
	if sentinelId then
		targetInst = instances[sentinelId]
	elseif sourcePlayer and sourcePlayer.Avatar and sourcePlayer.Avatar.Position then
		local nearId = SentinelAI.GetNearest(sourcePlayer.Avatar.Position)
		if nearId then
			targetInst = instances[nearId]
		end
	else
		targetInst = instances["CoralSentinel_1"]
	end

	if not targetInst or not targetInst.entity:IsAlive() then
		return false
	end

	targetInst.stunRemaining = math.max(targetInst.stunRemaining, duration)
	targetInst.targetPlayer = nil
	setState(targetInst, "STUNNED")
	local by = if sourcePlayer then sourcePlayer.Name else "unknown"
	print(string.format("[GlassTide] %s STUNNED for %.1fs by %s", targetInst.id, duration, by))
	return true
end

function SentinelAI.StunInRadius(origin: Vector3, radius: number, duration: number, sourcePlayer: Entity?): number
	local count = 0
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() and inst.entity.Position then
			local d = distance3(origin, inst.entity.Position)
			if d <= radius then
				if SentinelAI.Stun(duration, sourcePlayer, id) then
					count += 1
				end
			end
		end
	end
	return count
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
	-- D14: Sentinels disengage and return to PATROL if target enters dock safe zone (Z <= 32 or Y >= 23.5)
	return pos.Y < TideConfig.SAFE_DOCK_MIN_Y and pos.Z > 32
end

local function findChaseTarget(sentinelPos: Vector3): Entity?
	local bestPlayer: Entity? = nil
	local bestDist = math.huge
	for _, player in Players.All() do
		local av = getPlayerAvatar(player)
		if av and av.Position and isInSentinelArena(av.Position) then
			-- D14: shared per-player escape grace blocks ALL Sentinels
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

local function performStrike(inst: SentinelInstance, player: Entity, sentinelPos: Vector3)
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
		safePos = Vector3.new(p.X + nx * 4.5, p.Y + 1.5, p.Z + nz * 4.5)
	end

	av:MoveTo(safePos)
	local dropped = LootCarry.ForceDrop(player)
	-- D14: 3.5s grace is per player and blocks strikes from ALL Sentinels
	strikeCooldownByPlayer[player] = TideConfig.SENTINEL.StrikeGraceCooldown
	inst.targetPlayer = nil
	setState(inst, "PATROL")

	print(string.format("[GlassTide] %s STRUCK %s (relicDropped=%s, 3.5s multi-sentinel grace active)", inst.id, player.Name, tostring(dropped)))
	Net.SendTo(player, TideConfig.Net.Alert, {
		text = if dropped
			then "STRUCK BY CORAL SENTINEL — RELIC DROPPED"
			else "STRUCK BY CORAL SENTINEL — ESCAPE!",
		kind = "danger",
	})
end

local function findSentinelChild(root: Entity, prefix: string): Entity?
	for _, desc in root:Descendants() do
		if string.sub(desc.Name, 1, #prefix) == prefix then
			return desc
		end
	end
	return nil
end

local function stepInstance(inst: SentinelInstance, elapsed: number, dt: number)
	local cur = inst.entity
	if not cur or not cur:IsAlive() then
		return
	end

	if inst.state == "STUNNED" then
		inst.stunRemaining -= dt
		local shiver = math.sin(elapsed * 26 + inst.phaseOffset) * 0.12
		cur.Position = Vector3.new(inst.basePos.X + shiver, inst.basePos.Y, inst.basePos.Z)
		if inst.stunRemaining <= 0 then
			inst.stunRemaining = 0
			setState(inst, "PATROL")
		end
		return
	end

	if inst.state == "PATROL" then
		local found = findChaseTarget(inst.basePos)
		if found then
			inst.targetPlayer = found
			setState(inst, "CHASE")
			warnSpotted(found)
		end
	end

	local goalPos: Vector3
	local moveSpeed = TideConfig.SENTINEL.PatrolSpeed

	if inst.state == "CHASE" then
		local tp = inst.targetPlayer
		local av = if tp then getPlayerAvatar(tp) else nil
		if not tp or not av or not av.Position or not isInSentinelArena(av.Position) then
			inst.targetPlayer = nil
			setState(inst, "PATROL")
			goalPos = inst.waypoints[inst.waypointIndex]
		else
			local avPos = av.Position
			local dist = distance3(inst.basePos, avPos)
			if dist > TideConfig.SENTINEL.LoseTargetRadius then
				inst.targetPlayer = nil
				setState(inst, "PATROL")
				goalPos = inst.waypoints[inst.waypointIndex]
			elseif dist <= TideConfig.SENTINEL.StrikeRadius and (strikeCooldownByPlayer[tp] or 0) <= 0 then
				performStrike(inst, tp, inst.basePos)
				goalPos = inst.waypoints[inst.waypointIndex]
			else
				goalPos = Vector3.new(avPos.X, avPos.Y + 1.5, avPos.Z)
				local baseChase = if currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE"
					then TideConfig.SENTINEL.SurgeChaseSpeed
					else TideConfig.SENTINEL.ChaseSpeed
				moveSpeed = baseChase * chaseSpeedMultiplier
			end
		end
	else
		goalPos = inst.waypoints[inst.waypointIndex]
		if distance3(inst.basePos, goalPos) < 1.6 then
			inst.waypointIndex = (inst.waypointIndex % #inst.waypoints) + 1
			goalPos = inst.waypoints[inst.waypointIndex]
		end
	end

	local dx = goalPos.X - inst.basePos.X
	local dy = goalPos.Y - inst.basePos.Y
	local dz = goalPos.Z - inst.basePos.Z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist > 0.05 then
		local step = math.min(dist, moveSpeed * dt)
		local inv = step / dist
		inst.basePos = Vector3.new(inst.basePos.X + dx * inv, inst.basePos.Y + dy * inv, inst.basePos.Z + dz * inv)

		local horiz = math.sqrt(dx * dx + dz * dz)
		if horiz > 0.05 then
			cur.Rotation = Rotation.lookAt(Vector3.new(dx / horiz, 0, dz / horiz), Vector3.YAxis)
		end
	end

	local hoverBob = math.sin(elapsed * 2.6 + inst.phaseOffset) * 0.45
	cur.Position = Vector3.new(inst.basePos.X, inst.basePos.Y + hoverBob, inst.basePos.Z)
end

function SentinelAI.Init()
	if started then
		return
	end
	started = true

	local foundCount = 0
	for idx, name in TideConfig.SENTINEL_ENTITY_NAMES do
		local ent = World.FindDescendant(name)
		if ent then
			if ent.Collider ~= nil then
				ent:Remove(Component.Collider)
			end
			for _, desc in ent:Descendants() do
				if desc.Collider ~= nil then
					desc:Remove(Component.Collider)
				end
			end
			local wps = WAYPOINTS_BY_ID[name] or WAYPOINTS_BY_ID["CoralSentinel_1"]
			local inst: SentinelInstance = {
				id = name,
				entity = ent,
				light = findSentinelChild(ent, "SentinelLight"),
				aura = findSentinelChild(ent, "SentinelAura"),
				head = findSentinelChild(ent, "SentinelHead"),
				state = "PATROL",
				stunRemaining = 0,
				targetPlayer = nil,
				waypoints = wps,
				waypointIndex = 1,
				basePos = ent.Position or wps[1],
				phaseOffset = idx * 1.7,
			}
			instances[name] = inst
			table.insert(instanceOrder, name)
			foundCount += 1
			print(string.format("[GlassTide] SentinelAI registered %s at %s (%d waypoints)", name, tostring(inst.basePos), #wps))
		else
			warn("[GlassTide] Sentinel not found in world: " .. name)
		end
	end

	print(string.format("[GlassTide] SentinelAI initialized (%d/%d Sentinels active)", foundCount, #TideConfig.SENTINEL_ENTITY_NAMES))

	task.spawn(function()
		local elapsed = 0
		while true do
			local dt = task.wait(0.05)
			if dt <= 0 then
				continue
			end
			elapsed += dt

			-- Decay shared per-player strike escape grace timers (D14)
			for p, rem in table.clone(strikeCooldownByPlayer) do
				local nextRem = rem - dt
				if nextRem <= 0 then
					strikeCooldownByPlayer[p] = nil
				else
					strikeCooldownByPlayer[p] = nextRem
				end
			end

			for _, id in instanceOrder do
				local inst = instances[id]
				if inst then
					stepInstance(inst, elapsed, dt)
				end
			end
		end
	end)
end

return SentinelAI
