--!strict
-- Glass Tide (v1.2.0) — Stage 2: The Obsidian Cavern Full Gameplay Loop.
--   1. Auto-grants Mining Pickaxe on entering STAGE_2 (Left-Click or [E] near Wall Crystals).
--   2. Break CavernWallCrystal_1..6 (3 hits each) -> carry Raw Crystal -> deposit into CavernMinecart (0/5 -> 5/5).
--   3. Heat 5/5 crystals in CavernSmelter (4s molten orange-amber lava + roaring furnace SFX).
--   4. Pour molten lava into CavernMoldVessel (3s steam cool) -> forge & carry CavernDoorKey.
--   5. Unlock CavernExitGate -> gate slides open + ALL 3 Shadow Stalkers enter UNSTOPPABLE ENRAGED_CHASE!
--   6. Sprint/Grapple down 200-unit CavernEscapeCorridor -> step into White Exit Light (Stage2ExitLight)
--      -> StageFlow.EnterStage3({ player }) (+250 Shards saved to CloudStore + Stage 2 Cleared screen).

local TideConfig = require("../shared/TideConfig")
local StageFlow = require("./StageFlow.server")
local Stage2Stalkers = require("./Stage2Stalkers.server")
local Tools = require("./Tools.server")

local Stage2Cavern = {}

export type Stage2Phase =
	"MINE_CRYSTALS"
	| "SMELT_CRYSTALS"
	| "SMELTING"
	| "POUR_MOLD"
	| "COOLING_MOLD"
	| "UNLOCK_GATE"
	| "ESCAPE_CHASE"
	| "CLEARED"

type WallCrystalRec = {
	name: string,
	entity: Entity,
	origSize: Vector3,
	origPos: Vector3,
	childOrigSizes: { [Entity]: Vector3 },
	childOrigLocalPos: { [Entity]: Vector3 },
	hitsLeft: number,
	broken: boolean,
}

type CarryItemRec = {
	kind: "RawCrystal" | "DoorKey",
	entity: Entity,
}

local started = false
local phase: Stage2Phase = "MINE_CRYSTALS"
local lightCycle: "CAVERN_LIT" | "CAVERN_BLACKOUT" = "CAVERN_LIT"
local lightTimer = TideConfig.STAGE2_LIT_SECONDS
local cartCount = 0
local phaseProgress = 0.0
local gateOpen = false
local gateClosedPos = Vector3.new(4000, 8.1, 70)
local keySpawnPos = Vector3.new(3996, 4.8, 50)
local sprintingByPlayer: { [Entity]: boolean } = {}
type StaminaRec = {
	value: number,
	wantsSprint: boolean,
	isSprinting: boolean,
	exhausted: boolean,
	regenDelay: number,
	lastPos: Vector3?,
	lastSentKey: string,
}
local staminaByPlayer: { [Entity]: StaminaRec } = {}
local stage1SprintSavedSpeed: { [Entity]: { base: number, applied: number } } = {}

local function getOrCreateStamina(player: Entity): StaminaRec
	local rec = staminaByPlayer[player]
	if not rec then
		local created: StaminaRec = {
			value = TideConfig.STAMINA_MAX,
			wantsSprint = false,
			isSprinting = false,
			exhausted = false,
			regenDelay = 0.0,
			lastPos = nil,
			lastSentKey = "",
		}
		rec = created
		staminaByPlayer[player] = created
	end
	return rec :: StaminaRec
end

local function pushStamina(player: Entity, rec: StaminaRec, infinite: boolean, force: boolean?)
	local key = string.format("%d|%s|%s|%s", math.floor(rec.value + 0.5), tostring(rec.isSprinting), tostring(rec.exhausted), tostring(infinite))
	if not force and rec.lastSentKey == key then
		return
	end
	rec.lastSentKey = key
	Net.SendTo(player, TideConfig.Net.StaminaState, {
		stamina = rec.value,
		maxStamina = TideConfig.STAMINA_MAX,
		sprinting = rec.isSprinting,
		exhausted = rec.exhausted,
		infinite = infinite,
	})
end

local function setStage1SprintSpeed(player: Entity, active: boolean)
	local av = player.Avatar
	if not av or not av:IsAlive() or av.Locomotion == nil or StageFlow.IsPlayerDead(player) then
		stage1SprintSavedSpeed[player] = nil
		return
	end
	local curSpd = av.Locomotion.WalkSpeed or 16.0
	if active then
		if curSpd <= 0.1 then
			return -- respect shop lock
		end
		local prev = stage1SprintSavedSpeed[player]
		if prev == nil then
			local applied = curSpd * TideConfig.SPRINT_SPEED_MULT
			stage1SprintSavedSpeed[player] = { base = curSpd, applied = applied }
			av.Locomotion = { WalkSpeed = applied }
		end
	else
		local prev = stage1SprintSavedSpeed[player]
		stage1SprintSavedSpeed[player] = nil
		if prev ~= nil then
			-- Restore base only if carry/shock didn't already override WalkSpeed underneath
			if math.abs(curSpd - prev.applied) < 0.25 then
				av.Locomotion = { WalkSpeed = prev.base }
			end
		end
	end
end
local wallCrystalLights: { Entity } = {}
local gateLockSealEnt: Entity? = nil
local gateLockLightEnt: Entity? = nil

local wallCrystals: { WallCrystalRec } = {}
local cartSlots: { Entity } = {}
local torchFlames: { Entity } = {}
local torchLights: { Entity } = {}
local pickaxeByPlayer: { [Entity]: Entity } = {}
local carryingByPlayer: { [Entity]: CarryItemRec } = {}
local worldRawCrystals: { Entity } = {}
local escapedPlayers: { [Entity]: boolean } = {}
local onPickaxeSwingCb: ((player: Entity) -> ())? = nil

local minecartEnt: Entity? = nil
local smelterEnt: Entity? = nil
local smelterLavaEnt: Entity? = nil
local smelterLightEnt: Entity? = nil
local moldEnt: Entity? = nil
local moldLavaEnt: Entity? = nil
local moldLightEnt: Entity? = nil
local doorKeyEnt: Entity? = nil
local exitGateEnt: Entity? = nil
local exitLightEnt: Entity? = nil

local LAVA_DIM = Color.new(0.24, 0.10, 0.06)
local LAVA_HOT = Color.fromRGB(255, 118, 22)
local CYAN_COOLED = Color.fromRGB(56, 217, 200)
local BRASS_COLOR = Color.new(0.78, 0.56, 0.24)
local WOOD_COLOR = Color.new(0.36, 0.24, 0.14)
local IRON_COLOR = Color.new(0.24, 0.28, 0.34)

function Stage2Cavern.BindSwingCallback(cb: (player: Entity) -> ())
	onPickaxeSwingCb = cb
end

function Stage2Cavern.IsPlayerCarrying(player: Entity): boolean
	return carryingByPlayer[player] ~= nil
end

local function distance3(a: Vector3, b: Vector3): number
	local dx = a.X - b.X
	local dy = a.Y - b.Y
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function stripPhysics(ent: Entity)
	if ent.Collider ~= nil then
		ent:Remove(Component.Collider)
	end
	if ent.Body ~= nil then
		ent:Remove(Component.Body)
	end
end

local function setTreeVisible(root: Entity?, vis: boolean)
	if not root or not root:IsAlive() then
		return
	end
	root.Visible = vis
	for _, d in root:Descendants() do
		if d:IsAlive() and d.Shape ~= nil then
			d.Visible = vis
		end
	end
end

local function sendStage2SFX(sfx: string, pos: Vector3?)
	for _, p in StageFlow.GetStage2Players() do
		Net.SendTo(p, TideConfig.Net.Stage2SFX, {
			sfx = sfx,
			x = if pos then pos.X else 0,
			y = if pos then pos.Y else 0,
			z = if pos then pos.Z else 0,
			hasPos = pos ~= nil,
		})
	end
end

local function getObjectiveText(player: Entity): string
	local carry = carryingByPlayer[player]
	if phase == "MINE_CRYSTALS" then
		if carry and carry.kind == "RawCrystal" then
			return string.format("DEPOSIT CRYSTAL IN MINECART [E] (%d / %d)", cartCount, TideConfig.STAGE2_CRYSTALS_REQUIRED)
		end
		return string.format("MINE WALL CRYSTALS & LOAD MINECART (%d / %d)", cartCount, TideConfig.STAGE2_CRYSTALS_REQUIRED)
	elseif phase == "SMELT_CRYSTALS" then
		return "HEAT CRYSTALS IN THE SMELTER [E]"
	elseif phase == "SMELTING" then
		return string.format("SMELTING INTO MOLTEN LAVA... %d%%", math.floor(phaseProgress * 100 + 0.5))
	elseif phase == "POUR_MOLD" then
		return "POUR MOLTEN LAVA INTO THE MOLD VESSEL [E]"
	elseif phase == "COOLING_MOLD" then
		return string.format("COOLING KEY CRYSTAL IN MOLD... %d%%", math.floor(phaseProgress * 100 + 0.5))
	elseif phase == "UNLOCK_GATE" then
		if carry and carry.kind == "DoorKey" then
			return "UNLOCK THE CAVERN GATE WITH THE KEY CRYSTAL [E]"
		end
		return "PICK UP THE FORGED KEY CRYSTAL AT THE MOLD [E]"
	elseif phase == "ESCAPE_CHASE" then
		return "CAN'T STOP THEM — SPRINT [SHIFT] TO THE WHITE LIGHT!"
	else
		return "STAGE 2 CLEARED"
	end
end

local function broadcastStage2State()
	local chase = (phase == "ESCAPE_CHASE")
	for _, p in StageFlow.GetStage2Players() do
		local carry = carryingByPlayer[p]
		Net.SendTo(p, TideConfig.Net.Stage2State, {
			phase = phase,
			cartCount = cartCount,
			cartRequired = TideConfig.STAGE2_CRYSTALS_REQUIRED,
			carryingKind = if carry then carry.kind else "",
			objective = getObjectiveText(p),
			chaseActive = chase,
			toolsLocked = chase,
			lightCycle = lightCycle,
			lightRemaining = math.max(0, lightTimer),
			progress = phaseProgress,
		})
	end
end

local TORCH_FLAME_COL = Color.new(1.0, 0.62, 0.20)

local function applyTorchVisuals(lit: boolean, clock: number)
	for idx, fl in torchFlames do
		if fl:IsAlive() then
			fl.Visible = lit
		end
		local lt = torchLights[idx]
		if lt and lt:IsAlive() then
			if lit then
				local flick = 0.88 + 0.12 * math.sin(clock * 9.0 + idx * 1.3)
				lt.Light = { LightColor = TORCH_FLAME_COL, Intensity = 68.0 * flick, Range = 24 }
			else
				lt.Light = { LightColor = TORCH_FLAME_COL, Intensity = 0.0, Range = 24 }
			end
		end
	end
end

function Stage2Cavern.SetLightCycle(nextCycle: "CAVERN_LIT" | "CAVERN_BLACKOUT")
	lightCycle = nextCycle
	lightTimer = if nextCycle == "CAVERN_LIT" then TideConfig.STAGE2_LIT_SECONDS else TideConfig.STAGE2_BLACKOUT_SECONDS
	local isLit = (nextCycle == "CAVERN_LIT")
	applyTorchVisuals(isLit, os.clock())
	Stage2Stalkers.SetBlackoutActive(not isLit)
	for _, p in StageFlow.GetStage2Players() do
		Net.SendTo(p, TideConfig.Net.Alert, {
			text = if isLit
				then "TORCHES RELIT — SHADOWS RETREAT INTO THE VOID"
				else "CAVERN BLACKOUT! HIDE BEHIND CRATES & KILL YOUR LIGHT [F]",
			kind = if isLit then "info" else "bell3",
		})
	end
	broadcastStage2State()
	print(string.format("[GlassTide] Stage2 light cycle -> %s (%.0fs)", nextCycle, lightTimer))
end

function Stage2Cavern.GetLightCycle(): string
	return lightCycle
end

-- Equip compact Mining Pickaxe on player's Right Arm (non-anchored, zero collider, ShadowOff)
local function destroyPickaxe(player: Entity)
	local pk = pickaxeByPlayer[player]
	if pk and pk:IsAlive() then
		pk:Destroy()
	end
	pickaxeByPlayer[player] = nil
end

local function equipPickaxe(player: Entity)
	destroyPickaxe(player)
	local av = player.Avatar
	if not av or not av:IsAlive() then
		return
	end
	local rArm = av:FindDescendant("Right Arm")
	local parent = if rArm and rArm:IsAlive() then rArm else av
	local handle = World.Spawn({
		Name = "Stage2Pickaxe_" .. player.Name,
		Parent = parent,
		Shape = "Box",
		Size = Vector3.new(0.14, 1.55, 0.14),
		LocalPosition = Vector3.new(0.0, -0.95, -0.45),
		LocalRotation = Rotation.fromEuler(Vector3.new(75, 0, 0)),
		ShadowOff = true,
		Color = WOOD_COLOR,
		Material = "DockTimber",
	})
	stripPhysics(handle)

	local headCenter = World.Spawn({
		Name = "PickaxeHeadCenter",
		Parent = handle,
		Shape = "Box",
		Size = Vector3.new(0.24, 0.24, 0.95),
		LocalPosition = Vector3.new(0, 0.68, 0),
		LocalRotation = Rotation.Identity,
		ShadowOff = true,
		Color = IRON_COLOR,
		Material = "WeatheredBrassMoving",
	})
	stripPhysics(headCenter)

	local tipF = World.Spawn({
		Name = "PickaxeTipFront",
		Parent = handle,
		Shape = "Box",
		Size = Vector3.new(0.16, 0.16, 0.45),
		LocalPosition = Vector3.new(0, 0.60, -0.58),
		LocalRotation = Rotation.fromEuler(Vector3.new(-22, 0, 0)),
		ShadowOff = true,
		Color = BRASS_COLOR,
		Material = "WeatheredBrassMoving",
	})
	stripPhysics(tipF)

	local tipB = World.Spawn({
		Name = "PickaxeTipBack",
		Parent = handle,
		Shape = "Box",
		Size = Vector3.new(0.16, 0.16, 0.40),
		LocalPosition = Vector3.new(0, 0.62, 0.54),
		LocalRotation = Rotation.fromEuler(Vector3.new(20, 0, 0)),
		ShadowOff = true,
		Color = BRASS_COLOR,
		Material = "WeatheredBrassMoving",
	})
	stripPhysics(tipB)

	pickaxeByPlayer[player] = handle
	print(string.format("[GlassTide] Stage2 Mining Pickaxe equipped on %s.Right Arm (badColliders=0)", player.Name))
end

local function updatePickaxeVisibility(player: Entity)
	local pk = pickaxeByPlayer[player]
	if pk and pk:IsAlive() then
		setTreeVisible(pk, carryingByPlayer[player] == nil)
	end
end

local function attachStage2CarryToAvatar(ent: Entity, av: Entity)
	local function prep(part: Entity)
		if not part:IsAlive() then return end
		if part.Collider ~= nil then part:Remove(Component.Collider) end
		if part.Body ~= nil then part:Remove(Component.Body) end
		if part.Anchored ~= nil then part.Anchored = false end
		if part.Shape ~= nil then part.ShadowOff = true end
	end
	prep(ent)
	for _, d in ent:Descendants() do prep(d) end
	ent.Parent = av
	ent.LocalPosition = Vector3.new(0, 0.18, -1.46)
	ent.LocalRotation = Rotation.Identity
end

local function detachStage2CarryToWorld(ent: Entity, pos: Vector3)
	if not ent:IsAlive() then return end
	local s2 = World.FindDescendant(TideConfig.STAGE2_REALM_NAME)
	if s2 and s2:IsAlive() then
		ent.Parent = s2
	end
	if ent.Shape ~= nil then
		ent.Anchored = true
		ent.Trigger = true
	end
	for _, d in ent:Descendants() do
		if d:IsAlive() and d.Shape ~= nil then
			d.Anchored = true
			d.Trigger = true
		end
	end
	ent.Position = pos
	ent.Rotation = Rotation.Identity
end

local function spawnCarriedRawCrystal(av: Entity): Entity
	local chunk = World.Spawn({
		Name = "Stage2RawCrystal",
		Parent = av,
		Shape = "Box",
		Size = Vector3.new(0.65, 1.50, 0.65),
		LocalPosition = Vector3.new(0, 0.18, -1.46),
		LocalRotation = Rotation.Identity,
		ShadowOff = true,
		Color = CYAN_COOLED,
		Material = "QuartzCoreSolid",
	})
	stripPhysics(chunk)
	table.insert(worldRawCrystals, chunk)
	return chunk
end

local function applyStage2MoveSpeed(player: Entity)
	local av = player.Avatar
	if not av or not av:IsAlive() or av.Locomotion == nil then
		return
	end
	local carrying = carryingByPlayer[player] ~= nil
	local sprinting = sprintingByPlayer[player] == true
	local base = if carrying then 13.8 else TideConfig.STAGE2_WALK_SPEED
	local speed = if sprinting then (base * (TideConfig.STAGE2_SPRINT_SPEED / TideConfig.STAGE2_WALK_SPEED)) else base
	av.Locomotion = { WalkSpeed = speed, JumpPower = TideConfig.STAGE2_JUMP_POWER }
end

function Stage2Cavern.ForceDrop(player: Entity): boolean
	local rec = carryingByPlayer[player]
	if not rec then
		return false
	end
	carryingByPlayer[player] = nil
	local av = player.Avatar
	local dropPos = if av and av:IsAlive() and av.Position
		then Vector3.new(av.Position.X, math.max(1.2, av.Position.Y - 1.2), av.Position.Z)
		else Vector3.new(4000, 1.5, 0)

	if rec.entity and rec.entity:IsAlive() then
		detachStage2CarryToWorld(rec.entity, dropPos)
		setTreeVisible(rec.entity, true)
	end
	local av = player.Avatar
	if av and av:IsAlive() and av.Locomotion ~= nil then
		applyStage2MoveSpeed(player)
	end
	updatePickaxeVisibility(player)
	broadcastStage2State()
	print(string.format("[GlassTide] Stage2: %s dropped %s at (%.1f, %.1f, %.1f)", player.Name, rec.kind, dropPos.X, dropPos.Y, dropPos.Z))
	return true
end

local function setCarryItem(player: Entity, kind: "RawCrystal" | "DoorKey", ent: Entity)
	carryingByPlayer[player] = { kind = kind, entity = ent }
	local av = player.Avatar
	if av and av:IsAlive() then
		attachStage2CarryToAvatar(ent, av)
		applyStage2MoveSpeed(player)
	end
	updatePickaxeVisibility(player)
	broadcastStage2State()
end

local function startSmelting()
	if phase ~= "SMELT_CRYSTALS" then
		return
	end
	phase = "SMELTING"
	phaseProgress = 0.0
	-- Minecart VISIBLY EMPTIES the instant smelting begins!
	for _, slot in cartSlots do
		if slot:IsAlive() then
			slot.Visible = false
		end
	end
	sendStage2SFX("smelter_lava", if smelterEnt then smelterEnt.Position else nil)
	if smelterLavaEnt and smelterLavaEnt:IsAlive() then
		smelterLavaEnt.Material = "MoltenLava"
		smelterLavaEnt.Color = LAVA_HOT
	end
	if smelterLightEnt and smelterLightEnt:IsAlive() then
		smelterLightEnt.Light = { LightColor = LAVA_HOT, Intensity = 260, Range = 32 }
	end
	for _, p in StageFlow.GetStage2Players() do
		Net.SendTo(p, TideConfig.Net.Alert, { text = "MINECART EMPTIED — SMELTING INTO MOLTEN LAVA...", kind = "bell1" })
	end
	broadcastStage2State()
	print("[GlassTide] Stage2: CavernMinecart emptied (10/10 crystal meshes hidden) -> CavernSmelter melting (4.0s)")

	task.spawn(function()
		local elapsed = 0.0
		local dur = TideConfig.STAGE2_SMELT_SECONDS
		while elapsed < dur and phase == "SMELTING" do
			local dt = task.wait(0.1)
			elapsed += dt
			phaseProgress = math.clamp(elapsed / dur, 0, 1)
			local sLava = smelterLavaEnt
			if sLava and sLava:IsAlive() then
				sLava.Position = Vector3.new(3984, 2.2 + 1.35 * phaseProgress, 49.4)
				sLava.Size = Vector3.new(5.0, 0.6 + 1.8 * phaseProgress, 4.4)
			end
			local sLight = smelterLightEnt
			if sLight and sLight:IsAlive() then
				local flick = 0.85 + 0.15 * math.sin(elapsed * 14)
				sLight.Light = { LightColor = LAVA_HOT, Intensity = 280 * flick, Range = 34 }
			end
			broadcastStage2State()
		end
		if phase == "SMELTING" then
			phase = "POUR_MOLD"
			phaseProgress = 1.0
			for _, p in StageFlow.GetStage2Players() do
				Net.SendTo(p, TideConfig.Net.Alert, { text = "MOLTEN LAVA READY — POUR INTO MOLD VESSEL [E]", kind = "extract" })
			end
			broadcastStage2State()
			print("[GlassTide] Stage2: Molten lava ready! Phase -> POUR_MOLD")
		end
	end)
end

local function startPourMold()
	if phase ~= "POUR_MOLD" then
		return
	end
	phase = "COOLING_MOLD"
	phaseProgress = 0.0
	sendStage2SFX("mold_cool", if moldEnt then moldEnt.Position else nil)
	if moldLavaEnt and moldLavaEnt:IsAlive() then
		moldLavaEnt.Material = "MoltenLava"
		moldLavaEnt.Color = LAVA_HOT
	end
	if moldLightEnt and moldLightEnt:IsAlive() then
		moldLightEnt.Light = { LightColor = LAVA_HOT, Intensity = 220, Range = 26 }
	end
	for _, p in StageFlow.GetStage2Players() do
		Net.SendTo(p, TideConfig.Net.Alert, { text = "POURING LAVA INTO MOLD — COOLING KEY CRYSTAL...", kind = "bell1" })
	end
	broadcastStage2State()
	print("[GlassTide] Stage2: Molten lava poured into CavernMoldVessel (cooling 3.0s)")

	task.spawn(function()
		local elapsed = 0.0
		local dur = TideConfig.STAGE2_COOL_SECONDS
		while elapsed < dur and phase == "COOLING_MOLD" do
			local dt = task.wait(0.1)
			elapsed += dt
			phaseProgress = math.clamp(elapsed / dur, 0, 1)
			broadcastStage2State()
		end
		if phase == "COOLING_MOLD" then
			phase = "UNLOCK_GATE"
			phaseProgress = 1.0
			local mLava = moldLavaEnt
			if mLava and mLava:IsAlive() then
				mLava.Material = "QuartzCoreSolid"
				mLava.Color = CYAN_COOLED
			end
			local mLight = moldLightEnt
			if mLight and mLight:IsAlive() then
				mLight.Light = { LightColor = CYAN_COOLED, Intensity = 140, Range = 22 }
			end
			local dKey = doorKeyEnt
			if dKey and dKey:IsAlive() then
				dKey.Position = keySpawnPos
				setTreeVisible(dKey, true)
			end
			for _, p in StageFlow.GetStage2Players() do
				Net.SendTo(p, TideConfig.Net.Alert, { text = "KEY CRYSTAL FORGED! TAKE IT TO THE CAVERN GATE [E]", kind = "extract" })
			end
			broadcastStage2State()
			print("[GlassTide] Stage2: CavernDoorKey forged & spawned on CavernMoldVessel! Phase -> UNLOCK_GATE")
		end
	end)
end

local function unlockCavernGate(player: Entity)
	if gateOpen or phase ~= "UNLOCK_GATE" then
		return
	end
	local carry = carryingByPlayer[player]
	if not carry or carry.kind ~= "DoorKey" then
		return
	end
	carryingByPlayer[player] = nil
	detachStage2CarryToWorld(carry.entity, keySpawnPos)
	setTreeVisible(carry.entity, false)
	local av = player.Avatar
	if av and av:IsAlive() and av.Locomotion ~= nil then
		av.Locomotion = { WalkSpeed = 16 }
	end
	updatePickaxeVisibility(player)

	gateOpen = true
	phase = "ESCAPE_CHASE"
	phaseProgress = 0.0
	lightCycle = "CAVERN_BLACKOUT"
	sendStage2SFX("gate_open", gateClosedPos)

	-- Hide red lock barrier seal & shut ALL cavern/corridor lights OFF for pure terror chase!
	if gateLockSealEnt and gateLockSealEnt:IsAlive() then
		gateLockSealEnt.Visible = false
	end
	if gateLockLightEnt and gateLockLightEnt:IsAlive() then
		gateLockLightEnt.Light = { LightColor = Color.new(1, 0, 0), Intensity = 0, Range = 16 }
	end
	applyTorchVisuals(false, os.clock())
	for _, wl in wallCrystalLights do
		if wl:IsAlive() then
			wl.Light = { LightColor = CYAN_COOLED, Intensity = 0, Range = 7.5 }
		end
	end
	if smelterLightEnt and smelterLightEnt:IsAlive() then
		smelterLightEnt.Light = { LightColor = LAVA_HOT, Intensity = 0, Range = 18 }
	end
	if moldLightEnt and moldLightEnt:IsAlive() then
		moldLightEnt.Light = { LightColor = CYAN_COOLED, Intensity = 0, Range = 18 }
	end

	-- Slide gate upward cleanly and remove solid blocking Collider!
	local gate = exitGateEnt
	if gate and gate:IsAlive() then
		if gate.Collider ~= nil then
			gate:Remove(Component.Collider)
		end
		task.spawn(function()
			local t = 0.0
			while t < 1.6 and gate:IsAlive() do
				t += task.wait(0.033)
				local k = math.clamp(t / 1.6, 0, 1)
				local ease = k * k * (3 - 2 * k)
				gate.Position = Vector3.new(gateClosedPos.X, gateClosedPos.Y + 15.0 * ease, gateClosedPos.Z)
			end
		end)
	end

	-- Disable [R] Pulse for ALL Stage 2 players during the Final Chase; [F] Headlamp stays enabled (no freeze/stun/overheat)!
	-- v1.4.3: Instantly refill stamina to 100 and ENABLE INFINITE ADRENALINE SPRINT for the 400u corridor chase!
	for _, p in StageFlow.GetStage2Players() do
		local st = getOrCreateStamina(p)
		st.value = TideConfig.STAMINA_MAX
		st.exhausted = false
		st.regenDelay = 0.0
		st.isSprinting = st.wantsSprint
		sprintingByPlayer[p] = st.isSprinting
		applyStage2MoveSpeed(p)
		pushStamina(p, st, true, true)
		Tools.SetToolsLocked(p, true)
		Net.SendTo(p, TideConfig.Net.Alert, {
			text = "THE SHADOWS CANNOT BE STOPPED — RUN [SHIFT]!",
			kind = "bell3",
		})
	end

	-- Awaken ALL 3 Shadow Stalkers into UNSTOPPABLE ENRAGED_CHASE!
	Stage2Stalkers.TriggerEnragedChase()
	broadcastStage2State()
	print(string.format("[GlassTide] Stage2: %s unlocked CavernExitGate! [F] HEADLAMP ENABLED (NO STUN/OVERHEAT), [R] PULSE LOCKED -> ESCAPE_CHASE down 400u corridor!", player.Name))
end

local function tryMineCrystal(player: Entity): boolean
	if phase ~= "MINE_CRYSTALS" or carryingByPlayer[player] ~= nil then
		return false
	end
	local av = player.Avatar
	if not av or not av:IsAlive() or not av.Position then
		return false
	end
	local pos = av.Position
	local nearest: WallCrystalRec? = nil
	local bestDist = 9.8
	for _, rec in wallCrystals do
		if not rec.broken and rec.entity:IsAlive() and rec.entity.Position then
			local d = distance3(pos, rec.entity.Position)
			if d < bestDist then
				bestDist = d
				nearest = rec
			end
		end
	end
	if not nearest then
		return false
	end

	local swingCb = onPickaxeSwingCb
	if swingCb then
		swingCb(player)
	end
	nearest.hitsLeft -= 1
	sendStage2SFX("pickaxe_hit", nearest.origPos)

	if nearest.hitsLeft > 0 then
		local ratio = 0.62 + 0.38 * (nearest.hitsLeft / TideConfig.STAGE2_CRYSTAL_HITS)
		nearest.entity.Size = Vector3.new(nearest.origSize.X * ratio, nearest.origSize.Y * ratio, nearest.origSize.Z * ratio)
		for child, cSz in nearest.childOrigSizes do
			if child:IsAlive() then
				child.Size = Vector3.new(cSz.X * ratio, cSz.Y * ratio, cSz.Z * ratio)
			end
		end
		print(string.format("[GlassTide] Stage2: %s mined %s (hitsLeft=%d)", player.Name, nearest.name, nearest.hitsLeft))
	else
		nearest.broken = true
		setTreeVisible(nearest.entity, false)
		local suffix = string.match(nearest.name, "%d+$") or ""
		local light = nearest.entity:FindDescendant("WallCrystalLight_" .. suffix)
		if light and light:IsAlive() then
			light.Light = { LightColor = CYAN_COOLED, Intensity = 0, Range = 8 }
		end
		local chunk = spawnCarriedRawCrystal(av)
		setCarryItem(player, "RawCrystal", chunk)
		Net.SendTo(player, TideConfig.Net.Alert, {
			text = "CRYSTAL MINED — LOAD INTO MINECART [E]",
			kind = "info",
		})
		print(string.format("[GlassTide] Stage2: %s shattered %s -> carrying RawCrystal!", player.Name, nearest.name))
	end
	return true
end

local function tryStage2Interact(player: Entity)
	local av = player.Avatar
	if not av or not av:IsAlive() or not av.Position then
		return
	end
	local pos = av.Position
	local carry = carryingByPlayer[player]

	-- 1. Deposit RawCrystal into CavernMinecart
	if carry and carry.kind == "RawCrystal" then
		local cartPos = if minecartEnt and minecartEnt.Position then minecartEnt.Position else Vector3.new(4000, 1.5, 4)
		if distance3(pos, cartPos) <= 10.5 and phase == "MINE_CRYSTALS" then
			carryingByPlayer[player] = nil
			if carry.entity:IsAlive() then
				carry.entity:Destroy()
			end
			if av.Locomotion ~= nil then
				av.Locomotion = { WalkSpeed = 16 }
			end
			updatePickaxeVisibility(player)

			cartCount = math.min(TideConfig.STAGE2_CRYSTALS_REQUIRED, cartCount + 1)
			local slot = cartSlots[cartCount]
			if slot and slot:IsAlive() then
				slot.Visible = true
			end
			sendStage2SFX("relic_pickup", cartPos)
			print(string.format("[GlassTide] Stage2: %s loaded crystal into CavernMinecart (%d / %d)", player.Name, cartCount, TideConfig.STAGE2_CRYSTALS_REQUIRED))

			if cartCount >= TideConfig.STAGE2_CRYSTALS_REQUIRED then
				phase = "SMELT_CRYSTALS"
				for _, p in StageFlow.GetStage2Players() do
					Net.SendTo(p, TideConfig.Net.Alert, { text = "MINECART FULL (10/10) — HEAT CRYSTALS IN SMELTER [E]", kind = "extract" })
				end
			else
				Net.SendTo(player, TideConfig.Net.Alert, {
					text = string.format("MINECART LOADED (%d / %d)", cartCount, TideConfig.STAGE2_CRYSTALS_REQUIRED),
					kind = "extract",
				})
			end
			broadcastStage2State()
			return
		end
	end

	-- 2. Unlock CavernExitGate while carrying CavernDoorKey
	if carry and carry.kind == "DoorKey" and phase == "UNLOCK_GATE" then
		if distance3(pos, gateClosedPos) <= 11.0 then
			unlockCavernGate(player)
			return
		end
	end

	-- 3. Smelt 5/5 crystals at CavernSmelter
	if phase == "SMELT_CRYSTALS" then
		local sPos = if smelterEnt and smelterEnt.Position then smelterEnt.Position else Vector3.new(3986, 2, 28)
		if distance3(pos, sPos) <= 11.0 then
			startSmelting()
			return
		end
	end

	-- 4. Pour molten lava into CavernMoldVessel
	if phase == "POUR_MOLD" then
		local mPos = if moldEnt and moldEnt.Position then moldEnt.Position else Vector3.new(3994, 2, 28)
		if distance3(pos, mPos) <= 10.5 then
			startPourMold()
			return
		end
	end

	-- 5. Pick up forged CavernDoorKey
	if not carry and phase == "UNLOCK_GATE" and doorKeyEnt and doorKeyEnt:IsAlive() and doorKeyEnt.Visible then
		local kPos = doorKeyEnt.Position or keySpawnPos
		if distance3(pos, kPos) <= 10.0 then
			setCarryItem(player, "DoorKey", doorKeyEnt)
			sendStage2SFX("relic_pickup", kPos)
			Net.SendTo(player, TideConfig.Net.Alert, { text = "CARRYING KEY CRYSTAL — UNLOCK THE CAVERN GATE [E]", kind = "extract" })
			print(string.format("[GlassTide] Stage2: %s picked up CavernDoorKey!", player.Name))
			return
		end
	end

	-- 6. Pick up any dropped RawCrystal on the cavern floor
	if not carry and phase == "MINE_CRYSTALS" then
		for _, chunk in worldRawCrystals do
			if chunk:IsAlive() and chunk.Visible and chunk.Position then
				if distance3(pos, chunk.Position) <= 8.5 then
					setCarryItem(player, "RawCrystal", chunk)
					sendStage2SFX("relic_pickup", chunk.Position)
					return
				end
			end
		end
	end

	-- 7. Mine nearest wall crystal with Pickaxe via [E]
	if tryMineCrystal(player) then
		return
	end
end

function Stage2Cavern.GetPhase(): Stage2Phase
	return phase
end

function Stage2Cavern.GetCartCount(): number
	return cartCount
end

function Stage2Cavern.OnPlayerEntered(player: Entity)
	escapedPlayers[player] = nil
	sprintingByPlayer[player] = false
	stage1SprintSavedSpeed[player] = nil
	local st = getOrCreateStamina(player)
	st.value = TideConfig.STAMINA_MAX
	st.exhausted = false
	st.regenDelay = 0.0
	st.isSprinting = false
	st.wantsSprint = false
	st.lastPos = nil
	pushStamina(player, st, phase == "ESCAPE_CHASE", true)
	Tools.SetToolsLocked(player, phase == "ESCAPE_CHASE")
	applyStage2MoveSpeed(player)
	equipPickaxe(player)
	broadcastStage2State()
end

function Stage2Cavern.OnPlayerLeft(player: Entity)
	Stage2Cavern.ForceDrop(player)
	sprintingByPlayer[player] = nil
	stage1SprintSavedSpeed[player] = nil
	local st = getOrCreateStamina(player)
	st.value = TideConfig.STAMINA_MAX
	st.exhausted = false
	st.regenDelay = 0.0
	st.isSprinting = false
	st.wantsSprint = false
	st.lastPos = nil
	pushStamina(player, st, false, true)
	Tools.SetToolsLocked(player, false)
	local av = player.Avatar
	if av and av:IsAlive() and av.Locomotion ~= nil then
		av.Locomotion = { WalkSpeed = 16, JumpPower = TideConfig.STAGE1_DEFAULT_JUMP_POWER }
	end
	destroyPickaxe(player)
	escapedPlayers[player] = nil
end

function Stage2Cavern.GetStaminaInfo(player: Entity): string
	local st = getOrCreateStamina(player)
	local inf = StageFlow.IsInStage2(player) and phase == "ESCAPE_CHASE"
	return string.format("val=%.1f/%d sprinting=%s wants=%s exhausted=%s infinite=%s regenDelay=%.2f",
		st.value, TideConfig.STAMINA_MAX, tostring(st.isSprinting), tostring(st.wantsSprint), tostring(st.exhausted), tostring(inf), st.regenDelay)
end

function Stage2Cavern.DebugTriggerEscapeChase(player: Entity)
	if gateOpen then
		return
	end
	phase = "UNLOCK_GATE"
	local dKey = doorKeyEnt
	if dKey and dKey:IsAlive() then
		carryingByPlayer[player] = { kind = "DoorKey", entity = dKey }
	end
	unlockCavernGate(player)
end

function Stage2Cavern.DebugSetSprintIntent(player: Entity, wants: boolean)
	local st = getOrCreateStamina(player)
	st.wantsSprint = wants
end

function Stage2Cavern.Reset()
	phase = "MINE_CRYSTALS"
	lightCycle = "CAVERN_LIT"
	lightTimer = TideConfig.STAGE2_LIT_SECONDS
	cartCount = 0
	phaseProgress = 0.0
	gateOpen = false
	table.clear(carryingByPlayer)
	table.clear(escapedPlayers)
	applyTorchVisuals(true, os.clock())

	for _, chunk in worldRawCrystals do
		if chunk and chunk:IsAlive() then
			chunk:Destroy()
		end
	end
	table.clear(worldRawCrystals)

	for _, rec in wallCrystals do
		rec.hitsLeft = TideConfig.STAGE2_CRYSTAL_HITS
		rec.broken = false
		if rec.entity:IsAlive() then
			rec.entity.Size = rec.origSize
			rec.entity.Position = rec.origPos
			for child, cSz in rec.childOrigSizes do
				if child:IsAlive() then
					child.Size = cSz
				end
			end
			for child, cLp in rec.childOrigLocalPos do
				if child:IsAlive() then
					child.LocalPosition = cLp
				end
			end
			setTreeVisible(rec.entity, true)
			local suffix = string.match(rec.name, "%d+$") or ""
			local light = rec.entity:FindDescendant("WallCrystalLight_" .. suffix)
			if light and light:IsAlive() then
				light.Light = { LightColor = CYAN_COOLED, Intensity = 12, Range = 8 }
			end
		end
	end

	for _, slot in cartSlots do
		if slot:IsAlive() then
			slot.Visible = false
		end
	end

	if smelterLavaEnt and smelterLavaEnt:IsAlive() then
		smelterLavaEnt.Material = "WetObsidian"
		smelterLavaEnt.Color = LAVA_DIM
		smelterLavaEnt.Position = Vector3.new(3984, 2.2, 49.4)
		smelterLavaEnt.Size = Vector3.new(5.0, 0.6, 4.4)
	end
	if gateLockSealEnt and gateLockSealEnt:IsAlive() then
		gateLockSealEnt.Visible = true
	end
	if gateLockLightEnt and gateLockLightEnt:IsAlive() then
		gateLockLightEnt.Light = { LightColor = Color.new(1, 0.1, 0.12), Intensity = 42, Range = 16 }
	end
	for _, wl in wallCrystalLights do
		if wl:IsAlive() then
			wl.Light = { LightColor = CYAN_COOLED, Intensity = 10, Range = 7.5 }
		end
	end
	for _, p in StageFlow.GetStage2Players() do
		Tools.SetToolsLocked(p, false)
	end
	if smelterLightEnt and smelterLightEnt:IsAlive() then
		smelterLightEnt.Light = { LightColor = LAVA_HOT, Intensity = 16, Range = 18 }
	end
	if moldLavaEnt and moldLavaEnt:IsAlive() then
		moldLavaEnt.Material = "WetObsidian"
		moldLavaEnt.Color = Color.new(0.12, 0.14, 0.18)
	end
	if moldLightEnt and moldLightEnt:IsAlive() then
		moldLightEnt.Light = { LightColor = LAVA_HOT, Intensity = 0, Range = 18 }
	end
	if doorKeyEnt and doorKeyEnt:IsAlive() then
		detachStage2CarryToWorld(doorKeyEnt, keySpawnPos)
		setTreeVisible(doorKeyEnt, false)
	end
	if exitGateEnt and exitGateEnt:IsAlive() then
		exitGateEnt.Position = gateClosedPos
		if exitGateEnt.Collider == nil then
			exitGateEnt:Add(Component.Collider)
		end
	end

	Stage2Stalkers.Reset()
	print("[GlassTide] Stage2Cavern reset cleanly (6 crystals, 0/5 cart, smelter/mold/gate closed, Stalkers reset)")
end

function Stage2Cavern.Init()
	if started then
		return
	end
	started = true

	minecartEnt = World.FindDescendant("CavernMinecart")
	smelterEnt = World.FindDescendant("CavernSmelter")
	smelterLavaEnt = World.FindDescendant("SmelterLavaSurface")
	smelterLightEnt = World.FindDescendant("SmelterLavaLight")
	moldEnt = World.FindDescendant("CavernMoldVessel")
	moldLavaEnt = World.FindDescendant("MoldLavaPool")
	moldLightEnt = World.FindDescendant("MoldLight")
	doorKeyEnt = World.FindDescendant("CavernDoorKey")
	exitGateEnt = World.FindDescendant("CavernExitGate")
	exitLightEnt = World.FindDescendant("Stage2ExitLight")
	gateLockSealEnt = World.FindDescendant("CavernGateLockSeal")
	gateLockLightEnt = World.FindDescendant("CavernGateLockLight")

	for i = 1, 10 do
		local wl = World.FindDescendant("WallCrystalLight_" .. tostring(i))
		if wl then table.insert(wallCrystalLights, wl) end
	end

	Net.On(TideConfig.Net.SprintState, function(player: Entity, data)
		local st = getOrCreateStamina(player)
		st.wantsSprint = (data.sprinting == true)
		local infinite = StageFlow.IsInStage2(player) and phase == "ESCAPE_CHASE"
		if not st.wantsSprint then
			st.isSprinting = false
			if StageFlow.IsInStage2(player) then
				sprintingByPlayer[player] = false
				applyStage2MoveSpeed(player)
			else
				setStage1SprintSpeed(player, false)
			end
			pushStamina(player, st, infinite, false)
		elseif infinite then
			st.isSprinting = true
			sprintingByPlayer[player] = true
			applyStage2MoveSpeed(player)
			pushStamina(player, st, true, false)
		end
	end)

	if exitGateEnt and exitGateEnt.Position then
		gateClosedPos = exitGateEnt.Position
	end
	if doorKeyEnt and doorKeyEnt.Position then
		keySpawnPos = doorKeyEnt.Position
		setTreeVisible(doorKeyEnt, false)
	end

	for _, name in TideConfig.STAGE2_WALL_CRYSTALS do
		local ent = World.FindDescendant(name)
		if ent and ent.Position and ent.Size then
			local cSzMap: { [Entity]: Vector3 } = {}
			local cLpMap: { [Entity]: Vector3 } = {}
			for _, d in ent:Children() do
				if d:IsAlive() and d.Shape ~= nil and d.Size then
					cSzMap[d] = d.Size
					if d.LocalPosition then
						cLpMap[d] = d.LocalPosition
					end
				end
			end
			table.insert(wallCrystals, {
				name = name,
				entity = ent,
				origSize = ent.Size,
				origPos = ent.Position,
				childOrigSizes = cSzMap,
				childOrigLocalPos = cLpMap,
				hitsLeft = TideConfig.STAGE2_CRYSTAL_HITS,
				broken = false,
			})
		end
	end

	for i = 1, TideConfig.STAGE2_CRYSTALS_REQUIRED do
		local slot = World.FindDescendant("MinecartCrystal_" .. tostring(i))
		if slot then
			slot.Visible = false
			table.insert(cartSlots, slot)
		end
	end

	for i = 1, 10 do
		local fl = World.FindDescendant("CavernTorchFlame_" .. tostring(i))
		local lt = World.FindDescendant("CavernTorchLight_" .. tostring(i))
		if fl then table.insert(torchFlames, fl) end
		if lt then table.insert(torchLights, lt) end
	end
	applyTorchVisuals(true, os.clock())

	Stage2Stalkers.BindKillCallback(function(player: Entity): boolean
		return Stage2Cavern.ForceDrop(player)
	end)

	Tools.BindStage2PulseReflector(function(origin: Vector3, radius: number): Vector3?
		return Stage2Stalkers.GetActiveInRadius(origin, radius)
	end)

	Net.On(TideConfig.Net.Stage2Action, function(player: Entity, data)
		if not StageFlow.IsInStage2(player) then
			return
		end
		if data.action == "mine" then
			tryMineCrystal(player)
		elseif data.action == "interact" then
			tryStage2Interact(player)
		elseif data.action == "drop" then
			Stage2Cavern.ForceDrop(player)
		end
	end)

	-- CAVERN_LIT (60s) <-> CAVERN_BLACKOUT (60s) cycle + flickering torches + hovering key + White Exit Light!
	task.spawn(function()
		local t = 0.0
		local syncAccum = 0.0
		while true do
			local dt = task.wait(0.05)
			if dt <= 0 then
				continue
			end
			t += dt

			-- v1.4.3 Server-Authoritative Stamina Tick (Stage 1 + Stage 2 normal; INFINITE in ESCAPE_CHASE!)
			for _, p in Players.All() do
				if not p:IsAlive() then
					staminaByPlayer[p] = nil
					stage1SprintSavedSpeed[p] = nil
					continue
				end
				local st = getOrCreateStamina(p)
				local inS2 = StageFlow.IsInStage2(p)
				local infinite = inS2 and (phase == "ESCAPE_CHASE")
				local av = p.Avatar
				local isDead = StageFlow.IsPlayerDead(p)
				local moving = false
				if av and av:IsAlive() and av.Position then
					local curP = av.Position
					if st.lastPos then
						local dx = curP.X - st.lastPos.X
						local dz = curP.Z - st.lastPos.Z
						if math.sqrt(dx * dx + dz * dz) / dt > 0.75 then
							moving = true
						end
					end
					st.lastPos = curP
					if not moving and av.CharacterMoveIntent ~= nil and av.CharacterMoveIntent.HasInput then
						moving = true
					end
				end

				local wasSprinting = st.isSprinting
				if isDead then
					st.isSprinting = false
					st.wantsSprint = false
					st.value = TideConfig.STAMINA_MAX
					st.exhausted = false
					st.regenDelay = 0.0
				elseif infinite then
					st.value = TideConfig.STAMINA_MAX
					st.exhausted = false
					st.regenDelay = 0.0
					st.isSprinting = st.wantsSprint
				elseif st.wantsSprint and (not st.exhausted) and moving and st.value > 0 then
					st.isSprinting = true
					st.value = math.max(0, st.value - TideConfig.STAMINA_DRAIN_PER_SEC * dt)
					st.regenDelay = TideConfig.STAMINA_REGEN_DELAY
					if st.value <= 0.01 then
						st.value = 0
						st.exhausted = true
						st.isSprinting = false
						print(string.format("[GlassTide] Stamina EXHAUSTED for %s (sprint paused until >= %.0f)", p.Name, TideConfig.STAMINA_EXHAUST_RECOVER))
					end
				else
					st.isSprinting = false
					if st.regenDelay > 0 then
						st.regenDelay = math.max(0, st.regenDelay - dt)
					elseif st.value < TideConfig.STAMINA_MAX then
						st.value = math.min(TideConfig.STAMINA_MAX, st.value + TideConfig.STAMINA_REGEN_PER_SEC * dt)
						if st.exhausted and st.value >= TideConfig.STAMINA_EXHAUST_RECOVER then
							st.exhausted = false
							print(string.format("[GlassTide] Stamina RECOVERED for %s (>= %.0f)", p.Name, TideConfig.STAMINA_EXHAUST_RECOVER))
						end
					end
				end

				if st.isSprinting ~= wasSprinting then
					if inS2 then
						sprintingByPlayer[p] = st.isSprinting
						applyStage2MoveSpeed(p)
					else
						setStage1SprintSpeed(p, st.isSprinting)
					end
				end
				pushStamina(p, st, infinite, false)
			end

			local s2Players = StageFlow.GetStage2Players()
			if #s2Players > 0 and phase ~= "ESCAPE_CHASE" and phase ~= "CLEARED" then
				lightTimer -= dt
				if lightCycle == "CAVERN_LIT" then
					applyTorchVisuals(true, t)
					if lightTimer <= 0 then
						Stage2Cavern.SetLightCycle("CAVERN_BLACKOUT")
					end
				else
					if lightTimer <= 0 then
						Stage2Cavern.SetLightCycle("CAVERN_LIT")
					end
				end
				syncAccum += dt
				if syncAccum >= 0.5 then
					syncAccum = 0.0
					broadcastStage2State()
				end
			end

			-- Verify carried items stay valid if player disconnects/leaves Stage 2
			for player, rec in table.clone(carryingByPlayer) do
				local av = if player:IsAlive() then player.Avatar else nil
				if not av or not av:IsAlive() or not StageFlow.IsInStage2(player) then
					carryingByPlayer[player] = nil
					if rec.entity and rec.entity:IsAlive() then
						detachStage2CarryToWorld(rec.entity, keySpawnPos)
					end
				end
			end

			-- Gentle hover on forged CavernDoorKey while resting on Mold Vessel
			local dKey = doorKeyEnt
			if phase == "UNLOCK_GATE" and dKey and dKey:IsAlive() and dKey.Visible then
				local keyCarried = false
				for _, rec in carryingByPlayer do
					if rec.kind == "DoorKey" then
						keyCarried = true
						break
					end
				end
				if not keyCarried then
					dKey.Position = Vector3.new(keySpawnPos.X, keySpawnPos.Y + math.sin(t * 2.8) * 0.25, keySpawnPos.Z)
					dKey.Rotation = Rotation.fromEuler(Vector3.new(0, (t * 65) % 360, 0))
				end
			end

			-- Check White Exit Light touch during ESCAPE_CHASE!
			if phase == "ESCAPE_CHASE" then
				local exEnt = exitLightEnt
				local exitPos: Vector3 = if exEnt and exEnt.Position
					then exEnt.Position
					else Vector3.new(4000, 6.3, 240.5)
				for _, p in StageFlow.GetStage2Players() do
					if escapedPlayers[p] then
						continue
					end
					local av = p.Avatar
					if av and av:IsAlive() and av.Position then
						local ap = av.Position
						if ap.Z >= 460.0 or distance3(ap, Vector3.new(exitPos.X, ap.Y, exitPos.Z)) <= 9.5 then
							escapedPlayers[p] = true
							phase = "CLEARED"
							Stage2Stalkers.Reset()
							broadcastStage2State()
							StageFlow.EnterStage3({ p })
							print(string.format("[GlassTide] Stage2: %s stepped into White Exit Light! STAGE 2 CLEARED!", p.Name))
						end
					end
				end
			end
		end
	end)

	print(string.format(
		"[GlassTide] Stage2Cavern initialized (%d wall crystals, %d minecart slots, smelter/mold/gate/white-exit ready)",
		#wallCrystals,
		#cartSlots
	))
end

return Stage2Cavern
