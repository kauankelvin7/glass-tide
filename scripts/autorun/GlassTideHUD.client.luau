--!strict
-- Autorun entry point for Glass Tide client Lobby, HUD, Stage 2 HUD, Tool FX, Helmet FX, Cavern Zone & Procedural DSP SoundFX.
local LobbyHUD = require("../client/LobbyHUD.client")
local Stage2HUD = require("../client/Stage2HUD.client")
local TideHUD = require("../client/TideHUD.client")
local ToolsFX = require("../client/ToolsFX.client")
local HelmetFX = require("../client/HelmetFX.client")
local SpawnFX = require("../client/SpawnFX.client")
require("../client/SoundFX.client")
require("../client/CavernZone.client")

-- v1.4.0.1: Disable built-in Shift-Lock input context globally (keep CameraZoom sibling intact)
-- so [Left Shift] strictly triggers Sprint across Lobby, Stage 1, and Stage 2.
local function disableShiftLockInput()
	local slToggle = World.FindDescendant("ShiftLockToggle")
	if slToggle and slToggle:IsAlive() then
		if slToggle.InputContext ~= nil then
			slToggle.InputContext = { Enabled = false }
		end
		for _, ch in slToggle:Descendants() do
			if ch:IsAlive() and ch.InputAction ~= nil then
				ch.InputAction = { Enabled = false }
			end
		end
	end
	if Input.RotationType ~= "MovementRelative" then
		Input.RotationType = "MovementRelative"
	end
end

disableShiftLockInput()
task.spawn(function()
	for _ = 1, 5 do
		task.wait(0.25)
		disableShiftLockInput()
	end
end)

function Update(dt: number)
	LobbyHUD.UpdateBoot(dt)
	TideHUD.UpdateHourglass(dt)
	Stage2HUD.UpdateFX(dt)
	ToolsFX.UpdateReticle(dt)
	HelmetFX.Update(dt)
	SpawnFX.Update(dt)
end
