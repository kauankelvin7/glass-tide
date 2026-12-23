--!strict
-- Glass Tide (v1.3.5) — Client-side ObsidianCavern Pitch-Black Controller
-- + GPU-Agnostic Real-Time Diving Headlamp Beam (works identically on Intel UHD ANV,
-- NVIDIA, AMD, and llvmpipe even when clustered local lights are broken on ANV!).
-- Applies ALL layers simultaneously inside STAGE_2 (restoring cleanly on STAGE_1 / LOBBY):
--   1. Overrides actual World Sun entity DirectionalEnergy=0 & DirectionalShadowFill=0
--   2. Raises Exposure.MinEV (5.8 lit / 7.6 blackout) so auto-exposure CANNOT brighten dark walls
--   3. Zeroes Ambient (0.02 lit / Disabled+0.0 blackout) & closes Fog (6/30 lit, 1/14 blackout OFF, 6/44 blackout ON, 4/75 chase)
--   4. Clears fake rim emission on cave materials via Materials.Override in blackout
--   5. Drives VitreousCel headlamp uniforms (headlampOn/Pos/Dir/Range/Intensity) every frame from live Camera!

local TideConfig = require("../shared/TideConfig")

local CavernZone = {}

local activeOverride = false
local sunOverridden = false
local matRimOverridden = false
local headlampShaderActive = false
local blend = 0.0
local inCavern = false
local stage2Blackout = false
local stage2Chase = false
local stage2ToolsLocked = false
local localLanternOn = false
local headlampPowerScale = 1.0 -- calibrated empirically via viewport_capture pixel luminance against MinEV=7.6!

local CAVE_MATS = { "WetObsidian", "DockTimber", "WeatheredBrass", "SeaMoss", "BarnacleStone" }
local HEADLAMP_MATS = {
	"WetObsidian",
	"AbyssalSeabed",
	"DockTimber",
	"WeatheredBrass",
	"WeatheredBrassMoving",
	"SeaMoss",
	"BarnacleStone",
	"SentinelCoreCel",
}

local function setSunZeroed(zeroed: boolean)
	if zeroed then
		World.Override(Component.DirectionalLight.DirectionalEnergy, 0.0)
		World.Override(Component.DirectionalLight.DirectionalShadowFill, 0.0)
		sunOverridden = true
	elseif sunOverridden then
		World.ClearOverride(Component.DirectionalLight.DirectionalEnergy)
		World.ClearOverride(Component.DirectionalLight.DirectionalShadowFill)
		sunOverridden = false
	end
end

local function setCaveRimZeroed(zeroed: boolean)
	if zeroed then
		if not matRimOverridden then
			for _, m in CAVE_MATS do
				Materials.Override(m, "rimStrength", 0.0)
			end
			matRimOverridden = true
		end
	elseif matRimOverridden then
		for _, m in CAVE_MATS do
			Materials.ClearOverride(m, "rimStrength")
		end
		matRimOverridden = false
	end
end

local function clearHeadlampShader()
	if not headlampShaderActive then
		return
	end
	for _, m in HEADLAMP_MATS do
		Materials.ClearOverride(m, "headlampOn")
		Materials.ClearOverride(m, "headlampPos")
		Materials.ClearOverride(m, "headlampDir")
		Materials.ClearOverride(m, "headlampRange")
		Materials.ClearOverride(m, "headlampIntensity")
	end
	headlampShaderActive = false
end

local function getHeadlampOriginAndDir(av: Entity): (Vector3, Vector3)
	local avPos: Vector3 = av.Position or Vector3.new(0, 0, 0)
	local head = av:FindDescendant("Head")
	local headPos: Vector3 = if head and head:IsAlive() and head.Position
		then head.Position
		else Vector3.new(avPos.X, avPos.Y + 1.55, avPos.Z)
	local lookDir: Vector3 = av:ToGlobalDirection(Vector3.new(0, 0, -1))
	local vp = World.Viewport
	if vp then
		local _, rawDir = vp:ScreenToRay(nil)
		if rawDir and rawDir.Magnitude > 0.01 then
			lookDir = rawDir.Unit
		end
	end
	local visorPos = Vector3.new(
		headPos.X + lookDir.X * 0.55,
		headPos.Y + lookDir.Y * 0.55,
		headPos.Z + lookDir.Z * 0.55
	)
	return visorPos, lookDir
end

local function updateHeadlampShader(av: Entity?, inStage2: boolean)
	-- v1.3.13: [F] headlamp stays illuminating during Stage 2 Final Chase (does NOT freeze Stalkers!)
	local shouldLight = localLanternOn and (av ~= nil)
	if not shouldLight or not av then
		clearHeadlampShader()
		return
	end
	local pos, dir = getHeadlampOriginAndDir(av)
	-- Compensate for EV100 auto-exposure scale difference between Stage 1 (MinEV=1.5) and Stage 2 blackout (MinEV=7.6)
	local intensity = if inStage2
		then (if stage2Blackout then headlampPowerScale else headlampPowerScale * 0.35)
		else 0.05
	local range = if inStage2 then 50.0 else 44.0
	for _, m in HEADLAMP_MATS do
		Materials.Override(m, "headlampOn", 1.0)
		Materials.Override(m, "headlampPos", pos)
		Materials.Override(m, "headlampDir", dir)
		Materials.Override(m, "headlampRange", range)
		Materials.Override(m, "headlampIntensity", intensity)
	end
	headlampShaderActive = true
end

local function isInsideCavern(pos: Vector3): boolean
	if pos.X >= TideConfig.STAGE2_X_THRESHOLD then
		return true
	end
	local b = TideConfig.CAVERN_BOUNDS
	return pos.X >= b.MinX and pos.X <= b.MaxX
		and pos.Y >= b.MinY and pos.Y <= b.MaxY
		and pos.Z >= b.MinZ and pos.Z <= b.MaxZ
end

Net.On(TideConfig.Net.Stage2State, function(data)
	stage2Blackout = (data.lightCycle == "CAVERN_BLACKOUT")
	stage2Chase = (data.chaseActive == true)
	stage2ToolsLocked = (data.toolsLocked == true)
end)

Net.On(TideConfig.Net.ToolState, function(data)
	localLanternOn = (data.lanternOn == true)
end)

function CavernZone.IsPitchBlack(): boolean
	return inCavern and (stage2Blackout or stage2Chase)
end

function CavernZone.IsInCavern(): boolean
	return inCavern
end

function CavernZone.GetBlend(): number
	return blend
end

function CavernZone.SetHeadlampPower(p: number)
	headlampPowerScale = p
end

function CavernZone.GetDiagnostics(): (number?, number?, number?)
	local sunOvr = World.GetOverride(Component.DirectionalLight.DirectionalEnergy)
	local evOvr = World.GetOverride(Component.Exposure.MinEV)
	local ambOvr = World.GetOverride(Component.Ambient.Intensity)
	return sunOvr, evOvr, ambOvr
end

function CavernZone.ForceHeadlampUpdate()
	local player = Players.Local
	local av = if player and player:IsAlive() then player.Avatar else nil
	local pos = if av and av:IsAlive() then av.Position else nil
	local inStage2 = (pos ~= nil and pos.X >= TideConfig.STAGE2_X_THRESHOLD)
	updateHeadlampShader(av, inStage2)
end

task.spawn(function()
	while true do
		local dt = task.wait(0.016)
		if dt <= 0 then
			continue
		end

		local player = Players.Local
		local av = if player and player:IsAlive() then player.Avatar else nil
		local pos = if av and av:IsAlive() then av.Position else nil

		local nowInside = if pos then isInsideCavern(pos) else false
		if nowInside ~= inCavern then
			inCavern = nowInside
			print(string.format("[GlassTide] CavernZone: %s ObsidianCavern", if inCavern then "entered" else "exited"))
		end

		local inStage2 = (pos ~= nil and pos.X >= TideConfig.STAGE2_X_THRESHOLD)
		updateHeadlampShader(av, inStage2)

		local target = if inCavern then 1.0 else 0.0
		local step = math.min(1.0, dt * 6.0)
		blend += (target - blend) * step

		if blend > 0.01 then
			if inStage2 then
				setSunZeroed(true)
				if stage2Blackout or stage2Chase then
					setCaveRimZeroed(true)
					World.Override(Component.Exposure.MinEV, 7.6)
					World.Override(Component.Ambient.Source, "Disabled")
					World.Override(Component.Ambient.Contribution, 0.0)
					World.Override(Component.Ambient.Intensity, 0.0)
					if stage2Chase then
						World.Override(Component.Fog.Start, 4.0)
						World.Override(Component.Fog.End, 75.0)
					elseif localLanternOn and not stage2ToolsLocked then
						-- Relax fog while diving headlamp [F] is ON so the beam cuts 25–44u ahead!
						World.Override(Component.Fog.Start, 6.0)
						World.Override(Component.Fog.End, 44.0)
					else
						World.Override(Component.Fog.Start, 1.0)
						World.Override(Component.Fog.End, 14.0)
					end
				else
					setCaveRimZeroed(true)
					World.Override(Component.Exposure.MinEV, 5.8)
					World.Override(Component.Ambient.Source, "Color")
					World.Override(Component.Ambient.Contribution, 0.08)
					World.Override(Component.Ambient.Intensity, 0.02)
					World.Override(Component.Fog.Start, 6.0)
					World.Override(Component.Fog.End, if localLanternOn then 46.0 else 30.0)
				end
				activeOverride = true
			else
				setSunZeroed(false)
				setCaveRimZeroed(false)
				World.ClearOverride(Component.Exposure.MinEV)
				local baseAmb = 0.40
				local baseFogS = World.Fog.Start
				local baseFogE = World.Fog.End
				local ambVal = baseAmb + (0.08 - baseAmb) * blend
				local fogS = baseFogS + (6.0 - baseFogS) * blend
				local fogE = baseFogE + ((if localLanternOn then 44.0 else 28.0) - baseFogE) * blend
				World.Override(Component.Ambient.Source, "Color")
				World.Override(Component.Ambient.Contribution, 0.25)
				World.Override(Component.Ambient.Intensity, ambVal)
				World.Override(Component.Fog.Start, fogS)
				World.Override(Component.Fog.End, fogE)
				activeOverride = true
			end
		elseif activeOverride then
			setSunZeroed(false)
			setCaveRimZeroed(false)
			World.ClearOverride(Component.Exposure.MinEV)
			World.ClearOverride(Component.Ambient.Source)
			World.ClearOverride(Component.Ambient.Contribution)
			World.ClearOverride(Component.Ambient.Intensity)
			World.ClearOverride(Component.Fog.Start)
			World.ClearOverride(Component.Fog.End)
			activeOverride = false
		end
	end
end)

return CavernZone
