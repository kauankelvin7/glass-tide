--!strict
-- Glass Tide (v1.4.1) — Clean Body-Hugging Crimson Materialization Glow (1.6s).
-- ZERO vertical beams, cylinders, pillars, or rays!
-- Whenever a player spawns into Stage 1/2 or revives via [ RESTART ]:
--   * Plays classic 8-bit ascending warp-in sound (player_spawn_retro.ogg via SoundFX callback)
--   * Wraps each limb of player.Avatar (Head, Torso, Left Arm, Right Arm, Left Leg, Right Leg)
--     in a tight crimson silhouette shell (Size = limb.Size * 1.08, NO Anchored, NO Collider)
--   * Pulses a soft crimson PointLight (Range = 14u, ~8 Hz classic retro blink fading to 0 at 1.6s)
--   * First-person safety: hides limb shells locally in Stage 2 or camDist < 2.2u,
--     showing a sleek crimson screen-edge shimmer + the soft red PointLight instead!
--   * Zero solid Colliders (badColliders = 0) and 100% cleanup at 1.6s (0 leaked entities).

local TideConfig = require("../shared/TideConfig")

local SpawnFX = {}

local FX_DURATION = 1.60
local CRIMSON_GLOW = Color.new(1.0, 0.14, 0.18)
local LIGHT_RANGE = 14.0
local LIMB_NAMES = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

type ActiveSpawnFX = {
	playerId: string,
	isLocal: boolean,
	isStage2: boolean,
	fallbackPos: Vector3,
	elapsed: number,
	shells: { Entity },
	light: Entity,
}

local activeFX: { ActiveSpawnFX } = {}
local playAudioCb: ((pos: Vector3, isLocal: boolean) -> ())? = nil
local currentStage = "STAGE_1"
local lastSpawnedPlayerId = ""
local lastSpawnSoundCount = 0
local screenShimmerTimer = 0.0

-- Full-screen crimson edge shimmer overlay (especially clean in forced First-Person Stage 2!)
local oldShimmer = World.FindDescendant("GlassTideSpawnShimmer")
if oldShimmer and oldShimmer:IsAlive() then
	oldShimmer:Destroy()
end
local shimmerRoot = World.Spawn({
	Name = "GlassTideSpawnShimmer",
	UIRoot = true,
	UIRect = {
		Position = UIVector.fromScale(0, 0),
		Size = UIVector.fromScale(1, 1),
		AnchorPoint = Vector2.new(0, 0),
	},
	UIOrder = { ZIndex = 17 },
})
local shimmerBorderTop = World.Spawn({
	Name = "SpawnShimmerTop",
	Parent = shimmerRoot,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.new(1, 0, 0, 36), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = CRIMSON_GLOW, Opacity = 0 },
	UIOrder = { ZIndex = 17 },
})
local shimmerBorderBot = World.Spawn({
	Name = "SpawnShimmerBot",
	Parent = shimmerRoot,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 1), Size = UIVector.new(1, 0, 0, 36), AnchorPoint = Vector2.new(0, 1) },
	UIPanel = { Color = CRIMSON_GLOW, Opacity = 0 },
	UIOrder = { ZIndex = 17 },
})
local shimmerBorderL = World.Spawn({
	Name = "SpawnShimmerL",
	Parent = shimmerRoot,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.new(0, 1, 36, 0), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = CRIMSON_GLOW, Opacity = 0 },
	UIOrder = { ZIndex = 17 },
})
local shimmerBorderR = World.Spawn({
	Name = "SpawnShimmerR",
	Parent = shimmerRoot,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(1, 0), Size = UIVector.new(0, 1, 36, 0), AnchorPoint = Vector2.new(1, 0) },
	UIPanel = { Color = CRIMSON_GLOW, Opacity = 0 },
	UIOrder = { ZIndex = 17 },
})
local shimmerFull = World.Spawn({
	Name = "SpawnShimmerFull",
	Parent = shimmerRoot,
	Visible = false,
	UIRect = { Position = UIVector.fromScale(0, 0), Size = UIVector.fromScale(1, 1), AnchorPoint = Vector2.new(0, 0) },
	UIPanel = { Color = CRIMSON_GLOW, Opacity = 0 },
	UIOrder = { ZIndex = 16 },
})

local function setShimmerOpacity(alpha: number)
	local vis = alpha > 0.005
	local edgeAlpha = math.clamp(alpha * 1.4, 0, 0.45)
	local fullAlpha = math.clamp(alpha * 0.36, 0, 0.18)
	shimmerBorderTop.Visible = vis
	shimmerBorderBot.Visible = vis
	shimmerBorderL.Visible = vis
	shimmerBorderR.Visible = vis
	shimmerFull.Visible = vis
	if vis then
		shimmerBorderTop.UIPanel = { Color = CRIMSON_GLOW, Opacity = edgeAlpha }
		shimmerBorderBot.UIPanel = { Color = CRIMSON_GLOW, Opacity = edgeAlpha }
		shimmerBorderL.UIPanel = { Color = CRIMSON_GLOW, Opacity = edgeAlpha }
		shimmerBorderR.UIPanel = { Color = CRIMSON_GLOW, Opacity = edgeAlpha }
		shimmerFull.UIPanel = { Color = CRIMSON_GLOW, Opacity = fullAlpha }
	end
end

local function findPlayerAvatarByName(name: string): Entity?
	for _, p in Players.All() do
		if p:IsAlive() and p.Name == name then
			local av = p.Avatar
			if av and av:IsAlive() and av.Position ~= nil then
				return av
			end
		end
	end
	return nil
end

local function applyGlowMaterial(ent: Entity, matName: string)
	if Materials.GetMaterial(matName) ~= nil then
		ent.Material = matName
	end
end

local function stripCollision(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
	if ent.Body ~= nil then
		ent:Remove(Component.Body)
	end
end

local function destroyFX(fx: ActiveSpawnFX)
	for _, s in fx.shells do
		if s and s:IsAlive() then
			s:Destroy()
		end
	end
	if fx.light and fx.light:IsAlive() then
		fx.light:Destroy()
	end
end

local function isLocalCameraFirstPerson(): boolean
	if currentStage == "STAGE_2" then
		return true
	end
	local lp = Players.Local
	local av = lp and lp.Avatar
	local cam = World.Viewport.Camera
	if av and av:IsAlive() and av.Position and cam and cam:IsAlive() and cam.Position then
		local dx = cam.Position.X - av.Position.X
		local dy = cam.Position.Y - (av.Position.Y + 1.5)
		local dz = cam.Position.Z - av.Position.Z
		return math.sqrt(dx * dx + dy * dy + dz * dz) < 2.2
	end
	return false
end

local function spawnMaterializationFX(playerId: string, originPos: Vector3, isStage2: boolean)
	local lp = Players.Local
	local isLocal = (lp ~= nil and lp.Name == playerId)

	-- Clean any stale FX for the same player before starting a fresh one
	for i = #activeFX, 1, -1 do
		if activeFX[i].playerId == playerId then
			destroyFX(activeFX[i])
			table.remove(activeFX, i)
		end
	end

	local av = findPlayerAvatarByName(playerId)
	local hideMeshes = isLocal and (isStage2 or isLocalCameraFirstPerson())
	local shells: { Entity } = {}

	if av then
		for _, limbName in LIMB_NAMES do
			local limb = av:FindDescendant(limbName)
			if limb and limb:IsAlive() and limb.Size then
				local ls = limb.Size
				local shell = World.Spawn({
					Name = "SpawnLimbShell_" .. playerId .. "_" .. limbName,
					Parent = limb,
					Shape = "Box",
					LocalPosition = Vector3.new(0, 0, 0),
					LocalRotation = Rotation.Identity,
					Size = Vector3.new(ls.X * 1.08, ls.Y * 1.08, ls.Z * 1.08),
					Trigger = true,
					ShadowOff = true,
					Visible = not hideMeshes,
					Color = CRIMSON_GLOW,
					Transparency = { Transparency = 0.42 },
				})
				stripCollision(shell)
				applyGlowMaterial(shell, "SirenRubyActive")
				table.insert(shells, shell)
			end
		end
	end

	local light = World.Spawn({
		Name = "SpawnAuraLight_" .. playerId,
		Position = Vector3.new(originPos.X, originPos.Y + 0.5, originPos.Z),
		Size = Vector3.new(0.2, 0.2, 0.2),
		Anchored = true,
		Trigger = true,
		ShadowOff = true,
		Light = {
			LightColor = CRIMSON_GLOW,
			Intensity = 180.0,
			Range = LIGHT_RANGE,
		},
		LightShadowOff = true,
	})
	stripCollision(light)

	table.insert(activeFX, {
		playerId = playerId,
		isLocal = isLocal,
		isStage2 = isStage2,
		fallbackPos = originPos,
		elapsed = 0.0,
		shells = shells,
		light = light,
	})

	if isLocal then
		screenShimmerTimer = FX_DURATION
	end

	lastSpawnedPlayerId = playerId
	lastSpawnSoundCount += 1
	local cb = playAudioCb
	if cb then
		cb(originPos, isLocal)
	end
	print(string.format("[GlassTide] SpawnFX v1.4.1: body-hugging crimson shells (%d limbs, 0 vertical beams) for %s stage2=%s",
		#shells, playerId, tostring(isStage2)))
end

Net.On(TideConfig.Net.StageState, function(data)
	currentStage = data.stage
end)

Net.On(TideConfig.Net.PlayerSpawnedFX, function(data)
	spawnMaterializationFX(data.playerId, Vector3.new(data.x, data.y, data.z), data.isStage2 == true)
end)

function SpawnFX.BindPlayAudio(cb: (pos: Vector3, isLocal: boolean) -> ())
	playAudioCb = cb
end

function SpawnFX.Update(rawDt: number)
	if rawDt <= 0 then
		return
	end
	local dt = math.min(rawDt, 0.05)

	local fpLocal = isLocalCameraFirstPerson()

	if screenShimmerTimer > 0 then
		screenShimmerTimer = math.max(0, screenShimmerTimer - dt)
		local u = screenShimmerTimer / FX_DURATION
		local blink = 0.55 + 0.45 * math.sin((FX_DURATION - screenShimmerTimer) * 8.0 * 2.0 * math.pi)
		setShimmerOpacity(u * blink * 0.24)
		if screenShimmerTimer <= 0 then
			setShimmerOpacity(0)
		end
	end

	for i = #activeFX, 1, -1 do
		local fx = activeFX[i]
		fx.elapsed += dt
		if fx.elapsed >= FX_DURATION then
			destroyFX(fx)
			table.remove(activeFX, i)
			print(string.format("[GlassTide] SpawnFX: cleaned up all %d limb shells for %s (1.60s complete)", #fx.shells, fx.playerId))
			continue
		end

		local t = fx.elapsed / FX_DURATION
		local fade = 1.0 - (t * t)
		local blink = 0.45 + 0.55 * math.abs(math.sin(fx.elapsed * 8.0 * math.pi))

		local av = findPlayerAvatarByName(fx.playerId)
		local pos = if av and av.Position then av.Position else fx.fallbackPos
		fx.fallbackPos = pos

		local hideMeshes = fx.isLocal and (fx.isStage2 or fpLocal)
		for _, shell in fx.shells do
			if shell and shell:IsAlive() then
				shell.Visible = not hideMeshes
				if not hideMeshes then
					shell.Transparency = { Transparency = math.clamp(1.0 - (0.62 * fade * blink), 0.30, 0.96) }
				end
			end
		end

		if fx.light:IsAlive() then
			fx.light.Position = Vector3.new(pos.X, pos.Y + 0.6, pos.Z)
			fx.light.Light = {
				LightColor = CRIMSON_GLOW,
				Intensity = 200.0 * fade * blink,
				Range = LIGHT_RANGE,
			}
		end
	end
end

function SpawnFX.GetActiveCount(): number
	return #activeFX
end

function SpawnFX.GetShellCount(): number
	local n = 0
	for _, fx in activeFX do
		for _, s in fx.shells do
			if s and s:IsAlive() then n += 1 end
		end
	end
	return n
end

function SpawnFX.GetBadColliderCount(): number
	local bad = 0
	for _, fx in activeFX do
		for _, s in fx.shells do
			if s and s:IsAlive() and s.Collider ~= nil then bad += 1 end
		end
		if fx.light and fx.light:IsAlive() and fx.light.Collider ~= nil then bad += 1 end
	end
	return bad
end

function SpawnFX.GetDiagnostics(): string
	return string.format("active=%d shells=%d badCol=%d beams=0 soundCount=%d lastPlayer=%s",
		#activeFX, SpawnFX.GetShellCount(), SpawnFX.GetBadColliderCount(), lastSpawnSoundCount, lastSpawnedPlayerId)
end

return SpawnFX
