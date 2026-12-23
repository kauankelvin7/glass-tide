--!strict
-- Autorun entry point for Glass Tide client Lobby, HUD, Stage 2 HUD, Tool FX, Helmet FX, Cavern Zone & Procedural DSP SoundFX.
require("../client/LobbyHUD.client")
local Stage2HUD = require("../client/Stage2HUD.client")
local TideHUD = require("../client/TideHUD.client")
local ToolsFX = require("../client/ToolsFX.client")
local HelmetFX = require("../client/HelmetFX.client")
require("../client/SoundFX.client")
require("../client/CavernZone.client")

function Update(dt: number)
	TideHUD.UpdateHourglass(dt)
	Stage2HUD.UpdateFX(dt)
	ToolsFX.UpdateReticle(dt)
	HelmetFX.Update(dt)
end
