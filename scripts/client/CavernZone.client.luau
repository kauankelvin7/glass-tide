--!strict
-- Glass Tide (v1.0 M3) — Client-side ObsidianCavern darkness zone override (D11).
-- Because World.Ambient is global in Luduvo (proven in M0 API_NOTES), entering ObsidianCavern
-- smoothly blends local World.Override(Component.Ambient.Intensity / Fog.Start / Fog.End)
-- down to cave darkness (Ambient=0.08, Fog 6/28) and clears cleanly on exit without
-- conflicting with active server phase fog rewrites.

local TideConfig = require("../shared/TideConfig")

local CavernZone = {}

local activeOverride = false
local blend = 0.0
local inCavern = false

local function isInsideCavern(pos: Vector3): boolean
	local b = TideConfig.CAVERN_BOUNDS
	return pos.X >= b.MinX and pos.X <= b.MaxX
		and pos.Y >= b.MinY and pos.Y <= b.MaxY
		and pos.Z >= b.MinZ and pos.Z <= b.MaxZ
end

function CavernZone.IsInCavern(): boolean
	return inCavern
end

function CavernZone.GetBlend(): number
	return blend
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
		local step = math.min(1.0, dt * 3.5)
		blend += (target - blend) * step

		if blend > 0.01 then
			local baseAmb = 0.40
			local baseFogS = World.Fog.Start
			local baseFogE = World.Fog.End
			local ambVal = baseAmb + (0.08 - baseAmb) * blend
			local fogS = baseFogS + (6.0 - baseFogS) * blend
			local fogE = baseFogE + (28.0 - baseFogE) * blend

			World.Override(Component.Ambient.Intensity, ambVal)
			World.Override(Component.Fog.Start, fogS)
			World.Override(Component.Fog.End, fogE)
			activeOverride = true
		elseif activeOverride then
			World.ClearOverride(Component.Ambient.Intensity)
			World.ClearOverride(Component.Fog.Start)
			World.ClearOverride(Component.Fog.End)
			activeOverride = false
		end
	end
end)

return CavernZone
