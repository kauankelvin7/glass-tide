--!strict
-- Glass Tide (v0.7) — Server-authoritative Resonance Beacons (Beacon_Mid, Beacon_Vault).
-- Igniting a beacon lights its crystal crown + vertical beam + PointLight and awards +15 Glass Shards.
-- Resets cleanly at the start of each new EBB cycle.

local TideConfig = require("../shared/TideConfig")
local PlayerData = require("./PlayerData.server")
local MatchFlow = require("./MatchFlow.server")

local Beacons = {}

type BeaconRecord = {
	name: string,
	entity: Entity,
	crown: Entity?,
	beam: Entity?,
	light: Entity?,
	lit: boolean,
}

local started = false
local records: { [string]: BeaconRecord } = {}

local UNLIT_CROWN_COL = Color.new(0.22, 0.28, 0.34)
local LIT_CROWN_COL = Color.new(0.24, 0.96, 0.92)

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function applyBeaconVisuals(rec: BeaconRecord)
	local crown = rec.crown
	if crown and crown:IsAlive() then
		if rec.lit then
			crown.Material = "QuartzCoreSolid"
			crown.Color = LIT_CROWN_COL
		else
			crown.Material = "WetObsidian"
			crown.Color = UNLIT_CROWN_COL
		end
	end
	local beam = rec.beam
	if beam and beam:IsAlive() then
		beam.Visible = rec.lit
	end
	local light = rec.light
	if light and light:IsAlive() then
		if rec.lit then
			light.Light = { LightColor = Color.new(0.22, 0.94, 0.90), Intensity = 24.0, Range = 38 }
		else
			light.Light = { LightColor = Color.new(0.22, 0.94, 0.90), Intensity = 0.0, Range = 38 }
		end
	end
end

local function broadcastState()
	local mid = records["Beacon_Mid"]
	local vault = records["Beacon_Vault"]
	Net.SendAll(TideConfig.Net.BeaconState, {
		midLit = mid ~= nil and mid.lit,
		vaultLit = vault ~= nil and vault.lit,
	})
end

function Beacons.TryIgniteNearest(player: Entity): boolean
	local av = player.Avatar
	if not av or not av:IsAlive() or not av.Position then
		return false
	end
	local p = av.Position
	local best: BeaconRecord? = nil
	local bestDist = TideConfig.BEACON_INTERACT_RANGE

	for _, rec in records do
		if not rec.lit and rec.entity:IsAlive() and rec.entity.Position then
			local d = distance3(p, rec.entity.Position)
			if d <= bestDist then
				bestDist = d
				best = rec
			end
		end
	end

	if not best then
		return false
	end

	best.lit = true
	applyBeaconVisuals(best)
	PlayerData.RecordBeaconLit(player)
	MatchFlow.OnBeaconLit(player)
	broadcastState()

	print(string.format(
		"[GlassTide] BEACON LIT: %s ignited %s (+%d shards, dist=%.2f)",
		player.Name,
		best.name,
		TideConfig.BEACON_REWARD_SHARDS,
		bestDist
	))

	-- Only the igniter earns shards; teammates get a notice without a reward.
	for _, other in Players.All() do
		Net.SendTo(other, TideConfig.Net.Alert, {
			text = if other == player
				then string.format("+%d GLASS SHARDS — BEACON LIT", TideConfig.BEACON_REWARD_SHARDS)
				else string.format("BEACON LIT BY %s", player.Name),
			kind = "extract",
		})
	end
	return true
end

function Beacons.ResetAllBeacons()
	for _, rec in records do
		rec.lit = false
		applyBeaconVisuals(rec)
	end
	broadcastState()
	print("[GlassTide] All Resonance Beacons reset for new EBB cycle")
end

function Beacons.GetLitCount(): number
	local n = 0
	for _, rec in records do
		if rec.lit then
			n += 1
		end
	end
	return n
end

function Beacons.Init()
	if started then
		return
	end
	started = true

	local found = 0
	for _, name in TideConfig.BEACON_NAMES do
		local ent = World.FindDescendant(name)
		if ent then
			local suffix = if name == "Beacon_Mid" then "_Mid" else "_Vault"
			local rec: BeaconRecord = {
				name = name,
				entity = ent,
				crown = ent:FindDescendant("BeaconCrown" .. suffix),
				beam = ent:FindDescendant("BeaconBeam" .. suffix),
				light = ent:FindDescendant("BeaconLight" .. suffix),
				lit = false,
			}
			records[name] = rec
			applyBeaconVisuals(rec)
			found += 1
		else
			warn("[GlassTide] Beacon not found in world: " .. name)
		end
	end

	broadcastState()
	print(string.format("[GlassTide] Beacons initialized: Found %d/%d Resonance Beacons", found, #TideConfig.BEACON_NAMES))
end

return Beacons
