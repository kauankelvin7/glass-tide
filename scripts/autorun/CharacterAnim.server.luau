--!strict
-- Glass Tide (v1.0.9) — Fluid, Organic Character Animations.
-- Hybrid Architecture:
--   1. Dynamic Native Animator Masking (Animation.FirstScriptLayer = 5):
--      - Empty-handed (even with [F] Helmet Headlamp ON!): layer 5 CLEARED -> both arms & legs move 100% freely!
--      - Carry Glass: Mask = LeftArm + RightArm -> symmetric two-handed cradle, legs stay 100% native!
--   2. Unconditionally stable Second-Order Damped Springs (implicit Euler harmonic oscillator)
--      giving weighty momentum, subtle overshoot, turn lag, and organic settle.
--   3. Landing Impact / Squash-Settle (LAND_SETTLE): absorbs fall velocity with torso dip,
--      knee bend, head counter-nod, and spring rebound across carried relics.
--   4. Secondary Motion: torso forward lean proportional to speed, heavy-relic counterbalance
--      (HorologistHeart / AbyssalCore), stride counter-twist, turn side bank, head stabilization,
--      and wind-catch flutter on Fall.

local LootCarry = require("../systems/LootCarry.server")
local Stage2Cavern = require("../systems/Stage2Cavern.server")

type AnimState = "IDLE" | "WALK" | "JUMP" | "FALL" | "LAND_SETTLE"

type SpringVec = {
	x: number, y: number, z: number,
	vx: number, vy: number, vz: number,
}

type LimbMap = {
	Head: Entity?,
	Torso: Entity?,
	LeftArm: Entity?,
	RightArm: Entity?,
	LeftLeg: Entity?,
	RightLeg: Entity?,
}

type PlayerAnimData = {
	avatar: Entity,
	limbs: LimbMap,
	state: AnimState,
	lastGrounded: boolean,
	lastVelY: number,
	landTimer: number,
	lastPos: Vector3,
	lastYaw: number,
	smoothYawRate: number,
	phase: number,
	smoothVelY: number,
	smoothHoriz: number,
	lastMask: number,
	lastLogTime: number,
	lastCarrying: boolean,
	swingTimer: number,
	-- Second-order spring limbs (YXZ degrees)
	head: SpringVec,
	torso: SpringVec,
	leftArm: SpringVec,
	rightArm: SpringVec,
	leftLeg: SpringVec,
	rightLeg: SpringVec,
}

local MASK_NONE = 0
local MASK_RIGHT_ARM = Animation.Part.RightArm
local MASK_BOTH_ARMS = Animation.Part.LeftArm + Animation.Part.RightArm

local animByPlayer: { [Entity]: PlayerAnimData } = {}
local globalTime = 0.0

local function newSpringVec(): SpringVec
	return { x = 0, y = 0, z = 0, vx = 0, vy = 0, vz = 0 }
end

-- Unconditionally stable semi-implicit damped harmonic oscillator
local function springAxis(cur: number, vel: number, target: number, omega: number, zeta: number, dt: number): (number, number)
	local f = 1.0 + 2.0 * dt * zeta * omega
	local oo = omega * omega
	local hoo = dt * oo
	local hhoo = dt * hoo
	local detInv = 1.0 / (f + hhoo)
	local nextVal = (f * cur + dt * vel + hhoo * target) * detInv
	local nextVel = (vel + hoo * (target - cur)) * detInv
	return nextVal, nextVel
end

local function stepSpringVec(s: SpringVec, tx: number, ty: number, tz: number, omega: number, zeta: number, dt: number)
	s.x, s.vx = springAxis(s.x, s.vx, tx, omega, zeta, dt)
	s.y, s.vy = springAxis(s.y, s.vy, ty, omega, zeta, dt)
	s.z, s.vz = springAxis(s.z, s.vz, tz, omega, zeta, dt)
end

local function ensureLimbPose(limb: Entity?): Entity?
	if limb and limb:IsAlive() then
		if not limb:Has(Component.LimbPose) then
			limb:Add(Component.LimbPose)
		end
		return limb
	end
	return nil
end

local function getYawDeg(av: Entity): number
	local fwd = av:ToGlobalDirection(Vector3.new(0, 0, -1))
	return math.deg(math.atan2(-fwd.X, -fwd.Z))
end

local function wrapAngleDelta(delta: number): number
	while delta > 180 do delta -= 360 end
	while delta < -180 do delta += 360 end
	return delta
end

local function applyAnimatorMask(av: Entity, data: PlayerAnimData, desiredMask: number)
	if av.Animator == nil then
		return
	end
	if desiredMask == data.lastMask then
		return
	end
	data.lastMask = desiredMask
	local layer = Animation.FirstScriptLayer
	if desiredMask == MASK_NONE then
		av.Animator.Layers[layer] = nil
	else
		av.Animator.Layers[layer] = {
			Clip = "idle",
			Time = 0,
			Weight = 1.0,
			Speed = 0,
			Mask = desiredMask,
			Loop = true,
		}
	end
end

local function initPlayerAnim(player: Entity, av: Entity): PlayerAnimData
	if not av:Has(Component.PoseWeight) then
		av:Add(Component.PoseWeight)
	end
	av.PoseWeight = { Weight = 1.0 }

	local limbs: LimbMap = {
		Head = ensureLimbPose(av:FindDescendant("Head")),
		Torso = ensureLimbPose(av:FindDescendant("Torso")),
		LeftArm = ensureLimbPose(av:FindDescendant("Left Arm")),
		RightArm = ensureLimbPose(av:FindDescendant("Right Arm")),
		LeftLeg = ensureLimbPose(av:FindDescendant("Left Leg")),
		RightLeg = ensureLimbPose(av:FindDescendant("Right Leg")),
	}

	local data: PlayerAnimData = {
		avatar = av,
		limbs = limbs,
		state = "IDLE",
		lastGrounded = true,
		lastVelY = 0,
		landTimer = 0,
		lastPos = av.Position or Vector3.new(0, 0, 0),
		lastYaw = getYawDeg(av),
		smoothYawRate = 0,
		phase = 0,
		smoothVelY = 0,
		smoothHoriz = 0,
		lastMask = -1,
		lastLogTime = -10,
		lastCarrying = false,
		swingTimer = 0,
		head = newSpringVec(),
		torso = newSpringVec(),
		leftArm = newSpringVec(),
		rightArm = newSpringVec(),
		leftLeg = newSpringVec(),
		rightLeg = newSpringVec(),
	}
	applyAnimatorMask(av, data, MASK_NONE)
	animByPlayer[player] = data
	return data
end

local function applyLimb(limb: Entity?, s: SpringVec)
	if limb and limb:IsAlive() then
		limb.LimbPose = {
			Rotation = Rotation.fromEuler(Vector3.new(s.x, s.y, s.z)),
		}
	end
end

local function isGrounded(av: Entity, velY: number): boolean
	if av.FloorInfo ~= nil then
		return av.FloorInfo.OnGround
	end
	return math.abs(velY) < 0.75
end

local function updatePlayerAnim(player: Entity, dt: number)
	local av = player.Avatar
	if not av or not av:IsAlive() or av.Position == nil then
		animByPlayer[player] = nil
		return
	end

	local data = animByPlayer[player]
	if not data or data.avatar ~= av then
		data = initPlayerAnim(player, av)
	end

	local pos = av.Position
	local dx = pos.X - data.lastPos.X
	local dy = pos.Y - data.lastPos.Y
	local dz = pos.Z - data.lastPos.Z
	data.lastPos = pos

	local curYaw = getYawDeg(av)
	local yawDelta = wrapAngleDelta(curYaw - data.lastYaw)
	data.lastYaw = curYaw
	local rawYawRate = if dt > 0.001 then math.clamp(yawDelta / dt, -360, 360) else 0
	data.smoothYawRate += (rawYawRate - data.smoothYawRate) * (1 - math.exp(-10 * dt))

	local rawHoriz = if dt > 0.001 then math.sqrt(dx * dx + dz * dz) / dt else 0
	local rawVelY = if dt > 0.001 then dy / dt else 0
	if av.CharacterMoveIntent ~= nil and math.abs(av.CharacterMoveIntent.VelocityY) > 0.1 then
		rawVelY = av.CharacterMoveIntent.VelocityY
	end

	-- Guard against teleport spikes (grapples, respawns, submersion resets)
	if rawHoriz > 45 then
		rawHoriz = data.smoothHoriz
	end
	if math.abs(rawVelY) > 60 then
		rawVelY = 0
	end

	local velAlpha = 1 - math.exp(-10 * dt)
	data.smoothHoriz += (rawHoriz - data.smoothHoriz) * velAlpha
	data.smoothVelY += (rawVelY - data.smoothVelY) * velAlpha

	local grounded = isGrounded(av, data.smoothVelY)
	local carryingStage1 = LootCarry.IsCarrying(player)
	local carryingStage2 = Stage2Cavern.IsPlayerCarrying(player)
	local carrying = carryingStage1 or carryingStage2
	local carriedSpec = LootCarry.GetCarriedSpec(player)
	local isHeavyRelic = (carriedSpec ~= nil and carriedSpec.value >= 75)

	if data.swingTimer > 0 then
		data.swingTimer = math.max(0, data.swingTimer - dt)
	end

	-- Dynamic native Animator masking: both arms move 100% freely when empty-handed (even with headlamp ON!)
	local desiredMask = if carrying
		then MASK_BOTH_ARMS
		elseif data.swingTimer > 0 then MASK_RIGHT_ARM
		else MASK_NONE
	applyAnimatorMask(av, data, desiredMask)

	-- Detect Landing Impact (airborne -> grounded) and trigger spring squash-settle recoil!
	if grounded and not data.lastGrounded and data.lastVelY < -3.0 then
		local imp = math.clamp(-data.lastVelY / 28.0, 0.25, 1.0)
		data.landTimer = 0.26
		-- Direct spring velocity impulses for crisp, weighty absorption & rebound
		data.torso.vx += 135.0 * imp
		data.head.vx -= 75.0 * imp
		data.leftArm.vx -= (if carrying then 55.0 else 110.0) * imp
		data.rightArm.vx -= (if carrying then 55.0 else 110.0) * imp
		data.leftLeg.vx += 110.0 * imp
		data.rightLeg.vx -= 95.0 * imp
		print(string.format(
			"[GlassTide] Anim %s: %s -> LAND_SETTLE (impact=%.2f, velY=%.1f, carrying=%s)",
			player.Name,
			data.state,
			imp,
			data.lastVelY,
			tostring(carrying)
		))
		data.lastLogTime = globalTime
	end
	data.lastGrounded = grounded
	data.lastVelY = data.smoothVelY

	local nextState: AnimState
	if data.landTimer > 0 then
		data.landTimer = math.max(0, data.landTimer - dt)
		nextState = "LAND_SETTLE"
	elseif not grounded then
		if data.smoothVelY > 1.5 then
			nextState = "JUMP"
		elseif data.smoothVelY < -1.5 then
			nextState = "FALL"
		else
			nextState = if data.state == "JUMP" then "JUMP" else "FALL"
		end
	elseif data.smoothHoriz >= 0.8 then
		nextState = "WALK"
	else
		nextState = "IDLE"
	end

	local changed = (nextState ~= data.state) or (carrying ~= data.lastCarrying)
	if changed and nextState ~= "LAND_SETTLE" and (globalTime - data.lastLogTime >= 0.14 or nextState == "JUMP" or nextState == "FALL") then
		print(string.format(
			"[GlassTide] Anim %s: %s -> %s (carrying=%s, heavy=%s, hSpd=%.1f, velY=%.1f, twist=%.1f)",
			player.Name,
			data.state,
			nextState,
			tostring(carrying),
			tostring(isHeavyRelic),
			data.smoothHoriz,
			data.smoothVelY,
			data.torso.y
		))
		data.lastLogTime = globalTime
	end
	data.state = nextState
	data.lastCarrying = carrying

	-- Advance locomotion phase matched to real ground speed (no sliding metronome!)
	if nextState == "WALK" or (nextState == "LAND_SETTLE" and data.smoothHoriz >= 0.8) then
		local strideRate = math.clamp(data.smoothHoriz / (if carrying then 2.3 else 1.9), 4.0, 10.5)
		data.phase += dt * strideRate
	else
		data.phase += dt * 1.9
	end

	-- Eased stride curve (faster lift-forward, softer plant-back)
	local s = math.sin(data.phase) + 0.18 * math.sin(data.phase * 2.0)
	local breath = math.sin(globalTime * 2.0)
	local flutter = math.sin(globalTime * 7.2) * 3.2
	local bankRoll = math.clamp(-data.smoothYawRate * 0.032, -5.0, 5.0)
	local lookYaw = math.clamp(data.smoothYawRate * 0.045, -9.0, 9.0)

	-- Additive targets (relative to native Animator on unmasked limbs; full pose on masked limbs)
	local hx, hy, hz = 0.0, lookYaw, 0.0
	local tx, ty, tz = 0.0, 0.0, bankRoll
	local lax, lay, laz = 0.0, 0.0, 0.0
	local rax, ray, raz = 0.0, 0.0, 0.0
	local llx, lly, llz = 0.0, 0.0, 0.0
	local rlx, rly, rlz = 0.0, 0.0, 0.0

	-- 1. Expressive torso/head secondary motion + Jump/Fall silhouettes
	if nextState == "IDLE" then
		tx = breath * 1.4
		hx = -breath * 1.1
	elseif nextState == "WALK" then
		local speedLean = math.clamp(data.smoothHoriz * 0.42, 0.0, 7.2)
		-- Heavy relics (HorologistHeart / AbyssalCore) shift torso back slightly to counterbalance weight!
		tx = if isHeavyRelic then (speedLean - 5.5) else (speedLean + (if carrying then 1.2 else 0.0))
		ty = s * 5.8 -- lively counter-twist synced to footsteps
		hx = -tx * 0.55 + math.abs(s) * 1.8
		hy = lookYaw - ty * 0.45
		hz = -bankRoll * 0.5
	elseif nextState == "JUMP" then
		tx = 7.5
		hx = -5.5
		llx = 18.0
		rlx = -14.0
		if not carrying then
			lax = 38.0
			lay = -10.0
			rax = 28.0
			ray = 10.0
		end
	elseif nextState == "FALL" then
		tx = -5.5
		hx = 6.5
		llx = -18.0
		rlx = 15.0
		if not carrying then
			lax = 34.0 + flutter
			lay = -18.0
			rax = 34.0 - flutter
			ray = 18.0
		end
	else -- LAND_SETTLE
		local k = data.landTimer / 0.26
		tx = 9.0 * k
		hx = -5.0 * k
		llx = 12.0 * k
		rlx = -10.0 * k
	end

	-- 2. Upper-body spring-cushioned two-handed carry hold (steady grip + organic weight lag!)
	local carryOmega, carryZeta = 10.5, 0.78
	local bodyOmega, bodyZeta = 9.0, 0.72
	local limbOmega, limbZeta = 11.5, 0.80

	local armL_w, armL_z = limbOmega, limbZeta
	local armR_w, armR_z = limbOmega, limbZeta

	if carrying then
		local settle = if nextState == "WALK" then s * 2.3 elseif nextState == "JUMP" then 5.0 else breath * 0.9
		lax = 74.0 + settle
		lay = -28.0
		rax = 74.0 + settle
		ray = 28.0
		armL_w, armL_z = carryOmega, carryZeta
		armR_w, armR_z = carryOmega, carryZeta
	elseif data.swingTimer > 0 then
		-- Crisp right-hand Mining Pickaxe overhead-to-strike swing arc!
		local u = 1.0 - (data.swingTimer / 0.34)
		local swingPitch = if u < 0.35
			then 145.0 * (u / 0.35)
			else 145.0 - 125.0 * ((u - 0.35) / 0.65)
		rax = swingPitch
		ray = -10.0
		armR_w, armR_z = 22.0, 0.72
	end

	-- Step damped springs for every limb
	stepSpringVec(data.head, hx, hy, hz, bodyOmega, bodyZeta, dt)
	stepSpringVec(data.torso, tx, ty, tz, bodyOmega, bodyZeta, dt)
	stepSpringVec(data.leftArm, lax, lay, laz, armL_w, armL_z, dt)
	stepSpringVec(data.rightArm, rax, ray, raz, armR_w, armR_z, dt)
	stepSpringVec(data.leftLeg, llx, lly, llz, limbOmega, limbZeta, dt)
	stepSpringVec(data.rightLeg, rlx, rly, rlz, limbOmega, limbZeta, dt)

	applyLimb(data.limbs.Head, data.head)
	applyLimb(data.limbs.Torso, data.torso)
	applyLimb(data.limbs.LeftArm, data.leftArm)
	applyLimb(data.limbs.RightArm, data.rightArm)
	applyLimb(data.limbs.LeftLeg, data.leftLeg)
	applyLimb(data.limbs.RightLeg, data.rightLeg)
end

Stage2Cavern.BindSwingCallback(function(player: Entity)
	local d = animByPlayer[player]
	if d then
		d.swingTimer = 0.34
	end
end)

Component.User.Removed:Connect(function(player: Entity)
	animByPlayer[player] = nil
end)

function Update(dt: number)
	if dt <= 0 or dt > 0.25 then
		return
	end
	globalTime += dt
	for _, player in Players.All() do
		if player:IsAlive() then
			updatePlayerAnim(player, dt)
		end
	end
end

print("[GlassTide] CharacterAnim v1.0.9 started (free arms with headlamp ON + two-handed glass carry + damped springs)")
