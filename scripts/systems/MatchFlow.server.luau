--!strict
-- Glass Tide (v1.0 M4) — Server-authoritative MatchFlow state machine:
-- LOBBY -> EXPEDITION -> REPORT -> EXPEDITION.
-- Implements D1 (tide idle in lobby), D2 (solo instant / co-op 5s all-ready or 20s first-ready),
-- D3 (late joiners skip gate), D4 (fog mult), D6 (modifier relic bonus), D12 (weighted modifiers,
-- first run CalmEbb, never 3 identical in a row), D13 (100% carrier + 50% crew share), D15 (bench lock).

local TideConfig = require("../shared/TideConfig")
local PlayerData = require("./PlayerData.server")
local StageFlow = require("./StageFlow.server")

local MatchFlow = {}

export type MatchStateId = "LOBBY" | "EXPEDITION" | "REPORT"

type RunStats = {
	relics: number,
	beacons: number,
	modifierBonus: number,
	shardsEarned: number,
}

local started = false
local state: MatchStateId = "LOBBY"
local currentModifier: TideConfig.ModifierId = "CalmEbb"
local runNumber = 0
local modHistory: { TideConfig.ModifierId } = {}

local readyByPlayer: { [Entity]: boolean } = {}
local inExpeditionByPlayer: { [Entity]: boolean } = {}
local reportContinueByPlayer: { [Entity]: boolean } = {}
local shopLockedByPlayer: { [Entity]: boolean } = {}
local runStatsByPlayer: { [Entity]: RunStats } = {}

local lobbyCountdown: number = -1
local reportRemaining: number = 0

local onExpeditionStartCb: ((modifierId: TideConfig.ModifierId) -> ())? = nil
local onCycleResetCb: (() -> ())? = nil
local onShopLockChangedCb: ((player: Entity, locked: boolean) -> ())? = nil

local function ensureRunStats(player: Entity): RunStats
	local st = runStatsByPlayer[player]
	if not st then
		st = { relics = 0, beacons = 0, modifierBonus = 0, shardsEarned = 0 }
		runStatsByPlayer[player] = st
	end
	return st
end

local function resetAllRunStats()
	table.clear(runStatsByPlayer)
	for _, p in Players.All() do
		if p:IsAlive() then
			runStatsByPlayer[p] = { relics = 0, beacons = 0, modifierBonus = 0, shardsEarned = 0 }
		end
	end
end

-- D12: First expedition is always CalmEbb. Later cycles roll 50% CalmEbb / 25% MurkyTide / 25% FlashSurge,
-- never repeating the same modifier 3 times in a row.
local function rollNextModifier(): TideConfig.ModifierId
	runNumber += 1
	local picked: TideConfig.ModifierId
	if runNumber == 1 then
		picked = "CalmEbb"
	else
		local blocked: TideConfig.ModifierId? = nil
		local n = #modHistory
		if n >= 2 and modHistory[n] == modHistory[n - 1] then
			blocked = modHistory[n]
		end
		for _ = 1, 16 do
			local r = math.random()
			local cand: TideConfig.ModifierId = if r < 0.50
				then "CalmEbb"
				elseif r < 0.75 then "MurkyTide"
				else "FlashSurge"
			if cand ~= blocked then
				picked = cand
				break
			end
		end
		if not picked then
			picked = if blocked == "CalmEbb" then "MurkyTide" else "CalmEbb"
		end
	end
	table.insert(modHistory, picked)
	if #modHistory > 10 then
		table.remove(modHistory, 1)
	end
	return picked
end

local function countPlayersAndReady(): (number, number)
	local total = 0
	local ready = 0
	for _, p in Players.All() do
		if p:IsAlive() then
			total += 1
			if readyByPlayer[p] then
				ready += 1
			end
		end
	end
	return total, ready
end

local function broadcastMatchState()
	local total, ready = countPlayersAndReady()
	local modDef = TideConfig.GetModifier(currentModifier)
	for _, p in Players.All() do
		if p:IsAlive() then
			Net.SendTo(p, TideConfig.Net.MatchState, {
				state = state,
				modifierId = currentModifier,
				modifierLabel = modDef.label,
				modifierDesc = modDef.shortDesc,
				readyCount = ready,
				playerCount = math.max(1, total),
				countdown = lobbyCountdown,
				playerReady = readyByPlayer[p] == true,
				inExpedition = inExpeditionByPlayer[p] == true,
			})
		end
	end
end

local function startExpedition()
	currentModifier = rollNextModifier()
	local modDef = TideConfig.GetModifier(currentModifier)
	state = "EXPEDITION"
	lobbyCountdown = -1
	table.clear(readyByPlayer)
	table.clear(reportContinueByPlayer)
	resetAllRunStats()

	for _, p in Players.All() do
		if p:IsAlive() then
			inExpeditionByPlayer[p] = true
			local av = p.Avatar
			local sp = if av and av:IsAlive() and av.Position then av.Position else TideConfig.DOCK_SPAWN_POS
			Net.SendAll(TideConfig.Net.PlayerSpawnedFX, {
				playerId = p.Name or "",
				x = sp.X,
				y = sp.Y,
				z = sp.Z,
				isStage2 = StageFlow.IsInStage2(p),
			})
		end
	end

	local startCb = onExpeditionStartCb
	if startCb then
		startCb(currentModifier)
	end

	print(string.format("[GlassTide] MatchFlow: EXPEDITION #%d started (modifier=%s, fogMult=%.2f, payout=+%.0f%%)",
		runNumber,
		modDef.label,
		modDef.fogMult,
		modDef.payoutBonus * 100
	))

	Net.SendAll(TideConfig.Net.BellStrike, { bell = 1 })
	Net.SendAll(TideConfig.Net.Alert, {
		text = string.format("EXPEDITION — %s (+%d%%)", modDef.label, math.floor(modDef.payoutBonus * 100)),
		kind = if currentModifier == "FlashSurge" then "bell1" else "info",
	})
	broadcastMatchState()
end

function MatchFlow.GetState(): MatchStateId
	return state
end

function MatchFlow.GetModifierId(): TideConfig.ModifierId
	return currentModifier
end

function MatchFlow.GetModifier(): TideConfig.ModifierDef
	return TideConfig.GetModifier(currentModifier)
end

function MatchFlow.IsPlayerInExpedition(player: Entity): boolean
	return state == "EXPEDITION" and inExpeditionByPlayer[player] == true
end

function MatchFlow.CanUseGameplayInputs(player: Entity): boolean
	if StageFlow.IsInStage2(player) then
		return true
	end
	if state == "LOBBY" or not inExpeditionByPlayer[player] then
		return false
	end
	if shopLockedByPlayer[player] then
		return false
	end
	return true
end

function MatchFlow.IsShopLocked(player: Entity): boolean
	return shopLockedByPlayer[player] == true
end

-- D6 & D13: Carrier gets 100% of (base + modifierBonus), every other player in EXPEDITION gets 50% crew share (floor).
function MatchFlow.OnRelicDelivered(carrier: Entity, spec: TideConfig.RelicSpec): (number, number, number)
	local modDef = TideConfig.GetModifier(currentModifier)
	local base = spec.value
	local bonus = math.floor(base * modDef.payoutBonus)
	local carrierTotal = base + bonus

	local newTotal, totalExtractions = PlayerData.RecordExtraction(carrier, carrierTotal, spec.tier)
	local cStats = ensureRunStats(carrier)
	cStats.relics += 1
	cStats.modifierBonus += bonus
	cStats.shardsEarned += carrierTotal

	-- D13: 50% crew share to every other player past title screen in EXPEDITION
	local crewShare = math.floor(carrierTotal * 0.5)
	if crewShare > 0 then
		for _, other in Players.All() do
			if other ~= carrier and other:IsAlive() and inExpeditionByPlayer[other] then
				PlayerData.AddCrewShare(other, crewShare)
				local oStats = ensureRunStats(other)
				oStats.shardsEarned += crewShare
				Net.SendTo(other, TideConfig.Net.Alert, {
					text = string.format("+%d SHARDS — CREW SHARE (%s)", crewShare, spec.displayName),
					kind = "extract",
				})
				print(string.format("[GlassTide] D13 Crew Share: %s received +%d shards from %s's %s",
					other.Name, crewShare, carrier.Name, spec.name))
			end
		end
	end

	return carrierTotal, newTotal, totalExtractions
end

function MatchFlow.OnBeaconLit(player: Entity)
	local st = ensureRunStats(player)
	st.beacons += 1
	st.shardsEarned += TideConfig.BEACON_REWARD_SHARDS
end

function MatchFlow.EnterReport()
	if state ~= "EXPEDITION" then
		return
	end
	state = "REPORT"
	reportRemaining = 6.0
	table.clear(reportContinueByPlayer)
	local modDef = TideConfig.GetModifier(currentModifier)

	for _, p in Players.All() do
		if p:IsAlive() then
			local st = ensureRunStats(p)
			if inExpeditionByPlayer[p] then
				PlayerData.RecordRunFinished(p, st.shardsEarned)
			end
			local totalShards = PlayerData.GetShards(p)
			Net.SendTo(p, TideConfig.Net.ReportSync, {
				relics = st.relics,
				beacons = st.beacons,
				modifierBonus = st.modifierBonus,
				shardsEarned = st.shardsEarned,
				totalShards = totalShards,
				modifierLabel = modDef.label,
				countdown = math.ceil(reportRemaining),
			})
		end
	end

	print(string.format("[GlassTide] MatchFlow: EXPEDITION #%d -> REPORT (6s)", runNumber))
	broadcastMatchState()
end

function MatchFlow.BindCallbacks(
	onStart: (modifierId: TideConfig.ModifierId) -> (),
	onReset: () -> (),
	onShopLock: (player: Entity, locked: boolean) -> ()
)
	onExpeditionStartCb = onStart
	onCycleResetCb = onReset
	onShopLockChangedCb = onShopLock
end

function MatchFlow.ForceStartForTest()
	if state == "LOBBY" then
		startExpedition()
	end
end

function MatchFlow.Init()
	if started then
		return
	end
	started = true

	-- Handle already-present players
	for _, p in Players.All() do
		if p:IsAlive() then
			if state == "LOBBY" then
				inExpeditionByPlayer[p] = false
				readyByPlayer[p] = false
			else
				inExpeditionByPlayer[p] = true
			end
		end
	end

	-- D3: Late joiners skip title gate and join running cycle on the dock
	Component.User.Added:Connect(function(player: Entity)
		if state == "LOBBY" then
			inExpeditionByPlayer[player] = false
			readyByPlayer[player] = false
		else
			inExpeditionByPlayer[player] = true
			runStatsByPlayer[player] = { relics = 0, beacons = 0, modifierBonus = 0, shardsEarned = 0 }
			print(string.format("[GlassTide] D3 Late joiner %s skipped title gate into %s", player.Name, state))
		end
		task.spawn(function()
			task.wait(0.25)
			broadcastMatchState()
		end)
	end)

	Component.User.Removed:Connect(function(player: Entity)
		readyByPlayer[player] = nil
		inExpeditionByPlayer[player] = nil
		reportContinueByPlayer[player] = nil
		shopLockedByPlayer[player] = nil
		runStatsByPlayer[player] = nil
		broadcastMatchState()
	end)

	Net.On(TideConfig.Net.LobbyAction, function(player: Entity, data)
		if data.action == "ready" and state == "LOBBY" then
			readyByPlayer[player] = not (readyByPlayer[player] == true)
			local total, ready = countPlayersAndReady()
			print(string.format("[GlassTide] Lobby ready: %s=%s (%d/%d)", player.Name, tostring(readyByPlayer[player]), ready, total))
			if total <= 1 and ready >= 1 then
				-- D2: Solo starts immediately
				startExpedition()
				return
			elseif total >= 2 then
				if ready == total then
					-- D2: All ready -> 5s countdown
					lobbyCountdown = if lobbyCountdown < 0 then 5.0 else math.min(lobbyCountdown, 5.0)
				elseif ready >= 1 and lobbyCountdown < 0 then
					-- D2: First ready -> 20s countdown
					lobbyCountdown = 20.0
				elseif ready == 0 then
					lobbyCountdown = -1
				end
			end
			broadcastMatchState()
		elseif data.action == "continue" and state == "REPORT" then
			reportContinueByPlayer[player] = true
			local allCont = true
			for _, p in Players.All() do
				if p:IsAlive() and not reportContinueByPlayer[p] then
					allCont = false
					break
				end
			end
			if allCont then
				reportRemaining = 0
			end
		end
	end)

	Net.On(TideConfig.Net.ShopModalState, function(player: Entity, data)
		local locked = data.open == true
		shopLockedByPlayer[player] = locked
		if onShopLockChangedCb then
			onShopLockChangedCb(player, locked)
		end
	end)

	print("[GlassTide] MatchFlow initialized (state=LOBBY, D1/D2/D3/D12/D13/D15 active)")
	broadcastMatchState()

	task.spawn(function()
		local syncAccum = 0
		while true do
			local dt = task.wait(0.1)
			if dt <= 0 then
				continue
			end
			syncAccum += dt

			if state == "LOBBY" and lobbyCountdown >= 0 then
				lobbyCountdown -= dt
				if lobbyCountdown <= 0 then
					startExpedition()
				elseif syncAccum >= 0.5 then
					syncAccum = 0
					broadcastMatchState()
				end
			elseif state == "REPORT" then
				reportRemaining -= dt
				if reportRemaining <= 0 then
					local resetCb = onCycleResetCb
					if resetCb then
						resetCb()
					end
					startExpedition()
				elseif syncAccum >= 0.8 then
					syncAccum = 0
					local modDef = TideConfig.GetModifier(currentModifier)
					for _, p in Players.All() do
						if p:IsAlive() then
							local st = ensureRunStats(p)
							Net.SendTo(p, TideConfig.Net.ReportSync, {
								relics = st.relics,
								beacons = st.beacons,
								modifierBonus = st.modifierBonus,
								shardsEarned = st.shardsEarned,
								totalShards = PlayerData.GetShards(p),
								modifierLabel = modDef.label,
								countdown = math.max(0, math.ceil(reportRemaining)),
							})
						end
					end
				end
			elseif syncAccum >= 1.5 then
				syncAccum = 0
				broadcastMatchState()
			end
		end
	end)
end

return MatchFlow
