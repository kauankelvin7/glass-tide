--!strict
-- Glass Tide (v0.7) — Server-authoritative 6-relic pickup (3 QuartzCore, 2 BrassAstrolabe,
-- 1 HorologistHeart), Harness-scaled carry speed, beacon ignition fallback on [E],
-- hover/bob animation, drop, delivery & respawn.

local TideConfig = require("../shared/TideConfig")
local PlayerData = require("./PlayerData.server")
local Beacons = require("./Beacons.server")
local MatchFlow = require("./MatchFlow.server")
local StageFlow = require("./StageFlow.server")

local LootCarry = {}

type RelicRecord = {
	name: string,
	spec: TideConfig.RelicSpec,
	entity: Entity,
	origParent: Entity?,
	spawnPos: Vector3,
	spawnRot: Rotation,
	restPos: Vector3,
	phaseOffset: number,
	carrier: Entity?,
	sentinelId: string?,
	delivered: boolean,
}

local started = false
local relics: { [string]: RelicRecord } = {}
local carryingByPlayer: { [Entity]: string } = {}
local baseWalkSpeedByPlayer: { [Entity]: number } = {}
local lastLootKeyByPlayer: { [Entity]: string } = {}
local deliveryPad: Entity? = nil

local function getCharacterEntity(player: Entity): Entity?
	if not player:IsAlive() then
		return nil
	end
	local avatar = player.Avatar
	if avatar and avatar:IsAlive() and avatar.Position ~= nil then
		return avatar
	end
	return nil
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function getForwardVector(char: Entity): Vector3
	local fwd = char:ToGlobalDirection(Vector3.new(0, 0, -1))
	local horizLen = math.sqrt(fwd.X * fwd.X + fwd.Z * fwd.Z)
	if horizLen > 0.001 then
		return Vector3.new(fwd.X / horizLen, 0, fwd.Z / horizLen)
	end
	return Vector3.new(0, 0, -1)
end

local function applyCarrySpeed(player: Entity, isCarrying: boolean, spec: TideConfig.RelicSpec?)
	local char = getCharacterEntity(player)
	if not char then
		return
	end
	local loco = char.Locomotion
	if not loco then
		return
	end
	if isCarrying and spec then
		if baseWalkSpeedByPlayer[player] == nil then
			baseWalkSpeedByPlayer[player] = loco.WalkSpeed
		end
		local base = baseWalkSpeedByPlayer[player]
		local harnessLv = PlayerData.GetUpgradeLevel(player, "Harness")
		local effMult = TideConfig.GetHarnessSpeed(harnessLv, spec.baseSpeedMult)
		local carriedSpeed = base * effMult
		char.Locomotion = { WalkSpeed = carriedSpeed }
		print(string.format(
			"[GlassTide] Speed penalty applied to %s (%s, Harness Lv%d): %.1f -> %.2f (%.0f%%)",
			player.Name,
			spec.name,
			harnessLv,
			base,
			carriedSpeed,
			effMult * 100
		))
	else
		local base = baseWalkSpeedByPlayer[player]
		if base ~= nil then
			char.Locomotion = { WalkSpeed = base }
			print(string.format("[GlassTide] Speed restored for %s: %.1f", player.Name, base))
			baseWalkSpeedByPlayer[player] = nil
		end
	end
end

-- Recursively removes solid physics collision from an entity and every descendant
-- so relics, glass shells, rings, and beams can NEVER snag or fling a player.
local function disableSolidCollisionTree(root: Entity)
	local function disableOne(ent: Entity)
		if not ent:IsAlive() then
			return
		end
		if ent.Shape ~= nil then
			ent.Anchored = true
			ent.Trigger = true
			if ent.Collider ~= nil then
				ent.Collider = { Enabled = false, Trigger = true }
				ent:Remove(Component.Collider)
			end
		end
	end
	disableOne(root)
	for _, desc in root:Descendants() do
		disableOne(desc)
	end
end

-- v1.2.2 Zero-Lag Static Carry: attaches carried relic directly to player.Avatar WITHOUT Anchored,
-- WITHOUT Body, and WITHOUT Collider (badColliders = 0) so it inherits client-predicted Avatar
-- transforms natively with 0.0000u backward drift!
local function attachCarriedToAvatar(root: Entity, av: Entity, spec: TideConfig.RelicSpec)
	local function prep(ent: Entity)
		if not ent:IsAlive() then
			return
		end
		if ent.Collider ~= nil then
			ent:Remove(Component.Collider)
		end
		if ent.Body ~= nil then
			ent:Remove(Component.Body)
		end
		if ent.Anchored ~= nil then
			ent.Anchored = false
		end
		if ent.Shape ~= nil then
			ent.ShadowOff = true
		end
	end
	prep(root)
	for _, desc in root:Descendants() do
		prep(desc)
	end
	root.Parent = av
	root.LocalPosition = Vector3.new(0, spec.carryUpOffset, -spec.carryForwardOffset)
	root.LocalRotation = Rotation.Identity
end

local function detachCarriedToWorld(rec: RelicRecord, pos: Vector3, rot: Rotation)
	if not rec.entity:IsAlive() then
		return
	end
	local worldParent = rec.origParent or World.FindDescendant("GlassTideArena")
	if worldParent and worldParent:IsAlive() then
		rec.entity.Parent = worldParent
	end
	disableSolidCollisionTree(rec.entity)
	rec.entity.Rotation = rot
	rec.entity.Position = pos
end

local function registerRelics()
	local totalFound = 0
	local qCount = 0
	local aCount = 0
	local hCount = 0
	local abCount = 0

	for i, spec in TideConfig.RELIC_SPECS do
		local ent = World.FindDescendant(spec.name)
		if ent and ent.Position then
			disableSolidCollisionTree(ent)
			local par = ent.Parent
			relics[spec.name] = {
				name = spec.name,
				spec = spec,
				entity = ent,
				origParent = if typeof(par) == "Entity" then (par :: Entity) else nil,
				spawnPos = ent.Position,
				spawnRot = ent.Rotation or Rotation.Identity,
				restPos = ent.Position,
				phaseOffset = i * 1.15,
				carrier = nil,
				sentinelId = nil,
				delivered = false,
			}
			totalFound += 1
			if spec.tier == "QuartzCore" then
				qCount += 1
			elseif spec.tier == "BrassAstrolabe" then
				aCount += 1
			elseif spec.tier == "HorologistHeart" then
				hCount += 1
			elseif spec.tier == "AbyssalCore" then
				abCount += 1
			end
		else
			warn("[GlassTide] Relic not found in world: " .. spec.name)
		end
	end

	-- Also guarantee zero solid hitboxes on decorative glass/aura/beam/crystal/stalactite props & OceanDecor
	local arena = World.FindDescendant("GlassTideArena")
	if arena then
		local oceanDecor = arena:FindDescendant("OceanDecor")
		if oceanDecor then
			disableSolidCollisionTree(oceanDecor)
		end
		for _, desc in arena:Descendants() do
			local n = desc.Name
			if string.find(n, "Aura", 1, true)
				or string.find(n, "Beam", 1, true)
				or string.find(n, "Crystal", 1, true)
				or string.find(n, "BeaconCrown", 1, true)
				or string.find(n, "Stalactite", 1, true)
				or n == "ChimneySkylightShaft"
			then
				disableSolidCollisionTree(desc)
			end
		end
	end

	deliveryPad = World.FindDescendant(TideConfig.DELIVERY_PAD_NAME)
	if not deliveryPad then
		warn("[GlassTide] Delivery pad not found in world: " .. TideConfig.DELIVERY_PAD_NAME)
	end

	print(string.format(
		"[GlassTide] Found %d relics (%d QuartzCore, %d BrassAstrolabe, %d HorologistHeart, %d AbyssalCore, deliveryPad=%s)",
		totalFound,
		qCount,
		aCount,
		hCount,
		abCount,
		tostring(deliveryPad ~= nil)
	))
end

local function findNearestAvailableRelic(pos: Vector3, maxRange: number?): (RelicRecord?, number?)
	local best: RelicRecord? = nil
	local bestDist: number? = nil
	local closestAnyDist: number? = nil

	for _, rec in relics do
		if not rec.delivered and rec.carrier == nil and rec.sentinelId == nil and rec.entity:IsAlive() and rec.entity.Position then
			local d = distance3(pos, rec.entity.Position)
			if closestAnyDist == nil or d < closestAnyDist then
				closestAnyDist = d
			end
			if (maxRange == nil or d <= maxRange) and (bestDist == nil or d < bestDist) then
				bestDist = d
				best = rec
			end
		end
	end
	return best, closestAnyDist
end

local function computeDropPosition(char: Entity, relicEntity: Entity, halfHeight: number): Vector3
	local p = char.Position :: Vector3
	local fwd = getForwardVector(char)
	local dropXZ = Vector3.new(
		p.X + fwd.X * TideConfig.QUARTZ_CORE.DropDistance,
		p.Y + 2.0,
		p.Z + fwd.Z * TideConfig.QUARTZ_CORE.DropDistance
	)

	local hit = Physics.Raycast(dropXZ, Vector3.new(0, -1, 0), 14.0, {
		Exclude = { char, relicEntity },
	})
	if hit and hit.Position then
		return Vector3.new(hit.Position.X, hit.Position.Y + halfHeight, hit.Position.Z)
	end

	return Vector3.new(dropXZ.X, p.Y - 0.5, dropXZ.Z)
end

local function isOnDeliveryPad(pos: Vector3): boolean
	local pad = deliveryPad
	if not pad or not pad:IsAlive() or not pad.Position then
		return false
	end
	local padPos = pad.Position
	local half = TideConfig.DELIVERY_PAD_HALF_EXTENTS
	return math.abs(pos.X - padPos.X) <= half.X
		and math.abs(pos.Z - padPos.Z) <= half.Z
		and math.abs(pos.Y - padPos.Y) <= half.Y
end

local function sendLootState(player: Entity, force: boolean?)
	local char = getCharacterEntity(player)
	if not char or not char.Position then
		return
	end
	local shards = PlayerData.GetShards(player)
	local carriedName = carryingByPlayer[player]
	local carriedRec = if carriedName then relics[carriedName] else nil
	local isCarrying = carriedRec ~= nil
	local nearRelic: RelicRecord? = nil
	if not isCarrying then
		nearRelic = findNearestAvailableRelic(char.Position, TideConfig.QUARTZ_CORE.PromptRange)
	end
	local nearName = if nearRelic then nearRelic.name else ""

	local key = string.format("%d|%s|%s", shards, tostring(carriedName or ""), nearName)
	if not force and lastLootKeyByPlayer[player] == key then
		return
	end
	lastLootKeyByPlayer[player] = key

	Net.SendTo(player, TideConfig.Net.LootState, {
		shards = shards,
		carrying = isCarrying,
		carryingName = if carriedRec then carriedRec.spec.displayName else "",
		nearRelic = nearRelic ~= nil,
		nearRelicName = if nearRelic then nearRelic.spec.displayName else "",
		nearRelicValue = if nearRelic then nearRelic.spec.value else 0,
	})
end

function LootCarry.IsCarrying(player: Entity): boolean
	return carryingByPlayer[player] ~= nil
end

function LootCarry.GetCarriedSpec(player: Entity): TideConfig.RelicSpec?
	local name = carryingByPlayer[player]
	if name and relics[name] then
		return relics[name].spec
	end
	return nil
end

function LootCarry.DropRelic(player: Entity, dropPos: Vector3?): boolean
	local relicName = carryingByPlayer[player]
	if not relicName then
		return false
	end
	carryingByPlayer[player] = nil
	applyCarrySpeed(player, false, nil)

	local rec = relics[relicName]
	if rec and rec.entity:IsAlive() then
		rec.carrier = nil
		local finalPos: Vector3
		if dropPos then
			finalPos = dropPos
		else
			local char = getCharacterEntity(player)
			if char and char.Position then
				finalPos = computeDropPosition(char, rec.entity, rec.spec.halfHeight)
			else
				finalPos = rec.spawnPos
			end
		end
		rec.restPos = finalPos
		detachCarriedToWorld(rec, finalPos, rec.spawnRot)
		rec.entity.Visible = true
		print(string.format("[GlassTide] Drop: %s dropped %s at (%.1f, %.1f, %.1f)", player.Name, relicName, finalPos.X, finalPos.Y, finalPos.Z))
	end

	sendLootState(player, true)
	return true
end

function LootCarry.ForceDrop(player: Entity): boolean
	return LootCarry.DropRelic(player, nil)
end

-- v1.4.0 Clean Server Relic-Take Hooks for Stage 1 Sentinels & Scattered Foraging Cubes
-- Strictly safe: never delivered (Y <= -10), never player-carried, never stolen from another Sentinel,
-- disables hover-reset override while locked, updates restPos continuously, keeps badColliders = 0.
local function resolveRelicRecord(relic: Entity | string): RelicRecord?
	if typeof(relic) == "string" then
		return relics[relic]
	end
	for _, rec in relics do
		if rec.entity == relic then
			return rec
		end
	end
	return nil
end

local function distanceXZ(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

function LootCarry.GetRelicPosition(relicName: string): Vector3?
	local rec = relics[relicName]
	if rec and rec.entity:IsAlive() and rec.entity.Position then
		return rec.entity.Position
	end
	return nil
end

function LootCarry.GetRelicEntity(relicName: string): Entity?
	local rec = relics[relicName]
	if rec and rec.entity:IsAlive() then
		return rec.entity
	end
	return nil
end

function LootCarry.GetRelocatableRelic(originPos: Vector3, maxZ: number?, excludeNames: { [string]: boolean }?): (Entity?, string?, Vector3?)
	local limitZ = maxZ or 95.0
	local bestRec: RelicRecord? = nil
	local bestScore = math.huge
	for name, rec in relics do
		if not rec.delivered
			and rec.carrier == nil
			and rec.sentinelId == nil
			and rec.restPos.Y > -10
			and rec.entity:IsAlive()
			and rec.entity.Position
		then
			if excludeNames and excludeNames[name] then
				continue
			end
			local rp = rec.restPos
			if rp.Z >= limitZ then
				continue
			end
			local dXZ = distanceXZ(originPos, rp)
			-- Prioritize front/mid crystals closest to The Keeper's Dock (lowest Z), breaking ties by XZ distance
			local score = rp.Z + dXZ * 0.12
			if score < bestScore then
				bestScore = score
				bestRec = rec
			end
		end
	end
	if bestRec then
		return bestRec.entity, bestRec.name, bestRec.restPos
	end
	return nil, nil, nil
end

function LootCarry.SentinelTakeRelic(relic: Entity | string, sentinelId: string): boolean
	local rec = resolveRelicRecord(relic)
	if not rec or rec.delivered or rec.carrier ~= nil or rec.restPos.Y <= -10 or not rec.entity:IsAlive() then
		return false
	end
	if rec.sentinelId ~= nil and rec.sentinelId ~= sentinelId then
		return false
	end
	rec.sentinelId = sentinelId
	-- Ensure relic lives in world space (not parented to an Avatar) with badColliders = 0
	local worldParent = rec.origParent or World.FindDescendant("GlassTideArena")
	if worldParent and worldParent:IsAlive() and rec.entity.Parent ~= worldParent then
		rec.entity.Parent = worldParent
	end
	disableSolidCollisionTree(rec.entity)
	rec.entity.Visible = true
	print(string.format(
		"[GlassTide] LootCarry.SentinelTakeRelic SUCCESS: %s locked %s (pos=(%.1f,%.1f,%.1f), badCol=0)",
		sentinelId, rec.name, rec.restPos.X, rec.restPos.Y, rec.restPos.Z
	))
	return true
end

function LootCarry.SentinelMoveRelic(relic: Entity | string, worldPos: Vector3, rot: Rotation?)
	local rec = resolveRelicRecord(relic)
	if not rec or rec.sentinelId == nil or not rec.entity:IsAlive() then
		return
	end
	rec.restPos = worldPos
	rec.entity.Position = worldPos
	if rot ~= nil then
		rec.entity.Rotation = rot
	end
end

function LootCarry.SentinelDropRelic(relic: Entity | string, dryGroundPos: Vector3): boolean
	local rec = resolveRelicRecord(relic)
	if not rec or rec.sentinelId == nil then
		return false
	end
	local owner = rec.sentinelId
	local safePos = if dryGroundPos.Y > -10 then dryGroundPos else rec.spawnPos
	rec.sentinelId = nil
	rec.carrier = nil
	rec.restPos = safePos
	if rec.entity:IsAlive() then
		detachCarriedToWorld(rec, safePos, rec.spawnRot)
		rec.entity.Visible = true
	end
	print(string.format(
		"[GlassTide] LootCarry.SentinelDropRelic: %s released %s at (%.1f,%.1f,%.1f) [badCol=0, pickable=true]",
		owner, rec.name, safePos.X, safePos.Y, safePos.Z
	))
	return true
end

-- Backwards-compatible wrappers delegating to the v1.4.0 Sentinel hooks
function LootCarry.FindRelocatableRelic(pos: Vector3, maxRange: number?, maxZ: number?): (string?, Vector3?)
	local ent, name, rp = LootCarry.GetRelocatableRelic(pos, maxZ or 999.0, nil)
	if not ent or not name or not rp then
		return nil, nil
	end
	if maxRange ~= nil and distanceXZ(pos, rp) > maxRange then
		return nil, nil
	end
	return name, rp
end

function LootCarry.ClaimRelicForSentinel(sentinelRoot: Entity, relicName: string): boolean
	return LootCarry.SentinelTakeRelic(relicName, sentinelRoot.Name)
end

function LootCarry.MoveSentinelRelic(sentinelRoot: Entity, relicName: string, pos: Vector3, rot: Rotation)
	local rec = relics[relicName]
	if rec and rec.sentinelId == sentinelRoot.Name then
		LootCarry.SentinelMoveRelic(relicName, pos, rot)
	end
end

function LootCarry.ReleaseRelicFromSentinel(sentinelRoot: Entity, relicName: string, dropPos: Vector3): boolean
	local rec = relics[relicName]
	if rec and rec.sentinelId == sentinelRoot.Name then
		return LootCarry.SentinelDropRelic(relicName, dropPos)
	end
	return false
end

local function tryPickup(player: Entity): boolean
	if carryingByPlayer[player] ~= nil then
		print(string.format("[GlassTide] Pickup ignored: %s is already carrying %s", player.Name, carryingByPlayer[player]))
		return false
	end
	local char = getCharacterEntity(player)
	if not char or not char.Position then
		print(string.format("[GlassTide] Pickup failed: %s has no live Avatar character", player.Name))
		return false
	end
	local nearest, closestDist = findNearestAvailableRelic(char.Position, TideConfig.QUARTZ_CORE.PickupRange)
	if not nearest then
		local distStr = if closestDist ~= nil then string.format("%.2f", closestDist) else "none"
		print(string.format(
			"[GlassTide] Pickup failed for %s: no relic within %.1f units (closest=%s)",
			player.Name,
			TideConfig.QUARTZ_CORE.PickupRange,
			distStr
		))
		return false
	end

	nearest.carrier = player
	carryingByPlayer[player] = nearest.name
	attachCarriedToAvatar(nearest.entity, char, nearest.spec)
	nearest.entity.Visible = true

	applyCarrySpeed(player, true, nearest.spec)
	print(string.format(
		"[GlassTide] Pickup SUCCESS: %s picked up %s (+%d shards, dist=%.2f)",
		player.Name,
		nearest.name,
		nearest.spec.value,
		closestDist or 0
	))
	sendLootState(player, true)
	return true
end

local function broadcastPortalLockState(announceUnlock: boolean?)
	local delivered = 0
	local required = #TideConfig.RELIC_SPECS
	for _, rec in relics do
		if rec.delivered then
			delivered += 1
		end
	end
	local unlocked = (required > 0 and delivered >= required)
	if unlocked ~= StageFlow.IsPortalUnlocked() then
		StageFlow.SetPortalUnlocked(unlocked, announceUnlock == true)
	end
	Net.SendAll(TideConfig.Net.PortalLockState, {
		unlocked = unlocked,
		delivered = delivered,
		required = required,
	})
end

local function deliverRelic(player: Entity, rec: RelicRecord)
	carryingByPlayer[player] = nil
	applyCarrySpeed(player, false, nil)

	rec.carrier = nil
	rec.delivered = true
	if rec.entity:IsAlive() then
		detachCarriedToWorld(rec, Vector3.new(rec.spawnPos.X, -50, rec.spawnPos.Z), rec.spawnRot)
		rec.entity.Visible = false
	end

	-- Portal unlocks ONLY when ALL Stage 1 relics are delivered to DockDeliveryPad!
	broadcastPortalLockState(true)

	local reward, nextShards, totalExt = MatchFlow.OnRelicDelivered(player, rec.spec)

	print(string.format(
		"[GlassTide] DELIVERY: %s delivered %s (+%d shards, total=%d, extractions=%d)",
		player.Name,
		rec.name,
		reward,
		nextShards,
		totalExt
	))

	Net.SendTo(player, TideConfig.Net.Alert, {
		text = string.format("+%d GLASS SHARDS — %s EXTRACTED", reward, rec.spec.displayName),
		kind = "extract",
	})
	sendLootState(player, true)
end

function LootCarry.RespawnAllRelics()
	for player, _ in table.clone(carryingByPlayer) do
		applyCarrySpeed(player, false, nil)
	end
	table.clear(carryingByPlayer)

	for _, rec in relics do
		rec.carrier = nil
		rec.sentinelId = nil
		rec.delivered = false
		rec.restPos = rec.spawnPos
		if rec.entity:IsAlive() then
			detachCarriedToWorld(rec, rec.spawnPos, rec.spawnRot)
			rec.entity.Visible = true
		end
	end

	StageFlow.SetPortalUnlocked(false, false)
	broadcastPortalLockState(false)
	print(string.format("[GlassTide] All %d relics respawned for new EBB cycle (portal chained & locked)", #TideConfig.RELIC_SPECS))
	for _, player in Players.All() do
		sendLootState(player, true)
	end
end

function LootCarry.ForceDropAll()
	for player in table.clone(carryingByPlayer) do
		LootCarry.ForceDrop(player)
	end
end

function LootCarry.GetShards(player: Entity): number
	return PlayerData.GetShards(player)
end

function LootCarry.Init()
	if started then
		return
	end
	started = true

	registerRelics()
	StageFlow.SetPortalUnlocked(false, false)
	broadcastPortalLockState(false)

	Component.User.Added:Connect(function(player: Entity)
		task.spawn(function()
			task.wait(0.6)
			if player:IsAlive() then
				broadcastPortalLockState(false)
			end
		end)
	end)

	-- Disconnect while carrying: cleanly return relic to world so teammates can still grab it
	Component.User.Removed:Connect(function(player: Entity)
		local relicName = carryingByPlayer[player]
		if relicName then
			local rec = relics[relicName]
			carryingByPlayer[player] = nil
			baseWalkSpeedByPlayer[player] = nil
			if rec then
				rec.carrier = nil
				if rec.entity:IsAlive() then
					local curPos = rec.entity.Position or rec.spawnPos
					if curPos.Y < -10 then
						rec.restPos = rec.spawnPos
					else
						rec.restPos = curPos
					end
					detachCarriedToWorld(rec, rec.restPos, rec.spawnRot)
					rec.entity.Visible = true
				end
				print(string.format("[GlassTide] Disconnect while carrying: %s returned %s to world at %s",
					player.Name, rec.name, tostring(rec.restPos)))
			end
		end
	end)

	Net.On(TideConfig.Net.Interact, function(player: Entity, data)
		if not MatchFlow.CanUseGameplayInputs(player) then
			return
		end
		local char = getCharacterEntity(player)
		local posStr = if char and char.Position
			then string.format("(%.1f, %.1f, %.1f)", char.Position.X, char.Position.Y, char.Position.Z)
			else "nil"
		print(string.format("[GlassTide] Interact received from %s (action=%s, avatarPos=%s)", player.Name, tostring(data.action), posStr))

		if data.action == "drop" then
			LootCarry.DropRelic(player, nil)
		elseif data.action == "beacon" then
			Beacons.TryIgniteNearest(player)
		else
			if carryingByPlayer[player] ~= nil then
				LootCarry.DropRelic(player, nil)
			elseif not tryPickup(player) then
				Beacons.TryIgniteNearest(player)
			end
		end
	end)

	task.spawn(function()
		local elapsed = 0
		while true do
			local dt = task.wait(0.02)
			if dt <= 0 then
				continue
			end
			elapsed += dt

			-- Gentle hover/bob & slow rotation on uncarried relics + D13 out-of-bounds rescue (Y < -10)
			for _, rec in relics do
				if not rec.delivered and rec.carrier == nil and rec.sentinelId == nil and rec.entity:IsAlive() then
					if rec.restPos.Y < -10 then
						rec.restPos = rec.spawnPos
						print(string.format("[GlassTide] D13 OOB rescue: %s returned to pedestal", rec.name))
					end
					local bobY = math.sin(elapsed * 2.1 + rec.phaseOffset) * 0.30
					local yawDeg = (elapsed * 32 + rec.phaseOffset * 57) % 360
					local tilt = if rec.spec.tier == "BrassAstrolabe" then 10 else 6
					rec.entity.Position = Vector3.new(rec.restPos.X, rec.restPos.Y + bobY, rec.restPos.Z)
					rec.entity.Rotation = Rotation.fromEuler(Vector3.new(tilt, yawDeg, tilt * 0.6))
				end
			end

			-- Carried relics inherit player.Avatar transform natively (0.0000u lag!); check delivery pad!
			for player, relicName in table.clone(carryingByPlayer) do
				local char = getCharacterEntity(player)
				local rec = relics[relicName]
				if not char or not char.Position then
					if rec then
						rec.carrier = nil
						if rec.entity:IsAlive() then
							detachCarriedToWorld(rec, rec.spawnPos, rec.spawnRot)
						end
					end
					carryingByPlayer[player] = nil
					baseWalkSpeedByPlayer[player] = nil
				elseif rec and rec.entity:IsAlive() then
					if isOnDeliveryPad(char.Position) then
						deliverRelic(player, rec)
					end
				end
			end

			-- Refresh HUD prompts/state for connected players
			for _, player in Players.All() do
				if player:IsAlive() then
					sendLootState(player, false)
				end
			end
		end
	end)
end

LootCarry.Init()

return LootCarry
