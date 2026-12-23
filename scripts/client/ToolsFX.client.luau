--!strict
-- Glass Tide (v1.0.5) — Client Tool Input ([F] Lantern, [R] Pulse, [G] Mouse-Aimed Wall-Only Grapple),
-- Pixel-Art Aiming Reticle (strictly hidden in Lobby/Shop/Report), and lightweight procedural FX.

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")
local PixelIcons = require("./PixelIcons.client")

local ToolsFX = {}

local WHITE = Color.new(1, 1, 1, 1)
local currentGrappleMaxRange = TideConfig.TOOLS.GrappleMaxRange
local reticleFlashTimer = 0.0
local lastReticleState = ""

Net.On(TideConfig.Net.ProfileSync, function(data)
	local gRange = TideConfig.GetGrappleStats(data.grapple)
	currentGrappleMaxRange = gRange
end)

--------------------------------------------------------------------------------
-- Pixel-Art Aiming Reticle (ONLY visible during active EXPEDITION gameplay)
--------------------------------------------------------------------------------
local oldReticle = World.FindDescendant("GlassTideReticle")
if oldReticle and oldReticle:IsAlive() then
	oldReticle:Destroy()
end

local reticleRoot = World.Spawn({
	Name = "GlassTideReticle",
	UIRoot = true,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 25 },
})

local reticleImg = World.Spawn({
	Name = "ReticleIcon",
	Parent = reticleRoot,
	Visible = false,
	UIRect = {
		Position = UIVector.fromScale(0.5, 0.5),
		Size = UIVector.fromPoints(24, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
	},
	UIImage = {
		Asset = PixelIcons.GetAsset("icon_reticle_invalid"),
		Color = WHITE,
		Opacity = 0.90,
	},
	UIImageScale = {
		ResampleMode = "Pixelated",
		ScaleType = "Fit",
	},
	UIOrder = { ZIndex = 26 },
})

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

local function isIgnoredEntity(ent: Entity?, ownAvatar: Entity): boolean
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

local function isValidWallNormal(normal: Vector3): boolean
	return math.abs(normal.Y) < 0.45
end

-- Casts strictly where the mouse cursor points (or screen center when pointer-locked).
-- Returns: (hitPos?, hitNormal?, isValidWall, hitName)
local function castGrappleRay(): (Vector3?, Vector3?, boolean, string)
	local av = getLocalAvatar()
	local avPos = if av then av.Position else nil
	if not av or not avPos then
		return nil, nil, false, "no_avatar"
	end

	local aimPoint: Vector2? = nil
	if Input.MouseBehavior == "Default" then
		aimPoint = Input.MousePosition
	end

	local rawOrigin, rawDir = World.Viewport:ScreenToRay(aimPoint)
	local origin: Vector3 = if rawOrigin then rawOrigin else Vector3.new(avPos.X, avPos.Y + 1.6, avPos.Z)
	local dir: Vector3 = if rawDir then rawDir else av:ToGlobalDirection(Vector3.new(0, 0, -1))

	local maxRay = currentGrappleMaxRange + 28
	local hits = Physics.RaycastAll(origin, dir, maxRay, { Exclude = { av } })
	local closestPos: Vector3? = nil
	local closestNorm: Vector3? = nil
	local closestEnt: Entity? = nil
	local closestDist = math.huge
	for _, h in hits do
		if h.Entity and isIgnoredEntity(h.Entity, av) then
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

	local hitDist = distance3(avPos, hitP)
	if hitDist > currentGrappleMaxRange then
		return hitP, hitN, false, "out_of_range"
	end

	local entName = if closestEnt then (closestEnt.Name or "") else ""
	local anchor = isGrappleAnchor(closestEnt)
	local valid = anchor or isValidWallNormal(hitN)
	return hitP, hitN, valid, entName
end

-- Called every frame from GlassTideHUD.client.luau Update(dt)
function ToolsFX.UpdateReticle(dt: number)
	if not reticleImg:IsAlive() then
		return
	end
	local hide = LobbyHUD.IsGameplayBlocked() or LobbyHUD.IsReportOpen()
	if hide then
		reticleImg.Visible = false
		return
	end

	reticleImg.Visible = true
	local mp = Input.MousePosition
	if Input.MouseBehavior == "Default" and (mp.X > 1 or mp.Y > 1) then
		reticleImg.UIRect = {
			Position = UIVector.fromPoints(math.floor(mp.X + 0.5), math.floor(mp.Y + 0.5)),
		}
	else
		reticleImg.UIRect = {
			Position = UIVector.fromScale(0.5, 0.5),
		}
	end

	local nextState: string
	if reticleFlashTimer > 0 then
		reticleFlashTimer = math.max(0, reticleFlashTimer - dt)
		nextState = "flash"
	else
		local _pos, _norm, valid = castGrappleRay()
		nextState = if valid then "valid" else "invalid"
	end

	if nextState ~= lastReticleState then
		lastReticleState = nextState
		local sprite = if nextState == "valid"
			then "icon_reticle_valid"
			elseif nextState == "flash" then "icon_reticle_flash"
			else "icon_reticle_invalid"
		reticleImg.UIImage = {
			Asset = PixelIcons.GetAsset(sprite),
			Color = WHITE,
			Opacity = if nextState == "invalid" then 0.65 else 0.96,
		}
	end
end

Net.On(TideConfig.Net.Alert, function(data)
	local text: string = data.text
	if string.find(text, "WALLS ONLY", 1, true) then
		reticleFlashTimer = 0.45
	end
end)

--------------------------------------------------------------------------------
-- Resonance Pulse expanding translucent cyan shockwave sphere
--------------------------------------------------------------------------------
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
		Color = Color.fromRGB(56, 224, 214, 255),
		Material = "CoralGlass",
		Transparency = { Transparency = 0.35 },
	})

	local boostedLights: { Entity } = {}
	for _, relicName in TideConfig.RELIC_NAMES do
		local relic = World.FindDescendant(relicName)
		if relic and relic:IsAlive() and relic.Position and distance3(origin, relic.Position) <= radius + 8 then
			local light = relic:FindDescendant("QuartzLight_" .. string.sub(relicName, -1))
			if light and light:IsAlive() then
				light.Light = { LightColor = Color.fromRGB(90, 255, 245, 255), Intensity = 6.5, Range = 24 }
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
				light.Light = { LightColor = Color.fromRGB(56, 242, 235, 255), Intensity = 2.4, Range = 14 }
			end
		end
	end)
end)

--------------------------------------------------------------------------------
-- Brass Grapple glowing brass/cyan tether beam between player and wall anchor
--------------------------------------------------------------------------------
Net.On(TideConfig.Net.GrappleFX, function(data)
	local toPos = Vector3.new(data.toX, data.toY, data.toZ)
	local fromStart = Vector3.new(data.fromX, data.fromY, data.fromZ)
	local duration = math.max(0.2, data.duration)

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
		Color = Color.fromRGB(235, 182, 78, 255),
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
		Color = Color.fromRGB(56, 217, 200, 255),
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

--------------------------------------------------------------------------------
-- Input bindings for [F] Lantern, [R] Resonance Pulse, [G] Wall-Only Brass Grapple
--------------------------------------------------------------------------------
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
		local hitPos, hitNorm, valid, entName = castGrappleRay()
		if not valid or not hitPos then
			reticleFlashTimer = 0.45
			print(string.format("[GlassTide] Grapple REJECTED (%s, normalY=%s) — WALLS ONLY (cooldown preserved)",
				entName, hitNorm and string.format("%.2f", hitNorm.Y) or "nil"))
			return
		end
		print(string.format("[GlassTide] Client key pressed: G -> ToolAction(grapple WALL %s, normalY=%.2f)",
			entName, hitNorm and hitNorm.Y or 0))
		Net.Send(TideConfig.Net.ToolAction, {
			tool = "grapple",
			hitX = hitPos.X,
			hitY = hitPos.Y,
			hitZ = hitPos.Z,
			hasHit = true,
		})
	end
end)

return ToolsFX
