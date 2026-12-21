--!strict
-- Glass Tide (v0.3) — Shared configuration, cycle math, tools, sentinel tuning, and network messages.
-- Uses strictly native Luduvo Luau/ECS APIs.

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

-- Submersion rule
TideConfig.SUBMERGE_TIMEOUT_SECONDS = 3.0

-- World landmark names (must match scene entities)
TideConfig.WATER_ENTITY_NAME = "GlassTideWater"
TideConfig.DELIVERY_PAD_NAME = "DockDeliveryPad"
TideConfig.SENTINEL_ENTITY_NAME = "CoralSentinel_1"
TideConfig.DOCK_BELL_NAME = "DockBell"
TideConfig.DOCK_BELL_LIGHT_NAME = "DockBellLight"
TideConfig.DOCK_SPAWN_POS = Vector3.new(0, 26.5, -9)
TideConfig.DELIVERY_PAD_HALF_EXTENTS = Vector3.new(4.5, 4.0, 4.5)
TideConfig.SAFE_DOCK_MIN_Y = 23.5

-- Relic configuration
TideConfig.RELIC_NAMES = {
	"QuartzCore_1",
	"QuartzCore_2",
	"QuartzCore_3",
	"QuartzCore_4",
}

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

-- Core Tools configuration
TideConfig.TOOLS = {
	LanternRange = 22,
	LanternIntensity = 2.0,
	PulseCooldown = 8.0,
	PulseRadius = 16.0,
	PulseDuration = 0.6,
	PulseStunDuration = 3.5,
	GrappleCooldown = 6.0,
	GrappleMaxRange = 32.0,
	GrappleDuration = 0.45,
	GrappleHeavyDuration = 0.56,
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
		kind = "info", -- "info" | "bell1" | "bell3" | "extract" | "danger"
	}),
	LootState = Net.ToClients("GlassTide_LootState", {
		shards = 0,
		carrying = false,
		carryingName = "",
		nearRelic = false,
		nearRelicName = "",
	}),
	Interact = Net.ToServer("GlassTide_Interact", {
		action = "toggle", -- "toggle" (E) | "drop" (Q)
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

-- Samples current phase id, display label, water Y height, and seconds remaining in current phase.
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
