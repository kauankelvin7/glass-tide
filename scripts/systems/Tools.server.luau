--!strict
-- Glass Tide (v0.7) — Server-authoritative Core Tools with live upgrade scaling:
-- [F] Resonance Lantern (toggle), [R] Resonance Pulse (stun/CD upgrade),
-- [G] Brass Grapple (range/CD upgrade).

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")
local SentinelAI = require("./SentinelAI.server")
local PlayerData = require("./PlayerData.server")
local MatchFlow = require("./MatchFlow.server")
local DiverHelmet = require("./DiverHelmet.server")
local StageFlow = require("./StageFlow.server")

local Tools = {}

local stage2PulseReflectCb: ((origin: Vector3, radius: number) -> Vector3?)? = nil

function Tools.BindStage2PulseReflector(cb: (origin: Vector3, radius: number) -> Vector3?)
	stage2PulseReflectCb = cb
end

type ActiveGrapple = {
	startPos: Vector3,
	targetPos: Vector3,
	elapsed: number,
	duration: number,
	arcHeight: number,
	verticalVault: boolean,
}

local started = false
local lanternOnByPlayer: { [Entity]: boolean } = {}
local headlampSpotByPlayer: { [Entity]: Entity } = {}
local headlampFillByPlayer: { [Entity]: Entity } = {}
local headlampAimDirByPlayer: { [Entity]: Vector3 } = {}
local pulseCooldownByPlayer: { [Entity]: number } = {}
local grappleCooldownByPlayer: { [Entity]: number } = {}
local activeGrapples: { [Entity]: ActiveGrapple } = {}
local lastSentKeyByPlayer: { [Entity]: string } = {}
local flickeringByPlayer: { [Entity]: boolean } = {}
local savedWalkSpeedForShop: { [Entity]: number } = {}
local toolsLockedByPlayer: { [Entity]: boolean } = {}
local lampStressByPlayer: { [Entity]: number } = {}
local lampOverheatByPlayer: { [Entity]: number } = {}
local lastOverheatWarnByPlayer: { [Entity]: number } = {}

local function getAvatar(player: Entity): Entity?
	if not player:IsAlive() then
		return nil
	end
	local av = player.Avatar
	if av and av:IsAlive() and av.Position ~= nil then
		return av
	end
	return nil
end

function Tools.SetShopLocked(player: Entity, locked: boolean)
	local av = getAvatar(player)
	if not av or not av.Locomotion then
		return
	end
	if locked then
		if savedWalkSpeedForShop[player] == nil then
			savedWalkSpeedForShop[player] = av.Locomotion.WalkSpeed
		end
		av.Locomotion = { WalkSpeed = 0 }
	else
		local prev = savedWalkSpeedForShop[player]
		if prev ~= nil then
			av.Locomotion = { WalkSpeed = prev }
			savedWalkSpeedForShop[player] = nil
		end
	end
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function pushToolState(player: Entity, force: boolean?)
	local on = lanternOnByPlayer[player] == true
	local oh = math.max(0, lampOverheatByPlayer[player] or 0)
	local pCd = math.max(0, pulseCooldownByPlayer[player] or 0)
	local gCd = math.max(0, grappleCooldownByPlayer[player] or 0)
	local key = string.format("%s|%.1f|%.1f|%.1f", tostring(on), oh, pCd, gCd)
	if not force and lastSentKeyByPlayer[player] == key then
		return
	end
	lastSentKeyByPlayer[player] = key

	Net.SendTo(player, TideConfig.Net.ToolState, {
		lanternOn = on,
		lanternOverheat = oh,
		pulseCooldown = pCd,
		grappleCooldown = gCd,
	})
end

local function getHeadlampRanges(lanternLv: number): (number, number)
	local lv = math.clamp(math.floor(lanternLv), 0, TideConfig.MAX_UPGRADE_LEVEL)
	local spotRange = 55 + lv * 6 -- 55, 61, 67, 73 units strong forward cone
	local fillRange = 26 + lv * 4 -- 26, 30, 34, 38 units 360° surround glow
	return spotRange, fillRange
end

local HEADLAMP_SPOT_COLOR = Color.new(1.0, 0.82, 0.50)
local HEADLAMP_FILL_COLOR = Color.new(1.0, 0.80, 0.48)
local VISOR_LOCAL_OFFSET = Vector3.new(0, 1.58, -0.82)
local DEFAULT_SPOT_LOCAL_ROT = Rotation.fromEuler(Vector3.new(84, 0, 0))
local SPOT_LOCAL_NEG_Y_TO_NEG_Z = Rotation.fromEuler(Vector3.new(90, 0, 0))

-- Orients VisorSpotLight using LOCAL rotation only (relative to parent player.Avatar),
-- so Position/LocalPosition stay 100% untouched and zero-drift.
-- Luduvo SpotLight emits along local -Y; multiplying by +90 deg X maps -Y -> -Z (lookAt forward).
local function aimSpotLocal(av: Entity, spot: Entity, worldDir: Vector3)
	if worldDir.Magnitude < 0.01 then
		return
	end
	local localDir = av:ToLocalDirection(worldDir.Unit)
	if localDir.Magnitude < 0.01 then
		return
	end
	local unit = localDir.Unit
	local up = if math.abs(unit.Y) > 0.98 then Vector3.new(0, 0, 1) else Vector3.YAxis
	spot.LocalRotation = Rotation.lookAt(unit, up) * SPOT_LOCAL_NEG_Y_TO_NEG_Z
end

function Tools.RefreshLanternStats(player: Entity)
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local spotRange, fillRange = getHeadlampRanges(lanternLv)
	SentinelAI.SetPlayerLantern(player, lanternOnByPlayer[player] == true, lanternLv)

	local spot = headlampSpotByPlayer[player]
	if spot and spot:IsAlive() then
		spot.Light = {
			LightColor = HEADLAMP_SPOT_COLOR,
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		}
		spot.SpotCone = { InnerAngle = 0.50, OuterAngle = 1.02 }
	end
	local fill = headlampFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill.Light = {
			LightColor = HEADLAMP_FILL_COLOR,
			Intensity = TideConfig.TOOLS.LanternFillIntensity,
			Range = fillRange,
		}
	end
end

local function destroyHeadlampLights(player: Entity)
	local spot = headlampSpotByPlayer[player]
	if spot and spot:IsAlive() then
		spot:Destroy()
	end
	local fill = headlampFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill:Destroy()
	end
	headlampSpotByPlayer[player] = nil
	headlampFillByPlayer[player] = nil
end

-- v1.0.9.2: M0-proven server-replicated attachment pattern!
-- Parents VisorSpotLight and VisorPointLight DIRECTLY to player.Avatar (NO Anchored, NO Collider)
-- at exact head/visor LocalPosition (0, 1.58, -0.82).
-- Because they are siblings of DiverHelmet (NOT children of DiverHelmet), hiding DiverHelmet
-- in first-person can NEVER hide or disable either light!
local function buildHelmetHeadlamp(player: Entity, av: Entity, spotRange: number, fillRange: number)
	destroyHeadlampLights(player)

	-- Primary 360° surrounding PointLight directly on player.Avatar at visor height
	local fill = World.Spawn({
		Name = "VisorPointLight_" .. player.Name,
		Parent = av,
		LocalPosition = VISOR_LOCAL_OFFSET,
		Size = Vector3.new(0.4, 0.4, 0.4),
		Light = {
			LightColor = HEADLAMP_FILL_COLOR,
			Intensity = TideConfig.TOOLS.LanternFillIntensity,
			Range = fillRange,
		},
		LightShadowOff = true,
	})

	-- Secondary forward SpotLight directly on player.Avatar at visor height (emits local -Y)
	local spot = World.Spawn({
		Name = "VisorSpotLight_" .. player.Name,
		Parent = av,
		LocalPosition = VISOR_LOCAL_OFFSET,
		LocalRotation = DEFAULT_SPOT_LOCAL_ROT,
		Size = Vector3.new(0.4, 0.4, 0.4),
		Light = {
			LightColor = HEADLAMP_SPOT_COLOR,
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		},
		SpotCone = {
			InnerAngle = 0.52,
			OuterAngle = 1.05,
		},
		LightShadowOff = true,
	})

	headlampSpotByPlayer[player] = spot
	headlampFillByPlayer[player] = fill

	local aimDir = headlampAimDirByPlayer[player]
	if aimDir then
		aimSpotLocal(av, spot, aimDir)
	end

	print(string.format(
		"[GlassTide] Visor Headlamp attached directly to %s.Avatar (lpos=(%.2f,%.2f,%.2f), spot=%du/%.0f, fill=%du/%.0f, Lv%d)",
		player.Name,
		VISOR_LOCAL_OFFSET.X,
		VISOR_LOCAL_OFFSET.Y,
		VISOR_LOCAL_OFFSET.Z,
		spotRange,
		TideConfig.TOOLS.LanternSpotIntensity,
		fillRange,
		TideConfig.TOOLS.LanternFillIntensity,
		PlayerData.GetUpgradeLevel(player, "Lantern")
	))
end

local function setLantern(player: Entity, enabled: boolean)
	lanternOnByPlayer[player] = enabled
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local spotRange, fillRange = getHeadlampRanges(lanternLv)
	SentinelAI.SetPlayerLantern(player, enabled, lanternLv)
	DiverHelmet.SetVisorLit(player, enabled)

	if enabled then
		local av = getAvatar(player)
		if av then
			local spot = headlampSpotByPlayer[player]
			if not spot or not spot:IsAlive() then
				buildHelmetHeadlamp(player, av, spotRange, fillRange)
			else
				Tools.RefreshLanternStats(player)
			end
		end
	else
		destroyHeadlampLights(player)
	end

	print(string.format(
		"[GlassTide] Tool [F] Helmet Headlamp %s for %s (spot=%du, fill=%du, Lv%d)",
		if enabled then "ON" else "OFF",
		player.Name,
		spotRange,
		fillRange,
		lanternLv
	))
	pushToolState(player, true)
end

local function firePulse(player: Entity)
	local rem = pulseCooldownByPlayer[player] or 0
	if rem > 0.05 then
		return
	end
	local av = getAvatar(player)
	if not av or not av.Position then
		return
	end

	local pulseLv = PlayerData.GetUpgradeLevel(player, "Pulse")
	local stunDuration, cooldown, pulseRadius = TideConfig.GetPulseStats(pulseLv)

	local origin = av.Position
	pulseCooldownByPlayer[player] = cooldown

	-- Stage 2 Shadow Stalkers REFLECT [R] Pulse in BLOOD-RED (0 stun -> 10s glitch & camera contortion!)
	if StageFlow.IsInStage2(player) then
		local reflectCb = stage2PulseReflectCb
		local stalkerPos = if reflectCb then reflectCb(origin, pulseRadius + 8.0) else nil
		if stalkerPos then
			Net.SendTo(player, TideConfig.Net.Stage2Glitch, {
				duration = TideConfig.STAGE2_GLITCH_SECONDS,
				fromX = stalkerPos.X,
				fromY = stalkerPos.Y + 2.2,
				fromZ = stalkerPos.Z,
			})
			Net.SendTo(player, TideConfig.Net.Stage2SFX, {
				sfx = "pulse_reflect_glitch",
				x = 0,
				y = 0,
				z = 0,
				hasPos = false,
			})
			Net.SendTo(player, TideConfig.Net.Alert, {
				text = "PULSE REFLECTED! IT'S IN YOUR HEAD!",
				kind = "danger",
			})
			print(string.format("[GlassTide] Tool [R] REFLECTED by Shadow Stalker onto %s -> 10.0s RED GLITCH!", player.Name))
			pushToolState(player, true)
			return
		end
	end

	Net.SendAll(TideConfig.Net.PulseFX, {
		originX = origin.X,
		originY = origin.Y,
		originZ = origin.Z,
		radius = pulseRadius,
	})

	local stunnedCount = SentinelAI.StunInRadius(origin, pulseRadius, stunDuration, player)
	if stunnedCount > 0 then
		Net.SendAll(TideConfig.Net.Alert, {
			text = if stunnedCount > 1
				then string.format("%d SENTINELS STUNNED — %.1fs", stunnedCount, stunDuration)
				else string.format("SENTINEL STUNNED — %.1fs", stunDuration),
			kind = "extract",
		})
	end

	print(string.format(
		"[GlassTide] Tool [R] Resonance Pulse fired by %s (Lv%d, rad=%.0fu, stun=%.1fs, cd=%.1fs, stunnedCount=%d)",
		player.Name,
		pulseLv,
		pulseRadius,
		stunDuration,
		cooldown,
		stunnedCount
	))
	pushToolState(player, true)
end

local function isGrappleAnchor(ent: Entity?): boolean
	local cur = ent
	local depth = 0
	while cur and cur:IsAlive() and depth < 4 do
		local n = cur.Name or ""
		if string.sub(n, 1, 12) == "GrappleRing_" or string.sub(n, 1, 14) == "ChimneyAnchor_" then
			return true
		end
		local par = cur.Parent
		cur = if typeof(par) == "Entity" then par :: Entity else nil
		depth += 1
	end
	return false
end

local function isIgnoredForGrapple(ent: Entity?, ownAvatar: Entity): boolean
	if not ent or not ent:IsAlive() then
		return true
	end
	local cur: Entity? = ent
	local depth = 0
	while cur and cur:IsAlive() and depth < 5 do
		if cur == ownAvatar then
			return true
		end
		local n = cur.Name or ""
		if n == TideConfig.WATER_ENTITY_NAME
			or n == "OceanDecor"
			or string.sub(n, 1, 16) == "HandheldLantern_"
			or string.sub(n, 1, 7) == "Lantern"
			or string.sub(n, 1, 10) == "QuartzCore"
			or string.sub(n, 1, 14) == "BrassAstrolabe"
			or string.sub(n, 1, 14) == "HorologistHeart"
			or string.sub(n, 1, 11) == "AbyssalCore"
			or string.find(n, "Aura", 1, true)
			or string.find(n, "Beam", 1, true)
			or string.find(n, "Tip", 1, true)
			or string.find(n, "Shardlet", 1, true)
			or string.find(n, "Needle", 1, true)
		then
			return true
		end
		local par = cur.Parent
		cur = if typeof(par) == "Entity" then par :: Entity else nil
		depth += 1
	end
	return false
end

local function raycastWallOnly(origin: Vector3, dir: Vector3, maxDist: number, av: Entity): (Vector3?, Vector3?, boolean, string)
	local hits = Physics.RaycastAll(origin, dir, maxDist, { Exclude = { av } })
	local closestPos: Vector3? = nil
	local closestNorm: Vector3? = nil
	local closestEnt: Entity? = nil
	local closestDist = math.huge
	for _, h in hits do
		if h.Entity and isIgnoredForGrapple(h.Entity, av) then
			continue
		end
		if h.Position and h.Distance < closestDist then
			closestDist = h.Distance
			closestPos = h.Position
			closestNorm = h.Normal
			closestEnt = h.Entity
		end
	end
	if closestPos == nil or closestNorm == nil then
		return nil, nil, false, "open_air"
	end
	local hitP = closestPos :: Vector3
	local hitN = closestNorm :: Vector3
	local anchor = isGrappleAnchor(closestEnt)
	local valid = anchor or math.abs(hitN.Y) < 0.45
	return hitP, hitN, valid, if closestEnt then (closestEnt.Name or "") else ""
end

local function fireGrapple(player: Entity, data: { hitX: number, hitY: number, hitZ: number, hasHit: boolean })
	local rem = grappleCooldownByPlayer[player] or 0
	if rem > 0.05 then
		return
	end
	local av = getAvatar(player)
	local startPos = if av then av.Position else nil
	if not av or not startPos then
		return
	end

	local grappleLv = PlayerData.GetUpgradeLevel(player, "Grapple")
	local maxRange, cooldown = TideConfig.GetGrappleStats(grappleLv)

	local rayOrigin = Vector3.new(startPos.X, startPos.Y + 1.5, startPos.Z)
	local anchorPos: Vector3? = nil
	local rejectReason: string? = nil

	if data.hasHit then
		local candidate = Vector3.new(data.hitX, data.hitY, data.hitZ)
		local dist = distance3(startPos, candidate)
		if dist >= 2.0 and dist <= (maxRange + 3.0) then
			local delta = candidate - rayOrigin
			local dLen = delta.Magnitude
			if dLen > 0.1 then
				local hitPos, hitNorm, isWall, hitName = raycastWallOnly(rayOrigin, delta / dLen, dLen + 2.5, av)
				if hitPos and isWall then
					anchorPos = hitPos
				else
					rejectReason = string.format("non-wall (%s, normalY=%s)", hitName, hitNorm and string.format("%.2f", hitNorm.Y) or "nil")
				end
			end
		else
			rejectReason = string.format("range %.1f > %.1f", dist, maxRange)
		end
	else
		local fwd = av:ToGlobalDirection(Vector3.new(0, 0, -1))
		local hitPos, hitNorm, isWall, hitName = raycastWallOnly(rayOrigin, fwd, maxRange, av)
		if hitPos and isWall then
			anchorPos = hitPos
		else
			rejectReason = string.format("non-wall (%s, normalY=%s)", hitName, hitNorm and string.format("%.2f", hitNorm.Y) or "nil")
		end
	end

	if not anchorPos then
		-- Anti-spam 0.5s delay ONLY — do NOT burn the full grapple cooldown on rejected floor/air shots!
		grappleCooldownByPlayer[player] = 0.5
		print(string.format("[GlassTide] Tool [G] Brass Grapple REJECTED for %s (%s)", player.Name, rejectReason or "no wall"))
		Net.SendTo(player, TideConfig.Net.Alert, {
			text = "WALLS ONLY",
			kind = "info",
		})
		pushToolState(player, true)
		return
	end

	local anchor = anchorPos :: Vector3
	local carrying = LootCarry.IsCarrying(player)
	local duration = if carrying then TideConfig.TOOLS.GrappleHeavyDuration else TideConfig.TOOLS.GrappleDuration
	local arcHeight = if carrying then 1.4 else 2.4

	local dx = anchor.X - startPos.X
	local dy = anchor.Y - startPos.Y
	local dz = anchor.Z - startPos.Z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	local verticalVault = dy > 6.0
	local targetPos: Vector3
	if verticalVault then
		-- Upward grapple (escape chimney / high grapple rings): climb shaft high above ring first, then vault cleanly onto top ledge
		local hLen = math.sqrt(dx * dx + dz * dz)
		local nx = if hLen > 0.05 then dx / hLen else 0
		local nz = if hLen > 0.05 then dz / hLen else -1
		targetPos = Vector3.new(
			anchor.X + nx * 3.0,
			anchor.Y + 3.0,
			anchor.Z + nz * 3.0
		)
	else
		local pullback = math.min(2.0, dist * 0.25)
		local factor = if dist > 0.1 then (dist - pullback) / dist else 0
		targetPos = Vector3.new(
			startPos.X + dx * factor,
			startPos.Y + dy * factor + 2.2,
			startPos.Z + dz * factor
		)
	end

	grappleCooldownByPlayer[player] = cooldown
	activeGrapples[player] = {
		startPos = startPos,
		targetPos = targetPos,
		elapsed = 0,
		duration = duration,
		arcHeight = arcHeight,
		verticalVault = verticalVault,
	}

	Net.SendAll(TideConfig.Net.GrappleFX, {
		fromX = startPos.X,
		fromY = startPos.Y + 1.2,
		fromZ = startPos.Z,
		toX = anchor.X,
		toY = anchor.Y,
		toZ = anchor.Z,
		duration = duration,
	})

	print(string.format(
		"[GlassTide] Tool [G] Brass Grapple fired by %s (Lv%d, range=%du, cd=%.1fs) -> (%.1f, %.1f, %.1f) [dist=%.1f, carrying=%s]",
		player.Name,
		grappleLv,
		maxRange,
		cooldown,
		anchor.X,
		anchor.Y,
		anchor.Z,
		dist,
		tostring(carrying)
	))
	pushToolState(player, true)
end

-- Diegetic warning: the beam stutters as the Sentinel approaches.
-- Kept below 3 flashes per second (photosensitivity).
local function updateLanternFlicker(player: Entity, clock: number)
	local spot = headlampSpotByPlayer[player]
	local av = getAvatar(player)
	if not spot or not spot:IsAlive() or not av or not av.Position then
		flickeringByPlayer[player] = nil
		return
	end

	local radius = TideConfig.LANTERN_WARNING_RADIUS
	local dist = SentinelAI.GetNearestActiveDistance(av.Position)

	if dist >= radius then
		if flickeringByPlayer[player] then
			flickeringByPlayer[player] = nil
			Tools.RefreshLanternStats(player)
		end
		return
	end

	flickeringByPlayer[player] = true
	local closeness = 1 - dist / radius
	local wave = 0.5 + 0.5 * math.sin(clock * 11) * math.sin(clock * 7)
	local factor = 1 - math.min(0.5, 0.2 + closeness * 0.5) * wave
	local spotRange, fillRange = getHeadlampRanges(PlayerData.GetUpgradeLevel(player, "Lantern"))
	spot.Light = {
		LightColor = HEADLAMP_SPOT_COLOR,
		Intensity = TideConfig.TOOLS.LanternSpotIntensity * factor,
		Range = spotRange,
	}
	local fill = headlampFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill.Light = {
			LightColor = HEADLAMP_FILL_COLOR,
			Intensity = TideConfig.TOOLS.LanternFillIntensity * (0.35 + 0.65 * factor),
			Range = fillRange,
		}
	end
end

function Tools.IsLanternOn(player: Entity): boolean
	return lanternOnByPlayer[player] == true
end

function Tools.SetToolsLocked(player: Entity, locked: boolean)
	-- v1.3.13: During Stage 2 Final Chase, ONLY [R] Pulse is locked; [F] Headlamp stays ON/usable
	-- without monster-light overheat so players can see down CavernEscapeCorridor!
	toolsLockedByPlayer[player] = locked
	if locked then
		lampOverheatByPlayer[player] = nil
		lampStressByPlayer[player] = 0
	end
	pushToolState(player, true)
end

function Tools.GetLampOverheatRemaining(player: Entity): number
	return math.max(0, lampOverheatByPlayer[player] or 0)
end

-- v1.3.1 Monster Light-Overheat Penalty:
-- Continuous exposure to a Shadow Stalker (2.0s warn flicker -> 3.5s burnout -> 9.0s forced shutoff!)
function Tools.ReportHeadlampStalkerExposure(player: Entity, exposed: boolean, dt: number)
	-- v1.3.13: Disable 9s monster-light overheat during Final Chase so corridor readability stays uninterrupted
	if toolsLockedByPlayer[player] then
		lampStressByPlayer[player] = 0
		return
	end
	local oh = lampOverheatByPlayer[player] or 0
	if oh > 0 then
		return
	end
	if not lanternOnByPlayer[player] or not exposed then
		local prev = lampStressByPlayer[player] or 0
		if prev > 0 then
			lampStressByPlayer[player] = math.max(0, prev - dt * 0.9)
			if prev >= TideConfig.LANTERN_OVERHEAT_WARN and lampStressByPlayer[player] < TideConfig.LANTERN_OVERHEAT_WARN then
				Tools.RefreshLanternStats(player)
			end
		end
		return
	end

	local stress = (lampStressByPlayer[player] or 0) + dt
	lampStressByPlayer[player] = stress
	local spot = headlampSpotByPlayer[player]
	local fill = headlampFillByPlayer[player]
	local spotRange, fillRange = getHeadlampRanges(PlayerData.GetUpgradeLevel(player, "Lantern"))

	if stress >= TideConfig.LANTERN_OVERHEAT_TRIGGER then
		-- BURNOUT SHUTOFF: force headlamp OFF for 9.0 seconds!
		lampStressByPlayer[player] = 0
		lampOverheatByPlayer[player] = TideConfig.LANTERN_OVERHEAT_COOLDOWN
		lanternOnByPlayer[player] = false
		DiverHelmet.SetVisorLit(player, false)
		destroyHeadlampLights(player)
		Net.SendTo(player, TideConfig.Net.Stage2SFX, { sfx = "pulse_reflect_glitch", x = 0, y = 0, z = 0, hasPos = false })
		Net.SendTo(player, TideConfig.Net.Alert, { text = "HEADLAMP BURNED OUT — 9s COOLDOWN!", kind = "danger" })
		print(string.format("[GlassTide] Headlamp OVERHEAT SHUTOFF for %s (stress=%.2fs -> locked %.1fs)", player.Name, stress, TideConfig.LANTERN_OVERHEAT_COOLDOWN))
		pushToolState(player, true)
	elseif stress >= TideConfig.LANTERN_OVERHEAT_WARN then
		-- WARNING FLICKER (2.0s .. 3.5s)
		local now = os.clock()
		if now - (lastOverheatWarnByPlayer[player] or -10) >= 2.2 then
			lastOverheatWarnByPlayer[player] = now
			Net.SendTo(player, TideConfig.Net.Alert, { text = "LAMP OVERLOADING!", kind = "bell1" })
			print(string.format("[GlassTide] Headlamp OVERLOAD FLICKER for %s (stress=%.2fs)", player.Name, stress))
		end
		local flick = if (math.floor(now * 24) % 2 == 0) then 0.15 else 1.25
		if spot and spot:IsAlive() then
			spot.Light = { LightColor = HEADLAMP_SPOT_COLOR, Intensity = TideConfig.TOOLS.LanternSpotIntensity * flick, Range = spotRange }
		end
		if fill and fill:IsAlive() then
			fill.Light = { LightColor = HEADLAMP_FILL_COLOR, Intensity = TideConfig.TOOLS.LanternFillIntensity * flick, Range = fillRange }
		end
	end
end

function Tools.GetHeadlampAimDir(player: Entity): Vector3
	local aim = headlampAimDirByPlayer[player]
	if aim and aim.Magnitude > 0.01 then
		return aim.Unit
	end
	local av = getAvatar(player)
	if av then
		return av:ToGlobalDirection(Vector3.new(0, 0, -1))
	end
	return Vector3.new(0, 0, -1)
end

function Tools.Init()
	if started then
		return
	end
	started = true

	Net.On(TideConfig.Net.ToolAction, function(player: Entity, data)
		if not MatchFlow.CanUseGameplayInputs(player) then
			return
		end
		if toolsLockedByPlayer[player] and data.tool == "pulse" then
			Net.SendTo(player, TideConfig.Net.Alert, {
				text = "PULSE DISABLED — SPRINT [SHIFT]!",
				kind = "danger",
			})
			return
		end
		if data.tool == "lantern" then
			if (lampOverheatByPlayer[player] or 0) > 0.05 then
				Net.SendTo(player, TideConfig.Net.Alert, {
					text = string.format("HEADLAMP COOLING (%.0fs)", math.ceil(lampOverheatByPlayer[player] or 0)),
					kind = "danger",
				})
				return
			end
			setLantern(player, not (lanternOnByPlayer[player] == true))
		elseif data.tool == "pulse" then
			firePulse(player)
		elseif data.tool == "grapple" then
			fireGrapple(player, data)
		end
	end)

	DiverHelmet.OnEquipped(function(player: Entity, _visor: Entity)
		if lanternOnByPlayer[player] then
			local av = getAvatar(player)
			if av then
				local sR, fR = getHeadlampRanges(PlayerData.GetUpgradeLevel(player, "Lantern"))
				buildHelmetHeadlamp(player, av, sR, fR)
			end
		end
	end)

	Net.On(TideConfig.Net.HeadlampAim, function(player: Entity, data)
		local dir = Vector3.new(data.dirX, data.dirY, data.dirZ)
		if dir.Magnitude < 0.01 then
			return
		end
		local unit = dir.Unit
		headlampAimDirByPlayer[player] = unit
		local av = getAvatar(player)
		local spot = headlampSpotByPlayer[player]
		if av and spot and spot:IsAlive() then
			aimSpotLocal(av, spot, unit)
		end
	end)

	Component.User.Removed:Connect(function(player: Entity)
		destroyHeadlampLights(player)
		lanternOnByPlayer[player] = nil
		headlampAimDirByPlayer[player] = nil
		flickeringByPlayer[player] = nil
		savedWalkSpeedForShop[player] = nil
	end)

	print("[GlassTide] Tools initialized ([F] Helmet Visor Headlamp, [R] Resonance Pulse, [G] Brass Grapple — upgrade scaling enabled)")

	task.spawn(function()
		local clock = 0
		while true do
			local dt = task.wait(0.033)
			if dt <= 0 then
				continue
			end
			clock += dt

			for _, player in Players.All() do
				if not player:IsAlive() then
					continue
				end

				local oh = lampOverheatByPlayer[player]
				if oh and oh > 0 then
					local nextOh = math.max(0, oh - dt)
					lampOverheatByPlayer[player] = if nextOh <= 0 then nil else nextOh
					if nextOh <= 0 then
						Net.SendTo(player, TideConfig.Net.Alert, { text = "HEADLAMP RECOVERED [F]", kind = "info" })
						print(string.format("[GlassTide] Headlamp OVERHEAT RECOVERED for %s", player.Name))
					end
				end
				local pCd = pulseCooldownByPlayer[player]
				if pCd and pCd > 0 then
					pulseCooldownByPlayer[player] = math.max(0, pCd - dt)
				end
				local gCd = grappleCooldownByPlayer[player]
				if gCd and gCd > 0 then
					grappleCooldownByPlayer[player] = math.max(0, gCd - dt)
				end

				-- Keep helmet visor headlamp lights attached & oriented toward camera look direction
				if lanternOnByPlayer[player] then
					local spot = headlampSpotByPlayer[player]
					if not spot or not spot:IsAlive() then
						local av = getAvatar(player)
						if av then
							local lv = PlayerData.GetUpgradeLevel(player, "Lantern")
							local sR, fR = getHeadlampRanges(lv)
							buildHelmetHeadlamp(player, av, sR, fR)
						end
					else
						local av = getAvatar(player)
						local aimDir = headlampAimDirByPlayer[player]
						if av and aimDir then
							aimSpotLocal(av, spot, aimDir)
						end
					end
					updateLanternFlicker(player, clock)
				end

				pushToolState(player, false)
			end

			for player, g in table.clone(activeGrapples) do
				local av = getAvatar(player)
				if not av then
					activeGrapples[player] = nil
					continue
				end
				g.elapsed += dt
				local t = math.clamp(g.elapsed / g.duration, 0, 1)
				local ease = 1 - (1 - t) * (1 - t)
				local pos: Vector3
				if g.verticalVault then
					-- Climb straight up the open shaft to clear ceiling & ring first, then glide horizontally onto the exit ledge
					local yT = math.clamp(t / 0.58, 0, 1)
					local yEase = 1 - (1 - yT) * (1 - yT)
					local hT = math.clamp((t - 0.55) / 0.45, 0, 1)
					local hEase = hT * hT * (3 - 2 * hT)
					pos = Vector3.new(
						g.startPos.X + (g.targetPos.X - g.startPos.X) * hEase,
						g.startPos.Y + (g.targetPos.Y - g.startPos.Y) * yEase,
						g.startPos.Z + (g.targetPos.Z - g.startPos.Z) * hEase
					)
				else
					local arcY = math.sin(t * math.pi) * g.arcHeight
					pos = Vector3.new(
						g.startPos.X + (g.targetPos.X - g.startPos.X) * ease,
						g.startPos.Y + (g.targetPos.Y - g.startPos.Y) * ease + arcY,
						g.startPos.Z + (g.targetPos.Z - g.startPos.Z) * ease
					)
				end
				av:MoveTo(pos)
				if t >= 1 then
					activeGrapples[player] = nil
				end
			end
		end
	end)
end

return Tools
