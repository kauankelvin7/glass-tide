--!strict
-- Glass Tide (v0.3) — Client Tool Input ([F] Lantern, [R] Resonance Pulse, [G] Brass Grapple)
-- and lightweight procedural visual FX (expanding shockwave sphere, brass/cyan grapple tether).

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")

local currentGrappleMaxRange = TideConfig.TOOLS.GrappleMaxRange

Net.On(TideConfig.Net.ProfileSync, function(data)
	local gRange = TideConfig.GetGrappleStats(data.grapple)
	currentGrappleMaxRange = gRange
end)

local function getLocalAvatar(): Entity?
	local lp = Players.Local
	if not lp or not lp:IsAlive() then
		return nil
	end
	local av = lp.Avatar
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

-- Client-side aim raycast for Brass Grapple (ignores own Avatar and GlassTideWater)
local function castGrappleRay(): Vector3?
	local av = getLocalAvatar()
	if not av or not av.Position then
		return nil
	end

	local exclude: { Entity } = { av }
	local water = World.FindDescendant(TideConfig.WATER_ENTITY_NAME)
	if water then
		table.insert(exclude, water)
	end

	local rayOrigin, rayDir = World.Viewport:ScreenToRay()
	local origin: Vector3
	local dir: Vector3
	if rayOrigin and rayDir then
		origin = rayOrigin
		dir = rayDir
	else
		local p = av.Position
		origin = Vector3.new(p.X, p.Y + 1.6, p.Z)
		dir = av:ToGlobalDirection(Vector3.new(0, 0, -1))
	end

	local hit = Physics.Raycast(origin, dir, currentGrappleMaxRange + 14, {
		Exclude = exclude,
	})
	if hit and hit.Position then
		if distance3(av.Position, hit.Position) <= currentGrappleMaxRange then
			return hit.Position
		end
	end

	-- Fallback forward ray from character chest height
	local p = av.Position
	local fwd = av:ToGlobalDirection(Vector3.new(0, 0, -1))
	local fwdHit = Physics.Raycast(Vector3.new(p.X, p.Y + 1.6, p.Z), fwd, currentGrappleMaxRange, {
		Exclude = exclude,
	})
	if fwdHit and fwdHit.Position then
		return fwdHit.Position
	end

	return nil
end

-- Resonance Pulse expanding translucent cyan shockwave sphere
Net.On(TideConfig.Net.PulseFX, function(data)
	local originX: number = data.originX
	local originY: number = data.originY
	local originZ: number = data.originZ
	local radius: number = data.radius
	local origin = Vector3.new(originX, originY + 0.8, originZ)
	local maxDiameter = radius * 2
	local duration = TideConfig.TOOLS.PulseDuration

	local wave = World.Spawn({
		Name = "ResonancePulseWave",
		Shape = "Sphere",
		Position = origin,
		Size = Vector3.new(1.5, 1.5, 1.5),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.fromRGB(56, 224, 214),
		Material = "CoralGlass",
		Transparency = { Transparency = 0.35 },
	})

	-- Briefly brighten nearby QuartzCore lights during the pulse
	local boostedLights: { Entity } = {}
	for _, relicName in TideConfig.RELIC_NAMES do
		local relic = World.FindDescendant(relicName)
		if relic and relic:IsAlive() and relic.Position and distance3(origin, relic.Position) <= radius + 8 then
			local light = relic:FindDescendant("QuartzLight_" .. string.sub(relicName, -1))
			if light and light:IsAlive() then
				light.Light = { LightColor = Color.fromRGB(90, 255, 245), Intensity = 6.5, Range = 24 }
				table.insert(boostedLights, light)
			end
		end
	end

	task.spawn(function()
		local elapsed = 0
		while elapsed < duration do
			local dt = task.wait(0.025)
			elapsed += dt
			if not wave:IsAlive() then
				break
			end
			local t = math.clamp(elapsed / duration, 0, 1)
			local ease = 1 - (1 - t) * (1 - t)
			local d = 1.5 + (maxDiameter - 1.5) * ease
			wave.Size = Vector3.new(d, d * 0.55, d)
			wave.Transparency = { Transparency = 0.35 + 0.63 * t }
		end
		if wave:IsAlive() then
			wave:Destroy()
		end
		for _, light in boostedLights do
			if light:IsAlive() then
				light.Light = { LightColor = Color.fromRGB(56, 242, 235), Intensity = 2.4, Range = 14 }
			end
		end
	end)
end)

-- Brass Grapple glowing brass/cyan tether beam between player and anchor
Net.On(TideConfig.Net.GrappleFX, function(data)
	local toX: number = data.toX
	local toY: number = data.toY
	local toZ: number = data.toZ
	local fromX: number = data.fromX
	local fromY: number = data.fromY
	local fromZ: number = data.fromZ
	local rawDuration: number = data.duration
	local toPos = Vector3.new(toX, toY, toZ)
	local fromStart = Vector3.new(fromX, fromY, fromZ)
	local duration = math.max(0.2, rawDuration)

	local beam = World.Spawn({
		Name = "BrassGrappleTether",
		Shape = "Box",
		Position = Vector3.new(
			(fromStart.X + toPos.X) * 0.5,
			(fromStart.Y + toPos.Y) * 0.5,
			(fromStart.Z + toPos.Z) * 0.5
		),
		Size = Vector3.new(0.18, 0.18, math.max(0.5, distance3(fromStart, toPos))),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.fromRGB(235, 182, 78),
		Material = "AmberLantern",
	})

	local anchorSpark = World.Spawn({
		Name = "GrappleAnchorSpark",
		Shape = "Sphere",
		Position = toPos,
		Size = Vector3.new(0.75, 0.75, 0.75),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Color = Color.fromRGB(56, 217, 200),
		Material = "LuminousQuartz",
	})

	task.spawn(function()
		local elapsed = 0
		while elapsed < duration do
			local dt = task.wait(0.025)
			elapsed += dt
			if not beam:IsAlive() then
				break
			end
			local av = getLocalAvatar()
			local curFrom = if av and av.Position
				then Vector3.new(av.Position.X, av.Position.Y + 1.1, av.Position.Z)
				else fromStart
			local dx = toPos.X - curFrom.X
			local dy = toPos.Y - curFrom.Y
			local dz = toPos.Z - curFrom.Z
			local len = math.sqrt(dx * dx + dy * dy + dz * dz)
			if len > 0.1 then
				beam.Position = Vector3.new(
					(curFrom.X + toPos.X) * 0.5,
					(curFrom.Y + toPos.Y) * 0.5,
					(curFrom.Z + toPos.Z) * 0.5
				)
				beam.Size = Vector3.new(0.16, 0.16, len)
				beam.Rotation = Rotation.lookAt(Vector3.new(dx / len, dy / len, dz / len), Vector3.YAxis)
			end
		end
		if beam:IsAlive() then
			beam:Destroy()
		end
		if anchorSpark:IsAlive() then
			anchorSpark:Destroy()
		end
	end)
end)

-- Input bindings for [F] Lantern, [R] Resonance Pulse, [G] Brass Grapple
Input.Pressed:Connect(function(inputName, isRepeat)
	if isRepeat or Input.CaptureText or LobbyHUD.IsGameplayBlocked() then
		return
	end
	if inputName == "F" then
		print("[GlassTide] Client key pressed: F -> ToolAction(lantern)")
		Net.Send(TideConfig.Net.ToolAction, {
			tool = "lantern",
			hitX = 0,
			hitY = 0,
			hitZ = 0,
			hasHit = false,
		})
	elseif inputName == "R" then
		print("[GlassTide] Client key pressed: R -> ToolAction(pulse)")
		Net.Send(TideConfig.Net.ToolAction, {
			tool = "pulse",
			hitX = 0,
			hitY = 0,
			hitZ = 0,
			hasHit = false,
		})
	elseif inputName == "G" then
		local hitPos = castGrappleRay()
		print(string.format("[GlassTide] Client key pressed: G -> ToolAction(grapple, hasHit=%s)", tostring(hitPos ~= nil)))
		Net.Send(TideConfig.Net.ToolAction, {
			tool = "grapple",
			hitX = if hitPos then hitPos.X else 0,
			hitY = if hitPos then hitPos.Y else 0,
			hitZ = if hitPos then hitPos.Z else 0,
			hasHit = hitPos ~= nil,
		})
	end
end)

return true
