--!strict
-- Glass Tide (v0.7) — Server-authoritative Core Tools with live upgrade scaling:
-- [F] Resonance Lantern (toggle), [R] Resonance Pulse (stun/CD upgrade),
-- [G] Brass Grapple (range/CD upgrade).

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")
local SentinelAI = require("./SentinelAI.server")
local PlayerData = require("./PlayerData.server")
local MatchFlow = require("./MatchFlow.server")

local Tools = {}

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
local lanternRootByPlayer: { [Entity]: Entity } = {}
local lanternSpotByPlayer: { [Entity]: Entity } = {}
local lanternFillByPlayer: { [Entity]: Entity } = {}
local pulseCooldownByPlayer: { [Entity]: number } = {}
local grappleCooldownByPlayer: { [Entity]: number } = {}
local activeGrapples: { [Entity]: ActiveGrapple } = {}
local lastSentKeyByPlayer: { [Entity]: string } = {}
local flickeringByPlayer: { [Entity]: boolean } = {}
local savedWalkSpeedForShop: { [Entity]: number } = {}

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
	local pCd = math.max(0, pulseCooldownByPlayer[player] or 0)
	local gCd = math.max(0, grappleCooldownByPlayer[player] or 0)
	local key = string.format("%s|%.1f|%.1f", tostring(on), pCd, gCd)
	if not force and lastSentKeyByPlayer[player] == key then
		return
	end
	lastSentKeyByPlayer[player] = key

	Net.SendTo(player, TideConfig.Net.ToolState, {
		lanternOn = on,
		pulseCooldown = pCd,
		grappleCooldown = gCd,
	})
end

local function getLanternRanges(lanternLv: number): (number, number)
	local baseRange = TideConfig.GetLanternStats(lanternLv) -- 20, 26, 32, 38
	local spotRange = baseRange + 18 -- 38, 44, 50, 56 units forward beam
	local fillRange = math.clamp(baseRange - 4, 14, 22) -- 16..22 units soft local fill
	return spotRange, fillRange
end

local LANTERN_SPOT_COLOR = Color.new(1.0, 0.74, 0.36)
local LANTERN_FILL_COLOR = Color.new(1.0, 0.70, 0.34)

local function stripLanternCollision(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
end

function Tools.RefreshLanternStats(player: Entity)
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local spotRange, fillRange = getLanternRanges(lanternLv)
	SentinelAI.SetPlayerLantern(player, lanternOnByPlayer[player] == true, lanternLv)

	local spot = lanternSpotByPlayer[player]
	if spot and spot:IsAlive() then
		spot.Light = {
			LightColor = LANTERN_SPOT_COLOR,
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		}
		spot.SpotCone = { InnerAngle = 0.46, OuterAngle = 0.90 }
	end
	local fill = lanternFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill.Light = {
			LightColor = LANTERN_FILL_COLOR,
			Intensity = TideConfig.TOOLS.LanternFillIntensity,
			Range = fillRange,
		}
	end
end

local function destroyLantern(player: Entity)
	local root = lanternRootByPlayer[player]
	if root and root:IsAlive() then
		root:Destroy()
	end
	local spot = lanternSpotByPlayer[player]
	if spot and spot:IsAlive() then
		spot:Destroy()
	end
	local fill = lanternFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill:Destroy()
	end
	lanternRootByPlayer[player] = nil
	lanternSpotByPlayer[player] = nil
	lanternFillByPlayer[player] = nil
end

-- M1 Handheld Lantern (~0.35 x 0.60 x 0.35): brass carry ring, stepped cap, 4 cage ribs,
-- warm quartz core, brass base. Spawned WITHOUT Anchored and WITHOUT Collider so it
-- natively inherits Right Arm's dynamic walk/run/jump transform (per M0 API_NOTES).
local function buildHandheldLantern(player: Entity, av: Entity, spotRange: number, fillRange: number)
	destroyLantern(player)

	local rightArm = av:FindDescendant("Right Arm")
	local holdParent = if rightArm and rightArm:IsAlive() then rightArm else av
	-- Positioned at the right hand bottom/front so the carry ring meets the hand cleanly
	local holdLocalPos = if rightArm and rightArm:IsAlive()
		then Vector3.new(0.0, -1.42, -0.26)
		else Vector3.new(0.72, 0.10, -0.68)

	local brassColor = Color.new(0.78, 0.56, 0.24)

	-- Brass base (root of the lantern model, object-space brass so texture never swims)
	local root = World.Spawn({
		Name = "HandheldLantern_" .. player.Name,
		Parent = holdParent,
		Shape = "Box",
		Size = Vector3.new(0.34, 0.08, 0.34),
		LocalPosition = holdLocalPos,
		LocalRotation = Rotation.Identity,
		ShadowOff = true,
		Color = brassColor,
		Material = "WeatheredBrassMoving",
	})
	stripLanternCollision(root)

	local function addLanternPart(name: string, size: Vector3, localPos: Vector3, color: Color, mat: string)
		local part = World.Spawn({
			Name = name,
			Parent = root,
			Shape = "Box",
			Size = size,
			LocalPosition = localPos,
			LocalRotation = Rotation.Identity,
			ShadowOff = true,
			Color = color,
			Material = mat,
		})
		stripLanternCollision(part)
		return part
	end

	-- Warm amber-gold quartz core
	addLanternPart("LanternCore", Vector3.new(0.22, 0.32, 0.22), Vector3.new(0, 0.20, 0), Color.new(1.0, 0.80, 0.42), "AmberLantern")

	-- 4 thin brass cage ribs around the core
	addLanternPart("LanternRib_FL", Vector3.new(0.04, 0.34, 0.04), Vector3.new(-0.14, 0.20, -0.14), brassColor, "WeatheredBrassMoving")
	addLanternPart("LanternRib_FR", Vector3.new(0.04, 0.34, 0.04), Vector3.new(0.14, 0.20, -0.14), brassColor, "WeatheredBrassMoving")
	addLanternPart("LanternRib_BL", Vector3.new(0.04, 0.34, 0.04), Vector3.new(-0.14, 0.20, 0.14), brassColor, "WeatheredBrassMoving")
	addLanternPart("LanternRib_BR", Vector3.new(0.04, 0.34, 0.04), Vector3.new(0.14, 0.20, 0.14), brassColor, "WeatheredBrassMoving")

	-- Stepped brass cap (lower + upper tiers)
	addLanternPart("LanternCapLower", Vector3.new(0.35, 0.07, 0.35), Vector3.new(0, 0.39, 0), brassColor, "WeatheredBrassMoving")
	addLanternPart("LanternCapUpper", Vector3.new(0.24, 0.06, 0.24), Vector3.new(0, 0.455, 0), brassColor, "WeatheredBrassMoving")

	-- Brass carry ring gripping into the hand
	addLanternPart("LanternCarryRing", Vector3.new(0.16, 0.11, 0.05), Vector3.new(0, 0.535, 0), brassColor, "WeatheredBrassMoving")

	-- Warm amber-gold forward SpotLight parented to Avatar (steady aim, no Anchored).
	-- Luduvo SpotLight emits along local -Y; +84 deg around X aims forward (-Z) tilted 6 deg down.
	local spot = World.Spawn({
		Name = "LanternSpotLight_" .. player.Name,
		Parent = av,
		LocalPosition = Vector3.new(0.85, 0.35, -0.75),
		LocalRotation = Rotation.fromEuler(Vector3.new(84, 0, 0)),
		Size = Vector3.new(0.5, 0.5, 0.5),
		Light = {
			LightColor = LANTERN_SPOT_COLOR,
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		},
		SpotCone = {
			InnerAngle = 0.44,
			OuterAngle = 0.86,
		},
		LightShadowOff = true,
	})

	-- Warm local PointLight fill illuminating immediate footing
	local fill = World.Spawn({
		Name = "LanternFillLight_" .. player.Name,
		Parent = av,
		LocalPosition = Vector3.new(0.80, 0.20, -0.55),
		Size = Vector3.new(0.5, 0.5, 0.5),
		Light = {
			LightColor = LANTERN_FILL_COLOR,
			Intensity = TideConfig.TOOLS.LanternFillIntensity,
			Range = fillRange,
		},
		LightShadowOff = true,
	})

	lanternRootByPlayer[player] = root
	lanternSpotByPlayer[player] = spot
	lanternFillByPlayer[player] = fill

	print(string.format(
		"[GlassTide] Handheld Lantern attached to %s (%s, non-anchored, 9 parts)",
		player.Name,
		holdParent.Name
	))
end

local function setLantern(player: Entity, enabled: boolean)
	lanternOnByPlayer[player] = enabled
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local spotRange, fillRange = getLanternRanges(lanternLv)
	SentinelAI.SetPlayerLantern(player, enabled, lanternLv)

	if enabled then
		local av = getAvatar(player)
		if av then
			if not lanternRootByPlayer[player] or not lanternRootByPlayer[player]:IsAlive() then
				buildHandheldLantern(player, av, spotRange, fillRange)
			else
				Tools.RefreshLanternStats(player)
			end
		end
	else
		destroyLantern(player)
	end

	print(string.format(
		"[GlassTide] Tool [F] Lantern %s for %s (spot=%du, fill=%du, Lv%d)",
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

local function fireGrapple(player: Entity, data: { hitX: number, hitY: number, hitZ: number, hasHit: boolean })
	local rem = grappleCooldownByPlayer[player] or 0
	if rem > 0.05 then
		return
	end
	local av = getAvatar(player)
	if not av or not av.Position then
		return
	end

	local grappleLv = PlayerData.GetUpgradeLevel(player, "Grapple")
	local maxRange, cooldown = TideConfig.GetGrappleStats(grappleLv)

	local startPos = av.Position
	local anchorPos: Vector3? = nil

	if data.hasHit then
		local candidate = Vector3.new(data.hitX, data.hitY, data.hitZ)
		local dist = distance3(startPos, candidate)
		if dist >= 3.0 and dist <= (maxRange + 3.0) then
			anchorPos = candidate
		end
	end

	if not anchorPos then
		local fwd = av:ToGlobalDirection(Vector3.new(0, 0, -1))
		local water = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
		local exclude: { Entity } = {}
		table.insert(exclude, av)
		if water then
			table.insert(exclude, water)
		end
		local rayOrigin = Vector3.new(startPos.X, startPos.Y + 1.5, startPos.Z)
		local hit = Physics.Raycast(rayOrigin, fwd, maxRange, {
			Exclude = exclude,
		})
		if hit and hit.Position then
			anchorPos = hit.Position
		end
	end

	if not anchorPos then
		print(string.format("[GlassTide] Tool [G] Brass Grapple missed for %s (no solid anchor within %du)", player.Name, maxRange))
		Net.SendTo(player, TideConfig.Net.Alert, {
			text = "GRAPPLE — NO ANCHOR IN RANGE",
			kind = "info",
		})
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
	local spot = lanternSpotByPlayer[player]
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
	local spotRange = getLanternRanges(PlayerData.GetUpgradeLevel(player, "Lantern"))
	spot.Light = {
		LightColor = LANTERN_SPOT_COLOR,
		Intensity = TideConfig.TOOLS.LanternSpotIntensity * factor,
		Range = spotRange,
	}
end

function Tools.IsLanternOn(player: Entity): boolean
	return lanternOnByPlayer[player] == true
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
		if data.tool == "lantern" then
			setLantern(player, not (lanternOnByPlayer[player] == true))
		elseif data.tool == "pulse" then
			firePulse(player)
		elseif data.tool == "grapple" then
			fireGrapple(player, data)
		end
	end)

	Component.User.Removed:Connect(function(player: Entity)
		destroyLantern(player)
		lanternOnByPlayer[player] = nil
		flickeringByPlayer[player] = nil
		savedWalkSpeedForShop[player] = nil
	end)

	print("[GlassTide] Tools initialized ([F] Handheld Lantern, [R] Resonance Pulse, [G] Brass Grapple — upgrade scaling enabled)")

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

				local pCd = pulseCooldownByPlayer[player]
				if pCd and pCd > 0 then
					pulseCooldownByPlayer[player] = math.max(0, pCd - dt)
				end
				local gCd = grappleCooldownByPlayer[player]
				if gCd and gCd > 0 then
					grappleCooldownByPlayer[player] = math.max(0, gCd - dt)
				end

				-- Keep handheld lantern cleanly attached (no floating world-space updates needed)
				if lanternOnByPlayer[player] then
					local root = lanternRootByPlayer[player]
					if not root or not root:IsAlive() then
						local av = getAvatar(player)
						if av then
							local lv = PlayerData.GetUpgradeLevel(player, "Lantern")
							local sR, fR = getLanternRanges(lv)
							buildHandheldLantern(player, av, sR, fR)
						end
					end
				end

				if lanternOnByPlayer[player] then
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
