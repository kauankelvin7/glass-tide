--!strict
-- Glass Tide (v1.3.4) — Pure Floating Glowing Red-Eyes Shadow Stalkers (ZERO body geometry!).
-- Each Stalker consists STRICTLY of a non-collidable anchor carrying ONLY:
--   * LeftEye & RightEye (sleek, narrow, menacing crimson-red emissive slits at eye level Y=4.4u)
--   * One very tight subtle crimson PointLight (Range=3.0u, low intensity — never lights the cave!)
--   * Gentle floating bob, always rotating to stare straight at the target player,
--     angry narrowing during ENRAGED_CHASE, and eerie flicker when FROZEN by [F] headlamp.
-- 100% isolated to STAGE_2 players — NEVER affects STAGE_1!

local TideConfig = require("../shared/TideConfig")
local StageFlow = require("./StageFlow.server")
local Tools = require("./Tools.server")
local MonsterNav = require("./MonsterNav.server")

local Stage2Stalkers = {}

export type StalkerState = "HIDDEN" | "STALK" | "FROZEN" | "ENRAGED_CHASE"

type StalkerRecord = {
	id: string,
	root: Entity,
	eyeL: Entity,
	eyeR: Entity,
	eyeLight: Entity,
	homePos: Vector3,
	basePos: Vector3,
	patrolAngle: number,
	state: StalkerState,
	lastHissTime: number,
	lastStepTime: number,
	phaseOffset: number,
	wasTrackingPlayer: boolean,
	aggroTelegraphRemaining: number,
}

local started = false
local stalkers: { StalkerRecord } = {}
local blackoutActive = false
local enragedMode = false
local enragedRoarRemaining = 0.0
local hideCratePositions: { Vector3 } = {}
local spawnProtectUntil: { [Entity]: number } = {}
local respawning: { [Entity]: boolean } = {}
local onPlayerKilledCb: ((player: Entity) -> boolean)? = nil

local RED_EYE_STALK = Color.new(1.0, 0.03, 0.03)
local RED_EYE_FROZEN = Color.new(0.55, 0.02, 0.02)
local RED_EYE_ENRAGED = Color.new(1.0, 0.01, 0.01)
local PARKED_POS = Vector3.new(4000, -45, 0)
local EYE_HEIGHT = 4.4

local HOME_POSITIONS = {
	Vector3.new(3966, EYE_HEIGHT, 18),
	Vector3.new(4034, EYE_HEIGHT, 16),
	Vector3.new(4000, EYE_HEIGHT, 44),
}

-- Far back inside the mining cavern (>= 52u behind CavernExitGate at Z=70)
-- so 3 pairs of crimson eyes ignite in the distance behind the player — NEVER on top of the gate!
local ENRAGED_CONVERGE_POSITIONS = {
	Vector3.new(3993.5, EYE_HEIGHT, 16.0),
	Vector3.new(4000.0, EYE_HEIGHT, 12.0),
	Vector3.new(4006.5, EYE_HEIGHT, 18.0),
}

function Stage2Stalkers.BindKillCallback(cb: (player: Entity) -> boolean)
	onPlayerKilledCb = cb
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function stripCollision(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
	if ent.Body ~= nil then
		ent:Remove(Component.Body)
	end
end

local function setModelVisible(st: StalkerRecord, vis: boolean)
	if not st.root:IsAlive() then
		return
	end
	if st.eyeL:IsAlive() then st.eyeL.Visible = vis end
	if st.eyeR:IsAlive() then st.eyeR.Visible = vis end
	if st.eyeLight:IsAlive() then
		if not vis then
			st.eyeLight.Light = { LightColor = RED_EYE_STALK, Intensity = 0, Range = 3.0 }
		else
			st.eyeLight.Light = {
				LightColor = if enragedMode then RED_EYE_ENRAGED else RED_EYE_STALK,
				Intensity = if enragedMode then 28.0 else 18.0,
				Range = 3.0,
			}
		end
	end
end

local function spawnStalkerModel(id: string, homePos: Vector3, idx: number): StalkerRecord
	local parent = World.FindDescendant(TideConfig.STAGE2_REALM_NAME)

	-- Invisible non-collidable root anchor (ZERO body geometry!)
	local root = World.Spawn({
		Name = id,
		Parent = parent,
		Position = PARKED_POS,
		Rotation = Rotation.Identity,
	})
	stripCollision(root)

	local function addEye(name: string, lpos: Vector3, lrot: Rotation): Entity
		local p = World.Spawn({
			Name = name,
			Parent = root,
			Shape = "Box",
			Size = Vector3.new(0.42, 0.14, 0.12),
			LocalPosition = lpos,
			LocalRotation = lrot,
			ShadowOff = true,
			Color = RED_EYE_STALK,
			Material = "StalkerRedEye",
		})
		stripCollision(p)
		return p
	end

	-- ONLY TWO SHARP, GLOWING CRIMSON-RED EYES (spaced 0.65u apart at eye level!)
	local eyeL = addEye("LeftEye", Vector3.new(-0.325, 0, -0.10), Rotation.fromEuler(Vector3.new(0, 0, -14)))
	local eyeR = addEye("RightEye", Vector3.new(0.325, 0, -0.10), Rotation.fromEuler(Vector3.new(0, 0, 14)))

	-- Very tight subtle crimson PointLight (Range = 3.0u, low intensity — never illuminates the cave!)
	local eyeLight = World.Spawn({
		Name = id .. "_EyeLight",
		Parent = root,
		LocalPosition = Vector3.new(0, 0, -0.25),
		Size = Vector3.new(0.20, 0.20, 0.20),
		Light = {
			LightColor = RED_EYE_STALK,
			Intensity = 0,
			Range = 3.0,
		},
		LightShadowOff = true,
	})

	local rec: StalkerRecord = {
		id = id,
		root = root,
		eyeL = eyeL,
		eyeR = eyeR,
		eyeLight = eyeLight,
		homePos = homePos,
		basePos = PARKED_POS,
		patrolAngle = idx * 2.1,
		state = "HIDDEN",
		lastHissTime = -10,
		lastStepTime = -10,
		phaseOffset = idx * 1.9,
		wasTrackingPlayer = false,
		aggroTelegraphRemaining = 0.0,
	}
	setModelVisible(rec, false)
	print(string.format("[GlassTide] Stage2Stalkers spawned PURE FLOATING EYES %s (ZERO body parts, badColliders=0)", id))
	return rec
end

local function applyEyeVisuals(st: StalkerRecord, nextState: StalkerState)
	if nextState == "HIDDEN" then
		setModelVisible(st, false)
		return
	end
	setModelVisible(st, true)
	if nextState == "FROZEN" then
		if st.eyeL:IsAlive() then
			st.eyeL.Color = RED_EYE_FROZEN
			st.eyeL.Size = Vector3.new(0.42, 0.14, 0.12)
		end
		if st.eyeR:IsAlive() then
			st.eyeR.Color = RED_EYE_FROZEN
			st.eyeR.Size = Vector3.new(0.42, 0.14, 0.12)
		end
		if st.eyeLight:IsAlive() then
			st.eyeLight.Light = { LightColor = RED_EYE_FROZEN, Intensity = 6.0, Range = 3.0 }
		end
	elseif nextState == "ENRAGED_CHASE" then
		-- Angry narrowed crimson slits during Final Chase!
		if st.eyeL:IsAlive() then
			st.eyeL.Color = RED_EYE_ENRAGED
			st.eyeL.Size = Vector3.new(0.48, 0.10, 0.12)
			st.eyeL.LocalRotation = Rotation.fromEuler(Vector3.new(0, 0, -20))
		end
		if st.eyeR:IsAlive() then
			st.eyeR.Color = RED_EYE_ENRAGED
			st.eyeR.Size = Vector3.new(0.48, 0.10, 0.12)
			st.eyeR.LocalRotation = Rotation.fromEuler(Vector3.new(0, 0, 20))
		end
		if st.eyeLight:IsAlive() then
			st.eyeLight.Light = { LightColor = RED_EYE_ENRAGED, Intensity = 28.0, Range = 3.0 }
		end
	else
		if st.eyeL:IsAlive() then
			st.eyeL.Color = RED_EYE_STALK
			st.eyeL.Size = Vector3.new(0.42, 0.14, 0.12)
			st.eyeL.LocalRotation = Rotation.fromEuler(Vector3.new(0, 0, -14))
		end
		if st.eyeR:IsAlive() then
			st.eyeR.Color = RED_EYE_STALK
			st.eyeR.Size = Vector3.new(0.42, 0.14, 0.12)
			st.eyeR.LocalRotation = Rotation.fromEuler(Vector3.new(0, 0, 14))
		end
		if st.eyeLight:IsAlive() then
			st.eyeLight.Light = { LightColor = RED_EYE_STALK, Intensity = 18.0, Range = 3.0 }
		end
	end
end

local function setState(st: StalkerRecord, nextState: StalkerState)
	if st.state ~= nextState then
		print(string.format("[GlassTide] %s state: %s -> %s", st.id, st.state, nextState))
		st.state = nextState
		applyEyeVisuals(st, nextState)
	end
end

-- During CAVERN_BLACKOUT, players hiding near a CavernHideCrate_* with [F] Headlamp OFF are invisible to Stalkers!
local function isPlayerHiddenBehindCrate(player: Entity, pos: Vector3): boolean
	if Tools.IsLanternOn(player) then
		return false
	end
	local hideR = TideConfig.STAGE2_HIDE_CRATE_RADIUS
	for _, cratePos in hideCratePositions do
		if distance3(pos, cratePos) <= hideR then
			return true
		end
	end
	return false
end

local function isIlluminatedByStage2Player(st: StalkerRecord, s2Players: { Entity }, exposingPlayers: { [Entity]: boolean }): boolean
	local cfg = TideConfig.STAGE2_STALKER
	local stalkerEyePos = Vector3.new(st.basePos.X, st.basePos.Y + 2.4, st.basePos.Z)
	local anyLit = false

	for _, player in s2Players do
		if not Tools.IsLanternOn(player) then
			continue
		end
		local av = player.Avatar
		if not av or not av:IsAlive() or not av.Position then
			continue
		end
		local head = av:FindDescendant("Head")
		local origin = if head and head:IsAlive() and head.Position then head.Position else (av.Position + Vector3.new(0, 1.5, 0))
		local toStalker = stalkerEyePos - origin
		local dist = toStalker.Magnitude
		if dist > cfg.LightFreezeRange or dist < 0.1 then
			continue
		end
		local lookDir = Tools.GetHeadlampAimDir(player)
		if lookDir.Magnitude < 0.01 then
			lookDir = av:ToGlobalDirection(Vector3.new(0, 0, -1))
		end
		if lookDir.Unit:Dot(toStalker / dist) < cfg.LightFreezeDot then
			continue
		end

		local blocked = false
		local hits = Physics.RaycastAll(origin, toStalker / dist, dist - 1.2, { Exclude = { av } })
		for _, h in hits do
			if h.Entity and h.Entity:IsAlive() and h.Entity.Collider ~= nil and h.Distance < (dist - 1.5) then
				local n = h.Entity.Name or ""
				if string.sub(n, 1, 13) ~= "ShadowStalker" and string.sub(n, 1, 17) ~= "CavernWallCrystal" then
					blocked = true
					break
				end
			end
		end
		if not blocked then
			anyLit = true
			exposingPlayers[player] = true
		end
	end
	return anyLit
end

-- Subtle creepy eye animation: gentle floating bob, always staring at target,
-- angry narrowing during ENRAGED_CHASE, and eerie flicker when FROZEN by [F] headlamp!
local function animateStalker(st: StalkerRecord, now: number, _dt: number)
	if st.state == "HIDDEN" or not st.root:IsAlive() then
		return
	end
	if st.state == "FROZEN" then
		local flick = (math.floor(now * 16.0 + st.phaseOffset) % 3 ~= 0)
		if st.eyeL:IsAlive() then st.eyeL.Visible = flick end
		if st.eyeR:IsAlive() then st.eyeR.Visible = flick end
	else
		if st.eyeL:IsAlive() and not st.eyeL.Visible then st.eyeL.Visible = true end
		if st.eyeR:IsAlive() and not st.eyeR.Visible then st.eyeR.Visible = true end
	end
end

local function killStage2Player(st: StalkerRecord, player: Entity)
	if StageFlow.IsPlayerDead(player) or StageFlow.HasRespawnProtect(player) then
		return
	end
	local av = player.Avatar
	if not av or not av:IsAlive() then
		return
	end

	local dropped = false
	local cb = onPlayerKilledCb
	if cb then
		dropped = cb(player)
	end

	print(string.format(
		"[GlassTide] STAGE_2 KILL: %s caught %s (dropped=%s, jumpscare %.2fs -> GAME OVER)",
		st.id,
		player.Name,
		tostring(dropped),
		TideConfig.STAGE2_JUMPSCARE_SECONDS
	))
	Net.SendTo(player, TideConfig.Net.Stage2Jumpscare, { duration = TideConfig.STAGE2_JUMPSCARE_SECONDS })
	Net.SendTo(player, TideConfig.Net.Stage2SFX, { sfx = "stalker_jumpscare", x = 0, y = 0, z = 0, hasPos = false })
	StageFlow.MarkPlayerDead(player, "stalker")
end

local function emitStage2SFX(sfx: string, pos: Vector3?)
	for _, p in StageFlow.GetStage2Players() do
		Net.SendTo(p, TideConfig.Net.Stage2SFX, {
			sfx = sfx,
			x = if pos then pos.X else 0,
			y = if pos then pos.Y else 0,
			z = if pos then pos.Z else 0,
			hasPos = pos ~= nil,
		})
	end
end

function Stage2Stalkers.GetActiveInRadius(origin: Vector3, radius: number): Vector3?
	if not blackoutActive and not enragedMode then
		return nil
	end
	local bestPos: Vector3? = nil
	local bestDist = radius
	for _, st in stalkers do
		if st.state ~= "HIDDEN" and st.root:IsAlive() then
			local d = distance3(origin, st.basePos)
			if d <= bestDist then
				bestDist = d
				bestPos = st.basePos
			end
		end
	end
	return bestPos
end

-- Blackout-only spawning: Stalkers materialize ONLY during CAVERN_BLACKOUT (or ENRAGED_CHASE)!
function Stage2Stalkers.SetBlackoutActive(active: boolean)
	if blackoutActive == active then
		return
	end
	blackoutActive = active
	if enragedMode then
		return
	end
	if active then
		for idx, st in stalkers do
			st.basePos = HOME_POSITIONS[idx] or HOME_POSITIONS[1]
			if st.root:IsAlive() then
				st.root.Position = st.basePos
			end
			setState(st, "STALK")
		end
		emitStage2SFX("stalker_roar", HOME_POSITIONS[1])
		print("[GlassTide] CAVERN_BLACKOUT: All 3 pure-black Shadow Stalkers MATERIALIZED (roar triggered)!")
	else
		for _, st in stalkers do
			st.basePos = PARKED_POS
			if st.root:IsAlive() then
				st.root.Position = PARKED_POS
			end
			setState(st, "HIDDEN")
		end
		print("[GlassTide] CAVERN_LIT: All 3 Shadow Stalkers VANISHED (Visible=false)")
	end
end

function Stage2Stalkers.TriggerEnragedChase()
	enragedMode = true
	local roarDelay = TideConfig.STAGE2_STALKER.EnragedRoarDelay or 3.0
	enragedRoarRemaining = roarDelay
	for idx, st in stalkers do
		local cPos = ENRAGED_CONVERGE_POSITIONS[idx] or ENRAGED_CONVERGE_POSITIONS[1]
		st.basePos = cPos
		st.wasTrackingPlayer = false
		st.aggroTelegraphRemaining = 0.0
		if st.root:IsAlive() then
			st.root.Position = cPos
		end
		setState(st, "ENRAGED_CHASE")
	end
	emitStage2SFX("stalker_roar", ENRAGED_CONVERGE_POSITIONS[2])
	print(string.format(
		"[GlassTide] ALL 3 SHADOW STALKERS AWAKENED at Z=12..18 (>=52u behind gate) — %.1fs ROAR HEAD-START before chase (speed=%.1f u/s)!",
		roarDelay,
		TideConfig.STAGE2_STALKER.EnragedSpeed
	))
end

function Stage2Stalkers.GetEnragedRoarRemaining(): number
	if not enragedMode then
		return 0.0
	end
	return math.max(0.0, enragedRoarRemaining)
end

function Stage2Stalkers.IsEnraged(): boolean
	return enragedMode
end

function Stage2Stalkers.GetStates(): { [string]: StalkerState }
	local res: { [string]: StalkerState } = {}
	for _, st in stalkers do
		res[st.id] = st.state
	end
	return res
end

function Stage2Stalkers.Reset()
	enragedMode = false
	enragedRoarRemaining = 0.0
	blackoutActive = false
	table.clear(spawnProtectUntil)
	table.clear(respawning)
	for _, st in stalkers do
		st.basePos = PARKED_POS
		st.wasTrackingPlayer = false
		st.aggroTelegraphRemaining = 0.0
		if st.root:IsAlive() then
			st.root.Position = PARKED_POS
		end
		setState(st, "HIDDEN")
	end
	print("[GlassTide] Stage2Stalkers reset (HIDDEN during CAVERN_LIT)")
end

function Stage2Stalkers.OnPlayerEntered(player: Entity)
	spawnProtectUntil[player] = os.clock() + TideConfig.STAGE2_STALKER.SpawnProtect
end

local STALKER_BODY_RADIUS = 1.6

-- Swept SpherecastAll anti-wall-clipping movement + wall-slide + ±45°/±90°/±135° escape probes
local function moveStalkerSafely(st: StalkerRecord, goal: Vector3, speed: number, rawDt: number): boolean
	local dt = math.min(rawDt, 0.05) -- clamp dt so hitches can never tunnel through a thin wall
	local delta = Vector3.new(goal.X - st.basePos.X, 0, goal.Z - st.basePos.Z)
	local dist = delta.Magnitude
	if dist <= 0.12 then
		return false
	end
	local step = math.min(dist, speed * dt)
	local moved, nextPos, chosenDir = MonsterNav.TryMoveHorizontal(
		st.root,
		st.basePos,
		delta / dist,
		step,
		STALKER_BODY_RADIUS,
		-1.8,
		0.2
	)
	if not moved then
		return false
	end
	st.basePos = Vector3.new(nextPos.X, EYE_HEIGHT, nextPos.Z)
	st.root.Rotation = Rotation.lookAt(chosenDir, Vector3.YAxis)
	return true
end

function Stage2Stalkers.Init()
	if started then
		return
	end
	started = true

	table.clear(hideCratePositions)
	for _, cname in TideConfig.STAGE2_HIDE_CRATES do
		local c = World.FindDescendant(cname)
		if c and c.Position then
			table.insert(hideCratePositions, c.Position)
		end
	end

	for i = 1, 3 do
		local st = spawnStalkerModel("ShadowStalker_" .. tostring(i), HOME_POSITIONS[i], i)
		table.insert(stalkers, st)
	end

	task.spawn(function()
		local elapsed = 0.0
		while true do
			local dt = task.wait(0.033)
			if dt <= 0 then
				continue
			end
			elapsed += dt

			local s2Players = StageFlow.GetStage2Players()
			if #s2Players == 0 or (not blackoutActive and not enragedMode) then
				for _, st in stalkers do
					if st.state ~= "HIDDEN" then
						st.basePos = PARKED_POS
						if st.root:IsAlive() then
							st.root.Position = PARKED_POS
						end
						setState(st, "HIDDEN")
					end
				end
				continue
			end

			local now = os.clock()
			local cfg = TideConfig.STAGE2_STALKER
			local exposingPlayers: { [Entity]: boolean } = {}
			local simDt = math.min(dt, 0.05)
			if enragedMode and enragedRoarRemaining > 0 then
				enragedRoarRemaining = math.max(0.0, enragedRoarRemaining - simDt)
			end

			for idx, st in stalkers do
				if not st.root:IsAlive() then
					continue
				end

				-- Find nearest detectable Stage 2 player (during blackout, crate-hidden players with [F] OFF are unseen!)
				local targetPlayer: Entity? = nil
				local targetPos: Vector3? = nil
				local bestDist = math.huge
				for _, p in s2Players do
					local av = p.Avatar
					if av and av:IsAlive() and av.Position and not StageFlow.IsPlayerDead(p) then
						if not enragedMode and isPlayerHiddenBehindCrate(p, av.Position) then
							continue
						end
						local d = distance3(st.basePos, av.Position)
						if d < bestDist then
							bestDist = d
							targetPlayer = p
							targetPos = av.Position
						end
					end
				end

				if enragedMode then
					if st.state ~= "ENRAGED_CHASE" then
						setState(st, "ENRAGED_CHASE")
					end
					local roaring = (enragedRoarRemaining > 0)
					local tp = targetPlayer
					local tPos = targetPos
					if roaring then
						-- 3.0s awakening roar head-start: shiver menacingly far behind the gate, zero chase/kill yet!
						local jitter = math.sin(elapsed * 26.0 + st.phaseOffset) * 0.14
						local bob = math.sin(elapsed * 5.2 + st.phaseOffset) * 0.18
						st.root.Position = Vector3.new(st.basePos.X + jitter, EYE_HEIGHT + bob, st.basePos.Z)
					else
						if tp and tPos then
							if bestDist <= cfg.KillRadius and now >= (spawnProtectUntil[tp] or 0) then
								killStage2Player(st, tp)
							else
								local goalX = tPos.X
								if st.basePos.Z > 36 or tPos.Z > 40 then
									local laneOff = (idx - 2) * 2.2
									goalX = math.clamp(tPos.X + laneOff * 0.4, 3994.5, 4005.5)
								end
								local goal = Vector3.new(goalX, 3.8, tPos.Z)
								local moved = moveStalkerSafely(st, goal, cfg.EnragedSpeed, dt)
								if moved and now - st.lastStepTime >= 1.55 then
									st.lastStepTime = now
									emitStage2SFX("stalker_footsteps", st.basePos)
								end
							end
						end
						local bob = math.sin(elapsed * 3.8 + st.phaseOffset) * 0.12
						st.root.Position = Vector3.new(st.basePos.X, EYE_HEIGHT + bob, st.basePos.Z)
					end
					if targetPos then
						local look = Vector3.new(targetPos.X - st.basePos.X, 0, targetPos.Z - st.basePos.Z)
						if look.Magnitude > 0.1 then
							st.root.Rotation = Rotation.lookAt(look.Unit, Vector3.YAxis)
						end
					end
				else
					-- BLACKOUT HUNT: freezes under direct [F] light; 1.0s aggro telegraph roar when spotting an unhidden player
					local lit = isIlluminatedByStage2Player(st, s2Players, exposingPlayers)
					if lit then
						st.wasTrackingPlayer = false
						if st.state ~= "FROZEN" then
							setState(st, "FROZEN")
							if now - st.lastHissTime >= cfg.HissCooldown then
								st.lastHissTime = now
								for _, p in s2Players do
									Net.SendTo(p, TideConfig.Net.Stage2SFX, {
										sfx = "stalker_hiss",
										x = st.basePos.X,
										y = st.basePos.Y + 2.2,
										z = st.basePos.Z,
										hasPos = true,
									})
								end
							end
						end
						local shiver = math.sin(elapsed * 32.0 + st.phaseOffset) * 0.10
						st.root.Position = Vector3.new(st.basePos.X + shiver, st.basePos.Y, st.basePos.Z)
					else
						if st.state ~= "STALK" then
							setState(st, "STALK")
						end
						local tp = targetPlayer
						local tPos = targetPos
						if tp and tPos then
							if not st.wasTrackingPlayer then
								st.wasTrackingPlayer = true
								st.aggroTelegraphRemaining = cfg.AggroTelegraphSeconds or 1.0
								if now - st.lastHissTime >= 1.2 then
									st.lastHissTime = now
									emitStage2SFX("stalker_roar", st.basePos)
								end
								print(string.format("[GlassTide] %s spotted %s -> %.1fs aggro telegraph roar!", st.id, tp.Name, cfg.AggroTelegraphSeconds or 1.0))
							end
							if st.aggroTelegraphRemaining > 0 then
								st.aggroTelegraphRemaining = math.max(0.0, st.aggroTelegraphRemaining - simDt)
								-- 1.0s telegraph roar: hold position so player has a fair chance to sprint behind a crate!
								local shiver = math.sin(elapsed * 22.0 + st.phaseOffset) * 0.12
								st.root.Position = Vector3.new(st.basePos.X + shiver, EYE_HEIGHT + 0.15, st.basePos.Z)
							elseif bestDist <= cfg.KillRadius and now >= (spawnProtectUntil[tp] or 0) then
								killStage2Player(st, tp)
							else
								local goal = Vector3.new(math.clamp(tPos.X, 3952, 4048), 3.8, math.clamp(tPos.Z, -52, 64))
								local moved = moveStalkerSafely(st, goal, cfg.StalkSpeed, dt)
								if moved and now - st.lastStepTime >= 1.95 then
									st.lastStepTime = now
									emitStage2SFX("stalker_footsteps", st.basePos)
								end
								local creep = math.sin(elapsed * 2.8 + st.phaseOffset) * 0.12
								st.root.Position = Vector3.new(st.basePos.X, EYE_HEIGHT + creep, st.basePos.Z)
							end
						else
							st.wasTrackingPlayer = false
							-- All players safely hidden behind crates: prowl eerily through the cavern!
							st.patrolAngle += dt * 0.45
							local px = 4000 + math.cos(st.patrolAngle + idx * 2.0) * 28.0
							local pz = math.sin(st.patrolAngle * 0.8 + idx * 1.4) * 34.0
							local goal = Vector3.new(px, 3.8, pz)
							local patrolSpd = cfg.StalkPatrolSpeed or 9.0
							local moved = moveStalkerSafely(st, goal, patrolSpd, dt)
							if moved and now - st.lastStepTime >= 2.25 then
								st.lastStepTime = now
								emitStage2SFX("stalker_footsteps", st.basePos)
							end
							local creep = math.sin(elapsed * 2.8 + st.phaseOffset) * 0.12
							st.root.Position = Vector3.new(st.basePos.X, EYE_HEIGHT + creep, st.basePos.Z)
						end
						if targetPos then
							local look = Vector3.new(targetPos.X - st.basePos.X, 0, targetPos.Z - st.basePos.Z)
							if look.Magnitude > 0.1 then
								st.root.Rotation = Rotation.lookAt(look.Unit, Vector3.YAxis)
							end
						end
					end
				end
				animateStalker(st, now, dt)
			end

			-- Drive 9-second headlamp overheat penalty for every Stage 2 player
			for _, p in s2Players do
				Tools.ReportHeadlampStalkerExposure(p, exposingPlayers[p] == true, dt)
			end
		end
	end)

	print(string.format("[GlassTide] Stage2Stalkers initialized (3 pure-black void Stalkers, %d hiding crates)", #hideCratePositions))
end

return Stage2Stalkers
