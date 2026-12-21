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
local lanternOrbByPlayer: { [Entity]: Entity } = {}
local pulseCooldownByPlayer: { [Entity]: number } = {}
local grappleCooldownByPlayer: { [Entity]: number } = {}
local activeGrapples: { [Entity]: ActiveGrapple } = {}
local lastSentKeyByPlayer: { [Entity]: string } = {}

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

function Tools.RefreshLanternStats(player: Entity)
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local lightRange = TideConfig.GetLanternStats(lanternLv)
	SentinelAI.SetPlayerLantern(player, lanternOnByPlayer[player] == true, lanternLv)

	local orb = lanternOrbByPlayer[player]
	if orb and orb:IsAlive() then
		orb.Light = {
			LightColor = Color.fromRGB(130, 238, 224),
			Intensity = TideConfig.TOOLS.LanternIntensity,
			Range = lightRange,
		}
	end
end

local function setLantern(player: Entity, enabled: boolean)
	lanternOnByPlayer[player] = enabled
	local lanternLv = PlayerData.GetUpgradeLevel(player, "Lantern")
	local lightRange = TideConfig.GetLanternStats(lanternLv)
	SentinelAI.SetPlayerLantern(player, enabled, lanternLv)

	local existing = lanternOrbByPlayer[player]
	if enabled then
		local av = getAvatar(player)
		if av and av.Position then
			if not existing or not existing:IsAlive() then
				local p = av.Position
				local orb = World.Spawn({
					Name = "ResonanceLantern_" .. player.Name,
					Shape = "Sphere",
					Size = Vector3.new(0.55, 0.55, 0.55),
					Position = Vector3.new(p.X, p.Y + 2.4, p.Z),
					Anchored = true,
					Trigger = true,
					ShadowOff = true,
					Color = Color.fromRGB(115, 242, 232),
					Material = "QuartzCoreSolid",
					Light = {
						LightColor = Color.fromRGB(130, 238, 224),
						Intensity = TideConfig.TOOLS.LanternIntensity,
						Range = lightRange,
					},
				})
				lanternOrbByPlayer[player] = orb
			else
				Tools.RefreshLanternStats(player)
			end
		end
	else
		if existing and existing:IsAlive() then
			existing:Destroy()
		end
		lanternOrbByPlayer[player] = nil
	end

	print(string.format("[GlassTide] Tool [F] Lantern %s for %s (range=%du, Lv%d)", if enabled then "ON" else "OFF", player.Name, lightRange, lanternLv))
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

	print("[GlassTide] Tools initialized ([F] Lantern, [R] Resonance Pulse, [G] Brass Grapple — upgrade scaling enabled)")

	task.spawn(function()
		while true do
			local dt = task.wait(0.033)
			if dt <= 0 then
				continue
			end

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

				local orb = lanternOrbByPlayer[player]
				if lanternOnByPlayer[player] and orb and orb:IsAlive() then
					local av = getAvatar(player)
					if av and av.Position then
						local p = av.Position
						local right = av:ToGlobalDirection(Vector3.new(1, 0, 0))
						local fwd = av:ToGlobalDirection(Vector3.new(0, 0, -1))
						orb.Position = Vector3.new(
							p.X + right.X * 1.1 + fwd.X * 0.6,
							p.Y + 2.35,
							p.Z + right.Z * 1.1 + fwd.Z * 0.6
						)
					end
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
