--!strict
-- Glass Tide (v0.7) — Shared configuration, cycle math, 3 relic tiers (6 relics),
-- upgrades, beacons, tools, sentinel tuning, and network messages.

local TideConfig = {}

-- When true, full cycle = 90s for fast playtesting.
-- When false, full cycle = 360s (6 minutes).
TideConfig.DEBUG_FAST_CYCLE = true

TideConfig.FAST_CYCLE_SECONDS = 90
TideConfig.FULL_CYCLE_SECONDS = 360

-- Water plane heights (Y axis)
TideConfig.WATER_EBB_START_Y = 20
TideConfig.WATER_LOW_FLOOR_Y = 1
TideConfig.WATER_RISING_END_Y = 19
TideConfig.WATER_SURGE_PEAK_Y = 22
TideConfig.WATER_HALF_HEIGHT = 22.0 -- GlassTideWater is 44 units tall (center = surfaceY - 22)

-- Submersion rule
TideConfig.SUBMERGE_TIMEOUT_SECONDS = 3.0

-- World landmark names (must match scene entities)
TideConfig.WATER_ENTITY_NAME = "GlassTideWater"
TideConfig.DELIVERY_PAD_NAME = "DockDeliveryPad"
TideConfig.UPGRADE_BENCH_NAME = "DockUpgradeBench"
TideConfig.SENTINEL_ENTITY_NAME = "CoralSentinel_1"
TideConfig.DOCK_BELL_NAME = "DockBell"
TideConfig.DOCK_BELL_LIGHT_NAME = "DockBellLight"
TideConfig.DOCK_SPAWN_POS = Vector3.new(0, 26.5, -9)
TideConfig.DELIVERY_PAD_HALF_EXTENTS = Vector3.new(4.5, 4.0, 4.5)
TideConfig.BENCH_INTERACT_RANGE = 8.0
TideConfig.SAFE_DOCK_MIN_Y = 23.5

-- Resonance Beacons
TideConfig.BEACON_NAMES = { "Beacon_Mid", "Beacon_Vault" }
TideConfig.BEACON_INTERACT_RANGE = 8.0
TideConfig.BEACON_REWARD_SHARDS = 15

-- 3 Relic Tiers (6 relics total)
export type RelicSpec = {
	name: string,
	tier: "QuartzCore" | "BrassAstrolabe" | "HorologistHeart",
	displayName: string,
	value: number,
	baseSpeedMult: number,
	carryForwardOffset: number,
	carryUpOffset: number,
	halfHeight: number,
}

local RELIC_SPECS: { RelicSpec } = {
	{ name = "QuartzCore_1", tier = "QuartzCore", displayName = "QUARTZ CORE", value = 25, baseSpeedMult = 0.72, carryForwardOffset = 2.4, carryUpOffset = 1.2, halfHeight = 1.3 },
	{ name = "QuartzCore_2", tier = "QuartzCore", displayName = "QUARTZ CORE", value = 25, baseSpeedMult = 0.72, carryForwardOffset = 2.4, carryUpOffset = 1.2, halfHeight = 1.3 },
	{ name = "QuartzCore_3", tier = "QuartzCore", displayName = "QUARTZ CORE", value = 25, baseSpeedMult = 0.72, carryForwardOffset = 2.4, carryUpOffset = 1.2, halfHeight = 1.3 },
	{ name = "BrassAstrolabe_1", tier = "BrassAstrolabe", displayName = "BRASS ASTROLABE", value = 40, baseSpeedMult = 0.68, carryForwardOffset = 2.6, carryUpOffset = 1.25, halfHeight = 1.35 },
	{ name = "BrassAstrolabe_2", tier = "BrassAstrolabe", displayName = "BRASS ASTROLABE", value = 40, baseSpeedMult = 0.68, carryForwardOffset = 2.6, carryUpOffset = 1.25, halfHeight = 1.35 },
	{ name = "HorologistHeart_1", tier = "HorologistHeart", displayName = "HOROLOGIST HEART", value = 75, baseSpeedMult = 0.62, carryForwardOffset = 2.8, carryUpOffset = 1.35, halfHeight = 1.6 },
}
TideConfig.RELIC_SPECS = RELIC_SPECS

TideConfig.RELIC_NAMES = {
	"QuartzCore_1",
	"QuartzCore_2",
	"QuartzCore_3",
	"BrassAstrolabe_1",
	"BrassAstrolabe_2",
	"HorologistHeart_1",
}

TideConfig.RELIC_SPEC_MAP = {} :: { [string]: RelicSpec }
for _, spec in TideConfig.RELIC_SPECS do
	TideConfig.RELIC_SPEC_MAP[spec.name] = spec
end

TideConfig.QUARTZ_CORE = {
	DisplayName = "QUARTZ CORE",
	Value = 25,
	SpeedMultiplier = 0.72,
	PickupRange = 9.0,
	PromptRange = 9.0,
	CarryForwardOffset = 2.1,
	CarryUpOffset = 1.35,
	DropDistance = 3.0,
	HalfHeight = 1.3,
}

-- Core Tools base configuration (upgraded live via PlayerData)
-- Intensities are calibrated for Luduvo's EV100 auto-exposure (MinEV = 1.5, MaxEV = 14.0).
TideConfig.TOOLS = {
	LanternRange = 38,
	LanternFillRange = 18,
	LanternSpotIntensity = 95.0,
	LanternFillIntensity = 26.0,
	LanternIntensity = 26.0,
	PulseCooldown = 8.0,
	PulseRadius = 16.0,
	PulseDuration = 0.6,
	PulseStunDuration = 3.5,
	GrappleCooldown = 6.0,
	GrappleMaxRange = 32.0,
	GrappleDuration = 0.45,
	GrappleHeavyDuration = 0.56,
}

-- Upgrade definitions (levels 0..3)
export type UpgradeId = "Harness" | "Grapple" | "Pulse" | "Lantern"

export type UpgradeDef = {
	id: UpgradeId,
	name: string,
	costs: { number },
	statLabels: { string }, -- index 1 = Lv0, index 4 = Lv3
}

TideConfig.MAX_UPGRADE_LEVEL = 3

TideConfig.UPGRADE_ORDER = { "Harness", "Grapple", "Pulse", "Lantern" }

TideConfig.UPGRADES = {
	Harness = {
		id = "Harness" :: UpgradeId,
		name = "REINFORCED HARNESS",
		costs = { 40, 90, 160 },
		statLabels = { "72% SPD", "80% SPD", "88% SPD", "95% SPD" },
	},
	Grapple = {
		id = "Grapple" :: UpgradeId,
		name = "BRASS GRAPPLE COIL",
		costs = { 50, 110, 190 },
		statLabels = { "32u / 6.0s", "40u / 5.0s", "48u / 4.2s", "56u / 3.5s" },
	},
	Pulse = {
		id = "Pulse" :: UpgradeId,
		name = "RESONANCE CAPACITOR",
		costs = { 45, 100, 175 },
		statLabels = { "3.5s / 8.0s", "4.5s / 7.0s", "5.5s / 6.0s", "6.5s / 5.0s" },
	},
	Lantern = {
		id = "Lantern" :: UpgradeId,
		name = "KEEPER'S LANTERN LENS",
		costs = { 35, 80, 140 },
		statLabels = { "20u / +6 AGGRO", "26u / +4.5 AGGRO", "32u / +3 AGGRO", "38u / +1.5 AGGRO" },
	},
}

local HARNESS_SPEEDS = { 0.72, 0.80, 0.88, 0.95 }
local GRAPPLE_RANGES = { 32, 40, 48, 56 }
local GRAPPLE_COOLDOWNS = { 6.0, 5.0, 4.2, 3.5 }
local PULSE_STUNS = { 3.5, 4.5, 5.5, 6.5 }
local PULSE_COOLDOWNS = { 8.0, 7.0, 6.0, 5.0 }
local LANTERN_RANGES = { 20, 26, 32, 38 }
local LANTERN_AGGRO_BONUSES = { 6.0, 4.5, 3.0, 1.5 }

local function clampLv(level: number): number
	return math.clamp(math.floor(level), 0, TideConfig.MAX_UPGRADE_LEVEL) + 1
end

-- Returns effective carry speed multiplier combining relic base weight and Harness upgrade level
function TideConfig.GetHarnessSpeed(harnessLevel: number, baseRelicMult: number?): number
	local base = baseRelicMult or 0.72
	local harnessTarget = HARNESS_SPEEDS[clampLv(harnessLevel)]
	local bonus = harnessTarget - 0.72
	return math.clamp(base + bonus, 0.50, 0.98)
end

function TideConfig.GetGrappleStats(grappleLevel: number): (number, number)
	local idx = clampLv(grappleLevel)
	return GRAPPLE_RANGES[idx], GRAPPLE_COOLDOWNS[idx]
end

function TideConfig.GetPulseStats(pulseLevel: number): (number, number)
	local idx = clampLv(pulseLevel)
	return PULSE_STUNS[idx], PULSE_COOLDOWNS[idx]
end

function TideConfig.GetLanternStats(lanternLevel: number): (number, number)
	local idx = clampLv(lanternLevel)
	return LANTERN_RANGES[idx], LANTERN_AGGRO_BONUSES[idx]
end

-- Lantern flickers when the Sentinel is this close (wider than detection = early warning)
TideConfig.LANTERN_WARNING_RADIUS = 32.0

-- Fog closes in as the tide returns (Linear fog distances per phase)
TideConfig.PHASE_FOG = {
	EBB = { Start = 24, End = 140 },
	LOW_FLOOR = { Start = 22, End = 128 },
	RISING_TIDE = { Start = 18, End = 100 },
	GLASS_SURGE = { Start = 12, End = 78 },
}

-- Coral Sentinel configuration
TideConfig.SENTINEL = {
	PatrolSpeed = 7.2,
	ChaseSpeed = 11.4,
	SurgeChaseSpeed = 13.6,
	DetectRadius = 20.0,
	LanternDetectRadius = 26.0,
	LoseTargetRadius = 34.0,
	StrikeRadius = 3.5,
	StrikeGraceCooldown = 3.5,
	KnockbackDistance = 11.0,
	HoverOffset = 4.2,
}

-- Phase definitions (proportional to cycle duration)
export type TidePhaseId = "EBB" | "LOW_FLOOR" | "RISING_TIDE" | "GLASS_SURGE"

export type PhaseDef = {
	id: TidePhaseId,
	label: string,
	startPct: number,
	endPct: number,
}

TideConfig.PHASES = {
	{ id = "EBB", label = "EBB", startPct = 0.0, endPct = 0.25 },
	{ id = "LOW_FLOOR", label = "LOW FLOOR", startPct = 0.25, endPct = 0.67 },
	{ id = "RISING_TIDE", label = "RISING TIDE", startPct = 0.67, endPct = 0.875 },
	{ id = "GLASS_SURGE", label = "GLASS SURGE", startPct = 0.875, endPct = 1.0 },
}

-- Shared network messages
TideConfig.Net = {
	TideState = Net.ToClients("GlassTide_State", {
		phase = "EBB",
		label = "EBB",
		timeRemaining = 0,
		waterY = 20,
		cycleDuration = 90,
	}),
	Alert = Net.ToClients("GlassTide_Alert", {
		text = "",
		kind = "info",
	}),
	LootState = Net.ToClients("GlassTide_LootState", {
		shards = 0,
		carrying = false,
		carryingName = "",
		nearRelic = false,
		nearRelicName = "",
		nearRelicValue = 0,
	}),
	Interact = Net.ToServer("GlassTide_Interact", {
		action = "toggle", -- "toggle" (E) | "drop" (Q) | "beacon"
	}),
	ToolAction = Net.ToServer("GlassTide_ToolAction", {
		tool = "lantern", -- "lantern" (F) | "pulse" (R) | "grapple" (G)
		hitX = 0,
		hitY = 0,
		hitZ = 0,
		hasHit = false,
	}),
	ToolState = Net.ToClients("GlassTide_ToolState", {
		lanternOn = false,
		pulseCooldown = 0,
		grappleCooldown = 0,
	}),
	PulseFX = Net.ToClients("GlassTide_PulseFX", {
		originX = 0,
		originY = 0,
		originZ = 0,
		radius = 16,
	}),
	GrappleFX = Net.ToClients("GlassTide_GrappleFX", {
		fromX = 0,
		fromY = 0,
		fromZ = 0,
		toX = 0,
		toY = 0,
		toZ = 0,
		duration = 0.45,
	}),
	BellStrike = Net.ToClients("GlassTide_BellStrike", {
		bell = 1,
	}),
	ProfileSync = Net.ToClients("GlassTide_ProfileSync", {
		shards = 0,
		totalExtractions = 0,
		beaconsLit = 0,
		harness = 0,
		grapple = 0,
		pulse = 0,
		lantern = 0,
	}),
	ShopRequest = Net.ToServer("GlassTide_ShopRequest", {
		upgradeId = "",
	}),
	ShopResult = Net.ToClients("GlassTide_ShopResult", {
		ok = false,
		upgradeId = "",
		message = "",
	}),
	BeaconState = Net.ToClients("GlassTide_BeaconState", {
		midLit = false,
		vaultLit = false,
	}),
}

function TideConfig.GetCycleDuration(): number
	return if TideConfig.DEBUG_FAST_CYCLE
		then TideConfig.FAST_CYCLE_SECONDS
		else TideConfig.FULL_CYCLE_SECONDS
end

local function lerp(a: number, b: number, t: number): number
	local clamped = math.clamp(t, 0, 1)
	return a + (b - a) * clamped
end

local function smoothStep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

function TideConfig.SampleCycle(elapsed: number): (TidePhaseId, string, number, number)
	local duration = TideConfig.GetCycleDuration()
	local wrapped = elapsed % duration
	local pct = wrapped / duration

	if pct < 0.25 then
		local t = pct / 0.25
		local waterY = lerp(TideConfig.WATER_EBB_START_Y, TideConfig.WATER_LOW_FLOOR_Y, smoothStep(t))
		local remaining = (0.25 - pct) * duration
		return "EBB", "EBB", waterY, remaining
	elseif pct < 0.67 then
		local remaining = (0.67 - pct) * duration
		return "LOW_FLOOR", "LOW FLOOR", TideConfig.WATER_LOW_FLOOR_Y, remaining
	elseif pct < 0.875 then
		local t = (pct - 0.67) / (0.875 - 0.67)
		local waterY = lerp(TideConfig.WATER_LOW_FLOOR_Y, TideConfig.WATER_RISING_END_Y, smoothStep(t))
		local remaining = (0.875 - pct) * duration
		return "RISING_TIDE", "RISING TIDE", waterY, remaining
	else
		local t = (pct - 0.875) / (1.0 - 0.875)
		local waterY = lerp(TideConfig.WATER_RISING_END_Y, TideConfig.WATER_SURGE_PEAK_Y, smoothStep(t))
		local remaining = (1.0 - pct) * duration
		return "GLASS_SURGE", "GLASS SURGE", waterY, remaining
	end
end

return TideConfig
