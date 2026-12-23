--!strict
-- Glass Tide (v1.4.1) — Deterministic Pixel-Art Arcade Control Deck Sprites (ZERO AI art, zero CDN).
-- Mirrors tools/generate_arcade_deck.py using DynamicImage + UIImageScale.ResampleMode = "Pixelated".

local ArcadeDeckSprites = {}

local function renderGrid(grid: { string }, palette: { [string]: Color }): DynamicImage
	local h = #grid
	local w = #grid[1]
	local img = DynamicImage.new(Vector2.new(w, h))
	for y = 1, h do
		local row = grid[y]
		for x = 1, w do
			local col = palette[string.sub(row, x, x)]
			if col ~= nil then
				img:SetPixel(Vector2.new(x - 1, y - 1), col)
			end
		end
	end
	return img
end

local JOY_PAL: { [string]: Color } = {
	["O"] = Color.fromRGB(12, 10, 18, 255),
	["R"] = Color.fromRGB(218, 44, 48, 255),
	["H"] = Color.fromRGB(255, 168, 152, 255),
	["D"] = Color.fromRGB(124, 18, 24, 255),
	["S"] = Color.fromRGB(146, 156, 174, 255),
	["W"] = Color.fromRGB(224, 232, 242, 255),
	["M"] = Color.fromRGB(64, 70, 86, 255),
	["K"] = Color.fromRGB(28, 28, 38, 255),
	["G"] = Color.fromRGB(96, 104, 122, 255),
}

local JOY_GRID = {
	".........OOOOOO.........",
	".......OORRRRRROO.......",
	"......ORHHHRRRRRRO......",
	".....ORHHHHRRRRRRDO.....",
	".....ORRRRRRRRRRRDO.....",
	".....ORRRRRRRRRRRDO.....",
	"......ORRRRRRRRRDO......",
	".......OODDDDDDOO.......",
	".........OOWSOO.........",
	".........OOWSOO.........",
	".........OOWSOO.........",
	".........OOWSOO.........",
	"......OOOKKKKKKOOO......",
	"...OOOKKKKKKKKKKKKOOO...",
	"..OOGGGGGGGGGGGGGGGGOO..",
	".OGOWGMMMMMMMMMMMMGWOGO.",
	".OGGGMMMMMMMMMMMMMMGGGO.",
	".OOMMMMMMMMMMMMMMMMMMOO.",
	"..OOOOOOOOOOOOOOOOOOOO..",
}

local BTN_PAL: { [string]: Color } = {
	["O"] = Color.fromRGB(12, 10, 18, 255),
	["K"] = Color.fromRGB(32, 30, 44, 255),
	["C"] = Color.fromRGB(48, 212, 198, 255),
	["c"] = Color.fromRGB(166, 255, 248, 255),
	["d"] = Color.fromRGB(20, 118, 118, 255),
	["A"] = Color.fromRGB(240, 174, 58, 255),
	["a"] = Color.fromRGB(255, 238, 158, 255),
	["b"] = Color.fromRGB(152, 92, 22, 255),
	["R"] = Color.fromRGB(228, 52, 56, 255),
	["r"] = Color.fromRGB(255, 168, 164, 255),
	["q"] = Color.fromRGB(132, 22, 28, 255),
	["E"] = Color.fromRGB(54, 206, 118, 255),
	["e"] = Color.fromRGB(176, 255, 206, 255),
	["f"] = Color.fromRGB(24, 114, 64, 255),
}

local BTN_GRID = {
	"...OOOOOO......OOOOOO......OOOOOO......OOOOOO...",
	"..OKKKKKKO....OKKKKKKO....OKKKKKKO....OKKKKKKO..",
	".OKccCCCCKO..OKaaAAAAKO..OKrrRRRRKO..OKeeEEEEKO.",
	".OKcCCCCCdO..OKaAAAAAbO..OKrRRRRRqO..OKeEEEEEOO.",
	".OKCCCCCCdO..OKAAAAAAbO..OKRRRRRRqO..OKEEEEEEOO.",
	"..OKddddKO....OKbbbbKO....OKqqqqKO....OKffffKO..",
	"...OOOOOO......OOOOOO......OOOOOO......OOOOOO...",
}

local cache: { [string]: DynamicImage } = {}
local assets: { [string]: string } = {}

function ArcadeDeckSprites.GetAsset(name: string): string
	if assets[name] ~= nil then
		return assets[name]
	end
	local img: DynamicImage? = nil
	if name == "arcade_joystick" then
		img = renderGrid(JOY_GRID, JOY_PAL)
	elseif name == "arcade_buttons" then
		img = renderGrid(BTN_GRID, BTN_PAL)
	end
	if not img then
		return ""
	end
	cache[name] = img
	local id = img.Asset or ""
	assets[name] = id
	return id
end

return ArcadeDeckSprites
