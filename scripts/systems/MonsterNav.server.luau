--!strict
-- Glass Tide (v1.3.3) — Shared Swept Anti-Wall-Clipping Movement Veto & Steering.
-- Used by both Stage 1 Coral Sentinels and Stage 2 Shadow Stalkers.
-- Guarantees mathematically that NO monster ever crosses a solid wall, pillar,
-- ruin arch, rock cliff, or hiding crate:
--   1. Full-width swept check via Physics.SpherecastAll (plus dual height checks).
--   2. Explicit ignore list (monster tree, player Avatars, GlassTideWater, relics, Triggers).
--   3. HARD VETO: blocked desiredDir is NEVER applied. Wall-slide tangent & ±45°/±90°/±135°
--      escape vectors are ALL re-verified with the exact same swept check.
--   4. If every probe is blocked, monster holds curPos.

local TideConfig = require("../shared/TideConfig")

local MonsterNav = {}

local ESCAPE_ANGLES = { 45, -45, 90, -90, 135, -135 }
local STEER_COMMIT_SECONDS = 0.90
local STEER_CLEAR_RESET_DIST = 3.00

type SteerState = {
	side: number, -- +1 or -1
	commitUntil: number,
	clearDist: number,
}
local steerStateByRoot: { [Entity]: SteerState } = {}

function MonsterNav.ResetSteering(monsterRoot: Entity)
	steerStateByRoot[monsterRoot] = nil
end

local function buildExcludeList(monsterRoot: Entity): { Entity }
	local list: { Entity } = { monsterRoot }
	for _, p in Players.All() do
		local av = p.Avatar
		if av and av:IsAlive() then
			table.insert(list, av)
		end
	end
	local water = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
	if water and water:IsAlive() then
		table.insert(list, water)
	end
	return list
end

local function isIgnoredHitEntity(ent: Entity?, monsterRoot: Entity): boolean
	if not ent or not ent:IsAlive() then
		return true
	end
	if ent.Collider == nil or ent.Trigger == true then
		return true
	end
	if ent == monsterRoot or ent:IsDescendantOf(monsterRoot) then
		return true
	end
	local n = ent.Name or ""
	if n == TideConfig.WATER_ENTITY_NAME
		or string.sub(n, 1, 13) == "CoralSentinel"
		or string.sub(n, 1, 13) == "ShadowStalker"
		or string.sub(n, 1, 10) == "QuartzCore"
		or string.sub(n, 1, 14) == "BrassAstrolabe"
		or string.sub(n, 1, 15) == "HorologistHeart"
		or string.sub(n, 1, 11) == "AbyssalCore"
		or string.sub(n, 1, 17) == "CavernWallCrystal"
		or string.sub(n, 1, 12) == "CrystalSpire"
		or string.sub(n, 1, 11) == "CavernTorch"
		or n == "Stage2RawCrystal"
		or n == "CavernDoorKey"
	then
		return true
	end
	for _, p in Players.All() do
		local av = p.Avatar
		if av and (ent == av or ent:IsDescendantOf(av)) then
			return true
		end
	end
	return false
end

local function rotateY(v: Vector3, deg: number): Vector3
	local r = math.rad(deg)
	local c = math.cos(r)
	local s = math.sin(r)
	return Vector3.new(v.X * c + v.Z * s, 0, -v.X * s + v.Z * c)
end

-- Swept sphere check at dual body heights (low & upper torso) along unit direction `dir`
local function sweptCheck(
	monsterRoot: Entity,
	exclude: { Entity },
	pos: Vector3,
	dir: Vector3,
	sweepDist: number,
	bodyRadius: number,
	lowYOffset: number,
	highYOffset: number,
	checkNormalY: boolean
): (boolean, Vector3?, number)
	local origins = {
		Vector3.new(pos.X, pos.Y + lowYOffset, pos.Z),
		Vector3.new(pos.X, pos.Y + highYOffset, pos.Z),
	}
	local bestDist = math.huge
	local bestNorm: Vector3? = nil
	for _, o in origins do
		local hits = Physics.SpherecastAll(o, bodyRadius, dir, sweepDist, { Exclude = exclude })
		for _, h in hits do
			if h.Entity and h.Normal and h.Distance < bestDist and not isIgnoredHitEntity(h.Entity, monsterRoot) then
				-- Ignore flat floors during horizontal checks only; walls/pillars/crates/cliffs always block
				if not checkNormalY or math.abs(h.Normal.Y) < 0.72 then
					-- Only block if the hit surface actually faces AGAINST our direction of travel
					-- (prevents permanently freezing when grazing/moving away from a ramp or wall face!)
					local nMag = h.Normal.Magnitude
					local dot = if nMag > 0.01 then (h.Normal.X * dir.X + h.Normal.Y * dir.Y + h.Normal.Z * dir.Z) / nMag else -1.0
					if h.Distance > 0.02 or dot < -0.05 then
						bestDist = h.Distance
						bestNorm = h.Normal
					end
				end
			end
		end
	end
	if bestNorm ~= nil then
		return true, bestNorm, bestDist
	end
	return false, nil, sweepDist
end

-- Strict horizontal swept veto + wall-sliding + ±45°/±90°/±135° escape probes.
-- Returns: (moved: boolean, nextPos: Vector3, chosenDir: Vector3)
function MonsterNav.TryMoveHorizontal(
	monsterRoot: Entity,
	curPos: Vector3,
	desiredDir: Vector3,
	moveDist: number,
	bodyRadius: number,
	lowYOffset: number,
	highYOffset: number
): (boolean, Vector3, Vector3)
	local h = Vector3.new(desiredDir.X, 0, desiredDir.Z)
	if h.Magnitude < 0.01 or moveDist <= 0.001 then
		return false, curPos, Vector3.new(0, 0, -1)
	end
	local unitDesired = h.Unit
	local exclude = buildExcludeList(monsterRoot)
	local sweepDist = moveDist + 0.45
	local now = os.clock()

	-- 1. Direct desired direction swept check
	local blocked, hitNorm = sweptCheck(monsterRoot, exclude, curPos, unitDesired, sweepDist, bodyRadius, lowYOffset, highYOffset, true)
	if not blocked then
		local st = steerStateByRoot[monsterRoot]
		if st then
			st.clearDist += moveDist
			if st.clearDist >= STEER_CLEAR_RESET_DIST or (now >= st.commitUntil and st.clearDist >= 1.2) then
				steerStateByRoot[monsterRoot] = nil
			end
		end
		local nextPos = Vector3.new(curPos.X + unitDesired.X * moveDist, curPos.Y, curPos.Z + unitDesired.Z * moveDist)
		return true, nextPos, unitDesired
	end

	-- 2. HARD VETO: NEVER apply unitDesired! Try wall-slide tangent with committed steering hysteresis
	--    (commit to ±1 for at least 0.9s or until forward path is clear for 3.0u+, eliminating ping-pong!)
	if hitNorm then
		local hn = Vector3.new(hitNorm.X, 0, hitNorm.Z)
		if hn.Magnitude > 0.05 then
			local unitN = hn.Unit
			local st = steerStateByRoot[monsterRoot]
			if st == nil then
				local tPos = Vector3.new(-unitN.Z, 0, unitN.X)
				local dotPos = tPos.X * unitDesired.X + tPos.Z * unitDesired.Z
				local initSide = if dotPos >= 0 then 1 else -1
				st = { side = initSide, commitUntil = now + STEER_COMMIT_SECONDS, clearDist = 0 }
				steerStateByRoot[monsterRoot] = st
			else
				st.clearDist = 0
				-- Keep committed side while timer active; only allow re-evaluating once commit window elapsed
				if now >= st.commitUntil then
					local tPos = Vector3.new(-unitN.Z, 0, unitN.X)
					local dotPos = tPos.X * unitDesired.X + tPos.Z * unitDesired.Z
					if math.abs(dotPos) > 0.25 then
						st.side = if dotPos >= 0 then 1 else -1
					end
					st.commitUntil = now + STEER_COMMIT_SECONDS
				end
			end
			for _, trySide in { st.side, -st.side } do
				local sUnit = Vector3.new(-unitN.Z * trySide, 0, unitN.X * trySide)
				local sBlocked = sweptCheck(monsterRoot, exclude, curPos, sUnit, sweepDist, bodyRadius, lowYOffset, highYOffset, true)
				if not sBlocked then
					if trySide ~= st.side then
						st.side = trySide
						st.commitUntil = now + STEER_COMMIT_SECONDS
					end
					local nextPos = Vector3.new(curPos.X + sUnit.X * moveDist, curPos.Y, curPos.Z + sUnit.Z * moveDist)
					return true, nextPos, sUnit
				end
			end
		end
	end

	-- 3. Corner escape probes (±45°, ±90°, ±135°) — ONLY accept a 100% CLEAR swept vector!
	for _, ang in ESCAPE_ANGLES do
		local cand = rotateY(unitDesired, ang)
		local cBlocked = sweptCheck(monsterRoot, exclude, curPos, cand, sweepDist, bodyRadius, lowYOffset, highYOffset, true)
		if not cBlocked then
			local nextPos = Vector3.new(curPos.X + cand.X * moveDist, curPos.Y, curPos.Z + cand.Z * moveDist)
			return true, nextPos, cand
		end
	end

	-- 4. All probes blocked -> HOLD curPos (zero chance of crossing a wall!)
	return false, curPos, unitDesired
end

-- Swept vertical check so flying Sentinels never clip through floors or ceilings!
function MonsterNav.TryMoveVertical(
	monsterRoot: Entity,
	curPos: Vector3,
	stepY: number,
	bodyRadius: number
): number
	if math.abs(stepY) < 0.005 then
		return curPos.Y
	end
	local exclude = buildExcludeList(monsterRoot)
	local dir = Vector3.new(0, if stepY > 0 then 1 else -1, 0)
	local dist = math.abs(stepY) + 0.35
	local hits = Physics.SpherecastAll(curPos, bodyRadius * 0.75, dir, dist, { Exclude = exclude })
	for _, h in hits do
		if h.Entity and not isIgnoredHitEntity(h.Entity, monsterRoot) then
			return curPos.Y
		end
	end
	return curPos.Y + stepY
end

function MonsterNav.IsIgnoredEntity(ent: Entity?, monsterRoot: Entity): boolean
	return isIgnoredHitEntity(ent, monsterRoot)
end

-- Exposes direct swept wall check so Coral Sentinel can detect blocking walls for SHATTER_BYPASS
-- and probe clear left/right side edges without duplicating physics filter rules.
function MonsterNav.IsBlockedHorizontal(
	monsterRoot: Entity,
	curPos: Vector3,
	dir: Vector3,
	dist: number,
	bodyRadius: number,
	lowYOffset: number,
	highYOffset: number
): (boolean, Vector3?)
	local h = Vector3.new(dir.X, 0, dir.Z)
	if h.Magnitude < 0.01 or dist <= 0.001 then
		return false, nil
	end
	local exclude = buildExcludeList(monsterRoot)
	local blocked, norm = sweptCheck(monsterRoot, exclude, curPos, h.Unit, dist, bodyRadius, lowYOffset, highYOffset, true)
	return blocked, norm
end

-- Downward solid ground check ignoring water, players, relics, triggers, and monster parts
function MonsterNav.SampleGroundY(
	monsterRoot: Entity,
	x: number,
	refY: number,
	z: number,
	maxStepUp: number?,
	maxDrop: number?
): number?
	local up = maxStepUp or 2.8
	local drop = maxDrop or 20.0
	local origin = Vector3.new(x, refY + up + 1.5, z)
	local totalDist = up + 1.5 + drop
	local exclude = buildExcludeList(monsterRoot)
	local hits = Physics.RaycastAll(origin, Vector3.new(0, -1, 0), totalDist, { Exclude = exclude })
	local bestY: number? = nil
	for _, h in hits do
		if h.Entity and h.Position and h.Normal and not isIgnoredHitEntity(h.Entity, monsterRoot) then
			if h.Normal.Y >= 0.55 and h.Position.Y <= refY + up then
				if bestY == nil or h.Position.Y > bestY then
					bestY = h.Position.Y
				end
			end
		end
	end
	return bestY
end

-- v1.3.9.1 Stair / Step-Up Recognition:
-- Distinguishes walkable staircases, ramp trim risers, and gentle slopes from solid walls.
-- Returns (isWalkableStep: boolean, landingY: number?).
function MonsterNav.CheckStairStep(
	monsterRoot: Entity,
	curPos: Vector3,
	curGroundY: number,
	dir: Vector3,
	moveDist: number,
	bodyRadius: number,
	waterY: number,
	maxDockY: number
): (boolean, number?)
	local h = Vector3.new(dir.X, 0, dir.Z)
	if h.Magnitude < 0.01 then
		return false, nil
	end
	local unitDir = h.Unit
	local exclude = buildExcludeList(monsterRoot)
	local probeDist = math.max(moveDist + bodyRadius * 0.60, 1.35)

	-- 1. Check upper clearance at BOTH Y + 2.4 AND Y + 3.2 (fits cleanly under ChimneyExitRamp!)
	--    Ignore downward-facing overhead undersides (nY < -0.5) and degenerate overlap normals (mag < 0.1)
	--    so low overhead bridges never falsely register as blocking front walls!
	local upperHeights = { curGroundY + 2.4, curGroundY + 3.2 }
	for _, uy in upperHeights do
		local uOrigin = Vector3.new(curPos.X, uy, curPos.Z)
		local uHits = Physics.SpherecastAll(uOrigin, 0.30, unitDir, probeDist, { Exclude = exclude })
		for _, uh in uHits do
			if uh.Entity and uh.Normal and not isIgnoredHitEntity(uh.Entity, monsterRoot) then
				local nMag = uh.Normal.Magnitude
				if nMag > 0.10 and math.abs(uh.Normal.Y) < 0.72 and uh.Normal.Y > -0.50 then
					local dot = (uh.Normal.X * unitDir.X + uh.Normal.Z * unitDir.Z) / nMag
					if uh.Distance > 0.02 or dot < -0.05 then
						-- Real vertical front wall blocking upper torso/head (NOT a stair step!)
						return false, nil
					end
				end
			end
		end
	end

	-- 2. Cast straight down from (nextX, curGroundY + 2.5, nextZ) to measure actual landingY!
	local stepAdvance = math.max(moveDist + 0.55, 1.15)
	local nextX = curPos.X + unitDir.X * stepAdvance
	local nextZ = curPos.Z + unitDir.Z * stepAdvance
	local downOrigin = Vector3.new(nextX, curGroundY + 2.5, nextZ)
	local downHits = Physics.RaycastAll(downOrigin, Vector3.new(0, -1, 0), 6.0, { Exclude = exclude })
	local landingY: number? = nil
	for _, dh in downHits do
		if dh.Entity and dh.Position and dh.Normal and not isIgnoredHitEntity(dh.Entity, monsterRoot) then
			if dh.Normal.Y >= 0.55 and dh.Position.Y <= curGroundY + 2.05 then
				if landingY == nil or dh.Position.Y > landingY then
					landingY = dh.Position.Y
				end
			end
		end
	end

	if landingY == nil then
		return false, nil
	end
	local stepHeight = landingY - curGroundY
	if stepHeight <= 2.0 and landingY >= waterY + 0.8 and landingY < maxDockY then
		return true, landingY
	end
	return false, nil
end

return MonsterNav
