--!strict
-- Glass Tide (v0.7) — Server-authoritative Upgrade Bench shop.
-- All balances, levels, and deductions are strictly validated on the server.

local TideConfig = require("../shared/TideConfig")
local PlayerData = require("./PlayerData.server")
local Tools = require("./Tools.server")

local Shop = {}

local started = false

local function getUpgradeDef(upgradeId: string): TideConfig.UpgradeDef?
	if upgradeId == "Harness" then
		return TideConfig.UPGRADES.Harness
	elseif upgradeId == "Grapple" then
		return TideConfig.UPGRADES.Grapple
	elseif upgradeId == "Pulse" then
		return TideConfig.UPGRADES.Pulse
	elseif upgradeId == "Lantern" then
		return TideConfig.UPGRADES.Lantern
	end
	return nil
end

function Shop.Init()
	if started then
		return
	end
	started = true

	Net.On(TideConfig.Net.ShopRequest, function(player: Entity, data)
		local upgradeId: string = data.upgradeId
		local def = getUpgradeDef(upgradeId)
		if not def then
			Net.SendTo(player, TideConfig.Net.ShopResult, {
				ok = false,
				upgradeId = upgradeId,
				message = "INVALID UPGRADE",
			})
			return
		end

		local curLv = PlayerData.GetUpgradeLevel(player, upgradeId)
		if curLv >= TideConfig.MAX_UPGRADE_LEVEL then
			Net.SendTo(player, TideConfig.Net.ShopResult, {
				ok = false,
				upgradeId = upgradeId,
				message = "MAX LEVEL",
			})
			return
		end

		local cost = def.costs[curLv + 1]
		local ok, msg = PlayerData.TryPurchaseUpgrade(player, upgradeId, cost)

		if ok then
			-- Refresh active lantern light immediately if Lantern Lens was upgraded
			if upgradeId == "Lantern" then
				Tools.RefreshLanternStats(player)
			end
			Net.SendTo(player, TideConfig.Net.Alert, {
				text = string.format("%s LV %d — UPGRADED!", def.name, curLv + 1),
				kind = "extract",
			})
		end

		Net.SendTo(player, TideConfig.Net.ShopResult, {
			ok = ok,
			upgradeId = upgradeId,
			message = msg,
		})
	end)

	print("[GlassTide] Shop initialized (DockUpgradeBench ready — 4 upgrades)")
end

return Shop
