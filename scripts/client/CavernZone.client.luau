--!strict
-- Glass Tide (v1.3.4) — Client-side ObsidianCavern & Stage 2 True Pitch-Black Controller.
-- Applies ALL layers simultaneously inside STAGE_2 (restoring cleanly on STAGE_1 / LOBBY):
--   1. Overrides actual World Sun entity DirectionalEnergy=0 & DirectionalShadowFill=0
--   2. Raises Exposure.MinEV (5.8 lit / 7.6 blackout) so auto-exposure CANNOT brighten dark walls
--   3. Zeroes Ambient (0.02 lit / Disabled+0.0 blackout) & closes Fog (6/30 lit, 1/14 blackout, 4/75 chase)
--   4. Clears fake rim emission on cave materials via Materials.Override in blackout.

local TideConfig = require("../shared/TideConfig")

local CavernZone = {}

local activeOverride = false
local sunOverridden = false
local matRimOverridden = false
local blend = 0.0
local inCavern = false
local stage2Blackout = false
local stage2Chase = false

local CAVE_MATS = { "WetObsidian", "DockTimber", "WeatheredBrass", "SeaMoss", "BarnacleStone" }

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

function CavernZone.GetDiagnostics(): (number?, number?, number?)
	local sunOvr = World.GetOverride(Component.DirectionalLight.DirectionalEnergy)
	local evOvr = World.GetOverride(Component.Exposure.MinEV)
	local ambOvr = World.GetOverride(Component.Ambient.Intensity)
	return sunOvr, evOvr, ambOvr
end

task.spawn(function()
	while true do
		local dt = task.wait(0.05)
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

		local target = if inCavern then 1.0 else 0.0
		local step = math.min(1.0, dt * 6.0)
		blend += (target - blend) * step

		if blend > 0.01 then
			local inStage2 = (pos ~= nil and pos.X >= TideConfig.STAGE2_X_THRESHOLD)
			if inStage2 then
				setSunZeroed(true)
				if stage2Blackout or stage2Chase then
					-- TRUE PITCH-BLACK: zero sun, zero ambient, raised MinEV blocks auto-exposure lift, zero rim glow!
					setCaveRimZeroed(true)
					World.Override(Component.Exposure.MinEV, 7.6)
					World.Override(Component.Ambient.Source, "Disabled")
					World.Override(Component.Ambient.Contribution, 0.0)
					World.Override(Component.Ambient.Intensity, 0.0)
					World.Override(Component.Fog.Start, if stage2Chase then 4.0 else 1.0)
					World.Override(Component.Fog.End, if stage2Chase then 75.0 else 14.0)
				else
					-- CAVERN_LIT (30s): dim eerie torches & crystal glow only, zero sunlight!
					setCaveRimZeroed(true)
					World.Override(Component.Exposure.MinEV, 5.8)
					World.Override(Component.Ambient.Source, "Color")
					World.Override(Component.Ambient.Contribution, 0.08)
					World.Override(Component.Ambient.Intensity, 0.02)
					World.Override(Component.Fog.Start, 6.0)
					World.Override(Component.Fog.End, 30.0)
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
				local fogE = baseFogE + (28.0 - baseFogE) * blend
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
