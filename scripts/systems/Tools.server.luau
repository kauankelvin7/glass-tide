--!strict
-- Glass Tide (v0.7) — Server-authoritative Core Tools with live upgrade scaling:
-- [F] Resonance Lantern (toggle), [R] Resonance Pulse (stun/CD upgrade),
-- [G] Brass Grapple (range/CD upgrade).

local TideConfig = require("../shared/TideConfig")
local LootCarry = require("./LootCarry.server")
local SentinelAI = require("./SentinelAI.server")
local PlayerData = require("./PlayerData.server")

local Tools = {}

type ActiveGrapple = {
	startPos: Vector3,
	targetPos: Vector3,
	elapsed: number,
	duration: number,
	arcHeight: number,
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

function Tools.RefreshLanternStats(player: Entity)
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local spotRange, fillRange = getLanternRanges(lanternLv)
	SentinelAI.SetPlayerLantern(player, lanternOnByPlayer[player] == true, lanternLv)

	local spot = lanternSpotByPlayer[player]
	if spot and spot:IsAlive() then
		spot.Light = {
			LightColor = Color.new(0.72, 0.96, 0.92),
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		}
		spot.SpotCone = { InnerAngle = 0.48, OuterAngle = 0.92 }
	end
	local fill = lanternFillByPlayer[player]
	if fill and fill:IsAlive() then
		fill.Light = {
			LightColor = Color.new(0.62, 0.95, 0.90),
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

-- Physically attaches the brass-and-cyan lantern prop directly to player.Avatar's Right Arm
-- (NEVER floating in world space!) and attaches steady forward SpotLight + PointLight fill to Avatar.
local function buildHandheldLantern(player: Entity, av: Entity, spotRange: number, fillRange: number)
	destroyLantern(player)

	local rightArm = av:FindDescendant("Right Arm")
	local holdParent = if rightArm and rightArm:IsAlive() then rightArm else av
	local holdLocalPos = if rightArm and rightArm:IsAlive()
		then Vector3.new(0.0, -1.02, -0.34)
		else Vector3.new(1.15, 0.15, -0.55)

	-- Compact brass lantern base physically parented to Right Arm (strictly non-collidable, NO Collider)
	local root = World.Spawn({
		Name = "HandheldLantern_" .. player.Name,
		Parent = holdParent,
		Shape = "Box",
		Size = Vector3.new(0.42, 0.12, 0.42),
		LocalPosition = holdLocalPos,
		LocalRotation = Rotation.Identity,
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.new(0.76, 0.56, 0.24),
		Material = "WeatheredBrass",
	})

	-- Glowing cyan glass core
	World.Spawn({
		Name = "LanternCore",
		Parent = root,
		Shape = "Box",
		Size = Vector3.new(0.32, 0.46, 0.32),
		LocalPosition = Vector3.new(0, -0.28, 0),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.new(0.36, 0.98, 0.94),
		Material = "QuartzCoreSolid",
	})

	-- Brass bottom rim under glass core
	World.Spawn({
		Name = "LanternBottomCap",
		Parent = root,
		Shape = "Box",
		Size = Vector3.new(0.46, 0.10, 0.46),
		LocalPosition = Vector3.new(0, -0.56, 0),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.new(0.76, 0.56, 0.24),
		Material = "WeatheredBrass",
	})

	-- Brass handle bar gripping into the hand
	World.Spawn({
		Name = "LanternHandle",
		Parent = root,
		Shape = "Box",
		Size = Vector3.new(0.08, 0.22, 0.34),
		LocalPosition = Vector3.new(0, 0.14, 0),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.new(0.76, 0.56, 0.24),
		Material = "WeatheredBrass",
	})

	-- Steady forward directional SpotLight parented to Avatar (carves cleanly through misty ruins)
	local spot = World.Spawn({
		Name = "LanternSpotLight_" .. player.Name,
		Parent = av,
		LocalPosition = Vector3.new(0.95, 0.30, -0.75),
		LocalRotation = Rotation.fromEuler(Vector3.new(-6, 0, 0)),
		Light = {
			LightColor = Color.new(0.72, 0.96, 0.92),
			Intensity = TideConfig.TOOLS.LanternSpotIntensity,
			Range = spotRange,
		},
		SpotCone = {
			InnerAngle = 0.48,
			OuterAngle = 0.92,
		},
		LightShadowOff = true,
	})

	-- Soft warm-cyan PointLight fill illuminating immediate footing
	local fill = World.Spawn({
		Name = "LanternFillLight_" .. player.Name,
		Parent = av,
		LocalPosition = Vector3.new(0.85, 0.25, -0.50),
		Light = {
			LightColor = Color.new(0.62, 0.95, 0.90),
			Intensity = TideConfig.TOOLS.LanternFillIntensity,
			Range = fillRange,
		},
		LightShadowOff = true,
	})

	lanternRootByPlayer[player] = root
	lanternSpotByPlayer[player] = spot
	lanternFillByPlayer[player] = fill

	print(string.format(
		"[GlassTide] Handheld Lantern attached to %s (%s)",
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
	local stunDuration, cooldown = TideConfig.GetPulseStats(pulseLv)

	local origin = av.Position
	pulseCooldownByPlayer[player] = cooldown

	Net.SendAll(TideConfig.Net.PulseFX, {
		originX = origin.X,
		originY = origin.Y,
		originZ = origin.Z,
		radius = TideConfig.TOOLS.PulseRadius,
	})

	local stunnedAny = false
	local sentinelPos = SentinelAI.GetPosition()
	if sentinelPos then
		local dist = distance3(origin, sentinelPos)
		if dist <= TideConfig.TOOLS.PulseRadius then
			if SentinelAI.Stun(stunDuration, player) then
				stunnedAny = true
				Net.SendAll(TideConfig.Net.Alert, {
					text = string.format("SENTINEL STUNNED — %.1fs", stunDuration),
					kind = "extract",
				})
			end
		end
	end

	print(string.format(
		"[GlassTide] Tool [R] Resonance Pulse fired by %s (Lv%d, stun=%.1fs, cd=%.1fs, stunnedSentinel=%s)",
		player.Name,
		pulseLv,
		stunDuration,
		cooldown,
		tostring(stunnedAny)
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
	local pullback = math.min(2.0, dist * 0.25)
	local factor = if dist > 0.1 then (dist - pullback) / dist else 0
	local targetPos = Vector3.new(
		startPos.X + dx * factor,
		startPos.Y + dy * factor + 2.2,
		startPos.Z + dz * factor
	)

	grappleCooldownByPlayer[player] = cooldown
	activeGrapples[player] = {
		startPos = startPos,
		targetPos = targetPos,
		elapsed = 0,
		duration = duration,
		arcHeight = arcHeight,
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
	local sentinelPos = SentinelAI.GetPosition()
	local dist = if sentinelPos then distance3(av.Position, sentinelPos) else math.huge

	if dist >= radius or SentinelAI.IsStunned() then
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
		LightColor = Color.new(0.72, 0.96, 0.92),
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
				local arcY = math.sin(t * math.pi) * g.arcHeight
				local pos = Vector3.new(
					g.startPos.X + (g.targetPos.X - g.startPos.X) * ease,
					g.startPos.Y + (g.targetPos.Y - g.startPos.Y) * ease + arcY,
					g.startPos.Z + (g.targetPos.Z - g.startPos.Z) * ease
				)
				av:MoveTo(pos)
				if t >= 1 then
					activeGrapples[player] = nil
				end
			end
		end
	end)
end

return Tools
