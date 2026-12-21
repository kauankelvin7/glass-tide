--!strict
-- Glass Tide (v0.7.3) — Server-authoritative Slang 2026 cel/outline materials (refined 1.0–1.35px),
-- SeaMoss & BarnacleStone oceanic materials, pulsing crystal shader, and volumetric optical water.

local VitreousMaterials = {}

local defined = false

local function ensureMaterial(spec: MaterialSpec)
	if Materials.GetMaterial(spec.Name) == nil then
		Materials.DefineMaterial(spec)
	end
end

function VitreousMaterials.EnsureDefined()
	if defined then
		return
	end
	defined = true

	local refinedInk = Color.new(0.04, 0.06, 0.09)

	-- Opaque cel-shaded dark wet coastal obsidian with crisp refined 1.1px ink outline
	ensureMaterial({
		Name = "WetObsidian",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.48, 0.55, 0.66),
			bands = 3.0,
			rimColor = Color.new(0.20, 0.64, 0.72),
			rimStrength = 0.14,
			rimSharpness = 3.0,
			roughnessVal = 0.30,
			metallicVal = 0.14,
			emissiveStrength = 0.02,
			inkColor = refinedInk,
			inkWeight = 1.1,
		},
		Surface = {
			Tint = Color.fromRGB(40, 52, 68),
			RoughnessMult = 0.30,
			MetallicMult = 0.14,
		},
	})

	-- Opaque cel-shaded weathered antique brass with refined 1.15px ink outline
	ensureMaterial({
		Name = "WeatheredBrass",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.45, 0.36, 0.26),
			bands = 3.0,
			rimColor = Color.new(0.92, 0.72, 0.36),
			rimStrength = 0.15,
			rimSharpness = 3.0,
			roughnessVal = 0.34,
			metallicVal = 0.80,
			emissiveStrength = 0.0,
			inkColor = refinedInk,
			inkWeight = 1.15,
		},
		Surface = {
			Tint = Color.fromRGB(200, 146, 60),
			RoughnessMult = 0.34,
			MetallicMult = 0.80,
		},
	})

	-- Deep wet kelp/sea-moss green (#1D3B34) for hanging vines and moss patches (1.0px outline)
	ensureMaterial({
		Name = "SeaMoss",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.36, 0.48, 0.44),
			bands = 3.0,
			rimColor = Color.new(0.22, 0.56, 0.48),
			rimStrength = 0.12,
			rimSharpness = 3.2,
			roughnessVal = 0.44,
			metallicVal = 0.04,
			emissiveStrength = 0.01,
			inkColor = refinedInk,
			inkWeight = 1.0,
		},
		Surface = {
			Tint = Color.fromRGB(29, 59, 52),
			RoughnessMult = 0.44,
			MetallicMult = 0.04,
		},
	})

	-- Weathered pale-grey/teal coastal rock (#344248) for barnacles and outcrops (1.0px outline)
	ensureMaterial({
		Name = "BarnacleStone",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.44, 0.50, 0.56),
			bands = 3.0,
			rimColor = Color.new(0.34, 0.52, 0.58),
			rimStrength = 0.10,
			rimSharpness = 3.4,
			roughnessVal = 0.56,
			metallicVal = 0.05,
			emissiveStrength = 0.0,
			inkColor = refinedInk,
			inkWeight = 1.0,
		},
		Surface = {
			Tint = Color.fromRGB(52, 66, 72),
			RoughnessMult = 0.56,
			MetallicMult = 0.05,
		},
	})

	-- Opaque warm amber lantern glow (controlled emission)
	ensureMaterial({
		Name = "AmberLantern",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.70, 0.48, 0.20),
			bands = 2.0,
			rimColor = Color.new(1.0, 0.78, 0.34),
			rimStrength = 0.22,
			rimSharpness = 2.2,
			roughnessVal = 0.24,
			metallicVal = 0.10,
			emissiveStrength = 0.95,
			inkColor = Color.new(0.05, 0.04, 0.03),
			inkWeight = 1.0,
		},
		Surface = {
			Tint = Color.fromRGB(245, 178, 68),
			RoughnessMult = 0.24,
			Neon = true,
		},
		Emission = {
			Tint = Color.fromRGB(245, 178, 68),
			Intensity = 1.2,
		},
	})

	-- Opaque cel-shaded luminous quartz core (interactive pop: refined 1.35px ink outline)
	ensureMaterial({
		Name = "QuartzCoreSolid",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.18, 0.56, 0.62),
			bands = 3.0,
			rimColor = Color.new(0.32, 0.96, 0.92),
			rimStrength = 0.34,
			rimSharpness = 2.2,
			roughnessVal = 0.18,
			metallicVal = 0.12,
			emissiveStrength = 0.72,
			inkColor = Color.new(0.03, 0.06, 0.09),
			inkWeight = 1.35,
		},
		Surface = {
			Tint = Color.fromRGB(56, 217, 200),
			RoughnessMult = 0.18,
			Neon = true,
		},
		Emission = {
			Tint = Color.fromRGB(56, 217, 200),
			Intensity = 1.1,
		},
	})

	-- Opaque dark sentinel core with refined 1.35px ink outline
	ensureMaterial({
		Name = "SentinelCoreCel",
		Pipeline = "Opaque",
		Shader = "vitreous_cel",
		Params = {
			shadeColor = Color.new(0.24, 0.32, 0.42),
			bands = 3.0,
			rimColor = Color.new(0.24, 0.90, 0.88),
			rimStrength = 0.28,
			rimSharpness = 2.4,
			roughnessVal = 0.26,
			metallicVal = 0.22,
			emissiveStrength = 0.08,
			inkColor = Color.new(0.03, 0.05, 0.08),
			inkWeight = 1.35,
		},
		Surface = {
			Tint = Color.fromRGB(18, 24, 34),
			RoughnessMult = 0.26,
			MetallicMult = 0.22,
		},
	})

	-- Translucent animated crystal energy shader (Fresnel rim + pulsing bands + contact glow)
	ensureMaterial({
		Name = "LuminousQuartz",
		Pipeline = "Transparent",
		Shader = "quartz_crystal",
		Blend = "Alpha",
		Faces = "Both",
		Params = {
			glowColor = Color.new(0.22, 0.85, 0.78),
			glowStrength = 1.15,
			faceAlpha = 0.28,
			rimSharpness = 2.5,
			bandSpacing = 1.5,
			bandSpeed = 0.9,
			fadeDistance = 0.75,
		},
		Surface = {
			Tint = Color.fromRGB(56, 217, 200),
			RoughnessMult = 0.16,
		},
	})

	-- Translucent animated coral-glass shader for Coral Sentinel energy shell & antlers
	ensureMaterial({
		Name = "CoralGlass",
		Pipeline = "Transparent",
		Shader = "quartz_crystal",
		Blend = "Alpha",
		Faces = "Both",
		Params = {
			glowColor = Color.new(0.18, 0.84, 0.86),
			glowStrength = 1.0,
			faceAlpha = 0.32,
			rimSharpness = 2.4,
			bandSpacing = 1.8,
			bandSpeed = 0.7,
			fadeDistance = 0.8,
		},
		Surface = {
			Tint = Color.fromRGB(46, 214, 218),
			RoughnessMult = 0.16,
		},
	})

	-- Deep volumetric optical Glass Tide ocean water (1800x44x1800)
	ensureMaterial({
		Name = "GlassTideOcean",
		Pipeline = "Water",
		Model = "UV",
		Surface = {
			Tint = Color.new(1.0, 1.0, 1.0),
			RoughnessMult = 0.06,
		},
		Water = {
			Absorption = Vector3.new(0.22, 0.06, 0.03),
			DepthScale = 0.45,
			Refraction = 0.35,
			FoamScale = 1.6,
			FoamDepth = 1.8,
			FlowSpeed = 0.32,
			FlowScale = 16.0,
			WaveAmplitude = 0.28,
			WaveScale = 22.0,
			WaveSpeed = 0.95,
		},
	})
end

local function startsWith(str: string, prefix: string): boolean
	return string.sub(str, 1, #prefix) == prefix
end

local function contains(str: string, needle: string): boolean
	return string.find(str, needle, 1, true) ~= nil
end

function VitreousMaterials.ApplyArenaMaterials()
	VitreousMaterials.EnsureDefined()

	local arena = World.FindDescendant("GlassTideArena")
	if not arena then
		return
	end

	local appliedCount = 0
	for _, ent in arena:Descendants() do
		-- Calibrate PointLights for moody overcast twilight: warm welcoming Keeper's Dock, dim atmospheric ruins
		if ent.Light ~= nil then
			if startsWith(ent.Name, "DockLanternLight") then
				ent.Light = { LightColor = Color.new(1.0, 0.72, 0.34), Intensity = 10.5, Range = 32 }
			elseif ent.Name == "BenchLampLight" then
				ent.Light = { LightColor = Color.new(1.0, 0.74, 0.36), Intensity = 8.0, Range = 18 }
			elseif ent.Name == "DockBellLight" then
				ent.Light = { LightColor = Color.new(1.0, 0.70, 0.30), Intensity = 6.0, Range = 26 }
			elseif ent.Name == "DeliveryPadLight" then
				ent.Light = { LightColor = Color.new(0.22, 0.90, 0.86), Intensity = 6.5, Range = 18 }
			elseif startsWith(ent.Name, "VaultPocketLight") then
				ent.Light = { LightColor = Color.new(0.18, 0.82, 0.84), Intensity = 4.2, Range = 20 }
			elseif startsWith(ent.Name, "QuartzLight_") or startsWith(ent.Name, "AstrolabeLight_") or ent.Name == "HeartLight_1" then
				ent.Light = { LightColor = Color.new(0.22, 0.90, 0.88), Intensity = 4.5, Range = 14 }
			elseif ent.Name == "SentinelLight" then
				ent.Light = { LightColor = Color.new(0.20, 0.90, 0.88), Intensity = 6.0, Range = 16 }
			elseif ent.Name == "UpperArchLight" or ent.Name == "MidArchLight" then
				ent.Light = { LightColor = Color.new(0.26, 0.56, 0.64), Intensity = 2.2, Range = 20 }
			elseif startsWith(ent.Name, "BeaconLight_") then
				continue
			end
		end

		if ent.Shape == nil then
			continue
		end

		local name = ent.Name
		if name == "GlassTideWater" then
			ent.Material = "GlassTideOcean"
			ent.Color = Color.new(0.22, 0.78, 0.88)
			ent.Transparency = { Transparency = 0.0 }
			ent.Anchored = true
			ent.Trigger = false
			ent.ShadowOff = true
			appliedCount += 1
		elseif startsWith(name, "SeaVine_") or startsWith(name, "MossPatch_") then
			ent.Material = "SeaMoss"
			appliedCount += 1
		elseif startsWith(name, "Barnacle_") or startsWith(name, "RockCluster_") then
			ent.Material = "BarnacleStone"
			appliedCount += 1
		elseif startsWith(name, "QuartzAura_")
			or startsWith(name, "AstrolabeAura_")
			or startsWith(name, "HeartAura_")
			or startsWith(name, "BeaconBeam_")
		then
			ent.Material = "LuminousQuartz"
			appliedCount += 1
		elseif startsWith(name, "QuartzCore_")
			or startsWith(name, "BrassAstrolabe_")
			or startsWith(name, "HorologistHeart_")
			or startsWith(name, "VaultCrystal_")
			or startsWith(name, "PadFrame")
			or name == "DockDeliveryPad"
			or name == "BenchHoloTablet"
			or name == "SentinelEyeCore"
		then
			ent.Material = "QuartzCoreSolid"
			appliedCount += 1
		elseif startsWith(name, "DockLanternBulb_") or name == "DockBellClapper" or name == "BenchLampBulb" then
			ent.Material = "AmberLantern"
			appliedCount += 1
		elseif contains(name, "Brass")
			or contains(name, "GearRim")
			or contains(name, "GearSpoke")
			or contains(name, "AstrolabeRing")
			or contains(name, "HeartBrassCage")
			or startsWith(name, "DockBollard_")
			or startsWith(name, "DockChain_")
			or name == "HeartPedestalTrim"
			or name == "BenchLampPost"
			or startsWith(name, "BeaconCollar_")
			or name == "DockBell"
			or name == "DockBellYoke"
			or name == "BellTowerCrown"
			or name == "BellTowerSpire"
			or startsWith(name, "BellTowerBand")
			or startsWith(name, "UpperBrokenArch")
		then
			ent.Material = "WeatheredBrass"
			appliedCount += 1
		elseif name == "SentinelObsidianCore"
			or name == "SentinelRibUpper"
			or name == "SentinelRibLower"
		then
			ent.Material = "SentinelCoreCel"
			appliedCount += 1
		elseif name == "SentinelHead" then
			ent.Transparency = { Transparency = 0 }
			ent.Material = "QuartzCoreSolid"
			appliedCount += 1
		elseif name == "CoralSentinel_1"
			or name == "SentinelAura"
			or name == "SentinelLowerCrystal"
			or startsWith(name, "SentinelShoulder")
			or startsWith(name, "SentinelAntler")
		then
			ent.Material = "CoralGlass"
			appliedCount += 1
		else
			ent.Material = "WetObsidian"
			if name == "KeepersDock" or name == "UpperWalkway" or name == "MidCourtyard" or name == "DeepVault" then
				ent.Color = Color.new(0.17, 0.22, 0.29)
			elseif contains(name, "Ramp") then
				ent.Color = Color.new(0.22, 0.28, 0.36)
			elseif startsWith(name, "ObsidianMonolith") then
				ent.Color = Color.new(0.14, 0.18, 0.24)
			else
				ent.Color = Color.new(0.16, 0.21, 0.28)
			end
			appliedCount += 1
		end
	end

	local baseplate = World.FindDescendant("Baseplate")
	if baseplate then
		baseplate.Material = "WetObsidian"
		baseplate.Color = Color.new(0.08, 0.14, 0.18)
	end

	print(string.format("[GlassTide] VitreousMaterials (refined 1.0-1.35px ink + SeaMoss/BarnacleStone + optical water) applied to %d surfaces", appliedCount))
end

return VitreousMaterials
