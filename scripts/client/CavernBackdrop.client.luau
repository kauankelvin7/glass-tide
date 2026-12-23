--!strict
-- Glass Tide (v1.4.1) — Deterministic 8-Frame 16-Bit Pixel-Art Stage 2 Obsidian Cavern CRT Backdrop.
-- Mirrors tools/generate_cavern_frames.py (240x135 retro grid, ZERO AI art, zero CDN).
-- Uses static base buffer copy + async task.wait() yield per frame (0 instruction-budget risk!).

local CavernBackdrop = {}

local W = 240
local H = 135
local FRAMES = 8

local function packRGBA(r: number, g: number, b: number, a: number?): number
	local alpha = a or 255
	return bit32.bor(
		bit32.lshift(alpha, 24),
		bit32.lshift(b, 16),
		bit32.lshift(g, 8),
		r
	)
end

local C_VOID = packRGBA(4, 4, 6)
local C_ROCK_DARK = packRGBA(11, 9, 16)
local C_ROCK_MID = packRGBA(20, 16, 28)
local C_ROCK_RIM = packRGBA(34, 24, 40)
local C_CYAN_DIM = packRGBA(28, 128, 132)
local C_CYAN_HI = packRGBA(84, 232, 224)
local C_EYE_HALO = packRGBA(58, 4, 8)
local C_EYE_AURA = packRGBA(138, 8, 12)
local C_EYE_CORE = packRGBA(255, 24, 24)
local C_EYE_GLINT = packRGBA(255, 198, 198)

local frameAssets: { string } = {}
local frameImages: { DynamicImage } = {}
local staticBaseBuf: buffer? = nil
local built = false

local function setBufPixel(buf: buffer, x: number, y: number, packed: number)
	if x >= 0 and x < W and y >= 0 and y < H then
		buffer.writeu32(buf, (y * W + x) * 4, packed)
	end
end

local function buildStaticBase(): buffer
	local buf = buffer.create(W * H * 4)
	for i = 0, W * H - 1 do
		buffer.writeu32(buf, i * 4, C_VOID)
	end

	-- Jagged ceiling stalactites
	local spikes: { { number } } = { { 28, 34, 11 }, { 68, 28, 9 }, { 120, 22, 10 }, { 174, 31, 10 }, { 212, 36, 12 } }
	for x = 0, W - 1 do
		local depth = math.floor(12 + 7 * math.sin(x * 0.14) + 5 * math.abs(math.sin(x * 0.37 + 1.1)))
		for _, sp in spikes do
			local dx = math.abs(x - sp[1])
			if dx < sp[3] then
				depth = math.max(depth, math.floor(sp[2] * (1.0 - dx / sp[3])))
			end
		end
		for y = 0, math.min(H - 1, depth - 1) do
			local col = if y == depth - 1 then C_ROCK_RIM elseif y >= depth - 4 then C_ROCK_MID else C_ROCK_DARK
			buffer.writeu32(buf, (y * W + x) * 4, col)
		end
	end

	-- Jagged rock side cliffs
	for y = 0, H - 1 do
		local leftW = math.floor(14 + 6 * math.sin(y * 0.11) + 4 * math.abs(math.cos(y * 0.25)))
		local rightW = math.floor(14 + 6 * math.cos(y * 0.10) + 4 * math.abs(math.sin(y * 0.27)))
		for x = 0, leftW - 1 do
			local col = if x == leftW - 1 then C_ROCK_RIM elseif x >= leftW - 4 then C_ROCK_MID else C_ROCK_DARK
			buffer.writeu32(buf, (y * W + x) * 4, col)
		end
		for x = W - rightW, W - 1 do
			local col = if x == W - rightW then C_ROCK_RIM elseif x <= W - rightW + 3 then C_ROCK_MID else C_ROCK_DARK
			buffer.writeu32(buf, (y * W + x) * 4, col)
		end
	end

	-- Jagged cavern floor
	for x = 0, W - 1 do
		local fh = math.floor(12 + 5 * math.sin(x * 0.12 + 0.5) + 4 * math.abs(math.cos(x * 0.29)))
		for dy = 0, fh - 1 do
			local y = H - 1 - dy
			local col = if dy == fh - 1 then C_ROCK_RIM elseif dy >= fh - 3 then C_ROCK_MID else C_ROCK_DARK
			buffer.writeu32(buf, (y * W + x) * 4, col)
		end
	end

	return buf
end

local function drawEyePair(buf: buffer, cx: number, cy: number, sep: number, rw: number, rh: number, slant: number, pupilDx: number, blinkFactor: number, mainPair: boolean)
	if blinkFactor <= 0.12 then
		for _, side in { -1, 1 } do
			local ex = math.floor(cx + side * sep)
			for dx = -rw, rw do
				local px = ex + dx
				local py = math.floor(cy + side * dx * slant * 0.25)
				setBufPixel(buf, px, py, if math.abs(dx) > rw - 2 then C_EYE_AURA else C_EYE_CORE)
			end
		end
		return
	end

	local effH = math.max(1.2, rh * blinkFactor)
	local ySpan = math.floor(effH + 5)
	local xSpan = math.floor(rw + 6)
	for _, side in { -1, 1 } do
		local ex = cx + side * sep
		for dy = -ySpan, ySpan do
			for dx = -xSpan, xSpan do
				local px = math.floor(ex + dx)
				local py = math.floor(cy + dy)
				local sy = dy - side * dx * slant
				local nd = (dx / rw) ^ 2 + (sy / effH) ^ 2
				if nd <= 1.0 then
					setBufPixel(buf, px, py, if nd <= 0.58 then C_EYE_CORE else C_EYE_AURA)
				elseif (mainPair and nd <= 2.3) or (not mainPair and nd <= 1.9) then
					setBufPixel(buf, px, py, C_EYE_HALO)
				end
			end
		end
		local gx = math.floor(ex + pupilDx)
		local gy = math.floor(cy - math.max(0.0, effH * 0.22))
		setBufPixel(buf, gx, gy, C_EYE_GLINT)
		if mainPair then
			setBufPixel(buf, gx + 1, gy, C_EYE_GLINT)
		end
	end
end

local CRYSTALS: { { number } } = { { 32, 92 }, { 46, 108 }, { 196, 88 }, { 210, 106 }, { 62, 118 }, { 178, 117 } }
local MAIN_BLINK = { 1.0, 0.92, 0.65, 0.10, 0.72, 1.0, 0.85, 0.96 }
local LEFT_BLINK = { 0.75, 0.95, 1.0, 0.82, 0.10, 0.10, 0.78, 0.92 }
local RIGHT_BLINK = { 0.10, 0.70, 0.95, 1.0, 0.90, 0.65, 0.10, 0.55 }
local PUPIL_SHIFT = { 0, 1, 1, 0, -1, -1, 0, 1 }

local function buildDynamicFrame(baseBuf: buffer, frameIdx: number): string
	local f = frameIdx + 1
	local buf = buffer.create(W * H * 4)
	buffer.copy(buf, 0, baseBuf, 0, W * H * 4)

	local bright = (frameIdx % 4 == 0 or frameIdx % 4 == 1)
	local cCol = if bright then C_CYAN_HI else C_CYAN_DIM
	for _, cp in CRYSTALS do
		setBufPixel(buf, cp[1], cp[2], cCol)
		setBufPixel(buf, cp[1], cp[2] - 1, cCol)
		setBufPixel(buf, cp[1], cp[2] + 1, cCol)
		setBufPixel(buf, cp[1] - 1, cp[2], cCol)
	end

	drawEyePair(buf, 56, 62, 8, 5, 2.6, -0.18, PUPIL_SHIFT[f], LEFT_BLINK[f], false)
	drawEyePair(buf, 186, 56, 8, 5, 2.6, -0.16, -PUPIL_SHIFT[f], RIGHT_BLINK[f], false)
	drawEyePair(buf, 120, 68, 22, 14, 5.8, -0.18, PUPIL_SHIFT[f] * 2, MAIN_BLINK[f], true)

	local img = DynamicImage.new(Vector2.new(W, H))
	img:WritePixels(buf)
	table.insert(frameImages, img)
	return img.Asset or ""
end

function CavernBackdrop.Prewarm()
	if built then
		return
	end
	built = true
	local base = buildStaticBase()
	staticBaseBuf = base
	frameAssets[1] = buildDynamicFrame(base, 0)
	task.spawn(function()
		for i = 1, FRAMES - 1 do
			task.wait()
			frameAssets[i + 1] = buildDynamicFrame(base, i)
		end
		print(string.format("[GlassTide] CavernBackdrop ready (%d/%d frames, %dx%d pixel art)", #frameAssets, FRAMES, W, H))
	end)
end

function CavernBackdrop.GetFrameCount(): number
	return #frameAssets
end

function CavernBackdrop.GetFrameAsset(idx1Based: number): string
	if not built then
		CavernBackdrop.Prewarm()
	end
	local n = #frameAssets
	if n == 0 then
		return ""
	end
	local wrapped = ((idx1Based - 1) % n) + 1
	return frameAssets[wrapped]
end

return CavernBackdrop
