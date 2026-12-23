--!strict
-- Glass Tide (v1.2.2) — Client-Side Forced Stage 2 First-Person Camera,
-- DiverHelmet + Carried Crystal First-Person Local Auto-Hide, and Headlamp Look Sync.
--   1. Forced First-Person in Stage 2: locks native CameraOrbit (Distance=0, MinDistance=0, MaxDistance=0)
--      while in STAGE_2, cleanly restoring normal 3rd-person zoom when returning to STAGE_1 / LOBBY.
--   2. First-Person Local Auto-Hide (camDist < 2.2u OR Stage 2 forced 1P):
--      Locally hides ALL visual Shape parts of DiverHelmet AND any carried relic/crystal/key
--      parented to Players.Local.Avatar via :Override(Entity.Visible, false),
--      NEVER hiding VisorPointLight, VisorSpotLight, or Stage2Pickaxe!
--   3. Throttled HeadlampAim (~15 Hz) so server VisorSpotLight aims via LocalRotation only.

local TideConfig = require("../shared/TideConfig")
local LobbyHUD = require("./LobbyHUD.client")

local HelmetFX = {}

local FIRST_PERSON_HIDE_DIST = 2.2
local AIM_SEND_INTERVAL = 0.066 -- ~15 Hz
local AIM_MIN_DOT_DIFF = 0.9990

local currentStage = "STAGE_1"
local lampOn = false
local aimAccum = 0.0
local lastSentDir = Vector3.new(0, 0, -1)

local trackedHelmet: Entity? = nil
local lastHidden: boolean? = nil
local hiddenCarriedParts: { [Entity]: boolean } = {}

local fpLocked = false
local savedOrbitDist = 14.0
local savedOrbitMin = 0.0
local savedOrbitMax = 24.0

Net.On(TideConfig.Net.ToolState, function(data)
	lampOn = data.lanternOn == true
end)

Net.On(TideConfig.Net.StageState, function(data)
	currentStage = data.stage
end)

local function isCarriedRelicOrCrystal(name: string): boolean
	return string.sub(name, 1, 10) == "QuartzCore"
		or string.sub(name, 1, 14) == "BrassAstrolabe"
		or string.sub(name, 1, 15) == "HorologistHeart"
		or string.sub(name, 1, 11) == "AbyssalCore"
		or name == "Stage2RawCrystal"
		or name == "CavernDoorKey"
end

local function setTreeShapeVisibility(root: Entity, visible: boolean)
	if root.Shape ~= nil then
		root:Override(Entity.Visible, visible)
	end
	for _, desc in root:Descendants() do
		if desc:IsAlive() and desc.Shape ~= nil then
			desc:Override(Entity.Visible, visible)
		end
	end
end

local function syncCarriedFirstPersonHide(av: Entity, hide: boolean)
	local currentlyCarried: { [Entity]: boolean } = {}
	for _, child in av:Children() do
		if child:IsAlive() and isCarriedRelicOrCrystal(child.Name or "") then
			currentlyCarried[child] = true
			if hide then
				if not hiddenCarriedParts[child] then
					setTreeShapeVisibility(child, false)
					hiddenCarriedParts[child] = true
				end
			else
				if hiddenCarriedParts[child] then
					setTreeShapeVisibility(child, true)
					hiddenCarriedParts[child] = nil
				end
			end
		end
	end
	-- Restore any dropped/detached carried entity that was previously locally hidden
	for ent in table.clone(hiddenCarriedParts) do
		if not currentlyCarried[ent] then
			if ent:IsAlive() then
				setTreeShapeVisibility(ent, true)
			end
			hiddenCarriedParts[ent] = nil
		end
	end
end

local function updateStage2FirstPersonLock(cam: Entity?)
	local wantsLock = (currentStage == "STAGE_2") and not LobbyHUD.IsGameplayBlocked()
	if not cam or not cam:IsAlive() or cam.CameraOrbit == nil then
		return
	end
	if wantsLock then
		if not fpLocked then
			local orb = cam.CameraOrbit
			savedOrbitDist = math.max(8.0, orb.Distance)
			savedOrbitMin = orb.MinDistance
			savedOrbitMax = math.max(16.0, orb.MaxDistance)
			fpLocked = true
			print(string.format("[GlassTide] Forced First-Person LOCKED for STAGE_2 (saved 3P dist=%.1f)", savedOrbitDist))
		end
		local orb = cam.CameraOrbit
		if orb.Distance ~= 0 or orb.MinDistance ~= 0 or orb.MaxDistance ~= 0 then
			cam.CameraOrbit = {
				Distance = 0,
				MinDistance = 0,
				MaxDistance = 0,
				SideOffset = 0,
			}
		end
	elseif fpLocked then
		fpLocked = false
		cam.CameraOrbit = {
			MinDistance = savedOrbitMin,
			MaxDistance = savedOrbitMax,
			Distance = savedOrbitDist,
		}
		print(string.format("[GlassTide] First-Person lock RELEASED -> restored 3P camera (dist=%.1f)", savedOrbitDist))
	end
end

function HelmetFX.Update(dt: number)
	local lp = Players.Local
	if not lp or not lp:IsAlive() then
		return
	end
	local av = lp.Avatar
	if not av or not av:IsAlive() then
		return
	end
	local head = av:FindDescendant("Head")
	if not head or not head:IsAlive() or not head.Position then
		return
	end
	local helmet = head:FindDescendant("DiverHelmet")
	local cam = World.Viewport.Camera

	-- 1. Enforce First-Person Camera in Stage 2 (restores 3P cleanly on Stage 1 / Lobby)
	updateStage2FirstPersonLock(cam)

	-- 2. First-person visual mesh auto-hide for DiverHelmet AND carried crystals/relics!
	--    (VisorPointLight & VisorSpotLight live on Avatar and are NEVER hidden!)
	local camDist = 99.0
	if cam and cam:IsAlive() and cam.Position then
		local dx = cam.Position.X - head.Position.X
		local dy = cam.Position.Y - head.Position.Y
		local dz = cam.Position.Z - head.Position.Z
		camDist = math.sqrt(dx * dx + dy * dy + dz * dz)
	end
	local shouldHide = (camDist < FIRST_PERSON_HIDE_DIST) or (currentStage == "STAGE_2")

	if helmet and helmet:IsAlive() then
		if helmet ~= trackedHelmet or shouldHide ~= lastHidden then
			trackedHelmet = helmet
			lastHidden = shouldHide
			setTreeShapeVisibility(helmet, not shouldHide)
			print(string.format(
				"[GlassTide] DiverHelmet meshes -> %s (camDist=%.2fu, stage=%s)",
				if shouldHide then "HIDDEN (first-person)" else "VISIBLE (third-person)",
				camDist,
				currentStage
			))
		end
	end

	syncCarriedFirstPersonHide(av, shouldHide)

	-- 3. Send camera look vector to server (~15 Hz) so VisorSpotLight aims where player looks
	if lampOn and cam and cam:IsAlive() then
		aimAccum += dt
		if aimAccum >= AIM_SEND_INTERVAL then
			aimAccum = 0.0
			local f = cam:ToGlobalDirection(Vector3.new(0, 0, -1))
			if f.Magnitude > 0.01 then
				local unit = f.Unit
				local dot = unit.X * lastSentDir.X + unit.Y * lastSentDir.Y + unit.Z * lastSentDir.Z
				if dot < AIM_MIN_DOT_DIFF then
					lastSentDir = unit
					Net.Send(TideConfig.Net.HeadlampAim, {
						dirX = unit.X,
						dirY = unit.Y,
						dirZ = unit.Z,
					})
				end
			end
		end
	end
end

return HelmetFX
