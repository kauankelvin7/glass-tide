--!strict
-- Glass Tide (v1.3.7) — Limbless 32-Block Living Crystal-Cluster Coral Sentinels
-- with True All-Block Physics Shatter Swarm (SHATTER_BYPASS) & Hard Anti-Ocean Guard.
--   1. NO arms, NO legs, NO humanoid limbs! Each Sentinel is built directly from
--      32 distinct faceted crystal/obsidian cubes arranged around a glowing core.
--   2. On solid wall blockage, ALL 32 actual body cubes explode apart with real
--      simulated velocity, drag, 3D angular spin, wall-bounce raycast deflection,
--      and homing flight steering around the open side(s) of the wall at low-to-mid
--      altitude (+1.5u..+5.5u) pursuing the player, then magnetically reassemble!
--   3. Hard Anti-Ocean Guard: neither assembled Sentinels nor shattered cubes can
--      ever fall off edges or sink under GlassTideWater.
--   4. Zero solid Colliders on any Sentinel block (badColliders = 0).

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")
local StageFlow = require("./StageFlow.server")
local MonsterNav = require("./MonsterNav.server")

local SentinelAI = {}

export type SentinelState = "SCATTERED_FORAGE" | "REASSEMBLE_ON_TOUCH" | "PATROL" | "CHASE" | "STUNNED" | "SHATTER_BYPASS" | "RELOCATE_RELIC"
type BypassPhase = "BURST" | "SWARM" | "REFORM"
type ForagePhase = "IDLE" | "FETCH" | "CARRY"

type CrystalBlock = {
	ent: Entity,
	restOffset: Vector3,
	restSize: Vector3,
	restRotEuler: Vector3,
	layer: number, -- 0 = core, 1 = inner ring, 2 = outer jagged shards
	baseColor: Color,
	-- Real physics simulation state during SHATTER_BYPASS & SCATTERED_FORAGE
	pos: Vector3,
	vel: Vector3,
	rotEuler: Vector3,
	angVel: Vector3,
	phaseSeed: number,
	targetHover: number,
	isCore: boolean,
	-- v1.4.0 Scattered foraging & magnetic reassembly state
	role: "FORAGE" | "PROWL",
	forageSlot: number,
	scatterTarget: Vector3,
	scatterGroundY: number,
	scatterStartPos: Vector3,
	prowlTimer: number,
}

type SentinelInstance = {
	id: string,
	entity: Entity,
	light: Entity?,
	blocks: { CrystalBlock },
	state: SentinelState,
	resumeState: "PATROL" | "CHASE",
	stunRemaining: number,
	targetPlayer: Entity?,
	waypoints: { Vector3 },
	dryRetreatPoints: { Vector3 },
	waypointIndex: number,
	basePos: Vector3,
	lastGroundY: number,
	phaseOffset: number,
	headingYaw: number,
	tiltPitch: number,
	shatterCooldown: number,
	bypassPhase: BypassPhase,
	bypassMode: "GAP" | "SIDE",
	bypassTimer: number,
	bypassSidePoint: Vector3,
	bypassThroughPoint: Vector3,
	bypassGapY: number,
	bypassStage: number,
	bypassSwarmCenter: Vector3,
	waterEntity: Entity?,
	-- v1.3.9 Ranged crystal-block shock throw state
	throwCooldown: number,
	throwPhase: "IDLE" | "CHARGE" | "FLY" | "RETURN",
	throwTimer: number,
	throwBlockIdx: number,
	throwTargetPlayer: Entity?,
	throwPos: Vector3,
	throwDir: Vector3,
	throwOriginPos: Vector3,
	-- v1.3.9.1 Smart pathfinding & stuck/oscillation watchdog
	pathWaypoints: { Vector3 },
	pathIndex: number,
	pathRefreshTimer: number,
	pathLastTargetPos: Vector3?,
	watchdogAnchorPos: Vector3,
	watchdogTimer: number,
	-- v1.3.12 Patrol relic relocation AI state
	relocateCooldown: number,
	relocatePhase: "IDLE" | "FETCH" | "CARRY",
	relocateRelicName: string?,
	relocateOldPos: Vector3?,
	relocateDest: Vector3?,
	-- v1.4.0 Scattered crystal-foraging & touch-triggered reassembly state
	foragePhase: ForagePhase,
	forageCooldown: number,
	forageAnchor: Vector3,
	forageGroundY: number,
	foragePath: { Vector3 },
	foragePathIdx: number,
	foragePathTimer: number,
	forageRelicEnt: Entity?,
	forageRelicName: string?,
	forageOldPos: Vector3?,
	forageDest: Vector3?,
	reassembleTimer: number,
	reassembleAnchor: Vector3,
	reassembleTouchedIdx: number,
	reassembleTargetPlayer: Entity?,
	reassembleForPatrol: boolean,
	scatterPhaseTimer: number,
	assembledPatrolTimer: number,
	loseTargetTimer: number,
	scatterPoints: { Vector3 },
}

local started = false
local instances: { [string]: SentinelInstance } = {}
local instanceOrder: { string } = {}
local currentPhase: TideConfig.TidePhaseId = "EBB"
local chaseSpeedMultiplier = 1.0
local lanternByPlayer: { [Entity]: boolean } = {}
local lanternLevelByPlayer: { [Entity]: number } = {}
local strikeCooldownByPlayer: { [Entity]: number } = {}
local respawningByPlayer: { [Entity]: boolean } = {}
local lastSpottedAlert: { [Entity]: number } = {}
local lastChasedByPlayer: { [Entity]: boolean } = {}

local SPOTTED_ALERT_COOLDOWN = 8.0
local CLOSE_CHASE_PANIC_RADIUS = 28.0
local SENTINEL_BODY_RADIUS = 1.8
local GLIDE_HEIGHT_ABOVE_GROUND = 2.2
local WATER_CLEARANCE_ASSEMBLED = 0.8
local WATER_CLEARANCE_SWARM = 1.8
local SHATTER_BURST_SECONDS = 0.35
local SHATTER_SWARM_MIN_SECONDS = 1.05
local SHATTER_SWARM_MAX_SECONDS = 2.35
local SHATTER_REFORM_SECONDS = 0.40
local SHATTER_COOLDOWN_SECONDS = 2.60
local SWARM_CENTER_SPEED = 17.5

-- v1.4.1 Clean 12-Cube Grounded Foraging & Touch-Triggered Magnetic Reassembly tuning
local SCATTER_CUBE_SIZE = Vector3.new(0.58, 0.58, 0.58)
local TOUCH_CUBE_SIZE = Vector3.new(0.86, 0.86, 0.86)
local FORAGE_GROUP_COUNT = 3
local GROUND_SKITTER_OFFSET = 0.45
local FORAGE_PICKUP_XZ_RANGE = 4.5
local FORAGE_DROP_XZ_RANGE = 3.0
local FORAGE_MOVE_SPEED = 11.5
local FORAGE_INITIAL_COOLDOWN = 1.5
local FORAGE_REPEAT_COOLDOWN = 10.0
local TOUCH_TRIGGER_XZ_RANGE = 3.0
local TOUCH_TRIGGER_MAX_DY = 4.0
local REASSEMBLE_DURATION = 0.85
local SCATTER_PHASE_MIN_SECONDS = 14.0
local SCATTER_PHASE_MAX_SECONDS = 18.0
local ASSEMBLED_PATROL_MIN_SECONDS = 10.0
local ASSEMBLED_PATROL_MAX_SECONDS = 14.0
local LOSE_TARGET_SCATTER_SECONDS = 10.0
local WATER_CLEARANCE_SCATTER = 0.55
local SCATTER_MIN_Z = 34.5
local SCATTER_MAX_Y = 21.8

local CRIMSON_TOUCH = Color.fromRGB(255, 62, 78)
local claimedRelicsBySentinel: { [string]: string } = {}

-- Verified dry spread-out ruin scatter spots (strictly Z > 34, Y < 22, separated 5..14u apart!)
local SCATTER_POINTS_BY_ID: { [string]: { Vector3 } } = {
	CoralSentinel_1 = {
		Vector3.new(-15, 14.0, 44),
		Vector3.new(0,   14.0, 46),
		Vector3.new(15,  14.0, 44),
		Vector3.new(-14, 14.0, 56),
		Vector3.new(14,  14.0, 56),
		Vector3.new(-6,  14.0, 58),
		Vector3.new(6,   14.0, 58),
		Vector3.new(-16, 8.0,  84),
		Vector3.new(16,  8.0,  84),
		Vector3.new(-12, 8.0,  94),
		Vector3.new(12,  8.0,  94),
		Vector3.new(-18, 8.0,  104),
		Vector3.new(18,  8.0,  104),
		Vector3.new(-6,  8.0,  102),
		Vector3.new(6,   8.0,  102),
		Vector3.new(-10, 8.0,  112),
		Vector3.new(10,  8.0,  112),
		Vector3.new(0,   8.0,  110),
	},
	CoralSentinel_2 = {
		Vector3.new(-16, 2.0, 134),
		Vector3.new(0,   2.0, 134),
		Vector3.new(16,  2.0, 134),
		Vector3.new(-18, 2.0, 144),
		Vector3.new(-8,  2.0, 146),
		Vector3.new(8,   2.0, 146),
		Vector3.new(18,  2.0, 144),
		Vector3.new(-16, 2.0, 156),
		Vector3.new(-6,  2.0, 158),
		Vector3.new(6,   2.0, 158),
		Vector3.new(16,  2.0, 156),
		Vector3.new(-14, 2.0, 168),
		Vector3.new(0,   2.0, 168),
		Vector3.new(14,  2.0, 168),
		Vector3.new(-12, 2.0, 178),
		Vector3.new(0,   2.0, 178),
		Vector3.new(12,  2.0, 178),
	},
}

local WAYPOINTS_BY_ID: { [string]: { Vector3 } } = {
	CoralSentinel_1 = {
		Vector3.new(-12, 10.2, 92),
		Vector3.new(12, 10.2, 94),
		Vector3.new(0, 10.2, 110),
		Vector3.new(0, 4.2, 130),
		Vector3.new(-11, 4.2, 148),
		Vector3.new(11, 4.2, 150),
		Vector3.new(0, 4.2, 130),
		Vector3.new(0, 10.2, 110),
	},
	CoralSentinel_2 = {
		Vector3.new(-12, 4.2, 158),
		Vector3.new(12, 4.2, 158),
		Vector3.new(0, 4.2, 168),
		Vector3.new(-8, 4.2, 179),
		Vector3.new(8, 4.2, 179),
		Vector3.new(0, 4.2, 168),
	},
}

-- Safe higher dry ruin ledges Sentinels retreat toward when rising tide floods their tile
local DRY_RETREAT_POINTS: { Vector3 } = {
	Vector3.new(0, 10.2, 96),
	Vector3.new(-10, 10.2, 92),
	Vector3.new(10, 10.2, 92),
	Vector3.new(0, 16.2, 66),
	Vector3.new(0, 4.2, 160),
}

local CYAN_BRIGHT = Color.fromRGB(68, 252, 245)
local CYAN_CORE = Color.fromRGB(40, 224, 220)
local OBSIDIAN_COLOR = Color.fromRGB(22, 28, 38)
local AMBER_STUN = Color.fromRGB(245, 185, 92)
local AMBER_DIM = Color.fromRGB(165, 112, 48)

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function distance2(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function stripCollision(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
	if ent.Body ~= nil then
		ent:Remove(Component.Body)
	end
end

local function setMaterialSafe(ent: Entity, matName: string)
	if Materials.GetMaterial(matName) ~= nil then
		ent.Material = matName
	end
end

local function getWaterSurfaceY(inst: SentinelInstance): number
	local w = inst.waterEntity
	if not w or not w:IsAlive() then
		w = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
		inst.waterEntity = w
	end
	if w and w:IsAlive() and w.Position then
		return w.Position.Y + TideConfig.WATER_HALF_HEIGHT
	end
	return TideConfig.WATER_LOW_FLOOR_Y
end

local function sendSentinelSFX(sfx: string, pos: Vector3)
	Net.SendAll(TideConfig.Net.SentinelSFX, {
		sfx = sfx,
		x = pos.X,
		y = pos.Y,
		z = pos.Z,
	})
end

-- Rotates a local vector by yaw (Y-axis deg) then pitch (X-axis deg) for assembled monolith placement
local function transformOffset(offset: Vector3, yawDeg: number, pitchDeg: number, rollDeg: number): Vector3
	local yr = math.rad(yawDeg)
	local pr = math.rad(pitchDeg)
	local rr = math.rad(rollDeg)
	-- Roll (Z)
	local cx, sx = math.cos(rr), math.sin(rr)
	local x1 = offset.X * cx - offset.Y * sx
	local y1 = offset.X * sx + offset.Y * cx
	local z1 = offset.Z
	-- Pitch (X): positive pitch tilts top FORWARD (-Z)
	local cp, sp = math.cos(pr), math.sin(pr)
	local x2 = x1
	local y2 = y1 * cp + z1 * sp
	local z2 = -y1 * sp + z1 * cp
	-- Yaw (Y)
	local cy, sy = math.cos(yr), math.sin(yr)
	local x3 = x2 * cy + z2 * sy
	local y3 = y2
	local z3 = -x2 * sy + z2 * cy
	return Vector3.new(x3, y3, z3)
end

-- Exact 12-block SCULPTED limbless crystal guardian figure (v1.4.1 — tight, crisp silhouette, NO arms/legs!)
--   * Tapered lower keel/waist (2 blocks)
--   * Molded armored torso & glowing heart core (4 blocks)
--   * Broad sweeping crystal shoulders (2 blocks)
--   * Sculpted visor-head, glowing face-slit & flaring crown (4 blocks)
local function buildCrystalBlueprint(): { { offset: Vector3, size: Vector3, rot: Vector3, layer: number, mat: string, color: Color, isCore: boolean } }
	local bp: { { offset: Vector3, size: Vector3, rot: Vector3, layer: number, mat: string, color: Color, isCore: boolean } } = {}

	local function add(ox: number, oy: number, oz: number, sx: number, sy: number, sz: number, rx: number, ry: number, rz: number, mat: string, col: Color, isCore: boolean?)
		table.insert(bp, {
			offset = Vector3.new(ox, oy, oz),
			size = Vector3.new(sx, sy, sz),
			rot = Vector3.new(rx, ry, rz),
			layer = if isCore then 0 else 1,
			mat = mat,
			color = col,
			isCore = isCore == true,
		})
	end

	-- 1. Tapered lower keel / waist (2 blocks)
	add(0.00, -1.42,  0.00, 0.72, 0.88, 0.66,  0,  45,  0, "WetObsidian",     OBSIDIAN_COLOR)
	add(0.00, -0.78, -0.10, 1.04, 0.72, 0.82,  8,   0,  0, "CoralGlass",      CYAN_CORE)

	-- 2. Molded armored chest + pulsing front core (4 blocks)
	add(0.00,  0.06,  0.00, 1.44, 1.28, 1.02,  0,   0,  0, "WetObsidian",     OBSIDIAN_COLOR)
	add(0.00,  0.10, -0.50, 0.78, 0.84, 0.30,  0,   0,  0, "SentinelCoreCel", CYAN_BRIGHT, true)
	add(0.00,  0.10,  0.48, 0.76, 0.90, 0.28,  0,   0,  0, "CoralGlass",      CYAN_CORE)
	add(0.00,  0.62, -0.02, 1.38, 0.44, 0.96, 10,   0,  0, "WetObsidian",     OBSIDIAN_COLOR)

	-- 3. Broad sweeping crystal shoulders / mantle (2 blocks — NO arms!)
	add(1.04,  0.62,  0.00, 0.72, 0.92, 0.74,  6,  10,-26, "CoralGlass",      CYAN_CORE)
	add(-1.04, 0.62,  0.00, 0.72, 0.92, 0.74,  6, -10, 26, "CoralGlass",      CYAN_CORE)

	-- 4. Sculpted visor-head, glowing face-slit & flaring crown (4 blocks)
	add(0.00,  1.22, -0.04, 0.92, 0.76, 0.80,  0,   0,  0, "WetObsidian",     OBSIDIAN_COLOR)
	add(0.00,  1.22, -0.46, 0.72, 0.18, 0.18,  0,   0,  0, "SentinelCoreCel", CYAN_BRIGHT, true)
	add(0.00,  1.86,  0.06, 0.36, 0.82, 0.46, -16,  0,  0, "LuminousQuartz",  CYAN_BRIGHT)
	add(0.00,  1.56,  0.34, 0.56, 0.50, 0.32, -26,  0,  0, "WetObsidian",     OBSIDIAN_COLOR)

	return bp -- exactly 2 + 4 + 2 + 4 = 12 tightly sculpted crystal blocks!
end

local function spawnCrystalBlocks(id: string, startPos: Vector3): { CrystalBlock }
	local arena = World.FindDescendant("GlassTideArena")
	local blueprint = buildCrystalBlueprint()
	local blocks: { CrystalBlock } = {}

	for i, spec in blueprint do
		local worldPos = startPos + spec.offset
		local ent = World.Spawn({
			Name = id .. "_Block_" .. tostring(i),
			Parent = arena,
			Shape = "Box",
			Size = spec.size,
			Position = worldPos,
			Rotation = Rotation.fromEuler(spec.rot),
			Anchored = true,
			Trigger = true,
			ShadowOff = true,
			Color = spec.color,
		})
		stripCollision(ent)
		setMaterialSafe(ent, spec.mat)
		table.insert(blocks, {
			ent = ent,
			restOffset = spec.offset,
			restSize = spec.size,
			restRotEuler = spec.rot,
			layer = spec.layer,
			baseColor = spec.color,
			pos = worldPos,
			vel = Vector3.new(0, 0, 0),
			rotEuler = spec.rot,
			angVel = Vector3.new(0, 0, 0),
			phaseSeed = i * 1.37,
			targetHover = 1.0 + ((i * 29) % 100) / 100.0 * 1.8, -- +1.0u .. +2.8u brief low bypass lift!
			isCore = spec.isCore,
			role = (if i <= FORAGE_GROUP_COUNT then "FORAGE" else "PROWL") :: ("FORAGE" | "PROWL"),
			forageSlot = if i <= FORAGE_GROUP_COUNT then i else 0,
			scatterTarget = worldPos,
			scatterGroundY = startPos.Y - GLIDE_HEIGHT_ABOVE_GROUND,
			scatterStartPos = worldPos,
			prowlTimer = 0.8 + (i % 7) * 0.45,
		})
	end
	return blocks
end

local function applyBlockMood(inst: SentinelInstance, stunned: boolean, pulseScale: number?)
	local p = pulseScale or 1.0
	for _, b in inst.blocks do
		if b.ent:IsAlive() then
			if stunned then
				b.ent.Color = if b.isCore then AMBER_STUN else AMBER_DIM
			else
				b.ent.Color = b.baseColor
			end
		end
	end
	if inst.light and inst.light:IsAlive() then
		if inst.state == "SHATTER_BYPASS" then
			inst.light.Light = { LightColor = CYAN_BRIGHT, Intensity = 2.6, Range = 16 }
		elseif stunned then
			inst.light.Light = { LightColor = AMBER_STUN, Intensity = 1.4 * p, Range = 12 }
		else
			inst.light.Light = { LightColor = CYAN_BRIGHT, Intensity = 4.6 * p, Range = 22 }
		end
	end
end

local function updateAssembledBlocks(inst: SentinelInstance, elapsed: number)
	local isChase = (inst.state == "CHASE")
	local isStun = (inst.state == "STUNNED")
	-- Subtle cohesive breathing keeps the sculpted limbless figure tightly molded together!
	local breathe = 1.0 + (if isChase then 0.032 else 0.022) * math.sin(elapsed * (if isChase then 5.2 else 2.4) + inst.phaseOffset)
	local hoverBob = math.sin(elapsed * 2.2 + inst.phaseOffset) * 0.18
	local center = Vector3.new(inst.basePos.X, inst.basePos.Y + hoverBob, inst.basePos.Z)

	if isStun then
		local flick = 0.55 + 0.45 * math.sin(elapsed * 24.0)
		applyBlockMood(inst, true, flick)
	elseif isChase then
		local pulse = 1.2 + 0.4 * math.sin(elapsed * 9.0 + inst.phaseOffset)
		applyBlockMood(inst, false, pulse)
	end

	for i, b in inst.blocks do
		if not b.ent:IsAlive() then
			continue
		end
		-- Leave the currently thrown crystal block untouched while in CHARGE/FLY/RETURN!
		if inst.throwPhase ~= "IDLE" and i == inst.throwBlockIdx then
			continue
		end
		local lOff = Vector3.new(b.restOffset.X * breathe, b.restOffset.Y * breathe, b.restOffset.Z * breathe)
		local rollSway = if isChase then math.sin(elapsed * 6.0 + inst.phaseOffset) * 3.5 else math.sin(elapsed * 2.0 + inst.phaseOffset) * 2.0
		local worldOff = transformOffset(lOff, inst.headingYaw, inst.tiltPitch, rollSway)

		local jx, jy, jz = 0, 0, 0
		if isStun then
			jx = math.sin(elapsed * 37.0 + b.phaseSeed) * 0.18
			jy = math.cos(elapsed * 31.0 + b.phaseSeed * 1.3) * 0.12
			jz = math.sin(elapsed * 41.0 + b.phaseSeed * 0.9) * 0.18
		end
		b.pos = Vector3.new(center.X + worldOff.X + jx, center.Y + worldOff.Y + jy, center.Z + worldOff.Z + jz)
		b.rotEuler = Vector3.new(
			b.restRotEuler.X + (if isStun then math.sin(elapsed * 32.0 + i) * 28.0 else inst.tiltPitch * 0.65),
			b.restRotEuler.Y + inst.headingYaw,
			b.restRotEuler.Z + (if isStun then math.cos(elapsed * 29.0 + i) * 28.0 else rollSway * 0.6)
		)
		b.ent.Size = b.restSize
		b.ent.Position = b.pos
		b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
	end
	if inst.entity:IsAlive() then
		inst.entity.Position = center
	end
end

local ELECTRIC_CYAN = Color.new(0.3, 0.95, 1.0)
local THROW_COOLDOWN_SECONDS = 6.5
local THROW_CHARGE_SECONDS = 0.45
local THROW_SPEED = 46.0
local THROW_MAX_FLY_SECONDS = 1.1
local THROW_RETURN_SECONDS = 0.45
local THROW_MIN_RANGE = 12.0
local THROW_MAX_RANGE = 34.0
local SHOCK_SLOW_SECONDS = 3.0
local SHOCK_SLOW_MULT = 0.65

local shockedUntilByPlayer: { [Entity]: number } = {}
local savedSpeedBeforeShock: { [Entity]: number } = {}

local function applyElectricShockSlow(player: Entity)
	local av = player.Avatar
	if not player:IsAlive() or not av or not av:IsAlive() or StageFlow.IsPlayerDead(player) then
		return
	end
	local now = os.clock()
	local alreadyShocked = now < (shockedUntilByPlayer[player] or 0)
	shockedUntilByPlayer[player] = now + SHOCK_SLOW_SECONDS
	if not alreadyShocked and av.Locomotion ~= nil then
		local curSpd = av.Locomotion.WalkSpeed or 16.0
		if curSpd > 2.0 then
			savedSpeedBeforeShock[player] = curSpd
			av.Locomotion = { WalkSpeed = curSpd * SHOCK_SLOW_MULT }
		end
	end
	Net.SendTo(player, TideConfig.Net.PlayerShocked, { duration = SHOCK_SLOW_SECONDS })
	print(string.format("[GlassTide] Sentinel SHOCK HIT %s (NON-LETHAL): WalkSpeed slowed x%.2f for %.1fs!",
		player.Name, SHOCK_SLOW_MULT, SHOCK_SLOW_SECONDS))
end

local function broadcastStunState(inst: SentinelInstance, stunned: boolean)
	Net.SendAll(TideConfig.Net.SentinelStunState, {
		sentinelId = inst.id,
		stunned = stunned,
		x = inst.basePos.X,
		y = inst.basePos.Y,
		z = inst.basePos.Z,
	})
end

local RELOCATE_COOLDOWN_SECONDS = 25.0
local RELOCATE_INITIAL_COOLDOWN = 12.0
local RELOCATE_PICKUP_RANGE = 3.2
local RELOCATE_DROP_RANGE = 2.6
local RELOCATE_MAX_SOURCE_Z = 95.0 -- Never waste time moving crystals already hidden deep (Z >= 95)!
local RELOCATE_MIN_DEST_Z = 95.0
local RELOCATE_MIN_Z_GAIN = 18.0   -- Destination MUST be > start.Z + 18 (strictly deeper!)
local RELOCATE_SPEED = 10.5

-- v1.3.13.1 Dedicated deep back-of-map hiding spots (far from Keeper's Dock, tucked behind pillars/alcoves)
local HIDDEN_STASH_SPOTS: { Vector3 } = {
	Vector3.new(-19.0, 8.0, 108.0), -- MidCourtyard far west pillar alcove
	Vector3.new(19.0, 8.0, 108.0),  -- MidCourtyard far east pillar alcove
	Vector3.new(-18.0, 2.0, 138.0), -- DeepVault west corner behind monolith
	Vector3.new(18.0, 2.0, 138.0),  -- DeepVault east corner behind monolith
	Vector3.new(-17.0, 2.0, 158.0), -- DeepVault back west retaining-wall alcove
	Vector3.new(17.0, 2.0, 158.0),  -- DeepVault back east retaining-wall alcove
	Vector3.new(-12.0, 2.0, 178.0), -- Back cavern west alcove
	Vector3.new(12.0, 2.0, 178.0),  -- Back cavern east alcove
}

local function nearestActiveStage1PlayerDist(pos: Vector3): number
	local minD = math.huge
	for _, p in Players.All() do
		if p:IsAlive() and not StageFlow.IsInStage2(p) and not StageFlow.IsPlayerDead(p) then
			local av = p.Avatar
			if av and av:IsAlive() and av.Position then
				local d = distance2(pos, av.Position)
				if d < minD then
					minD = d
				end
			end
		end
	end
	return if minD < math.huge then minD else 0
end

local function computeSafeRelicDropPos(inst: SentinelInstance, waterY: number, hintPos: Vector3): Vector3
	local x = math.clamp(hintPos.X, -22.0, 22.0)
	local z = math.clamp(hintPos.Z, 36.0, 185.0)
	local gY = MonsterNav.SampleGroundY(inst.entity, x, hintPos.Y, z, 3.0, 22.0)
	if gY ~= nil and gY >= waterY + 0.85 and gY < 20.5 then
		return Vector3.new(x, gY + 1.5, z)
	end
	-- Fallback to deepest valid dry stash spot strictly >= waterY + 0.85 and < 21
	for i = #HIDDEN_STASH_SPOTS, 1, -1 do
		local pt = HIDDEN_STASH_SPOTS[i]
		local rgY = MonsterNav.SampleGroundY(inst.entity, pt.X, pt.Y, pt.Z, 4.0, 14.0)
		if rgY ~= nil and rgY >= waterY + 0.85 and rgY < 20.5 then
			return Vector3.new(pt.X, rgY + 1.5, pt.Z)
		end
	end
	return Vector3.new(0, math.max(9.5, waterY + 2.0), 108)
end

-- v1.3.13.1 Strictly selects a HIDDEN_STASH_SPOT with dest.Z >= 95, dest.Z > oldPos.Z + 18,
-- dry solid ground >= waterY + 1.0, and further away from the nearest active Stage 1 player!
local function pickRelocateDestination(inst: SentinelInstance, oldPos: Vector3, waterY: number): Vector3?
	local oldPlayerDist = nearestActiveStage1PlayerDist(oldPos)
	local bestFurther: Vector3? = nil
	local bestFurtherScore = -math.huge
	local bestFallback: Vector3? = nil
	local bestFallbackScore = -math.huge

	for _, pt in HIDDEN_STASH_SPOTS do
		if pt.Z >= RELOCATE_MIN_DEST_Z and pt.Z > (oldPos.Z + RELOCATE_MIN_Z_GAIN) and pt.Y < 20.5 then
			local gY = MonsterNav.SampleGroundY(inst.entity, pt.X, pt.Y, pt.Z, 4.0, 14.0)
			if gY ~= nil and gY >= waterY + 0.85 and gY < 20.5 then
				local cand = Vector3.new(pt.X, gY + 1.5, pt.Z)
				local pDist = nearestActiveStage1PlayerDist(cand)
				local score = cand.Z * 1.4 + pDist
				if pDist >= oldPlayerDist or oldPlayerDist <= 0 then
					if score > bestFurtherScore then
						bestFurtherScore = score
						bestFurther = cand
					end
				end
				if score > bestFallbackScore then
					bestFallbackScore = score
					bestFallback = cand
				end
			end
		end
	end
	return bestFurther or bestFallback
end

local function dropCarriedRelicSafely(inst: SentinelInstance, reason: string)
	local rName = inst.relocateRelicName
	if not rName then
		inst.relocatePhase = "IDLE"
		inst.relocateDest = nil
		inst.relocateOldPos = nil
		return
	end
	local waterY = getWaterSurfaceY(inst)
	if inst.relocatePhase == "CARRY" then
		local dropPos = computeSafeRelicDropPos(inst, waterY, inst.basePos)
		local released = LootCarry.ReleaseRelicFromSentinel(inst.entity, rName, dropPos)
		if released then
			sendSentinelSFX("relic_drop", dropPos)
			print(string.format(
				"[GlassTide] %s RELOCATE_RELIC DROP (%s): %s placed safely at (%.1f,%.1f,%.1f) [waterY=%.1f, badCol=0]",
				inst.id, reason, rName, dropPos.X, dropPos.Y, dropPos.Z, waterY
			))
		end
	end
	inst.relocateRelicName = nil
	inst.relocatePhase = "IDLE"
	inst.relocateDest = nil
	inst.relocateOldPos = nil
	inst.relocateCooldown = RELOCATE_COOLDOWN_SECONDS
end

local function dropForagedRelicSafely(inst: SentinelInstance, reason: string)
	local rEnt = inst.forageRelicEnt
	local rName = inst.forageRelicName
	if rName ~= nil then
		claimedRelicsBySentinel[inst.id] = nil
	end
	if rEnt and rName and inst.foragePhase == "CARRY" then
		local waterY = getWaterSurfaceY(inst)
		local dropPos = computeSafeRelicDropPos(inst, waterY, inst.forageAnchor)
		local released = LootCarry.SentinelDropRelic(rEnt, dropPos)
		if released then
			sendSentinelSFX("relic_drop", dropPos)
			print(string.format(
				"[GlassTide] %s FORAGE DROP (%s): %s placed safely at (%.1f,%.1f,%.1f) [waterY=%.1f, badCol=0]",
				inst.id, reason, rName, dropPos.X, dropPos.Y, dropPos.Z, waterY
			))
		end
	end
	inst.forageRelicEnt = nil
	inst.forageRelicName = nil
	inst.forageOldPos = nil
	inst.forageDest = nil
	inst.foragePhase = "IDLE"
	inst.foragePath = {}
	inst.foragePathIdx = 1
	inst.forageCooldown = FORAGE_REPEAT_COOLDOWN
end

local function enterScatteredForage(inst: SentinelInstance, playShatterSfx: boolean)
	local waterY = getWaterSurfaceY(inst)
	if inst.relocateRelicName ~= nil then
		dropCarriedRelicSafely(inst, "scatter")
	end
	if inst.forageRelicName ~= nil and inst.foragePhase == "CARRY" then
		dropForagedRelicSafely(inst, "reset_scatter")
	end
	inst.targetPlayer = nil
	inst.throwPhase = "IDLE"
	inst.throwBlockIdx = 0
	inst.reassembleTouchedIdx = 0
	inst.reassembleTargetPlayer = nil
	inst.reassembleForPatrol = false
	local rFrac = (math.sin(os.clock() * 3.17 + inst.phaseOffset * 2.3) + 1.0) * 0.5
	inst.scatterPhaseTimer = SCATTER_PHASE_MIN_SECONDS + rFrac * (SCATTER_PHASE_MAX_SECONDS - SCATTER_PHASE_MIN_SECONDS)
	inst.loseTargetTimer = 0
	inst.foragePhase = "IDLE"
	inst.forageCooldown = if playShatterSfx then 4.5 else FORAGE_INITIAL_COOLDOWN
	inst.foragePath = {}
	inst.foragePathIdx = 1

	local pts = inst.scatterPoints
	local nPts = math.max(1, #pts)
	local anchorSum = Vector3.new(0, 0, 0)
	local anchorCnt = 0

	for i, b in inst.blocks do
		local basePt = pts[((i - 1) % nPts) + 1]
		-- Spread cubes cleanly around each ruin point so NO two cubes ever clump!
		local angle = i * 2.39996 + inst.phaseOffset
		local jitterR = if i <= nPts then 1.2 else (3.6 + (i % 4) * 1.1)
		local tx = math.clamp(basePt.X + math.cos(angle) * jitterR, -20.5, 20.5)
		local tz = math.clamp(basePt.Z + math.sin(angle) * jitterR, SCATTER_MIN_Z, 181.0)
		local gY = MonsterNav.SampleGroundY(inst.entity, tx, basePt.Y + 2.0, tz, 4.0, 20.0) or basePt.Y
		if gY >= SCATTER_MAX_Y or gY < waterY + WATER_CLEARANCE_SCATTER then
			tx, tz = basePt.X, basePt.Z
			gY = math.max(basePt.Y, waterY + WATER_CLEARANCE_SCATTER)
		end
		local yPos = math.clamp(gY + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
		local spawnAt = Vector3.new(tx, yPos, tz)

		b.scatterGroundY = gY
		b.scatterTarget = spawnAt
		b.pos = spawnAt
		b.vel = Vector3.new(0, 0, 0)
		b.prowlTimer = 0.6 + (i % 8) * 0.45
		b.angVel = Vector3.new(
			38 + (i * 19) % 45,
			55 + (i * 29) % 60,
			28 + (i * 17) % 35
		)
		if b.ent:IsAlive() then
			b.ent.Size = SCATTER_CUBE_SIZE
			b.ent.Color = b.baseColor
			b.ent.Position = spawnAt
			b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
		end
		if b.role == "FORAGE" then
			anchorSum = anchorSum + spawnAt
			anchorCnt += 1
		end
	end

	if anchorCnt > 0 then
		local avg = anchorSum / anchorCnt
		local agY = MonsterNav.SampleGroundY(inst.entity, avg.X, avg.Y, avg.Z, 4.0, 20.0) or inst.lastGroundY
		inst.forageGroundY = agY
		inst.forageAnchor = Vector3.new(avg.X, math.max(agY + 1.8, waterY + WATER_CLEARANCE_SCATTER + 0.5), avg.Z)
		inst.basePos = inst.forageAnchor
	end

	local prev = inst.state
	inst.state = "SCATTERED_FORAGE"
	if prev ~= "SCATTERED_FORAGE" then
		print(string.format("[GlassTide] %s state: %s -> SCATTERED_FORAGE (%d cubes spread across dry ruins!)", inst.id, prev, #inst.blocks))
	end
	if inst.light and inst.light:IsAlive() then
		inst.light.Light = { LightColor = CYAN_CORE, Intensity = 1.6, Range = 12 }
	end
	if playShatterSfx then
		sendSentinelSFX("sentinel_shatter", inst.basePos)
	end
end

local function triggerReassembleOnTouch(inst: SentinelInstance, touchedIdx: number, touchedCube: CrystalBlock, player: Entity)
	local waterY = getWaterSurfaceY(inst)
	-- Immediately release any crystal being carried by the foraging group onto verified dry ground!
	if inst.forageRelicName ~= nil or inst.foragePhase == "CARRY" then
		dropForagedRelicSafely(inst, "touch_reassemble")
	end
	if inst.relocateRelicName ~= nil then
		dropCarriedRelicSafely(inst, "touch_reassemble")
	end

	-- Anchor the full Sentinel right onto the touched cube (clamped safely to dry ground!)
	local tp = touchedCube.pos
	local safeX = math.clamp(tp.X, -21.0, 21.0)
	local safeZ = math.clamp(tp.Z, SCATTER_MIN_Z, 182.0)
	local gY = MonsterNav.SampleGroundY(inst.entity, safeX, tp.Y + 2.5, safeZ, 4.0, 22.0) or touchedCube.scatterGroundY
	local anchorY = math.clamp(math.max(gY + GLIDE_HEIGHT_ABOVE_GROUND, waterY + WATER_CLEARANCE_ASSEMBLED + 0.4), waterY + WATER_CLEARANCE_ASSEMBLED, SCATTER_MAX_Y)
	local anchor = Vector3.new(safeX, anchorY, safeZ)

	inst.reassembleAnchor = anchor
	inst.basePos = anchor
	inst.lastGroundY = gY
	inst.reassembleTimer = 0.0
	inst.reassembleTouchedIdx = touchedIdx
	inst.reassembleTargetPlayer = player
	inst.reassembleForPatrol = false
	inst.targetPlayer = player
	inst.loseTargetTimer = 0.0

	local av = player.Avatar
	if av and av.Position then
		local look = Vector3.new(av.Position.X - anchor.X, 0, av.Position.Z - anchor.Z)
		if look.Magnitude > 0.1 then
			inst.headingYaw = math.deg(math.atan2(-look.Unit.X, -look.Unit.Z))
		end
	end

	-- Snapshot each cube's current world position so magnetic pull rockets from across the entire ruins!
	for i, b in inst.blocks do
		b.scatterStartPos = b.pos
		if b.ent:IsAlive() then
			if i == touchedIdx then
				b.ent.Color = CRIMSON_TOUCH
				b.ent.Size = TOUCH_CUBE_SIZE
			else
				b.ent.Color = b.baseColor
			end
		end
	end

	local prev = inst.state
	inst.state = "REASSEMBLE_ON_TOUCH"
	if inst.light and inst.light:IsAlive() then
		inst.light.Light = { LightColor = CRIMSON_TOUCH, Intensity = 5.4, Range = 22 }
	end
	sendSentinelSFX("sentinel_reform", anchor)
	Net.SendTo(player, TideConfig.Net.Alert, {
		text = "IT'S REASSEMBLING!",
		kind = "danger",
	})
	print(string.format(
		"[GlassTide] %s state: %s -> REASSEMBLE_ON_TOUCH! touchedCube=#%d by %s anchor=(%.2f,%.2f,%.2f) (0.85s magnetic snap)",
		inst.id, prev, touchedIdx, player.Name, anchor.X, anchor.Y, anchor.Z
	))
end

-- v1.4.2 Periodic Auto-Reassembly: pulls the 12 scattered cubes into full sculpted PATROL form!
local function triggerAutoReassembleForPatrol(inst: SentinelInstance)
	local waterY = getWaterSurfaceY(inst)
	if inst.forageRelicName ~= nil or inst.foragePhase == "CARRY" then
		dropForagedRelicSafely(inst, "auto_reassemble")
	end
	if inst.relocateRelicName ~= nil then
		dropCarriedRelicSafely(inst, "auto_reassemble")
	end

	-- Pick a safe dry ruin anchor near forageAnchor (fallback to nearest dry high-ruin ledge)
	local fx = math.clamp(inst.forageAnchor.X, -20.0, 20.0)
	local fz = math.clamp(inst.forageAnchor.Z, SCATTER_MIN_Z, 180.0)
	local gY = MonsterNav.SampleGroundY(inst.entity, fx, inst.forageGroundY + 2.5, fz, 4.0, 22.0)
	if gY == nil or gY < waterY + WATER_CLEARANCE_ASSEMBLED or gY >= SCATTER_MAX_Y then
		local bestPt = DRY_RETREAT_POINTS[1]
		local bestD = math.huge
		for _, rpt in DRY_RETREAT_POINTS do
			local rg = MonsterNav.SampleGroundY(inst.entity, rpt.X, rpt.Y, rpt.Z, 4.0, 14.0)
			if rg and rg >= waterY + WATER_CLEARANCE_ASSEMBLED and rg < SCATTER_MAX_Y then
				local d = distance2(inst.forageAnchor, rpt)
				if d < bestD then
					bestD = d
					bestPt = Vector3.new(rpt.X, rg, rpt.Z)
				end
			end
		end
		fx, gY, fz = bestPt.X, bestPt.Y, bestPt.Z
	end

	local anchorY = math.clamp(math.max((gY :: number) + GLIDE_HEIGHT_ABOVE_GROUND, waterY + WATER_CLEARANCE_ASSEMBLED + 0.4), waterY + WATER_CLEARANCE_ASSEMBLED, SCATTER_MAX_Y)
	local anchor = Vector3.new(fx, anchorY, fz)

	inst.reassembleAnchor = anchor
	inst.basePos = anchor
	inst.lastGroundY = gY :: number
	inst.reassembleTimer = 0.0
	inst.reassembleTouchedIdx = 0
	inst.reassembleTargetPlayer = nil
	inst.reassembleForPatrol = true
	inst.targetPlayer = nil
	inst.loseTargetTimer = 0.0

	for _, b in inst.blocks do
		b.scatterStartPos = b.pos
		if b.ent:IsAlive() then
			b.ent.Color = b.baseColor
		end
	end

	local prev = inst.state
	inst.state = "REASSEMBLE_ON_TOUCH"
	if inst.light and inst.light:IsAlive() then
		inst.light.Light = { LightColor = CYAN_BRIGHT, Intensity = 4.2, Range = 20 }
	end
	sendSentinelSFX("sentinel_reform", anchor)
	print(string.format(
		"[GlassTide] %s state: %s -> REASSEMBLE (AUTO-PATROL) anchor=(%.2f,%.2f,%.2f) (0.85s magnetic snap)",
		inst.id, prev, anchor.X, anchor.Y, anchor.Z
	))
end

local function setState(inst: SentinelInstance, nextState: SentinelState)
	if inst.state ~= nextState then
		local wasStunned = (inst.state == "STUNNED")
		local nowStunned = (nextState == "STUNNED")
		-- Interrupt safety: entering CHASE, STUNNED, or SHATTER_BYPASS immediately drops any carried relic safely!
		if inst.relocateRelicName ~= nil and (nextState == "CHASE" or nextState == "STUNNED" or nextState == "SHATTER_BYPASS") then
			dropCarriedRelicSafely(inst, "interrupt:" .. nextState)
		end
		if inst.forageRelicName ~= nil and (nextState == "CHASE" or nextState == "STUNNED" or nextState == "SHATTER_BYPASS") then
			dropForagedRelicSafely(inst, "interrupt:" .. nextState)
		end
		print(string.format("[GlassTide] %s state: %s -> %s", inst.id, inst.state, nextState))
		inst.state = nextState
		applyBlockMood(inst, nowStunned, 1.0)
		if wasStunned ~= nowStunned then
			broadcastStunState(inst, nowStunned)
		end
	end
end

function SentinelAI.ClearAllStuns()
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.state == "STUNNED" then
			inst.stunRemaining = 0
			setState(inst, "PATROL")
		end
	end
end

local function reseedAllOnDryGround(reason: string)
	for _, id in instanceOrder do
		local inst = instances[id]
		if not inst or not inst.entity:IsAlive() then
			continue
		end
		local waterY = getWaterSurfaceY(inst)
		if inst.state == "SCATTERED_FORAGE" then
			-- Validate every single cube sits cleanly on dry ruin ground & unstick any flooded/stranded cube!
			local pts = inst.scatterPoints
			local nPts = math.max(1, #pts)
			local unstuck = 0
			for i, b in inst.blocks do
				local gY = MonsterNav.SampleGroundY(inst.entity, b.pos.X, b.scatterGroundY + 2.5, b.pos.Z, 4.0, 22.0)
				if gY == nil or gY < waterY + WATER_CLEARANCE_SCATTER or gY >= SCATTER_MAX_Y or b.pos.Z < SCATTER_MIN_Z then
					local bp = pts[((i - 1) % nPts) + 1]
					local bg = MonsterNav.SampleGroundY(inst.entity, bp.X, bp.Y + 2.0, bp.Z, 4.0, 20.0) or bp.Y
					local ry = math.clamp(math.max(bg + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER), waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
					b.scatterGroundY = math.max(bg, waterY + WATER_CLEARANCE_SCATTER)
					b.pos = Vector3.new(bp.X, ry, bp.Z)
					b.scatterTarget = b.pos
					b.vel = Vector3.new(0, 0, 0)
					b.prowlTimer = 0.2 + (i % 5) * 0.25
					if b.ent:IsAlive() then
						b.ent.Position = b.pos
					end
					unstuck += 1
				end
			end
			if inst.forageGroundY < waterY + WATER_CLEARANCE_SCATTER then
				local bestPt = DRY_RETREAT_POINTS[1]
				local bestD = math.huge
				for _, rpt in DRY_RETREAT_POINTS do
					local rg = MonsterNav.SampleGroundY(inst.entity, rpt.X, rpt.Y, rpt.Z, 4.0, 14.0)
					if rg and rg >= waterY + WATER_CLEARANCE_SCATTER and rg < SCATTER_MAX_Y then
						local d = distance2(inst.forageAnchor, rpt)
						if d < bestD then
							bestD = d
							bestPt = Vector3.new(rpt.X, rg, rpt.Z)
						end
					end
				end
				inst.forageGroundY = bestPt.Y
				inst.forageAnchor = Vector3.new(bestPt.X, math.max(bestPt.Y + GROUND_SKITTER_OFFSET + 0.6, waterY + WATER_CLEARANCE_SCATTER), bestPt.Z)
				inst.forageCooldown = 1.5
			end
			print(string.format("[GlassTide] %s TIDE RECOVERY (%s): validated %d grounded cubes (unstuck=%d, waterY=%.2f)",
				inst.id, reason, #inst.blocks, unstuck, waterY))
		elseif inst.state == "SHATTER_BYPASS" then
			enterScatteredForage(inst, false)
		end
	end
end

function SentinelAI.SetTidePhase(phase: TideConfig.TidePhaseId)
	local prev = currentPhase
	currentPhase = phase
	if prev ~= phase and (phase == "EBB" or phase == "LOW_FLOOR") then
		reseedAllOnDryGround(prev .. "->" .. phase)
	end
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
		if inst and inst.entity:IsAlive() then
			local d = distance3(position, inst.basePos)
			if d < bestDist then
				bestDist = d
				bestId = id
				bestPos = inst.basePos
			end
		end
	end
	return bestId, bestPos, bestDist
end

function SentinelAI.GetNearestActiveDistance(position: Vector3): number
	local bestDist = math.huge
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() and inst.state ~= "STUNNED" and inst.state ~= "SHATTER_BYPASS" and inst.state ~= "SCATTERED_FORAGE" then
			local d = distance3(position, inst.basePos)
			if d < bestDist then
				bestDist = d
			end
		end
	end
	return bestDist
end

function SentinelAI.GetPosition(sentinelId: string?): Vector3?
	if sentinelId then
		local inst = instances[sentinelId]
		if inst and inst.entity:IsAlive() then
			return inst.basePos
		end
		return nil
	end
	local first = instances["CoralSentinel_1"]
	if first and first.entity:IsAlive() then
		return first.basePos
	end
	for _, id in instanceOrder do
		local inst = instances[id]
		if inst and inst.entity:IsAlive() then
			return inst.basePos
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

function SentinelAI.DebugPlace(sentinelId: string, pos: Vector3)
	local inst = instances[sentinelId]
	if not inst then
		return
	end
	local waterY = getWaterSurfaceY(inst)
	local gY = MonsterNav.SampleGroundY(inst.entity, pos.X, pos.Y - GLIDE_HEIGHT_ABOVE_GROUND + 3.0, pos.Z, 5.0, 24.0) or (pos.Y - GLIDE_HEIGHT_ABOVE_GROUND)
	inst.lastGroundY = gY
	local targetY = math.max(gY + GLIDE_HEIGHT_ABOVE_GROUND, waterY + WATER_CLEARANCE_ASSEMBLED + 0.5)
	inst.basePos = Vector3.new(pos.X, targetY, pos.Z)
	inst.shatterCooldown = 0
	inst.bypassPhase = "BURST"
	setState(inst, "PATROL")
	updateAssembledBlocks(inst, 0)
end

function SentinelAI.GetDiagnostics(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	local waterY = getWaterSurfaceY(inst)
	local badCol = 0
	local limbs = 0
	if inst.entity.Collider ~= nil then badCol += 1 end
	for _, d in inst.entity:Descendants() do
		if d.Collider ~= nil then badCol += 1 end
		local n = d.Name or ""
		if string.find(n, "Leg", 1, true) or string.find(n, "Arm", 1, true) then
			if d.Visible then limbs += 1 end
		end
	end
	for _, b in inst.blocks do
		if b.ent.Collider ~= nil then badCol += 1 end
	end
	return string.format(
		"%s state=%s bypass=%s(%s) pos=(%.2f,%.2f,%.2f) groundY=%.2f waterY=%.2f blocks=%d visLimbs=%d badCol=%d",
		inst.id,
		inst.state,
		inst.bypassPhase,
		inst.bypassMode,
		inst.basePos.X,
		inst.basePos.Y,
		inst.basePos.Z,
		inst.lastGroundY,
		waterY,
		#inst.blocks,
		limbs,
		badCol
	)
end

function SentinelAI.GetBlockSwarmSummary(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	local waterY = getWaterSurfaceY(inst)
	local minX, maxX = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	local maxSpeed = 0
	for _, b in inst.blocks do
		local p = b.pos
		if p.X < minX then minX = p.X end
		if p.X > maxX then maxX = p.X end
		if p.Y < minY then minY = p.Y end
		if p.Y > maxY then maxY = p.Y end
		local sp = b.vel.Magnitude
		if sp > maxSpeed then maxSpeed = sp end
	end
	return string.format(
		"blocks=%d x=[%.1f..%.1f] y=[%.2f..%.2f] waterY=%.2f minAboveWater=%.2f maxVel=%.1f",
		#inst.blocks, minX, maxX, minY, maxY, waterY, minY - waterY, maxSpeed
	)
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
		if inst and inst.entity:IsAlive() then
			if inst.state == "SCATTERED_FORAGE" then
				-- Pulse disrupts foraging cubes nearby & drops any carried crystal cleanly
				if inst.foragePhase == "CARRY" and distance2(origin, inst.forageAnchor) <= radius then
					dropForagedRelicSafely(inst, "pulse_disrupt")
				end
			else
				local d = distance3(origin, inst.basePos)
				if d <= radius then
					if SentinelAI.Stun(duration, sourcePlayer, id) then
						count += 1
					end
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
	return pos.Y < TideConfig.SAFE_DOCK_MIN_Y and pos.Z > 32
end

local function findChaseTarget(sentinelPos: Vector3): Entity?
	local bestPlayer: Entity? = nil
	local bestDist = math.huge
	for _, player in Players.All() do
		if StageFlow.IsInStage2(player) then
			continue
		end
		local av = getPlayerAvatar(player)
		if av and av.Position and isInSentinelArena(av.Position) and not StageFlow.IsPlayerDead(player) and not StageFlow.HasRespawnProtect(player) then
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

local function performStrike(inst: SentinelInstance, player: Entity)
	-- NEVER kill player during SCATTERED_FORAGE or the 0.85s REASSEMBLE_ON_TOUCH warning beat!
	if inst.state ~= "CHASE" or StageFlow.IsPlayerDead(player) or StageFlow.HasRespawnProtect(player) then
		return
	end
	local av = getPlayerAvatar(player)
	if not av or not av.Position then
		return
	end

	local dropped = LootCarry.ForceDrop(player)
	inst.targetPlayer = nil
	inst.throwPhase = "IDLE"
	inst.throwBlockIdx = 0
	enterScatteredForage(inst, true)

	print(string.format(
		"[GlassTide] LETHAL STRIKE: %s KILLED %s (relicDropped=%s -> GAME OVER)",
		inst.id,
		player.Name,
		tostring(dropped)
	))
	StageFlow.MarkPlayerDead(player, "sentinel")
end

-- Connected Stage 1 Ruin Waypoint Graph (verified against GlassTideArena geometry)
local RUIN_NODES: { Vector3 } = {
	Vector3.new(0, 14.0, 48),    -- 1: UpperWalk_C
	Vector3.new(-14, 14.0, 48),  -- 2: UpperWalk_W
	Vector3.new(14, 14.0, 48),   -- 3: UpperWalk_E
	Vector3.new(0, 14.0, 60),    -- 4: UpperStair_Top
	Vector3.new(0, 8.0, 76),     -- 5: UpperStair_Bot
	Vector3.new(-11, 8.0, 94),   -- 6: MidCourt_W (skirts MidArchKeystone)
	Vector3.new(11, 8.0, 94),    -- 7: MidCourt_E (skirts MidArchKeystone)
	Vector3.new(0, 8.0, 98),     -- 8: MidCourt_C
	Vector3.new(0, 8.0, 112),    -- 9: MidStair_Top
	Vector3.new(0, 2.0, 129),    -- 10: MidStair_Bot
	Vector3.new(0, 2.0, 148),    -- 11: Vault_C
	Vector3.new(-12, 2.0, 152),  -- 12: Vault_W
	Vector3.new(12, 2.0, 152),   -- 13: Vault_E
	Vector3.new(0, 2.0, 168),    -- 14: Vault_Deep
}
local RUIN_EDGES: { { number } } = {
	{ 2, 3, 4 },          -- 1: UpperWalk_C
	{ 1, 4 },             -- 2: UpperWalk_W
	{ 1, 4 },             -- 3: UpperWalk_E
	{ 1, 2, 3, 5 },       -- 4: UpperStair_Top
	{ 4, 6, 7 },          -- 5: UpperStair_Bot (route via W/E around MidArchKeystone)
	{ 5, 8, 9 },          -- 6: MidCourt_W
	{ 5, 8, 9 },          -- 7: MidCourt_E
	{ 6, 7, 9 },          -- 8: MidCourt_C
	{ 6, 7, 8, 10 },      -- 9: MidStair_Top
	{ 9, 11, 12, 13 },    -- 10: MidStair_Bot
	{ 10, 12, 13, 14 },   -- 11: Vault_C
	{ 10, 11, 14 },       -- 12: Vault_W
	{ 10, 11, 14 },       -- 13: Vault_E
	{ 11, 12, 13 },       -- 14: Vault_Deep
}

local function nearestRuinNode(pos: Vector3, waterY: number): number
	local bestIdx = 1
	local bestScore = math.huge
	for i, pt in RUIN_NODES do
		if pt.Y >= waterY + WATER_CLEARANCE_ASSEMBLED then
			local d = distance3(pos, pt)
			if d < bestScore then
				bestScore = d
				bestIdx = i
			end
		end
	end
	return bestIdx
end

local function computeGraphPath(fromPos: Vector3, toPos: Vector3, waterY: number): { Vector3 }
	local startIdx = nearestRuinNode(fromPos, waterY)
	local goalIdx = nearestRuinNode(toPos, waterY)
	if startIdx == goalIdx then
		return { RUIN_NODES[goalIdx] }
	end
	local queue: { number } = { startIdx }
	local visited: { [number]: boolean } = { [startIdx] = true }
	local parent: { [number]: number } = {}
	local qHead = 1
	local found = false
	while qHead <= #queue do
		local u = queue[qHead]
		qHead += 1
		if u == goalIdx then
			found = true
			break
		end
		local nbrs = RUIN_EDGES[u]
		if nbrs then
			for _, v in nbrs do
				if not visited[v] and RUIN_NODES[v].Y >= waterY + WATER_CLEARANCE_ASSEMBLED then
					visited[v] = true
					parent[v] = u
					table.insert(queue, v)
				end
			end
		end
	end
	if not found then
		return { toPos }
	end
	local rev: { Vector3 } = {}
	local cur: number? = goalIdx
	while cur ~= nil do
		table.insert(rev, RUIN_NODES[cur])
		cur = parent[cur]
	end
	local path: { Vector3 } = {}
	for i = #rev, 1, -1 do
		-- Skip starting node if we're already practically standing on it
		if not (i == #rev and distance2(fromPos, rev[i]) < 3.0) then
			table.insert(path, rev[i])
		end
	end
	table.insert(path, toPos)
	return path
end

local function computeSmartPath(inst: SentinelInstance, targetPos: Vector3, waterY: number): { Vector3 }
	local fromPt = Vector3.new(inst.basePos.X, inst.lastGroundY + 0.5, inst.basePos.Z)
	local toPt = Vector3.new(targetPos.X, targetPos.Y, targetPos.Z)
	local ok, res, pts = pcall(function()
		return World.Navigation:ComputePath(fromPt, toPt)
	end)
	if ok and tostring(res) == "Complete" and pts and #pts >= 2 then
		local clean: { Vector3 } = {}
		for i = 2, #pts do
			local pt = pts[i]
			if pt.Z > 33.0 and pt.Y < (TideConfig.SAFE_DOCK_MIN_Y - 0.5) and pt.Y >= (waterY + WATER_CLEARANCE_ASSEMBLED) then
				table.insert(clean, pt)
			end
		end
		if #clean > 0 then
			return clean
		end
	end
	return computeGraphPath(inst.basePos, targetPos, waterY)
end

-- Dry-ground helper: returns solid dry ground height >= waterY + clearance, or nil if ocean/edge!
local function sampleDryGround(inst: SentinelInstance, x: number, refY: number, z: number, waterY: number, clearance: number): number?
	if z <= 32.5 or z > 205.0 or math.abs(x) > 38.0 then
		return nil
	end
	-- Keep maxStepUp tight (2.6u) so overhead bridges (e.g. ChimneyExitRamp) NEVER steal the ramp ground sample!
	local gY = MonsterNav.SampleGroundY(inst.entity, x, refY, z, 2.6, 22.0)
	if gY == nil then
		return nil
	end
	if gY >= TideConfig.SAFE_DOCK_MIN_Y - 0.5 then
		return nil
	end
	if gY < waterY + clearance then
		return nil
	end
	return gY
end

local function findNearestDryRetreat(inst: SentinelInstance, waterY: number): Vector3
	local best = DRY_RETREAT_POINTS[1]
	local bestScore = math.huge
	for _, pt in inst.dryRetreatPoints do
		local gY = MonsterNav.SampleGroundY(inst.entity, pt.X, pt.Y, pt.Z, 4.0, 12.0)
		if gY and gY >= waterY + WATER_CLEARANCE_ASSEMBLED then
			local d = distance2(inst.basePos, pt)
			if d < bestScore then
				bestScore = d
				best = Vector3.new(pt.X, gY + GLIDE_HEIGHT_ABOVE_GROUND, pt.Z)
			end
		end
	end
	return best
end

-- Probes left (-tangent) & right (+tangent) along the blocking wall face to pick the shortest open side edge
local function computeBypassDetour(inst: SentinelInstance, wallNorm: Vector3, desiredDir: Vector3): ("GAP" | "SIDE", Vector3, Vector3, number)
	local hn = Vector3.new(wallNorm.X, 0, wallNorm.Z)
	local unitN = if hn.Magnitude > 0.05 then hn.Unit else -desiredDir.Unit
	local forward = -unitN
	local tangent = Vector3.new(-unitN.Z, 0, unitN.X)
	local cur = inst.basePos
	local waterY = getWaterSurfaceY(inst)
	local baseY = math.max(inst.lastGroundY, waterY)

	-- 1. Scan 5x5 grid directly across the blocking barrier for any narrow gap/hole/crack (>= 0.7u)!
	for _, tOff in { 0.0, 2.0, -2.0, 4.0, -4.0 } do
		for _, hOff in { 1.4, 2.4, 3.4, 0.9, 4.4 } do
			local probeY = math.max(baseY + hOff, waterY + WATER_CLEARANCE_SWARM)
			local origin = Vector3.new(cur.X + tangent.X * tOff, probeY, cur.Z + tangent.Z * tOff)
			local hit = Physics.Spherecast(origin, 0.30, forward, 8.5, { Exclude = { inst.entity } })
			if hit == nil or (hit.Entity ~= nil and MonsterNav.IsIgnoredEntity(hit.Entity, inst.entity)) then
				local exitPt = Vector3.new(origin.X + forward.X * 8.0, probeY, origin.Z + forward.Z * 8.0)
				if exitPt.Z > 33.5 then
					return "GAP", origin, exitPt, probeY
				end
			end
		end
	end

	-- 2. No gap found -> probe shortest clear side edge around the wall!
	local bestSide = 1
	local bestDist = 16.0
	local found = false

	for _, tryDist in { 3.5, 6.5, 9.5, 12.5, 15.5, 18.5 } do
		for _, side in { 1, -1 } do
			local cand = Vector3.new(cur.X + tangent.X * side * tryDist, cur.Y, cur.Z + tangent.Z * side * tryDist)
			local sideBlocked = MonsterNav.IsBlockedHorizontal(inst.entity, cur, tangent * side, tryDist, 0.9, -0.6, 0.8)
			if not sideBlocked then
				local throughBlocked = MonsterNav.IsBlockedHorizontal(inst.entity, cand, forward, 8.0, 0.9, -0.6, 0.8)
				if not throughBlocked then
					bestSide = side
					bestDist = tryDist + 2.8
					found = true
					break
				end
			end
		end
		if found then
			break
		end
	end

	local sideY = math.max(cur.Y, waterY + WATER_CLEARANCE_SWARM + 1.0)
	local sidePt = Vector3.new(cur.X + tangent.X * bestSide * bestDist, sideY, cur.Z + tangent.Z * bestSide * bestDist)
	local throughPt = Vector3.new(sidePt.X + forward.X * 7.5, sideY, sidePt.Z + forward.Z * 7.5)
	if throughPt.Z <= 33.5 then
		throughPt = Vector3.new(throughPt.X, sideY, 34.0)
	end
	return "SIDE", sidePt, throughPt, sideY
end

local function enterShatterBypass(inst: SentinelInstance, wallNorm: Vector3, desiredDir: Vector3, resumeState: "PATROL" | "CHASE")
	local mode, sidePt, throughPt, gapY = computeBypassDetour(inst, wallNorm, desiredDir)
	inst.resumeState = resumeState
	inst.bypassMode = mode
	inst.bypassPhase = "BURST"
	inst.bypassTimer = 0.0
	inst.bypassSidePoint = sidePt
	inst.bypassThroughPoint = throughPt
	inst.bypassGapY = gapY
	inst.bypassStage = 1
	inst.bypassSwarmCenter = inst.basePos

	-- Shatter the molded crystal figure into 32 crisp 0.45u tumbling mini cubes!
	local miniSize = Vector3.new(0.45, 0.45, 0.45)
	for i, b in inst.blocks do
		if b.ent:IsAlive() then
			b.ent.Size = miniSize
		end
		local off = b.pos - inst.basePos
		local dir = if off.Magnitude > 0.05 then off.Unit else Vector3.new(math.cos(i * 1.7), 0.3, math.sin(i * 1.7)).Unit
		local burstSpd = 7.5 + ((i * 37) % 100) / 100.0 * 5.5
		b.vel = Vector3.new(
			dir.X * burstSpd + math.sin(i * 2.3) * 2.0,
			math.max(1.2, dir.Y * burstSpd * 0.65 + 2.2),
			dir.Z * burstSpd + math.cos(i * 2.1) * 2.0
		)
		b.angVel = Vector3.new(
			260 + ((i * 73) % 240) * ((i % 2 == 0) and 1 or -1),
			240 + ((i * 59) % 260) * ((i % 3 == 0) and -1 or 1),
			220 + ((i * 41) % 220)
		)
	end

	setState(inst, "SHATTER_BYPASS")
	sendSentinelSFX("sentinel_shatter", inst.basePos)
	print(string.format(
		"[GlassTide] %s SHATTER_BYPASS [%s]: BURST (32x 0.45u mini cubes!) -> entry=(%.1f,%.1f,%.1f) -> exit=(%.1f,%.1f,%.1f)",
		inst.id, mode, sidePt.X, sidePt.Y, sidePt.Z, throughPt.X, throughPt.Y, throughPt.Z
	))
end

-- Real physics simulation step for every shattered crystal cube (velocity, drag, spin,
-- raycast wall-bounce deflection, homing flight around walls, hard anti-ocean clamp!)
local function stepShatterBypass(inst: SentinelInstance, elapsed: number, dt: number)
	inst.bypassTimer += dt
	local waterY = getWaterSurfaceY(inst)

	if inst.bypassPhase == "BURST" then
		for _, b in inst.blocks do
			local nextPos = b.pos + b.vel * dt
			-- Bounce off solid walls instead of passing straight through!
			local vMag = b.vel.Magnitude
			if vMag > 0.2 then
				local hit = Physics.Raycast(b.pos, b.vel / vMag, vMag * dt + 0.55, { Exclude = { inst.entity } })
				if hit and hit.Entity and hit.Normal and not MonsterNav.IsIgnoredEntity(hit.Entity, inst.entity) then
					local vn = b.vel.X * hit.Normal.X + b.vel.Y * hit.Normal.Y + b.vel.Z * hit.Normal.Z
					if vn < 0 then
						b.vel = Vector3.new(
							b.vel.X - 1.65 * vn * hit.Normal.X,
							b.vel.Y - 1.65 * vn * hit.Normal.Y,
							b.vel.Z - 1.65 * vn * hit.Normal.Z
						)
						nextPos = b.pos + b.vel * dt * 0.5
					end
				end
			end
			-- Drag + hard floor/anti-ocean clamp
			local drag = math.exp(-3.4 * dt)
			b.vel = Vector3.new(b.vel.X * drag, b.vel.Y * drag - 4.0 * dt, b.vel.Z * drag)
			local gY = MonsterNav.SampleGroundY(inst.entity, nextPos.X, inst.lastGroundY, nextPos.Z, 4.0, 16.0) or inst.lastGroundY
			local minY = math.max(gY + 0.7, waterY + WATER_CLEARANCE_SWARM)
			if nextPos.Y < minY then
				nextPos = Vector3.new(nextPos.X, minY, nextPos.Z)
				b.vel = Vector3.new(b.vel.X, math.abs(b.vel.Y) * 0.5, b.vel.Z)
			end
			b.pos = nextPos
			b.rotEuler = Vector3.new(
				b.rotEuler.X + b.angVel.X * dt,
				b.rotEuler.Y + b.angVel.Y * dt,
				b.rotEuler.Z + b.angVel.Z * dt
			)
			if b.ent:IsAlive() then
				b.ent.Position = b.pos
				b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
			end
		end

		if inst.bypassTimer >= SHATTER_BURST_SECONDS then
			inst.bypassPhase = "SWARM"
			inst.bypassTimer = 0.0
			print(string.format("[GlassTide] %s SHATTER_BYPASS: SWARMING (32 cubes flying around wall pursuing target!)", inst.id))
		end
		return
	end

	if inst.bypassPhase == "SWARM" then
		-- Actively pursue live player once past the side edge!
		local tp = inst.targetPlayer
		local av = if tp then getPlayerAvatar(tp) else nil
		local goal = if inst.bypassStage == 1 then inst.bypassSidePoint else inst.bypassThroughPoint
		if inst.bypassStage == 2 and av and av.Position and isInSentinelArena(av.Position) then
			goal = Vector3.new(av.Position.X, math.max(av.Position.Y + 2.2, waterY + WATER_CLEARANCE_SWARM + 1.0), av.Position.Z)
		end

		local dGoal = distance2(inst.bypassSwarmCenter, goal)
		if inst.bypassStage == 1 and dGoal <= 2.4 then
			inst.bypassStage = 2
			goal = inst.bypassThroughPoint
		end

		local delta = Vector3.new(goal.X - inst.bypassSwarmCenter.X, 0, goal.Z - inst.bypassSwarmCenter.Z)
		if delta.Magnitude > 0.25 then
			local step = math.min(delta.Magnitude, SWARM_CENTER_SPEED * dt)
			local navRadius = if inst.bypassMode == "GAP" then 0.28 else 0.95
			local moved, nextC = MonsterNav.TryMoveHorizontal(
				inst.entity,
				inst.bypassSwarmCenter,
				delta.Unit,
				step,
				navRadius,
				-0.25,
				0.25
			)
			if moved then
				local gY = MonsterNav.SampleGroundY(inst.entity, nextC.X, inst.lastGroundY, nextC.Z, 4.5, 18.0) or inst.lastGroundY
				inst.lastGroundY = gY
				local baseFloor = math.max(gY, waterY)
				local targetCY = if inst.bypassMode == "GAP" then math.max(inst.bypassGapY, waterY + WATER_CLEARANCE_SWARM) else (baseFloor + 2.8)
				inst.bypassSwarmCenter = Vector3.new(nextC.X, targetCY, nextC.Z)
			elseif inst.bypassStage == 1 then
				inst.bypassStage = 2
			end
		end

		local isGap = (inst.bypassMode == "GAP")
		for i, b in inst.blocks do
			local orbitA = elapsed * (if isGap then 5.5 else 4.2) + b.phaseSeed
			local orbitR = if isGap then (0.14 + (i % 3) * 0.08) else (0.75 + (i % 4) * 0.42)
			local desiredY = if isGap
				then (inst.bypassGapY + math.sin(elapsed * 6.0 + b.phaseSeed) * 0.18)
				else (math.max(inst.lastGroundY, waterY) + b.targetHover + math.sin(elapsed * 5.0 + b.phaseSeed) * 0.45)
			desiredY = math.clamp(desiredY, math.max(inst.lastGroundY + 0.7, waterY + WATER_CLEARANCE_SWARM), math.max(inst.lastGroundY, waterY) + 5.0)
			local targetPt = Vector3.new(
				inst.bypassSwarmCenter.X + math.cos(orbitA) * orbitR,
				desiredY,
				inst.bypassSwarmCenter.Z + math.sin(orbitA) * orbitR
			)
			local toT = targetPt - b.pos
			b.vel = b.vel + toT * (24.0 * dt)
			local drag = math.exp(-4.2 * dt)
			b.vel = Vector3.new(b.vel.X * drag, b.vel.Y * drag, b.vel.Z * drag)
			local spd = b.vel.Magnitude
			if spd > 28.0 then
				b.vel = (b.vel / spd) * 28.0
				spd = 28.0
			end

			local nextPos = b.pos + b.vel * dt
			if spd > 0.25 then
				local hit = Physics.Raycast(b.pos, b.vel / spd, spd * dt + 0.55, { Exclude = { inst.entity } })
				if hit and hit.Entity and hit.Normal and not MonsterNav.IsIgnoredEntity(hit.Entity, inst.entity) then
					local vn = b.vel.X * hit.Normal.X + b.vel.Y * hit.Normal.Y + b.vel.Z * hit.Normal.Z
					if vn < 0 then
						b.vel = Vector3.new(
							b.vel.X - 1.75 * vn * hit.Normal.X,
							b.vel.Y - 1.75 * vn * hit.Normal.Y,
							b.vel.Z - 1.75 * vn * hit.Normal.Z
						)
						nextPos = b.pos + b.vel * dt * 0.45
					end
				end
			end

			-- Hard anti-ocean & anti-floor clamp for EVERY flying cube!
			local minY = math.max(inst.lastGroundY + 0.7, waterY + WATER_CLEARANCE_SWARM)
			local maxY = math.max(inst.lastGroundY, waterY) + 5.5
			if nextPos.Y < minY then
				nextPos = Vector3.new(nextPos.X, minY, nextPos.Z)
				b.vel = Vector3.new(b.vel.X, math.max(0.0, b.vel.Y), b.vel.Z)
			elseif nextPos.Y > maxY then
				nextPos = Vector3.new(nextPos.X, maxY, nextPos.Z)
			end
			if nextPos.Z <= 33.0 then
				nextPos = Vector3.new(nextPos.X, nextPos.Y, 33.0)
			end

			b.pos = nextPos
			b.rotEuler = Vector3.new(
				b.rotEuler.X + b.angVel.X * dt,
				b.rotEuler.Y + b.angVel.Y * dt,
				b.rotEuler.Z + b.angVel.Z * dt
			)
			if b.ent:IsAlive() then
				b.ent.Position = b.pos
				b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
			end
		end

		local doneRounding = (inst.bypassStage == 2 and dGoal <= 2.8 and inst.bypassTimer >= SHATTER_SWARM_MIN_SECONDS)
		if doneRounding or inst.bypassTimer >= SHATTER_SWARM_MAX_SECONDS then
			local rfG = sampleDryGround(inst, inst.bypassSwarmCenter.X, inst.lastGroundY, inst.bypassSwarmCenter.Z, waterY, WATER_CLEARANCE_ASSEMBLED)
			local reformPos: Vector3
			if rfG ~= nil then
				inst.lastGroundY = rfG
				reformPos = Vector3.new(inst.bypassSwarmCenter.X, rfG + GLIDE_HEIGHT_ABOVE_GROUND, inst.bypassSwarmCenter.Z)
			else
				reformPos = findNearestDryRetreat(inst, waterY)
				inst.lastGroundY = reformPos.Y - GLIDE_HEIGHT_ABOVE_GROUND
			end
			inst.basePos = reformPos
			inst.bypassPhase = "REFORM"
			inst.bypassTimer = 0.0
			sendSentinelSFX("sentinel_reform", inst.basePos)
			print(string.format("[GlassTide] %s SHATTER_BYPASS: REFORM (32 cubes) at (%.1f,%.1f,%.1f) waterY=%.1f",
				inst.id, inst.basePos.X, inst.basePos.Y, inst.basePos.Z, waterY))
		end
		return
	end

	-- REFORM phase (0.40s magnetic snap back into exact restOffset!)
	local t = math.clamp(inst.bypassTimer / SHATTER_REFORM_SECONDS, 0, 1)
	local ease = t * t * (3 - 2 * t)
	for _, b in inst.blocks do
		local goalOff = transformOffset(b.restOffset, inst.headingYaw, 0, 0)
		local targetPos = inst.basePos + goalOff
		b.pos = Vector3.new(
			b.pos.X + (targetPos.X - b.pos.X) * (ease * 0.45 + 0.18),
			b.pos.Y + (targetPos.Y - b.pos.Y) * (ease * 0.45 + 0.18),
			b.pos.Z + (targetPos.Z - b.pos.Z) * (ease * 0.45 + 0.18)
		)
		local minY = waterY + 0.9
		if b.pos.Y < minY then
			b.pos = Vector3.new(b.pos.X, minY, b.pos.Z)
		end
		b.rotEuler = Vector3.new(
			b.rotEuler.X + (b.restRotEuler.X - b.rotEuler.X) * (ease * 0.5 + 0.15),
			b.rotEuler.Y + ((b.restRotEuler.Y + inst.headingYaw) - b.rotEuler.Y) * (ease * 0.5 + 0.15),
			b.rotEuler.Z + (b.restRotEuler.Z - b.rotEuler.Z) * (ease * 0.5 + 0.15)
		)
		if b.ent:IsAlive() then
			local curSz = b.ent.Size or b.restSize
			b.ent.Size = Vector3.new(
				curSz.X + (b.restSize.X - curSz.X) * (ease * 0.45 + 0.18),
				curSz.Y + (b.restSize.Y - curSz.Y) * (ease * 0.45 + 0.18),
				curSz.Z + (b.restSize.Z - curSz.Z) * (ease * 0.45 + 0.18)
			)
			b.ent.Position = b.pos
			b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
		end
	end

	if inst.bypassTimer >= SHATTER_REFORM_SECONDS then
		inst.shatterCooldown = SHATTER_COOLDOWN_SECONDS
		local nextS: "PATROL" | "CHASE" = inst.resumeState
		if nextS == "CHASE" and (not inst.targetPlayer or not getPlayerAvatar(inst.targetPlayer)) then
			nextS = "PATROL"
		end
		setState(inst, nextS)
		updateAssembledBlocks(inst, elapsed)
	end
end

local function startCrystalThrow(inst: SentinelInstance, target: Entity): boolean
	if inst.throwPhase ~= "IDLE" or inst.state == "SHATTER_BYPASS" or inst.state == "STUNNED" then
		return false
	end
	local pickIdx = 7 -- outer crystal shoulder shard (12-block blueprint)!
	local b = inst.blocks[pickIdx]
	if not b or not b.ent:IsAlive() then
		return false
	end
	inst.throwPhase = "CHARGE"
	inst.throwTimer = 0.0
	inst.throwBlockIdx = pickIdx
	inst.throwTargetPlayer = target
	inst.throwOriginPos = b.pos
	inst.throwPos = b.pos
	inst.throwCooldown = THROW_COOLDOWN_SECONDS
	b.ent.Color = ELECTRIC_CYAN
	sendSentinelSFX("sentinel_throw", inst.basePos)
	print(string.format("[GlassTide] %s THROW: detached block #%d -> CHARGE (%.2fs) at %s!", inst.id, pickIdx, THROW_CHARGE_SECONDS, target.Name))
	return true
end

local function stepCrystalThrow(inst: SentinelInstance, elapsed: number, dt: number)
	if inst.throwPhase == "IDLE" then
		return
	end
	local b = inst.blocks[inst.throwBlockIdx]
	if not b or not b.ent:IsAlive() then
		inst.throwPhase = "IDLE"
		inst.throwBlockIdx = 0
		return
	end
	inst.throwTimer += dt

	if inst.throwPhase == "CHARGE" then
		local fwd = transformOffset(Vector3.new(0, 0.4, -2.5), inst.headingYaw, 0, 0)
		local hoverPt = inst.basePos + fwd
		local k = math.min(1.0, dt * 14.0)
		b.pos = Vector3.new(
			b.pos.X + (hoverPt.X - b.pos.X) * k,
			b.pos.Y + (hoverPt.Y - b.pos.Y) * k,
			b.pos.Z + (hoverPt.Z - b.pos.Z) * k
		)
		b.ent.Color = ELECTRIC_CYAN
		b.ent.Position = b.pos
		b.ent.Rotation = Rotation.fromEuler(Vector3.new(elapsed * 720, elapsed * 540, elapsed * 420))
		if inst.throwTimer >= THROW_CHARGE_SECONDS then
			local tp = inst.throwTargetPlayer
			local av = if tp then getPlayerAvatar(tp) else nil
			local aimPt = if av and av.Position then Vector3.new(av.Position.X, av.Position.Y + 1.0, av.Position.Z) else (b.pos + transformOffset(Vector3.new(0, 0, -1), inst.headingYaw, 0, 0) * 18.0)
			local d = aimPt - b.pos
			inst.throwDir = if d.Magnitude > 0.05 then d.Unit else Vector3.new(0, 0, -1)
			inst.throwPos = b.pos
			inst.throwPhase = "FLY"
			inst.throwTimer = 0.0
			print(string.format("[GlassTide] %s THROW: block #%d HURLED at %.1f u/s!", inst.id, inst.throwBlockIdx, THROW_SPEED))
		end
		return
	end

	if inst.throwPhase == "FLY" then
		local stepDist = THROW_SPEED * dt
		local hit = Physics.Raycast(inst.throwPos, inst.throwDir, stepDist + 0.4, { Exclude = { inst.entity } })
		if hit and hit.Entity and not MonsterNav.IsIgnoredEntity(hit.Entity, inst.entity) then
			inst.throwPos = hit.Position or inst.throwPos
			inst.throwPhase = "RETURN"
			inst.throwTimer = 0.0
			print(string.format("[GlassTide] %s THROW: block #%d hit wall (%s) -> RETURN", inst.id, inst.throwBlockIdx, hit.Entity.Name or "?"))
			return
		end
		inst.throwPos = inst.throwPos + inst.throwDir * stepDist
		b.pos = inst.throwPos
		b.ent.Color = ELECTRIC_CYAN
		b.ent.Position = b.pos
		b.ent.Rotation = Rotation.fromEuler(Vector3.new(elapsed * 980, elapsed * 760, elapsed * 620))

		-- Check non-lethal electric shock hit against any Stage 1 player (dist <= 2.4u)!
		for _, player in Players.All() do
			if StageFlow.IsInStage2(player) or StageFlow.IsPlayerDead(player) then
				continue
			end
			local av = getPlayerAvatar(player)
			if av and av.Position and distance3(inst.throwPos, av.Position) <= 2.4 then
				sendSentinelSFX("sentinel_shock_hit", inst.throwPos)
				applyElectricShockSlow(player)
				inst.throwPhase = "RETURN"
				inst.throwTimer = 0.0
				return
			end
		end

		if inst.throwTimer >= THROW_MAX_FLY_SECONDS then
			inst.throwPhase = "RETURN"
			inst.throwTimer = 0.0
		end
		return
	end

	-- RETURN phase (0.45s magnetic snap back into exact restOffset!)
	local t = math.clamp(inst.throwTimer / THROW_RETURN_SECONDS, 0, 1)
	local ease = t * t * (3 - 2 * t)
	local restWorld = inst.basePos + transformOffset(b.restOffset, inst.headingYaw, inst.tiltPitch, 0)
	b.pos = Vector3.new(
		b.pos.X + (restWorld.X - b.pos.X) * (ease * 0.45 + 0.2),
		b.pos.Y + (restWorld.Y - b.pos.Y) * (ease * 0.45 + 0.2),
		b.pos.Z + (restWorld.Z - b.pos.Z) * (ease * 0.45 + 0.2)
	)
	b.ent.Position = b.pos
	b.ent.Rotation = Rotation.fromEuler(b.restRotEuler)
	if inst.throwTimer >= THROW_RETURN_SECONDS then
		b.ent.Color = b.baseColor
		b.pos = restWorld
		inst.throwPhase = "IDLE"
		inst.throwBlockIdx = 0
		print(string.format("[GlassTide] %s THROW: block magnetically returned to restOffset!", inst.id))
	end
end

function SentinelAI.DebugTriggerThrow(sentinelId: string, targetPlayer: Entity): boolean
	local inst = instances[sentinelId]
	if not inst then
		return false
	end
	inst.throwCooldown = 0
	return startCrystalThrow(inst, targetPlayer)
end

function SentinelAI.GetThrowState(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	return string.format("phase=%s blk=%d cd=%.1f", inst.throwPhase, inst.throwBlockIdx, inst.throwCooldown)
end

function SentinelAI.DebugTriggerRelocate(sentinelId: string, relicName: string?, customDest: Vector3?): boolean
	local inst = instances[sentinelId]
	if not inst or inst.state == "STUNNED" or inst.state == "SHATTER_BYPASS" then
		return false
	end
	local waterY = getWaterSurfaceY(inst)
	local targetName: string? = relicName
	local targetPos: Vector3? = if relicName then LootCarry.GetRelicPosition(relicName) else nil
	if not targetName or not targetPos then
		targetName, targetPos = LootCarry.FindRelocatableRelic(inst.basePos, 120.0, RELOCATE_MAX_SOURCE_Z)
	end
	if targetName == nil or targetPos == nil or targetPos.Y <= -10 then
		return false
	end
	local safePos: Vector3 = targetPos :: Vector3
	local dest = customDest or pickRelocateDestination(inst, safePos, waterY)
	if not dest then
		return false
	end
	inst.relocateCooldown = 0
	inst.relocateRelicName = targetName
	inst.relocateOldPos = safePos
	inst.relocateDest = dest
	inst.relocatePhase = "FETCH"
	setState(inst, "RELOCATE_RELIC")
	print(string.format("[GlassTide] %s RELOCATE_RELIC DEBUG -> FETCH %s from (%.1f,%.1f,%.1f) -> (%.1f,%.1f,%.1f)",
		inst.id, targetName, safePos.X, safePos.Y, safePos.Z, dest.X, dest.Y, dest.Z))
	return true
end

function SentinelAI.GetRelocateState(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	return string.format("state=%s reloc=%s relic=%s cd=%.1f",
		inst.state, inst.relocatePhase, tostring(inst.relocateRelicName or "none"), inst.relocateCooldown)
end

-- v1.4.0 Verification & Debug Helpers
function SentinelAI.GetCubePosition(sentinelId: string, idx: number): Vector3?
	local inst = instances[sentinelId]
	if not inst then
		return nil
	end
	local b = inst.blocks[idx]
	return if b then b.pos else nil
end

function SentinelAI.GetForageSummary(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	return string.format("state=%s forage=%s relic=%s anchor=(%.1f,%.1f,%.1f) dest=%s cd=%.1f",
		inst.state, inst.foragePhase, tostring(inst.forageRelicName or "none"),
		inst.forageAnchor.X, inst.forageAnchor.Y, inst.forageAnchor.Z,
		if inst.forageDest then string.format("(%.1f,%.1f,%.1f)", inst.forageDest.X, inst.forageDest.Y, inst.forageDest.Z) else "none",
		inst.forageCooldown)
end

function SentinelAI.GetScatterSummary(sentinelId: string): string
	local inst = instances[sentinelId]
	if not inst then
		return "MISSING"
	end
	local waterY = getWaterSurfaceY(inst)
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	local minPairDist = math.huge
	local badCol = 0
	local inOcean = 0
	for i, b in inst.blocks do
		local p = b.pos
		if p.X < minX then minX = p.X end
		if p.X > maxX then maxX = p.X end
		if p.Z < minZ then minZ = p.Z end
		if p.Z > maxZ then maxZ = p.Z end
		if p.Y < minY then minY = p.Y end
		if p.Y > maxY then maxY = p.Y end
		if p.Y < waterY + 0.5 then inOcean += 1 end
		if b.ent.Collider ~= nil then badCol += 1 end
		for j = i + 1, #inst.blocks do
			local d = distance2(p, inst.blocks[j].pos)
			if d < minPairDist then minPairDist = d end
		end
	end
	return string.format(
		"state=%s n=%d x=[%.1f..%.1f] z=[%.1f..%.1f] y=[%.2f..%.2f] waterY=%.2f minAboveW=%.2f inOcean=%d badCol=%d touched=#%d t=%.2fs",
		inst.state, #inst.blocks, minX, maxX, minZ, maxZ, minY, maxY, waterY, minY - waterY, inOcean, badCol, inst.reassembleTouchedIdx, inst.reassembleTimer
	)
end

function SentinelAI.DebugScatterNow(sentinelId: string): boolean
	local inst = instances[sentinelId]
	if not inst then
		return false
	end
	enterScatteredForage(inst, false)
	return true
end

function SentinelAI.DebugTriggerForage(sentinelId: string): boolean
	local inst = instances[sentinelId]
	if not inst then
		return false
	end
	if inst.state ~= "SCATTERED_FORAGE" then
		enterScatteredForage(inst, false)
	end
	inst.forageCooldown = 0
	inst.foragePhase = "IDLE"
	return true
end

-- v1.4.0 Step SCATTERED_FORAGE: 5 foraging cubes actively seek & carry front/mid crystals deep to Z >= 95,
-- while 27 prowler cubes spread independently across the dry ruins (3-12u apart, zero clumping, never in ocean!)
local function stepScatteredForage(inst: SentinelInstance, elapsed: number, dt: number)
	local waterY = getWaterSurfaceY(inst)

	-- 1. Touch-triggered ambush check: ANY active Stage 1 player within <= 3.0u of ANY single cube!
	for _, player in Players.All() do
		if StageFlow.IsInStage2(player) or StageFlow.IsPlayerDead(player) or StageFlow.HasRespawnProtect(player) then
			continue
		end
		local av = getPlayerAvatar(player)
		if av and av.Position and isInSentinelArena(av.Position) then
			local avPos = av.Position
			for i, b in inst.blocks do
				if distance2(b.pos, avPos) <= TOUCH_TRIGGER_XZ_RANGE and math.abs(b.pos.Y - avPos.Y) <= TOUCH_TRIGGER_MAX_DY then
					triggerReassembleOnTouch(inst, i, b, player)
					return
				end
			end
		end
	end

	-- 1B. Periodic Auto-Reassembly into full sculpted PATROL form (after 14-18s scattered!)
	inst.scatterPhaseTimer -= dt
	if inst.scatterPhaseTimer <= 0 then
		triggerAutoReassembleForPatrol(inst)
		return
	end

	-- 2. Foraging Group (5 cubes) crystal-seeking & deep-back relocation via LootCarry hooks!
	if inst.forageCooldown > 0 then
		inst.forageCooldown = math.max(0, inst.forageCooldown - dt)
	end

	if inst.foragePhase == "IDLE" then
		if inst.forageCooldown <= 0 then
			local exclude: { [string]: boolean } = {}
			for otherId, rName in claimedRelicsBySentinel do
				if otherId ~= inst.id then
					exclude[rName] = true
				end
			end
			local rEnt, rName, rPos = LootCarry.GetRelocatableRelic(inst.forageAnchor, RELOCATE_MAX_SOURCE_Z, exclude)
			if rEnt and rName and rPos and rPos.Y > -10 and rPos.Y >= waterY + 0.8 then
				local dest = pickRelocateDestination(inst, rPos, waterY)
				if dest then
					claimedRelicsBySentinel[inst.id] = rName
					inst.forageRelicEnt = rEnt
					inst.forageRelicName = rName
					inst.forageOldPos = rPos
					inst.forageDest = dest
					inst.foragePhase = "FETCH"
					inst.foragePath = computeSmartPath(inst, rPos, waterY)
					inst.foragePathIdx = 1
					inst.foragePathTimer = 0.65
					print(string.format(
						"[GlassTide] %s FORAGE START: 5 cubes targeting %s (%.1f,%.1f,%.1f) -> DEEP STASH (%.1f,%.1f,%.1f) [dZ=+%.1f]",
						inst.id, rName, rPos.X, rPos.Y, rPos.Z, dest.X, dest.Y, dest.Z, dest.Z - rPos.Z
					))
				else
					inst.forageCooldown = 5.0
				end
			else
				inst.forageCooldown = 4.0
			end
		end
	elseif inst.foragePhase == "FETCH" then
		local rEnt = inst.forageRelicEnt
		local rName = inst.forageRelicName
		local livePos = if rName then LootCarry.GetRelicPosition(rName) else nil
		if not rEnt or not rName or not livePos or livePos.Y <= -10 or livePos.Y < waterY + 0.5 then
			dropForagedRelicSafely(inst, "target_lost")
		else
			-- Route smoothly across stairs/ramps toward the target crystal!
			local goal = livePos
			inst.foragePathTimer -= dt
			if math.abs((livePos.Y - 1.0) - inst.forageGroundY) > 2.2 then
				if #inst.foragePath == 0 or inst.foragePathTimer <= 0 then
					inst.foragePath = computeSmartPath(inst, livePos, waterY)
					inst.foragePathIdx = 1
					inst.foragePathTimer = 0.65
				end
				while inst.foragePathIdx < #inst.foragePath and distance2(inst.forageAnchor, inst.foragePath[inst.foragePathIdx]) < 3.0 do
					inst.foragePathIdx += 1
				end
				goal = inst.foragePath[inst.foragePathIdx] or livePos
			end
			local delta = Vector3.new(goal.X - inst.forageAnchor.X, 0, goal.Z - inst.forageAnchor.Z)
			if delta.Magnitude > 0.25 then
				local step = math.min(delta.Magnitude, FORAGE_MOVE_SPEED * dt)
				local nx = math.clamp(inst.forageAnchor.X + delta.Unit.X * step, -21.0, 21.0)
				local nz = math.clamp(inst.forageAnchor.Z + delta.Unit.Z * step, SCATTER_MIN_Z, 182.0)
				local gY = MonsterNav.SampleGroundY(inst.entity, nx, inst.forageGroundY + 2.0, nz, 2.6, 22.0)
				if gY ~= nil and gY < SCATTER_MAX_Y and gY >= waterY + WATER_CLEARANCE_SCATTER then
					inst.forageGroundY = gY
					inst.forageAnchor = Vector3.new(nx, gY + 1.45, nz)
				elseif gY ~= nil and gY < waterY + WATER_CLEARANCE_SCATTER then
					-- Water flooded this tile: retreat smoothly upward to dry high ground!
					local retreat = findNearestDryRetreat(inst, waterY)
					inst.forageGroundY = retreat.Y - GLIDE_HEIGHT_ABOVE_GROUND
					inst.forageAnchor = Vector3.new(
						inst.forageAnchor.X + (retreat.X - inst.forageAnchor.X) * math.min(1.0, dt * 3.0),
						math.max(inst.forageGroundY + GROUND_SKITTER_OFFSET + 0.6, waterY + WATER_CLEARANCE_SCATTER),
						inst.forageAnchor.Z + (retreat.Z - inst.forageAnchor.Z) * math.min(1.0, dt * 3.0)
					)
				end
			end
			-- Horizontal XZ proximity pickup (fixes Y-offset pickup failure permanently!)
			if distance2(inst.forageAnchor, livePos) <= FORAGE_PICKUP_XZ_RANGE then
				if LootCarry.SentinelTakeRelic(rEnt, inst.id) then
					inst.foragePhase = "CARRY"
					inst.forageOldPos = livePos
					inst.foragePath = computeSmartPath(inst, inst.forageDest or livePos, waterY)
					inst.foragePathIdx = 1
					inst.foragePathTimer = 0.65
					sendSentinelSFX("sentinel_reform", livePos)
					print(string.format(
						"[GlassTide] %s FORAGE PICKUP: 5 cubes lifted %s at (%.1f,%.1f,%.1f) -> carrying to %s",
						inst.id, rName, livePos.X, livePos.Y, livePos.Z, tostring(inst.forageDest)
					))
				else
					dropForagedRelicSafely(inst, "take_refused")
				end
			end
		end
	elseif inst.foragePhase == "CARRY" then
		local rEnt = inst.forageRelicEnt
		local rName = inst.forageRelicName
		local dest = inst.forageDest
		if not rEnt or not rName or not dest then
			dropForagedRelicSafely(inst, "carry_lost")
		elseif inst.forageAnchor.Y < waterY + WATER_CLEARANCE_SCATTER then
			dropForagedRelicSafely(inst, "flood_retreat")
		else
			local goal = dest
			inst.foragePathTimer -= dt
			if math.abs((dest.Y - 1.5) - inst.forageGroundY) > 2.2 then
				if #inst.foragePath == 0 or inst.foragePathTimer <= 0 then
					inst.foragePath = computeSmartPath(inst, dest, waterY)
					inst.foragePathIdx = 1
					inst.foragePathTimer = 0.65
				end
				while inst.foragePathIdx < #inst.foragePath and distance2(inst.forageAnchor, inst.foragePath[inst.foragePathIdx]) < 3.2 do
					inst.foragePathIdx += 1
				end
				goal = inst.foragePath[inst.foragePathIdx] or dest
			end
			local delta = Vector3.new(goal.X - inst.forageAnchor.X, 0, goal.Z - inst.forageAnchor.Z)
			if delta.Magnitude > 0.25 then
				local step = math.min(delta.Magnitude, (FORAGE_MOVE_SPEED * 0.90) * dt)
				local nx = math.clamp(inst.forageAnchor.X + delta.Unit.X * step, -21.0, 21.0)
				local nz = math.clamp(inst.forageAnchor.Z + delta.Unit.Z * step, SCATTER_MIN_Z, 182.0)
				local gY = MonsterNav.SampleGroundY(inst.entity, nx, inst.forageGroundY + 2.0, nz, 2.6, 22.0)
				if gY ~= nil and gY < SCATTER_MAX_Y and gY >= waterY + WATER_CLEARANCE_SCATTER then
					inst.forageGroundY = gY
					inst.forageAnchor = Vector3.new(nx, math.max(gY + 1.65, waterY + WATER_CLEARANCE_SCATTER + 0.9), nz)
				elseif gY ~= nil and gY < waterY + WATER_CLEARANCE_SCATTER then
					dropForagedRelicSafely(inst, "flood_retreat")
				end
			end
			-- Move the lifted crystal smoothly in the center of the 5 orbiting glowing cubes!
			local carryPos = Vector3.new(inst.forageAnchor.X, math.max(inst.forageAnchor.Y + math.sin(elapsed * 3.0) * 0.16, waterY + 1.15), inst.forageAnchor.Z)
			LootCarry.SentinelMoveRelic(rEnt, carryPos, Rotation.fromEuler(Vector3.new(8, elapsed * 62, 0)))

			if distance2(inst.forageAnchor, dest) <= FORAGE_DROP_XZ_RANGE then
				local oldP = inst.forageOldPos or dest
				local finalDrop = computeSafeRelicDropPos(inst, waterY, dest)
				LootCarry.SentinelDropRelic(rEnt, finalDrop)
				claimedRelicsBySentinel[inst.id] = nil
				sendSentinelSFX("relic_drop", finalDrop)
				print(string.format(
					"[GlassTide] %s FORAGE COMPLETE: %s moved (%.1f,%.1f,%.1f) -> (%.1f,%.1f,%.1f) [dZ=+%.1f, waterY=%.1f, badCol=0]",
					inst.id, rName, oldP.X, oldP.Y, oldP.Z, finalDrop.X, finalDrop.Y, finalDrop.Z, finalDrop.Z - oldP.Z, waterY
				))
				inst.forageRelicEnt = nil
				inst.forageRelicName = nil
				inst.forageOldPos = nil
				inst.forageDest = nil
				inst.foragePhase = "IDLE"
				inst.foragePath = {}
				inst.forageCooldown = FORAGE_REPEAT_COOLDOWN
			end
		end
	end

	-- 3. Update all 32 cubes (5 orbiting the foraging anchor/crystal + 27 roving independently across dry ruins!)
	local pts = inst.scatterPoints
	local nPts = math.max(1, #pts)
	for i, b in inst.blocks do
		if not b.ent:IsAlive() then
			continue
		end
		if b.role == "FORAGE" then
			local ang = elapsed * (if inst.foragePhase == "CARRY" then 3.2 else 2.2) + (b.forageSlot / FORAGE_GROUP_COUNT) * math.pi * 2
			local rad = if inst.foragePhase == "CARRY" then 1.38 else 1.85
			local targetX = math.clamp(inst.forageAnchor.X + math.cos(ang) * rad, -21.0, 21.0)
			local targetZ = math.clamp(inst.forageAnchor.Z + math.sin(ang) * rad, SCATTER_MIN_Z, 182.0)
			local fgY = MonsterNav.SampleGroundY(inst.entity, targetX, inst.forageGroundY + 2.0, targetZ, 2.6, 18.0) or inst.forageGroundY
			local targetY = if inst.foragePhase == "CARRY"
				then math.clamp(inst.forageAnchor.Y + 0.10, waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
				else math.clamp(fgY + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
			local goalPos = Vector3.new(targetX, targetY, targetZ)
			local k = math.min(1.0, dt * 8.5)
			b.scatterGroundY = fgY
			b.pos = Vector3.new(
				b.pos.X + (goalPos.X - b.pos.X) * k,
				b.pos.Y + (goalPos.Y - b.pos.Y) * k,
				b.pos.Z + (goalPos.Z - b.pos.Z) * k
			)
		else
			b.prowlTimer -= dt
			if b.prowlTimer <= 0 or distance2(b.pos, b.scatterTarget) < 1.8 then
				local pickIdx = ((i * 7 + math.floor(elapsed * 0.5)) % nPts) + 1
				local basePt = pts[pickIdx]
				local offA = b.phaseSeed + elapsed * 0.2
				local ox = math.clamp(basePt.X + math.cos(offA) * 2.4, -20.5, 20.5)
				local oz = math.clamp(basePt.Z + math.sin(offA) * 2.4, SCATTER_MIN_Z, 181.0)
				local gY = MonsterNav.SampleGroundY(inst.entity, ox, basePt.Y + 2.0, oz, 3.0, 20.0) or basePt.Y
				if gY >= waterY + WATER_CLEARANCE_SCATTER and gY < SCATTER_MAX_Y then
					b.scatterGroundY = gY
					b.scatterTarget = Vector3.new(ox, gY + GROUND_SKITTER_OFFSET, oz)
				else
					-- Water rose onto this lower ruin -> retreat upward onto a dry high-ruin point!
					local retreat = findNearestDryRetreat(inst, waterY)
					b.scatterGroundY = retreat.Y - GLIDE_HEIGHT_ABOVE_GROUND
					b.scatterTarget = Vector3.new(
						math.clamp(retreat.X + math.cos(b.phaseSeed) * 3.0, -20.0, 20.0),
						math.clamp(b.scatterGroundY + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y),
						math.clamp(retreat.Z + math.sin(b.phaseSeed) * 3.0, SCATTER_MIN_Z, 180.0)
					)
				end
				b.prowlTimer = 3.0 + (i % 5) * 0.75
			end

			local toT = Vector3.new(b.scatterTarget.X - b.pos.X, 0, b.scatterTarget.Z - b.pos.Z)
			if toT.Magnitude > 0.2 then
				local step = math.min(toT.Magnitude, (3.6 + (i % 3) * 0.65) * dt)
				local nx = math.clamp(b.pos.X + toT.Unit.X * step, -21.0, 21.0)
				local nz = math.clamp(b.pos.Z + toT.Unit.Z * step, SCATTER_MIN_Z, 182.0)
				local gY = MonsterNav.SampleGroundY(inst.entity, nx, b.scatterGroundY + 2.0, nz, 2.6, 18.0)
				if gY ~= nil and gY >= waterY + WATER_CLEARANCE_SCATTER and gY < SCATTER_MAX_Y then
					b.scatterGroundY = gY
					local ty = math.clamp(gY + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
					b.pos = Vector3.new(nx, b.pos.Y + (ty - b.pos.Y) * math.min(1.0, dt * 10.0), nz)
				else
					-- Ocean, Dock lip, or tall drop-off ahead -> smoothly pick a new dry high-ruin waypoint!
					b.prowlTimer = 0
					local retreat = findNearestDryRetreat(inst, waterY)
					local rgY = retreat.Y - GLIDE_HEIGHT_ABOVE_GROUND
					local ry = math.clamp(math.max(rgY + GROUND_SKITTER_OFFSET, waterY + WATER_CLEARANCE_SCATTER), waterY + WATER_CLEARANCE_SCATTER, SCATTER_MAX_Y)
					b.pos = Vector3.new(b.pos.X, b.pos.Y + (ry - b.pos.Y) * math.min(1.0, dt * 4.0), math.max(b.pos.Z, SCATTER_MIN_Z))
				end
			end
		end

		-- Hard anti-ocean & anti-Dock clamp for EVERY cube on EVERY tick!
		if b.pos.Y < waterY + WATER_CLEARANCE_SCATTER then
			b.pos = Vector3.new(b.pos.X, waterY + WATER_CLEARANCE_SCATTER, b.pos.Z)
		elseif b.pos.Y > SCATTER_MAX_Y then
			b.pos = Vector3.new(b.pos.X, SCATTER_MAX_Y, b.pos.Z)
		end
		if b.pos.Z < SCATTER_MIN_Z then
			b.pos = Vector3.new(b.pos.X, b.pos.Y, SCATTER_MIN_Z)
		end

		b.rotEuler = Vector3.new(
			b.rotEuler.X + b.angVel.X * dt,
			b.rotEuler.Y + b.angVel.Y * dt,
			b.rotEuler.Z + b.angVel.Z * dt
		)
		b.ent.Position = b.pos
		b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
	end

	inst.basePos = inst.forageAnchor
	if inst.entity:IsAlive() then
		inst.entity.Position = inst.forageAnchor
	end
end

-- v1.4.0 Magnetic convergence over 0.85s onto the exact touched cube anchor, then instant CHASE!
local function stepReassembleOnTouch(inst: SentinelInstance, elapsed: number, dt: number)
	local waterY = getWaterSurfaceY(inst)
	inst.reassembleTimer += dt
	local t = math.clamp(inst.reassembleTimer / REASSEMBLE_DURATION, 0, 1)
	-- Dramatic magnetic acceleration (slow start -> blistering snap at end!)
	local pull = t * t * (2.4 - 1.4 * t)

	for i, b in inst.blocks do
		if not b.ent:IsAlive() then
			continue
		end
		local goalOff = transformOffset(b.restOffset, inst.headingYaw, 0, 0)
		local targetPos = inst.reassembleAnchor + goalOff
		b.pos = Vector3.new(
			b.scatterStartPos.X + (targetPos.X - b.scatterStartPos.X) * pull,
			b.scatterStartPos.Y + (targetPos.Y - b.scatterStartPos.Y) * pull,
			b.scatterStartPos.Z + (targetPos.Z - b.scatterStartPos.Z) * pull
		)
		if b.pos.Y < waterY + WATER_CLEARANCE_ASSEMBLED then
			b.pos = Vector3.new(b.pos.X, waterY + WATER_CLEARANCE_ASSEMBLED, b.pos.Z)
		end
		local curSize: Vector3
		if i == inst.reassembleTouchedIdx then
			local pulse = 1.0 + 0.35 * math.sin(elapsed * 28.0) * (1.0 - t)
			curSize = Vector3.new(
				(TOUCH_CUBE_SIZE.X * pulse) + (b.restSize.X - TOUCH_CUBE_SIZE.X * pulse) * t,
				(TOUCH_CUBE_SIZE.Y * pulse) + (b.restSize.Y - TOUCH_CUBE_SIZE.Y * pulse) * t,
				(TOUCH_CUBE_SIZE.Z * pulse) + (b.restSize.Z - TOUCH_CUBE_SIZE.Z * pulse) * t
			)
			b.ent.Color = if (t < 0.72 and math.floor(elapsed * 22) % 2 == 0) then CRIMSON_TOUCH else b.baseColor
		else
			curSize = Vector3.new(
				SCATTER_CUBE_SIZE.X + (b.restSize.X - SCATTER_CUBE_SIZE.X) * pull,
				SCATTER_CUBE_SIZE.Y + (b.restSize.Y - SCATTER_CUBE_SIZE.Y) * pull,
				SCATTER_CUBE_SIZE.Z + (b.restSize.Z - SCATTER_CUBE_SIZE.Z) * pull
			)
		end
		b.rotEuler = Vector3.new(
			b.rotEuler.X + (b.restRotEuler.X - b.rotEuler.X) * (0.14 + pull * 0.86),
			b.rotEuler.Y + ((b.restRotEuler.Y + inst.headingYaw) - b.rotEuler.Y) * (0.14 + pull * 0.86),
			b.rotEuler.Z + (b.restRotEuler.Z - b.rotEuler.Z) * (0.14 + pull * 0.86)
		)
		b.ent.Size = curSize
		b.ent.Position = b.pos
		b.ent.Rotation = Rotation.fromEuler(b.rotEuler)
	end

	if inst.light and inst.light:IsAlive() then
		inst.light.Light = { LightColor = if t < 0.75 then CRIMSON_TOUCH else CYAN_BRIGHT, Intensity = 3.2 + t * 3.2, Range = 22 }
	end
	if inst.entity:IsAlive() then
		inst.entity.Position = inst.reassembleAnchor
	end

	if inst.reassembleTimer >= REASSEMBLE_DURATION then
		for _, b in inst.blocks do
			if b.ent:IsAlive() then
				b.ent.Color = b.baseColor
				b.ent.Size = b.restSize
			end
		end
		inst.basePos = inst.reassembleAnchor
		inst.shatterCooldown = SHATTER_COOLDOWN_SECONDS
		inst.pathWaypoints = {}
		inst.pathIndex = 1
		inst.pathRefreshTimer = 0
		inst.watchdogAnchorPos = inst.basePos
		inst.watchdogTimer = 0
		inst.loseTargetTimer = 0
		MonsterNav.ResetSteering(inst.entity)

		if inst.reassembleForPatrol then
			inst.reassembleForPatrol = false
			local pFrac = (math.sin(os.clock() * 4.11 + inst.phaseOffset * 1.9) + 1.0) * 0.5
			inst.assembledPatrolTimer = ASSEMBLED_PATROL_MIN_SECONDS + pFrac * (ASSEMBLED_PATROL_MAX_SECONDS - ASSEMBLED_PATROL_MIN_SECONDS)
			inst.targetPlayer = nil
			inst.state = "PATROL"
			applyBlockMood(inst, false, 1.0)
			print(string.format("[GlassTide] %s state: REASSEMBLE -> PATROL (assembled for %.1fs!) at (%.2f,%.2f,%.2f)",
				inst.id, inst.assembledPatrolTimer, inst.basePos.X, inst.basePos.Y, inst.basePos.Z))
		else
			local tp = inst.reassembleTargetPlayer
			if tp and getPlayerAvatar(tp) and not StageFlow.IsPlayerDead(tp) then
				inst.targetPlayer = tp
				inst.state = "CHASE"
				applyBlockMood(inst, false, 1.3)
				warnSpotted(tp)
				print(string.format("[GlassTide] %s state: REASSEMBLE_ON_TOUCH -> CHASE! pursuing %s from (%.2f,%.2f,%.2f)",
					inst.id, tp.Name, inst.basePos.X, inst.basePos.Y, inst.basePos.Z))
			else
				enterScatteredForage(inst, true)
			end
		end
		updateAssembledBlocks(inst, elapsed)
	end
end

local function stepInstance(inst: SentinelInstance, elapsed: number, rawDt: number)
	local dt = math.min(rawDt, 0.05)
	if not inst.entity or not inst.entity:IsAlive() then
		return
	end

	if inst.shatterCooldown > 0 then
		inst.shatterCooldown = math.max(0, inst.shatterCooldown - dt)
	end
	if inst.throwCooldown > 0 then
		inst.throwCooldown = math.max(0, inst.throwCooldown - dt)
	end
	if inst.relocateCooldown > 0 then
		inst.relocateCooldown = math.max(0, inst.relocateCooldown - dt)
	end

	if inst.state == "SCATTERED_FORAGE" then
		stepScatteredForage(inst, elapsed, dt)
		return
	end

	if inst.state == "REASSEMBLE_ON_TOUCH" then
		stepReassembleOnTouch(inst, elapsed, dt)
		return
	end

	if inst.state == "SHATTER_BYPASS" then
		if inst.relocateRelicName ~= nil then
			dropCarriedRelicSafely(inst, "SHATTER_BYPASS")
		end
		inst.throwPhase = "IDLE"
		inst.throwBlockIdx = 0
		stepShatterBypass(inst, elapsed, dt)
		return
	end

	stepCrystalThrow(inst, elapsed, dt)

	local waterY = getWaterSurfaceY(inst)

	-- Anti-ocean vertical safety: if rising Glass Tide floods this Sentinel's tile, glide safely above water!
	if inst.basePos.Y < waterY + WATER_CLEARANCE_ASSEMBLED then
		if inst.relocateRelicName ~= nil then
			dropCarriedRelicSafely(inst, "flood_retreat")
		end
		local retreat = findNearestDryRetreat(inst, waterY)
		inst.basePos = Vector3.new(inst.basePos.X, waterY + WATER_CLEARANCE_ASSEMBLED + 0.6, inst.basePos.Z)
		local rDir = Vector3.new(retreat.X - inst.basePos.X, 0, retreat.Z - inst.basePos.Z)
		if rDir.Magnitude > 0.5 then
			local step = math.min(rDir.Magnitude, 14.0 * dt)
			inst.basePos = Vector3.new(inst.basePos.X + rDir.Unit.X * step, inst.basePos.Y, inst.basePos.Z + rDir.Unit.Z * step)
			inst.headingYaw = math.deg(math.atan2(-rDir.Unit.X, -rDir.Unit.Z))
		end
		updateAssembledBlocks(inst, elapsed)
		return
	end

	if inst.state == "STUNNED" then
		inst.stunRemaining -= dt
		inst.tiltPitch = 0
		updateAssembledBlocks(inst, elapsed)
		if inst.stunRemaining <= 0 then
			inst.stunRemaining = 0
			local chaseAfter = findChaseTarget(inst.basePos)
			if chaseAfter then
				inst.targetPlayer = chaseAfter
				setState(inst, "CHASE")
			else
				enterScatteredForage(inst, true)
			end
		end
		return
	end

	if inst.state == "PATROL" or inst.state == "RELOCATE_RELIC" then
		local found = findChaseTarget(inst.basePos)
		if found then
			inst.targetPlayer = found
			inst.pathWaypoints = {}
			inst.pathIndex = 1
			inst.pathRefreshTimer = 0
			inst.pathLastTargetPos = nil
			inst.watchdogAnchorPos = inst.basePos
			inst.watchdogTimer = 0
			MonsterNav.ResetSteering(inst.entity)
			setState(inst, "CHASE")
			warnSpotted(found)
		elseif inst.state == "PATROL" then
			inst.assembledPatrolTimer -= dt
			if inst.assembledPatrolTimer <= 0 then
				print(string.format("[GlassTide] %s PATROL timer complete -> disassembling back into SCATTERED_FORAGE", inst.id))
				enterScatteredForage(inst, true)
				return
			end
			if inst.relocateCooldown <= 0 then
				local rName, rPos = LootCarry.FindRelocatableRelic(inst.basePos, 85.0, RELOCATE_MAX_SOURCE_Z)
				if rName and rPos and rPos.Y > -10 and rPos.Y >= waterY + 0.8 then
					local dest = pickRelocateDestination(inst, rPos, waterY)
					if dest then
						inst.relocateRelicName = rName
						inst.relocateOldPos = rPos
						inst.relocateDest = dest
						inst.relocatePhase = "FETCH"
						setState(inst, "RELOCATE_RELIC")
						print(string.format("[GlassTide] %s RELOCATE_RELIC START: hiding %s from (%.1f,%.1f,%.1f) -> DEEP STASH (%.1f,%.1f,%.1f) [dZ=+%.1f]",
							inst.id, rName, rPos.X, rPos.Y, rPos.Z, dest.X, dest.Y, dest.Z, dest.Z - rPos.Z))
					else
						inst.relocateCooldown = 8.0
					end
				else
					inst.relocateCooldown = 6.0
				end
			end
		end
	end

	local goalPos: Vector3
	local moveSpeed = TideConfig.SENTINEL.PatrolSpeed
	local hasDirectLOS = true

	if inst.state == "RELOCATE_RELIC" then
		moveSpeed = RELOCATE_SPEED
		local rName = inst.relocateRelicName
		if not rName then
			setState(inst, "PATROL")
			goalPos = inst.waypoints[inst.waypointIndex]
		elseif inst.relocatePhase == "FETCH" then
			local livePos = LootCarry.GetRelicPosition(rName)
			if not livePos or livePos.Y <= -10 then
				dropCarriedRelicSafely(inst, "missing")
				setState(inst, "PATROL")
				goalPos = inst.waypoints[inst.waypointIndex]
			else
				goalPos = livePos
				if distance3(inst.basePos, livePos) <= RELOCATE_PICKUP_RANGE then
					if LootCarry.ClaimRelicForSentinel(inst.entity, rName) then
						inst.relocatePhase = "CARRY"
						inst.relocateOldPos = livePos
						sendSentinelSFX("sentinel_reform", inst.basePos)
						print(string.format("[GlassTide] %s RELOCATE_RELIC PICKUP: claimed %s at (%.1f,%.1f,%.1f) -> carrying to %s",
							inst.id, rName, livePos.X, livePos.Y, livePos.Z, tostring(inst.relocateDest)))
					else
						dropCarriedRelicSafely(inst, "claim_failed")
						setState(inst, "PATROL")
					end
				end
			end
		else
			-- CARRY phase: hold relic right in front of glowing core & route to deep back hiding spot!
			local dest = inst.relocateDest or computeSafeRelicDropPos(inst, waterY, inst.basePos)
			local heightDelta = math.abs((dest.Y - 1.5) - inst.lastGroundY)
			inst.pathRefreshTimer -= dt
			if heightDelta > 2.5 then
				if #inst.pathWaypoints == 0 or inst.pathRefreshTimer <= 0 then
					inst.pathWaypoints = computeSmartPath(inst, dest, waterY)
					inst.pathIndex = 1
					inst.pathRefreshTimer = 0.60
				end
				while inst.pathIndex < #inst.pathWaypoints and distance2(inst.basePos, inst.pathWaypoints[inst.pathIndex]) < 2.8 do
					inst.pathIndex += 1
				end
				goalPos = inst.pathWaypoints[inst.pathIndex] or dest
			else
				goalPos = dest
			end
			local fwd = transformOffset(Vector3.new(0, 0.2, -2.1), inst.headingYaw, 0, 0)
			local holdPos = inst.basePos + fwd
			LootCarry.MoveSentinelRelic(inst.entity, rName, holdPos, Rotation.fromEuler(Vector3.new(8, elapsed * 55, 0)))
			if inst.light and inst.light:IsAlive() then
				inst.light.Light = { LightColor = CYAN_BRIGHT, Intensity = 6.2, Range = 24 }
			end
			if distance2(inst.basePos, dest) <= RELOCATE_DROP_RANGE then
				local finalDrop = computeSafeRelicDropPos(inst, waterY, dest)
				local oldP = inst.relocateOldPos or finalDrop
				LootCarry.ReleaseRelicFromSentinel(inst.entity, rName, finalDrop)
				sendSentinelSFX("relic_drop", finalDrop)
				print(string.format(
					"[GlassTide] %s RELOCATE_RELIC COMPLETE: %s moved (%.1f,%.1f,%.1f) -> (%.1f,%.1f,%.1f) [waterY=%.1f, badCol=0]",
					inst.id, rName, oldP.X, oldP.Y, oldP.Z, finalDrop.X, finalDrop.Y, finalDrop.Z, waterY
				))
				inst.relocateRelicName = nil
				inst.relocatePhase = "IDLE"
				inst.relocateDest = nil
				inst.relocateOldPos = nil
				inst.relocateCooldown = RELOCATE_COOLDOWN_SECONDS
				setState(inst, "PATROL")
			end
		end
	elseif inst.state == "CHASE" then
		local tp = inst.targetPlayer
		local av = if tp then getPlayerAvatar(tp) else nil
		if not tp or not av or not av.Position or not isInSentinelArena(av.Position) or StageFlow.IsPlayerDead(tp) then
			inst.targetPlayer = nil
			inst.pathWaypoints = {}
			enterScatteredForage(inst, true)
			return
		else
			local avPos = av.Position
			local dist = distance3(inst.basePos, avPos)
			if dist > TideConfig.SENTINEL.LoseTargetRadius then
				inst.loseTargetTimer += dt
				if inst.loseTargetTimer >= LOSE_TARGET_SCATTER_SECONDS then
					inst.targetPlayer = nil
					inst.pathWaypoints = {}
					enterScatteredForage(inst, true)
					return
				end
				goalPos = Vector3.new(avPos.X, avPos.Y, avPos.Z)
			elseif dist <= TideConfig.SENTINEL.StrikeRadius and (strikeCooldownByPlayer[tp] or 0) <= 0 then
				performStrike(inst, tp)
				return
			else
				inst.loseTargetTimer = 0
				-- Check LOS between Sentinel torso and player torso
				local toP = (avPos - inst.basePos)
				local losHit = if dist > 1.5
					then Physics.Raycast(inst.basePos, toP.Unit, dist - 1.2, { Exclude = { inst.entity, av } })
					else nil
				hasDirectLOS = (losHit == nil or (losHit.Entity ~= nil and MonsterNav.IsIgnoredEntity(losHit.Entity, inst.entity)))

				-- Mid-range ranged attack: throw 1 of Sentinel's own outer crystal blocks (12u..34u, LOS clear)
				if hasDirectLOS and inst.throwPhase == "IDLE" and inst.throwCooldown <= 0 and dist >= THROW_MIN_RANGE and dist <= THROW_MAX_RANGE then
					startCrystalThrow(inst, tp)
				end

				-- Smart routing whenever LOS is blocked OR height delta > 2.5u (stairs/ramps/tiers!)
				local heightDelta = math.abs((avPos.Y - 1.5) - inst.lastGroundY)
				inst.pathRefreshTimer -= dt
				if (not hasDirectLOS) or heightDelta > 2.5 then
					local targetMoved = (inst.pathLastTargetPos == nil) or (distance3(avPos, inst.pathLastTargetPos) > 3.5)
					if #inst.pathWaypoints == 0 or inst.pathRefreshTimer <= 0 or targetMoved then
						inst.pathWaypoints = computeSmartPath(inst, avPos, waterY)
						inst.pathIndex = 1
						inst.pathRefreshTimer = 0.45
						inst.pathLastTargetPos = avPos
					end
					while inst.pathIndex < #inst.pathWaypoints and distance2(inst.basePos, inst.pathWaypoints[inst.pathIndex]) < 2.6 do
						inst.pathIndex += 1
					end
					goalPos = inst.pathWaypoints[inst.pathIndex] or avPos
				else
					inst.pathWaypoints = {}
					goalPos = Vector3.new(avPos.X, avPos.Y, avPos.Z)
				end

				-- Stuck / Oscillation Watchdog (1.0s): net horizontal distance < 1.2u -> reroute or SHATTER_BYPASS!
				inst.watchdogTimer += dt
				if inst.watchdogTimer >= 1.0 then
					local netMoved = distance2(inst.basePos, inst.watchdogAnchorPos)
					inst.watchdogAnchorPos = inst.basePos
					inst.watchdogTimer = 0.0
					if netMoved < 1.2 and dist > TideConfig.SENTINEL.StrikeRadius + 1.0 then
						if #inst.pathWaypoints > inst.pathIndex then
							inst.pathIndex += 1
							print(string.format("[GlassTide] %s WATCHDOG: net=%.2fu < 1.2u -> advance waypoint %d/%d", inst.id, netMoved, inst.pathIndex, #inst.pathWaypoints))
						elseif inst.shatterCooldown <= 0 then
							local fwd = if dist > 0.1 then Vector3.new(toP.X, 0, toP.Z).Unit else Vector3.new(0, 0, -1)
							local blk, wNorm = MonsterNav.IsBlockedHorizontal(inst.entity, inst.basePos, fwd, 2.5, SENTINEL_BODY_RADIUS, -0.9, 0.9)
							if blk and wNorm then
								print(string.format("[GlassTide] %s WATCHDOG: stuck net=%.2fu -> SHATTER_BYPASS", inst.id, netMoved))
								enterShatterBypass(inst, wNorm, fwd, "CHASE")
								return
							end
						else
							inst.pathWaypoints = computeSmartPath(inst, avPos, waterY)
							inst.pathIndex = 1
							inst.pathRefreshTimer = 0.45
							MonsterNav.ResetSteering(inst.entity)
						end
					end
				end

				local baseChase = if currentPhase == "RISING_TIDE" or currentPhase == "GLASS_SURGE"
					then TideConfig.SENTINEL.SurgeChaseSpeed
					else TideConfig.SENTINEL.ChaseSpeed
				moveSpeed = baseChase * chaseSpeedMultiplier
			end
		end
	else
		goalPos = inst.waypoints[inst.waypointIndex]
		if distance2(inst.basePos, goalPos) < 2.2 then
			inst.waypointIndex = (inst.waypointIndex % #inst.waypoints) + 1
			goalPos = inst.waypoints[inst.waypointIndex]
		end
	end

	local dx = goalPos.X - inst.basePos.X
	local dz = goalPos.Z - inst.basePos.Z
	local horiz = math.sqrt(dx * dx + dz * dz)
	local targetTilt = if inst.state == "CHASE" then 14.0 else 0.0
	inst.tiltPitch += (targetTilt - inst.tiltPitch) * math.min(1.0, dt * 8.0)

	if horiz > 0.15 then
		local hDir = Vector3.new(dx / horiz, 0, dz / horiz)
		local hStep = math.min(horiz, moveSpeed * dt)

		-- v1.3.9.1 Stair / Step-Up Recognition FIRST!
		-- If a low obstacle (RampStepTrim / stair riser / sloped ramp) is in front, check upper clearance
		-- at Y+2.4 and Y+3.6 plus landingY so walkable stairs NEVER trigger wall-slide or SHATTER_BYPASS!
		local directBlocked, wallNorm = MonsterNav.IsBlockedHorizontal(
			inst.entity,
			inst.basePos,
			hDir,
			hStep + 1.3,
			SENTINEL_BODY_RADIUS,
			-0.9,
			0.9
		)
		local isWalkableStair = false
		local stairLandingY: number? = nil
		if directBlocked then
			isWalkableStair, stairLandingY = MonsterNav.CheckStairStep(
				inst.entity,
				inst.basePos,
				inst.lastGroundY,
				hDir,
				hStep,
				SENTINEL_BODY_RADIUS,
				waterY,
				TideConfig.SAFE_DOCK_MIN_Y - 0.5
			)
		end

		if isWalkableStair and stairLandingY ~= nil then
			-- Climb smoothly straight up the stair / ramp with ZERO side-sliding or SHATTER_BYPASS!
			local nextX = inst.basePos.X + hDir.X * hStep
			local nextZ = inst.basePos.Z + hDir.Z * hStep
			local exactG = sampleDryGround(inst, nextX, inst.lastGroundY, nextZ, waterY, WATER_CLEARANCE_ASSEMBLED) or stairLandingY
			if nextZ > 32.5 and exactG < TideConfig.SAFE_DOCK_MIN_Y - 0.5 and exactG >= waterY + WATER_CLEARANCE_ASSEMBLED then
				local targetY = math.max(exactG + GLIDE_HEIGHT_ABOVE_GROUND, waterY + WATER_CLEARANCE_ASSEMBLED)
				local newY = inst.basePos.Y + (targetY - inst.basePos.Y) * math.min(1.0, dt * 12.0)
				inst.lastGroundY = exactG
				inst.basePos = Vector3.new(nextX, newY, nextZ)
				inst.headingYaw = math.deg(math.atan2(-hDir.X, -hDir.Z))
				MonsterNav.ResetSteering(inst.entity)
			end
		else
			if directBlocked and wallNorm and inst.shatterCooldown <= 0 and horiz > 3.2 and (not hasDirectLOS or inst.state == "PATROL") then
				-- Only shatter for a TRUE solid wall (upper clearance blocked or stepHeight > 2.0u)!
				local resume: "PATROL" | "CHASE" = if inst.state == "CHASE" then "CHASE" else "PATROL"
				enterShatterBypass(inst, wallNorm, hDir, resume)
				return
			end

			local moved, sweptPos, chosenDir = MonsterNav.TryMoveHorizontal(
				inst.entity,
				inst.basePos,
				hDir,
				hStep,
				SENTINEL_BODY_RADIUS,
				-0.9,
				0.9
			)
			if moved then
				-- HARD ANTI-OCEAN / DRY-GROUND STEP GUARD: reject step over ocean/drop-off!
				local dryY = sampleDryGround(inst, sweptPos.X, inst.lastGroundY, sweptPos.Z, waterY, WATER_CLEARANCE_ASSEMBLED)
				if dryY ~= nil then
					local targetY = math.max(dryY + GLIDE_HEIGHT_ABOVE_GROUND, waterY + WATER_CLEARANCE_ASSEMBLED)
					local newY = inst.basePos.Y + (targetY - inst.basePos.Y) * math.min(1.0, dt * 10.0)
					inst.lastGroundY = dryY
					inst.basePos = Vector3.new(sweptPos.X, newY, sweptPos.Z)
					inst.headingYaw = math.deg(math.atan2(-chosenDir.X, -chosenDir.Z))
				else
					-- Edge of dry ruins or underwater ahead -> steer back toward higher dry ruins!
					if inst.state == "PATROL" then
						inst.waypointIndex = (inst.waypointIndex % #inst.waypoints) + 1
					end
					local retreat = findNearestDryRetreat(inst, waterY)
					local rDir = Vector3.new(retreat.X - inst.basePos.X, 0, retreat.Z - inst.basePos.Z)
					if rDir.Magnitude > 0.2 then
						inst.headingYaw = math.deg(math.atan2(-rDir.Unit.X, -rDir.Unit.Z))
					end
				end
			elseif inst.state == "PATROL" then
				inst.waypointIndex = (inst.waypointIndex % #inst.waypoints) + 1
			end
		end
	end

	updateAssembledBlocks(inst, elapsed)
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
			stripCollision(ent)
			-- Hide legacy humanoid/placeholder body/head/limb shapes so ONLY the 32 crystal cubes render!
			if ent.Shape ~= nil then
				ent.Visible = false
			end
			for _, desc in ent:Descendants() do
				stripCollision(desc)
				if desc.Shape ~= nil then
					desc.Visible = false
				end
			end

			local lightEnt = ent:FindDescendant("SentinelLight")
			if not lightEnt then
				lightEnt = World.Spawn({
					Name = "SentinelLight_" .. name,
					Parent = ent,
					LocalPosition = Vector3.new(0, 0, 0),
					Size = Vector3.new(0.4, 0.4, 0.4),
					Light = { LightColor = CYAN_BRIGHT, Intensity = 4.6, Range = 22 },
					LightShadowOff = true,
				})
			end

			local wps = WAYPOINTS_BY_ID[name] or WAYPOINTS_BY_ID["CoralSentinel_1"]
			local startPos = ent.Position or wps[1]
			local gY = MonsterNav.SampleGroundY(ent, startPos.X, startPos.Y, startPos.Z, 4.0, 22.0) or (startPos.Y - GLIDE_HEIGHT_ABOVE_GROUND)
			local groundedStart = Vector3.new(startPos.X, gY + GLIDE_HEIGHT_ABOVE_GROUND, startPos.Z)
			ent.Position = groundedStart

			local blocks = spawnCrystalBlocks(name, groundedStart)
			local inst: SentinelInstance = {
				id = name,
				entity = ent,
				light = lightEnt,
				blocks = blocks,
				state = "SCATTERED_FORAGE",
				resumeState = "PATROL",
				stunRemaining = 0,
				targetPlayer = nil,
				waypoints = wps,
				dryRetreatPoints = DRY_RETREAT_POINTS,
				waypointIndex = 1,
				basePos = groundedStart,
				lastGroundY = gY,
				phaseOffset = idx * 1.7,
				headingYaw = 0,
				tiltPitch = 0,
				shatterCooldown = 0,
				bypassPhase = "BURST",
				bypassMode = "SIDE",
				bypassTimer = 0,
				bypassSidePoint = groundedStart,
				bypassThroughPoint = groundedStart,
				bypassGapY = groundedStart.Y,
				bypassStage = 1,
				bypassSwarmCenter = groundedStart,
				waterEntity = World.FindDescendant(TideConfig.WATER_ENTITY_NAME),
				throwCooldown = 2.0,
				throwPhase = "IDLE",
				throwTimer = 0.0,
				throwBlockIdx = 0,
				throwTargetPlayer = nil,
				throwPos = groundedStart,
				throwDir = Vector3.new(0, 0, -1),
				throwOriginPos = groundedStart,
				pathWaypoints = {},
				pathIndex = 1,
				pathRefreshTimer = 0.0,
				pathLastTargetPos = nil,
				watchdogAnchorPos = groundedStart,
				watchdogTimer = 0.0,
				relocateCooldown = RELOCATE_INITIAL_COOLDOWN + idx * 5.0,
				relocatePhase = "IDLE",
				relocateRelicName = nil,
				relocateOldPos = nil,
				relocateDest = nil,
				foragePhase = "IDLE",
				forageCooldown = FORAGE_INITIAL_COOLDOWN + (idx - 1) * 2.0,
				forageAnchor = groundedStart,
				forageGroundY = gY,
				foragePath = {},
				foragePathIdx = 1,
				foragePathTimer = 0.0,
				forageRelicEnt = nil,
				forageRelicName = nil,
				forageOldPos = nil,
				forageDest = nil,
				reassembleTimer = 0.0,
				reassembleAnchor = groundedStart,
				reassembleTouchedIdx = 0,
				reassembleTargetPlayer = nil,
				reassembleForPatrol = false,
				scatterPhaseTimer = if idx == 1 then 15.0 else 18.0,
				assembledPatrolTimer = if idx == 1 then 11.5 else 13.5,
				loseTargetTimer = 0.0,
				scatterPoints = SCATTER_POINTS_BY_ID[name] or SCATTER_POINTS_BY_ID["CoralSentinel_1"],
			}
			instances[name] = inst
			table.insert(instanceOrder, name)
			enterScatteredForage(inst, false)
			-- Stagger initial scatter duration so S1 & S2 never reassemble at the exact same second!
			inst.scatterPhaseTimer = if idx == 1 then 14.5 else 18.0
			foundCount += 1
			print(string.format("[GlassTide] SentinelAI v1.4.1 registered CLEAN GROUNDED %s (%d cubes, 3 foragers + %d prowlers, badColliders=0)",
				name, #blocks, #blocks - FORAGE_GROUP_COUNT))
		else
			warn("[GlassTide] Sentinel not found in world: " .. name)
		end
	end

	print(string.format("[GlassTide] SentinelAI v1.4.1 initialized (%d/%d clean 12-cube grounded Sentinels)", foundCount, #TideConfig.SENTINEL_ENTITY_NAMES))

	task.spawn(function()
		local elapsed = 0
		while true do
			local dt = task.wait(0.033)
			if dt <= 0 then
				continue
			end
			elapsed += dt

			for p, rem in table.clone(strikeCooldownByPlayer) do
				local nextRem = rem - dt
				if nextRem <= 0 then
					strikeCooldownByPlayer[p] = nil
				else
					strikeCooldownByPlayer[p] = nextRem
				end
			end

			-- Expire Electric Shock Slow Debuff cleanly & restore WalkSpeed
			local nowClk = os.clock()
			for p, untilT in table.clone(shockedUntilByPlayer) do
				if nowClk >= untilT or not p:IsAlive() or StageFlow.IsPlayerDead(p) then
					shockedUntilByPlayer[p] = nil
					local prev = savedSpeedBeforeShock[p]
					savedSpeedBeforeShock[p] = nil
					if prev ~= nil and p:IsAlive() and not StageFlow.IsPlayerDead(p) then
						local liveAv = getPlayerAvatar(p)
						if liveAv and liveAv.Locomotion ~= nil then
							liveAv.Locomotion = { WalkSpeed = prev }
						end
						print(string.format("[GlassTide] Shock slow expired on %s -> WalkSpeed restored to %.1f", p.Name, prev))
					end
				end
			end

			for _, id in instanceOrder do
				local inst = instances[id]
				if inst then
					stepInstance(inst, elapsed, dt)
				end
			end

			local chasedNow: { [Entity]: number } = {}
			for _, id in instanceOrder do
				local inst = instances[id]
				if inst and inst.state == "CHASE" and inst.targetPlayer and inst.targetPlayer:IsAlive() then
					local tp = inst.targetPlayer
					local av = getPlayerAvatar(tp)
					if av and av.Position then
						local d = distance3(inst.basePos, av.Position)
						if d <= CLOSE_CHASE_PANIC_RADIUS then
							local prevD = chasedNow[tp]
							if prevD == nil or d < prevD then
								chasedNow[tp] = d
							end
						end
					end
				end
			end

			for _, p in Players.All() do
				if p:IsAlive() then
					local dist = chasedNow[p]
					local isChased = (dist ~= nil) and (not respawningByPlayer[p])
					if (lastChasedByPlayer[p] == true) ~= isChased then
						lastChasedByPlayer[p] = isChased
						Net.SendTo(p, TideConfig.Net.SentinelChase, {
							chased = isChased,
							dist = dist or 999,
						})
					end
				end
			end
			for p in table.clone(lastChasedByPlayer) do
				if not p:IsAlive() then
					lastChasedByPlayer[p] = nil
				end
			end
		end
	end)
end

return SentinelAI
