--!strict
-- Glass Tide (v1.0 M4) — Server-authoritative player persistence via Luduvo's native Store API.
-- Preserves existing 'GlassTide_PlayerData_v1' saves (never wipes!), adding RunsCompleted,
-- BestHaul, and RelicsDiscovered with safe defaults in sanitizeProfile.

local TideConfig = require("../shared/TideConfig")

local PlayerData = {}

export type UpgradeLevels = {
	Harness: number,
	Grapple: number,
	Pulse: number,
	Lantern: number,
}

export type RelicsDiscovered = {
	QuartzCore: boolean,
	BrassAstrolabe: boolean,
	HorologistHeart: boolean,
	AbyssalCore: boolean,
}

export type PlayerProfile = {
	GlassShards: number,
	TotalExtractions: number,
	BeaconsLit: number,
	RunsCompleted: number,
	BestHaul: number,
	MaxUnlockedStage: number,
	ResetV131Applied: boolean,
	RelicsDiscovered: RelicsDiscovered,
	Upgrades: UpgradeLevels,
}

local STORE_NAME = "GlassTide_PlayerData_v1"

local started = false
local store: Store? = nil
local usingFallback = false
local profiles: { [Entity]: PlayerProfile } = {}

local function defaultProfile(): PlayerProfile
	return {
		GlassShards = 0,
		TotalExtractions = 0,
		BeaconsLit = 0,
		RunsCompleted = 0,
		BestHaul = 0,
		MaxUnlockedStage = 1,
		ResetV131Applied = true,
		RelicsDiscovered = {
			QuartzCore = false,
			BrassAstrolabe = false,
			HorologistHeart = false,
			AbyssalCore = false,
		},
		Upgrades = {
			Harness = 0,
			Grapple = 0,
			Pulse = 0,
			Lantern = 0,
		},
	}
end

local function sanitizeNumber(value: any, minVal: number, maxVal: number?): number
	if type(value) ~= "number" or value ~= value then
		return minVal
	end
	local v = math.floor(value)
	if v < minVal then
		return minVal
	end
	if maxVal ~= nil and v > maxVal then
		return maxVal
	end
	return v
end

local function sanitizeProfile(raw: any): PlayerProfile
	local prof = defaultProfile()
	if type(raw) ~= "table" then
		return prof
	end
	prof.GlassShards = sanitizeNumber(raw.GlassShards, 0)
	prof.TotalExtractions = sanitizeNumber(raw.TotalExtractions, 0)
	prof.BeaconsLit = sanitizeNumber(raw.BeaconsLit, 0)
	prof.RunsCompleted = sanitizeNumber(raw.RunsCompleted, 0)
	prof.BestHaul = sanitizeNumber(raw.BestHaul, 0)
	prof.MaxUnlockedStage = sanitizeNumber(raw.MaxUnlockedStage, 1)
	prof.ResetV131Applied = raw.ResetV131Applied == true
	if type(raw.RelicsDiscovered) == "table" then
		prof.RelicsDiscovered.QuartzCore = raw.RelicsDiscovered.QuartzCore == true
		prof.RelicsDiscovered.BrassAstrolabe = raw.RelicsDiscovered.BrassAstrolabe == true
		prof.RelicsDiscovered.HorologistHeart = raw.RelicsDiscovered.HorologistHeart == true
		prof.RelicsDiscovered.AbyssalCore = raw.RelicsDiscovered.AbyssalCore == true
	end
	if type(raw.Upgrades) == "table" then
		local maxLv = TideConfig.MAX_UPGRADE_LEVEL
		prof.Upgrades.Harness = sanitizeNumber(raw.Upgrades.Harness, 0, maxLv)
		prof.Upgrades.Grapple = sanitizeNumber(raw.Upgrades.Grapple, 0, maxLv)
		prof.Upgrades.Pulse = sanitizeNumber(raw.Upgrades.Pulse, 0, maxLv)
		prof.Upgrades.Lantern = sanitizeNumber(raw.Upgrades.Lantern, 0, maxLv)
	end
	return prof
end

local function getPlayerKey(player: Entity): string
	local user = player.User
	if user then
		return "player_" .. tostring(user.Id)
	end
	return "player_local_" .. player.Name
end

local function openStore()
	local ok, result = pcall(function()
		return Store.Open(STORE_NAME)
	end)
	if ok and result then
		store = result
		usingFallback = false
		print(string.format("[GlassTide] PlayerData opened Store '%s'", STORE_NAME))
	else
		store = nil
		usingFallback = true
		print(string.format("[GlassTide] PlayerData running with in-memory fallback (Store unavailable: %s)", tostring(result)))
	end
end

function PlayerData.Sync(player: Entity)
	local prof = profiles[player]
	if not prof or not player:IsAlive() then
		return
	end
	Net.SendTo(player, TideConfig.Net.ProfileSync, {
		shards = prof.GlassShards,
		totalExtractions = prof.TotalExtractions,
		beaconsLit = prof.BeaconsLit,
		runsCompleted = prof.RunsCompleted,
		bestHaul = prof.BestHaul,
		discQuartz = prof.RelicsDiscovered.QuartzCore,
		discAstrolabe = prof.RelicsDiscovered.BrassAstrolabe,
		discHeart = prof.RelicsDiscovered.HorologistHeart,
		discAbyssal = prof.RelicsDiscovered.AbyssalCore,
		harness = prof.Upgrades.Harness,
		grapple = prof.Upgrades.Grapple,
		pulse = prof.Upgrades.Pulse,
		lantern = prof.Upgrades.Lantern,
		maxUnlockedStage = prof.MaxUnlockedStage,
	})
end

function PlayerData.Save(player: Entity): boolean
	local prof = profiles[player]
	if not prof then
		return false
	end
	local s = store
	if not s then
		return true
	end
	local key = getPlayerKey(player)
	local ok, saved, err = pcall(function()
		return s:Set(key, {
			GlassShards = prof.GlassShards,
			TotalExtractions = prof.TotalExtractions,
			BeaconsLit = prof.BeaconsLit,
			RunsCompleted = prof.RunsCompleted,
			BestHaul = prof.BestHaul,
			MaxUnlockedStage = prof.MaxUnlockedStage,
			ResetV131Applied = prof.ResetV131Applied,
			RelicsDiscovered = {
				QuartzCore = prof.RelicsDiscovered.QuartzCore,
				BrassAstrolabe = prof.RelicsDiscovered.BrassAstrolabe,
				HorologistHeart = prof.RelicsDiscovered.HorologistHeart,
				AbyssalCore = prof.RelicsDiscovered.AbyssalCore,
			},
			Upgrades = {
				Harness = prof.Upgrades.Harness,
				Grapple = prof.Upgrades.Grapple,
				Pulse = prof.Upgrades.Pulse,
				Lantern = prof.Upgrades.Lantern,
			},
		})
	end)
	if not ok then
		usingFallback = true
		print(string.format("[GlassTide] PlayerData save fallback for %s: %s", player.Name, tostring(saved)))
		return false
	end
	if not saved then
		print(string.format("[GlassTide] PlayerData save warning for %s: %s", player.Name, tostring(err)))
		return false
	end
	return true
end

function PlayerData.Load(player: Entity): PlayerProfile
	local existing = profiles[player]
	if existing then
		return existing
	end

	local prof = defaultProfile()
	local s = store
	if s then
		local key = getPlayerKey(player)
		local ok, raw, err = pcall(function()
			return s:Get(key)
		end)
		if ok then
			if raw ~= nil then
				prof = sanitizeProfile(raw)
				-- One-time clean test save reset for v1.3.1 (gated by ResetV131Applied so future real saves persist!)
				if not prof.ResetV131Applied then
					prof = defaultProfile()
					profiles[player] = prof
					PlayerData.Save(player)
					print(string.format("[GlassTide] TEST_RESET_v131 applied for %s -> fresh Stage 1 profile (shards=0, maxUnlockedStage=1)", player.Name))
				else
					print(string.format(
						"[GlassTide] PlayerData loaded %s: shards=%d extractions=%d runs=%d best=%d beacons=%d maxStage=%d (H=%d G=%d P=%d L=%d)",
						player.Name,
						prof.GlassShards,
						prof.TotalExtractions,
						prof.RunsCompleted,
						prof.BestHaul,
						prof.BeaconsLit,
						prof.MaxUnlockedStage,
						prof.Upgrades.Harness,
						prof.Upgrades.Grapple,
						prof.Upgrades.Pulse,
						prof.Upgrades.Lantern
					))
				end
			elseif err ~= nil then
				print(string.format("[GlassTide] PlayerData Get notice for %s: %s (using defaults)", player.Name, tostring(err)))
			else
				print(string.format("[GlassTide] PlayerData initialized fresh profile for %s", player.Name))
			end
		else
			usingFallback = true
			print(string.format("[GlassTide] PlayerData Get error for %s: %s (in-memory fallback)", player.Name, tostring(raw)))
		end
	else
		print(string.format("[GlassTide] PlayerData initialized in-memory profile for %s", player.Name))
	end

	profiles[player] = prof
	PlayerData.Sync(player)
	return prof
end

function PlayerData.GetProfile(player: Entity): PlayerProfile
	local prof = profiles[player]
	if prof then
		return prof
	end
	return PlayerData.Load(player)
end

function PlayerData.GetShards(player: Entity): number
	return PlayerData.GetProfile(player).GlassShards
end

function PlayerData.GetMaxUnlockedStage(player: Entity): number
	return PlayerData.GetProfile(player).MaxUnlockedStage
end

function PlayerData.UnlockStage(player: Entity, stageNum: number): number
	local prof = PlayerData.GetProfile(player)
	local target = math.max(1, math.floor(stageNum))
	if target > prof.MaxUnlockedStage then
		prof.MaxUnlockedStage = target
		PlayerData.Sync(player)
		PlayerData.Save(player)
		print(string.format("[GlassTide] PlayerData UNLOCKED Stage %d for %s (saved to CloudStore)", target, player.Name))
	end
	return prof.MaxUnlockedStage
end

function PlayerData.GetUpgradeLevel(player: Entity, upgradeId: string): number
	local prof = PlayerData.GetProfile(player)
	if upgradeId == "Harness" then
		return prof.Upgrades.Harness
	elseif upgradeId == "Grapple" then
		return prof.Upgrades.Grapple
	elseif upgradeId == "Pulse" then
		return prof.Upgrades.Pulse
	elseif upgradeId == "Lantern" then
		return prof.Upgrades.Lantern
	end
	return 0
end

function PlayerData.AddShards(player: Entity, amount: number, reason: string?): number
	local prof = PlayerData.GetProfile(player)
	prof.GlassShards = math.max(0, prof.GlassShards + math.floor(amount))
	PlayerData.Sync(player)
	PlayerData.Save(player)
	print(string.format(
		"[GlassTide] PlayerData +%d shards for %s (%s) -> total=%d",
		amount,
		player.Name,
		tostring(reason or "award"),
		prof.GlassShards
	))
	return prof.GlassShards
end

function PlayerData.AddCrewShare(player: Entity, amount: number): number
	if amount <= 0 then
		return PlayerData.GetShards(player)
	end
	local prof = PlayerData.GetProfile(player)
	prof.GlassShards += math.floor(amount)
	PlayerData.Sync(player)
	PlayerData.Save(player)
	return prof.GlassShards
end

function PlayerData.RecordExtraction(player: Entity, shardReward: number, tier: string?): (number, number)
	local prof = PlayerData.GetProfile(player)
	prof.GlassShards += math.floor(shardReward)
	prof.TotalExtractions += 1
	if tier == "QuartzCore" then
		prof.RelicsDiscovered.QuartzCore = true
	elseif tier == "BrassAstrolabe" then
		prof.RelicsDiscovered.BrassAstrolabe = true
	elseif tier == "HorologistHeart" then
		prof.RelicsDiscovered.HorologistHeart = true
	elseif tier == "AbyssalCore" then
		prof.RelicsDiscovered.AbyssalCore = true
	end
	PlayerData.Sync(player)
	PlayerData.Save(player)
	return prof.GlassShards, prof.TotalExtractions
end

function PlayerData.RecordRunFinished(player: Entity, runShardsEarned: number)
	local prof = PlayerData.GetProfile(player)
	prof.RunsCompleted += 1
	if runShardsEarned > prof.BestHaul then
		prof.BestHaul = math.floor(runShardsEarned)
	end
	PlayerData.Sync(player)
	PlayerData.Save(player)
end

function PlayerData.RecordBeaconLit(player: Entity): number
	local prof = PlayerData.GetProfile(player)
	prof.BeaconsLit += 1
	prof.GlassShards += TideConfig.BEACON_REWARD_SHARDS
	PlayerData.Sync(player)
	PlayerData.Save(player)
	return prof.GlassShards
end

function PlayerData.TryPurchaseUpgrade(player: Entity, upgradeId: string, cost: number): (boolean, string)
	local prof = PlayerData.GetProfile(player)
	local curLv = PlayerData.GetUpgradeLevel(player, upgradeId)
	if curLv >= TideConfig.MAX_UPGRADE_LEVEL then
		return false, "MAX LEVEL"
	end
	if prof.GlassShards < cost then
		return false, "NOT ENOUGH SHARDS"
	end

	prof.GlassShards -= cost
	local nextLv = curLv + 1
	if upgradeId == "Harness" then
		prof.Upgrades.Harness = nextLv
	elseif upgradeId == "Grapple" then
		prof.Upgrades.Grapple = nextLv
	elseif upgradeId == "Pulse" then
		prof.Upgrades.Pulse = nextLv
	elseif upgradeId == "Lantern" then
		prof.Upgrades.Lantern = nextLv
	else
		return false, "UNKNOWN UPGRADE"
	end

	PlayerData.Sync(player)
	PlayerData.Save(player)
	print(string.format(
		"[GlassTide] PlayerData UPGRADE: %s bought %s Lv %d (-%d shards, rem=%d)",
		player.Name,
		upgradeId,
		nextLv,
		cost,
		prof.GlassShards
	))
	return true, "UPGRADED!"
end

function PlayerData.IsFallback(): boolean
	return usingFallback
end

function PlayerData.Init()
	if started then
		return
	end
	started = true

	openStore()

	for _, player in Players.All() do
		task.spawn(function()
			PlayerData.Load(player)
		end)
	end

	Component.User.Added:Connect(function(player: Entity)
		task.spawn(function()
			PlayerData.Load(player)
		end)
	end)

	Component.User.Removed:Connect(function(player: Entity)
		PlayerData.Save(player)
		profiles[player] = nil
	end)
end

return PlayerData
