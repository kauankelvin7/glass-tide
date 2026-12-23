--!strict
-- Glass Tide (v1.2.0) — Server-authoritative Stage Isolation Manager (STAGE_1 <-> STAGE_2)
-- + Stage 3 forward-compatible hook (StageFlow.EnterStage3).
-- Guarantees 100% isolation: Stage 1 water/tide/Sentinels NEVER affect STAGE_2 players,
-- and Stage 2 Stalkers/cavern/chase NEVER affect STAGE_1 players.

local TideConfig = require("../shared/TideConfig")
local PlayerData = require("./PlayerData.server")

local StageFlow = {}

export type StageId = "STAGE_1" | "STAGE_2"

local started = false
local stageByPlayer: { [Entity]: StageId } = {}
local deadByPlayer: { [Entity]: boolean } = {}
local respawnProtectUntil: { [Entity]: number } = {}
local portalUnlocked = false

function StageFlow.IsPlayerDead(player: Entity): boolean
	return deadByPlayer[player] == true
end

function StageFlow.HasRespawnProtect(player: Entity): boolean
	return os.clock() < (respawnProtectUntil[player] or 0)
end

function StageFlow.MarkPlayerDead(player: Entity, reason: "water" | "sentinel" | "stalker")
	if not player:IsAlive() or deadByPlayer[player] then
		return
	end
	deadByPlayer[player] = true
	local av = player.Avatar
	if av and av:IsAlive() and av.Locomotion ~= nil then
		av.Locomotion = { WalkSpeed = 0 }
	end
	Net.SendTo(player, TideConfig.Net.PlayerDeath, {
		reason = reason,
		duration = 0,
	})
	print(string.format("[GlassTide] StageFlow: %s marked DEAD (reason=%s, awaiting [RESTART])", player.Name, reason))
end

local function respawnPlayer(player: Entity)
	if not player:IsAlive() then
		return
	end
	deadByPlayer[player] = nil
	respawnProtectUntil[player] = os.clock() + TideConfig.SPAWN_PROTECT_SECONDS + 0.5
	local inStage2 = (stageByPlayer[player] == "STAGE_2")
	local dest = if inStage2 then TideConfig.STAGE2_SPAWN_POS else TideConfig.DOCK_SPAWN_POS
	local walkSpd = if inStage2 then TideConfig.STAGE2_WALK_SPEED else 16.0
	local av = player.Avatar
	if av and av:IsAlive() then
		av:MoveTo(dest)
		if av.Locomotion ~= nil then
			av.Locomotion = { WalkSpeed = walkSpd }
		end
	end
	Net.SendAll(TideConfig.Net.PlayerSpawnedFX, {
		playerId = player.Name or "",
		x = dest.X,
		y = dest.Y,
		z = dest.Z,
		isStage2 = inStage2,
	})
	print(string.format("[GlassTide] StageFlow: %s RESTARTED from GAME OVER -> %s (stage=%s)", player.Name, tostring(dest), StageFlow.GetStage(player)))
end

local onEnterStage2Cb: ((player: Entity) -> ())? = nil
local onLeaveStage2Cb: ((player: Entity) -> ())? = nil
local onStage2EmptyCb: (() -> ())? = nil
local onDropStage1LootCb: ((player: Entity) -> ())? = nil

function StageFlow.BindCallbacks(
	onEnterStage2: (player: Entity) -> (),
	onLeaveStage2: (player: Entity) -> (),
	onStage2Empty: () -> (),
	onDropStage1Loot: (player: Entity) -> ()
)
	onEnterStage2Cb = onEnterStage2
	onLeaveStage2Cb = onLeaveStage2
	onStage2EmptyCb = onStage2Empty
	onDropStage1LootCb = onDropStage1Loot
end

function StageFlow.GetStage(player: Entity): StageId
	return stageByPlayer[player] or "STAGE_1"
end

function StageFlow.IsInStage2(player: Entity): boolean
	return stageByPlayer[player] == "STAGE_2"
end

function StageFlow.GetStage2Players(): { Entity }
	local list: { Entity } = {}
	for _, p in Players.All() do
		if p:IsAlive() and stageByPlayer[p] == "STAGE_2" then
			table.insert(list, p)
		end
	end
	return list
end

local function checkStage2Empty()
	if #StageFlow.GetStage2Players() == 0 then
		local cb = onStage2EmptyCb
		if cb then
			cb()
		end
	end
end

function StageFlow.IsPortalUnlocked(): boolean
	return portalUnlocked
end

function StageFlow.SetPortalUnlocked(unlocked: boolean, announce: boolean?)
	portalUnlocked = unlocked
	local lockNames = { "PortalChain_1", "PortalChain_2", "PortalChain_3", "PortalChain_4", "PortalPadlock", "PortalPadlockShackle" }
	for _, nm in lockNames do
		local ent = World.FindDescendant(nm)
		if ent and ent:IsAlive() then
			ent.Visible = not unlocked
		end
	end
	local core = World.FindDescendant("S2PortalCore")
	local pLight = World.FindDescendant("S2PortalLight")
	if core and core:IsAlive() then
		core.Color = if unlocked then Color.fromRGB(56, 224, 214) else Color.new(0.72, 0.14, 0.22)
		local matName = if unlocked then "QuartzCoreSolid" else "WetObsidian"
		if Materials.GetMaterial(matName) ~= nil then
			core.Material = matName
		end
	end
	if pLight and pLight:IsAlive() then
		pLight.Light = {
			LightColor = if unlocked then Color.fromRGB(56, 224, 214) else Color.new(0.85, 0.12, 0.16),
			Intensity = if unlocked then 180.0 else 45.0,
			Range = 18,
		}
	end
	if unlocked and announce then
		Net.SendAll(TideConfig.Net.Stage2SFX, { sfx = "gate_open", x = -14.5, y = 28, z = -13, hasPos = true })
		Net.SendAll(TideConfig.Net.Alert, { text = "CHAINS BROKEN — STAGE 2 PORTAL UNLOCKED!", kind = "extract" })
		print("[GlassTide] StageFlow: PortalChain_1..4 & PortalPadlock BROKEN -> Stage 2 Portal UNLOCKED!")
	end
end

function StageFlow.EnterStage2(player: Entity, fromPortal: boolean?)
	if not player:IsAlive() then
		return
	end
	if stageByPlayer[player] == "STAGE_2" then
		return
	end
	-- Strict Stage 1 Lock: portal requires ALL Stage 1 crystals delivered;
	-- Lobby direct launch requires maxUnlockedStage >= 2!
	if fromPortal then
		if not portalUnlocked and PlayerData.GetMaxUnlockedStage(player) < 2 then
			print(string.format("[GlassTide] StageFlow blocked %s at chained Portal (Stage 1 relics incomplete)", player.Name))
			Net.SendTo(player, TideConfig.Net.Alert, { text = "PORTAL LOCKED — DELIVER ALL STAGE 1 CRYSTALS!", kind = "danger" })
			return
		end
		PlayerData.UnlockStage(player, 2)
	elseif PlayerData.GetMaxUnlockedStage(player) < 2 then
		print(string.format("[GlassTide] StageFlow blocked %s from entering STAGE_2 (maxUnlockedStage=%d < 2)", player.Name, PlayerData.GetMaxUnlockedStage(player)))
		Net.SendTo(player, TideConfig.Net.Alert, { text = "COMPLETE STAGE 1 TO UNLOCK STAGE 2", kind = "info" })
		return
	end
	local dropCb = onDropStage1LootCb
	if dropCb then
		dropCb(player)
	end

	stageByPlayer[player] = "STAGE_2"
	local av = player.Avatar
	if av and av:IsAlive() then
		av:MoveTo(TideConfig.STAGE2_SPAWN_POS)
		av.Rotation = Rotation.fromEuler(Vector3.new(0, 180, 0)) -- face +Z into mining cavern
		if av.Locomotion ~= nil then
			av.Locomotion = { WalkSpeed = 16 }
		end
	end

	Net.SendTo(player, TideConfig.Net.StageState, { stage = "STAGE_2" })
	Net.SendAll(TideConfig.Net.PlayerSpawnedFX, {
		playerId = player.Name or "",
		x = TideConfig.STAGE2_SPAWN_POS.X,
		y = TideConfig.STAGE2_SPAWN_POS.Y,
		z = TideConfig.STAGE2_SPAWN_POS.Z,
		isStage2 = true,
	})
	local enterCb = onEnterStage2Cb
	if enterCb then
		enterCb(player)
	end
	print(string.format("[GlassTide] StageFlow: %s entered STAGE_2 (The Obsidian Cavern at X=4000)", player.Name))
end

function StageFlow.ReturnToStage1(player: Entity)
	if not player:IsAlive() then
		return
	end
	local wasStage2 = (stageByPlayer[player] == "STAGE_2")
	stageByPlayer[player] = "STAGE_1"

	if wasStage2 then
		local leaveCb = onLeaveStage2Cb
		if leaveCb then
			leaveCb(player)
		end
	end

	local av = player.Avatar
	if av and av:IsAlive() then
		av:MoveTo(TideConfig.DOCK_SPAWN_POS)
		if av.Locomotion ~= nil then
			av.Locomotion = { WalkSpeed = 16 }
		end
	end

	Net.SendTo(player, TideConfig.Net.StageState, { stage = "STAGE_1" })
	Net.SendAll(TideConfig.Net.PlayerSpawnedFX, {
		playerId = player.Name or "",
		x = TideConfig.DOCK_SPAWN_POS.X,
		y = TideConfig.DOCK_SPAWN_POS.Y,
		z = TideConfig.DOCK_SPAWN_POS.Z,
		isStage2 = false,
	})
	print(string.format("[GlassTide] StageFlow: %s returned to STAGE_1 (Keeper's Dock)", player.Name))

	if wasStage2 then
		checkStage2Empty()
	end
end

-- Forward-compatible Stage 3 hook: unlocks Stage 3 (maxUnlockedStage >= 3),
-- awards +250 Glass Shards (persisted to CloudStore), and displays STAGE 2 CLEARED overlay.
function StageFlow.EnterStage3(party: { Entity })
	local bonus = TideConfig.STAGE2_CLEAR_BONUS_SHARDS
	for _, player in party do
		if player:IsAlive() then
			PlayerData.UnlockStage(player, 3)
			local newTotal = PlayerData.AddShards(player, bonus)
			PlayerData.Save(player)
			Net.SendTo(player, TideConfig.Net.Stage2SFX, {
				sfx = "stage2_escape",
				x = 0,
				y = 0,
				z = 0,
				hasPos = false,
			})
			Net.SendTo(player, TideConfig.Net.Stage2Cleared, {
				bonusShards = bonus,
				totalShards = newTotal,
			})
			print(string.format(
				"[GlassTide] StageFlow.EnterStage3 stub invoked for %s (+%d Shards awarded & saved to CloudStore, total=%d)",
				player.Name,
				bonus,
				newTotal
			))
		end
	end
end

function StageFlow.Init()
	if started then
		return
	end
	started = true

	Net.On(TideConfig.Net.StageRequest, function(player: Entity, data)
		if data.action == "enter_stage2" then
			StageFlow.EnterStage2(player, false)
		elseif data.action == "enter_stage2_portal" then
			StageFlow.EnterStage2(player, true)
		elseif data.action == "return_stage1" then
			StageFlow.ReturnToStage1(player)
		end
	end)

	Net.On(TideConfig.Net.RestartRequest, function(player: Entity)
		respawnPlayer(player)
	end)

	Component.User.Added:Connect(function(player: Entity)
		stageByPlayer[player] = "STAGE_1"
		task.spawn(function()
			task.wait(0.35)
			if player:IsAlive() then
				Net.SendTo(player, TideConfig.Net.StageState, { stage = StageFlow.GetStage(player) })
			end
		end)
	end)

	Component.User.Removed:Connect(function(player: Entity)
		local was2 = (stageByPlayer[player] == "STAGE_2")
		stageByPlayer[player] = nil
		deadByPlayer[player] = nil
		respawnProtectUntil[player] = nil
		if was2 then
			checkStage2Empty()
		end
	end)

	print("[GlassTide] StageFlow initialized (STAGE_1 <-> STAGE_2 isolation + StageFlow.EnterStage3 hook)")
end

return StageFlow
