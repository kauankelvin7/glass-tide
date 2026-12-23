--!strict
-- Glass Tide (v1.3.14) — Deterministic 8-Frame 16-Bit Pixel-Art Late-Afternoon Ocean Sunset Backdrop.
-- Mirrors tools/generate_sunset_frames.py (240x135 retro grid, fixed seed=42, ZERO AI art, zero CDN).
-- Uses static base buffer copy + async task.wait() yield per frame so it uses minimal script budget!

local SunsetBackdrop = {}

local W = 240
local H = 135
local FRAMES = 8
local HORIZON_Y = 78
local SUN_X = 120.0
local SUN_Y = 82.0
local SUN_R = 22.0

local BAYER_4X4 = {
	{ 0, 8, 2, 10 },
	{ 12, 4, 14, 6 },
	{ 3, 11, 1, 9 },
	{ 15, 7, 13, 5 },
}

local function packRGBA(r: number, g: number, b: number, a: number?): number
	local alpha = a or 255
	return bit32.bor(
		bit32.lshift(alpha, 24),
		bit32.lshift(b, 16),
		bit32.lshift(g, 8),
		r
	)
end

local function lerpPacked(c0: { number }, c1: { number }, t: number): number
	local r = math.floor(c0[1] + (c1[1] - c0[1]) * t + 0.5)
	local g = math.floor(c0[2] + (c1[2] - c0[2]) * t + 0.5)
	local b = math.floor(c0[3] + (c1[3] - c0[3]) * t + 0.5)
	return packRGBA(r, g, b, 255)
end

local SKY_STOPS = {
	{ 0.00, { 0x1A, 0x15, 0x38 } },
	{ 0.28, { 0x4A, 0x25, 0x4F } },
	{ 0.56, { 0xB8, 0x43, 0x55 } },
	{ 0.80, { 0xEB, 0x7A, 0x3C } },
	{ 1.00, { 0xFF, 0xD2, 0x7D } },
}

local OCEAN_STOPS = {
	{ 0.00, { 0x1C, 0x40, 0x5A } },
	{ 0.38, { 0x13, 0x36, 0x4E } },
	{ 1.00, { 0x0A, 0x1F, 0x33 } },
}

local C_SUN_CORE = packRGBA(0xFF, 0xF3, 0xB8)
local C_SUN_RIM = packRGBA(0xFF, 0xBE, 0x55)
local C_SUN_HALO = { 0xFF, 0x9F, 0x4A }
local C_GOLD_BRIGHT = packRGBA(0xFF, 0xF3, 0xB8)
local C_GOLD_MID = packRGBA(0xFF, 0xBA, 0x52)
local C_GOLD_WARM = { 0xD9, 0x6E, 0x3A }
local C_GOLD_WARM_P = packRGBA(0xD9, 0x6E, 0x3A)
local C_CLOUD_TOP = packRGBA(0x3D, 0x1E, 0x49)
local C_CLOUD_MID = packRGBA(0x9B, 0x3F, 0x58)
local C_CLOUD_LIT = packRGBA(0xFF, 0xC9, 0x6B)
local C_SILHOUETTE = packRGBA(0x11, 0x0C, 0x1C)
local C_SILHOUETTE_DARK = { 0x09, 0x08, 0x12 }
local C_WAVE_HI = packRGBA(0x2D, 0x62, 0x80)
local C_WAVE_SOFT = packRGBA(0x1E, 0x47, 0x62)
local C_LANTERN = packRGBA(0xFF, 0xBE, 0x4A)
local C_QUARTZ = packRGBA(0x38, 0xD9, 0xC8)
local C_STAR_DIM = packRGBA(0xC9, 0xB8, 0xD8)

local function ditheredRamp(stops: { any }, u: number, x: number, y: number): { number }
	local uu = math.clamp(u, 0, 1)
	local bayer = (BAYER_4X4[(y % 4) + 1][(x % 4) + 1] + 0.5) / 16.0
	for i = 1, #stops - 1 do
		local u0 = stops[i][1]
		local c0 = stops[i][2]
		local u1 = stops[i + 1][1]
		local c1 = stops[i + 1][2]
		if uu <= u1 then
			local lt = (uu - u0) / math.max(1e-5, u1 - u0)
			return if lt > bayer then c1 else c0
		end
	end
	return stops[#stops][2]
end

local CLOUDS: { { any } } = {
	{ 28,  26, { { -16, 0, 12, 3 }, { -4, -3, 14, 5 }, { 10, -2, 12, 4 }, { 22, 0, 9, 3 } }, 1.0 },
	{ 176, 24, { { -18, 0, 13, 3 }, { -4, -4, 15, 5 }, { 12, -2, 13, 4 }, { 24, 0, 10, 3 } }, 1.0 },
	{ 66,  44, { { -22, 0, 14, 3 }, { -8, -3, 14, 4 }, { 6, -4, 13, 5 }, { 18, -1, 14, 3 }, { 30, 0, 9, 2 } }, 0.5 },
	{ 198, 48, { { -18, 0, 12, 3 }, { -4, -3, 13, 4 }, { 10, -2, 11, 4 }, { 22, 0, 10, 2 } }, 0.5 },
	{ 14,  60, { { -12, 0, 10, 2 }, { 0, -2, 12, 3 }, { 12, 0, 10, 2 } }, 0.5 },
	{ 222, 62, { { -12, 0, 10, 2 }, { 0, -2, 11, 3 }, { 12, 0, 10, 2 } }, 0.5 },
}

local STARS: { { number } } = {}
local WAVE_BARS: { { number } } = {}
local SUN_GLINTS: { { number } } = {}
do
	local s = 424242
	local function nextRand(): number
		s = (s * 1664525 + 1013904223) % 4294967296
		return s / 4294967296
	end
	for _ = 1, 30 do
		table.insert(STARS, {
			8 + math.floor(nextRand() * (W - 16)),
			4 + math.floor(nextRand() * 25),
			nextRand() * 6.283,
		})
	end
	local oceanH = H - HORIZON_Y - 1
	for wy = 3, oceanH - 1, 3 do
		local v = wy / oceanH
		local count = math.max(3, math.floor(9 - v * 5))
		for _ = 1, count do
			local bx = math.floor(nextRand() * W)
			local blen = math.floor(6 + v * 12 + nextRand() * (6 + v * 14))
			local spd = if wy % 6 == 0 then 1 else -1
			table.insert(WAVE_BARS, { bx, HORIZON_Y + wy, blen, spd })
		end
	end
	for wy = 0, H - HORIZON_Y - 1 do
		local v = wy / oceanH
		table.insert(SUN_GLINTS, { wy, math.floor(17 + v * 26), nextRand() * 6.283 })
	end
end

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
	-- Sky + low almost-submerged setting sun + warm halo
	for y = 0, HORIZON_Y - 1 do
		local u = y / (HORIZON_Y - 1)
		for x = 0, W - 1 do
			local cRGB = ditheredRamp(SKY_STOPS, u, x, y)
			local packed = packRGBA(cRGB[1], cRGB[2], cRGB[3])
			local dx = x - SUN_X
			local dy = y - SUN_Y
			local d = math.sqrt(dx * dx + dy * dy)
			if d < SUN_R - 3.0 then
				packed = C_SUN_CORE
			elseif d < SUN_R then
				packed = C_SUN_RIM
			elseif d < SUN_R + 20.0 then
				local ht = 1.0 - (d - SUN_R) / 20.0
				local bayer = (BAYER_4X4[(y % 4) + 1][(x % 4) + 1] + 0.5) / 16.0
				if ht * 0.72 > bayer then
					packed = lerpPacked(cRGB, C_SUN_HALO, 0.62)
				end
			end
			buffer.writeu32(buf, (y * W + x) * 4, packed)
		end
	end

	-- Static deep twilight ocean base
	local oceanH = H - HORIZON_Y - 1
	for y = HORIZON_Y, H - 1 do
		local wy = y - HORIZON_Y
		local v = wy / oceanH
		for x = 0, W - 1 do
			local cRGB = ditheredRamp(OCEAN_STOPS, v, x, y)
			local packed = packRGBA(cRGB[1], cRGB[2], cRGB[3])
			if wy < 14 and (x < 34 or x > 206) then
				packed = lerpPacked(cRGB, C_SILHOUETTE_DARK, 0.42 * (1.0 - wy / 14.0))
			end
			buffer.writeu32(buf, (y * W + x) * 4, packed)
		end
	end
	return buf
end

local function overlayArchipelago(buf: buffer)
	-- Grounded far-left cliff & Bell Tower silhouette (drawn OVER clouds!)
	for x = 0, 55 do
		local t = x / 55.0
		local h = math.max(0, math.floor(19 * (1.0 - t) ^ 1.35 + 2.0 * math.sin(x * 0.22) + (if x < 28 then 3 else 0)))
		for dy = 0, h - 1 do
			setBufPixel(buf, x, HORIZON_Y - 1 - dy, C_SILHOUETTE)
		end
	end
	for x = 16, 24 do
		for y = HORIZON_Y - 31, HORIZON_Y - 1 do
			if y < HORIZON_Y - 26 then
				if math.abs(x - 20.0) <= (y - (HORIZON_Y - 31)) then
					setBufPixel(buf, x, y, C_SILHOUETTE)
				end
			elseif y >= HORIZON_Y - 23 and y <= HORIZON_Y - 19 and x >= 19 and x <= 21 then
				if x == 20 and (y == HORIZON_Y - 21 or y == HORIZON_Y - 20) then
					setBufPixel(buf, x, y, C_LANTERN)
				else
					local u = y / (HORIZON_Y - 1)
					local sky = ditheredRamp(SKY_STOPS, u, x, y)
					setBufPixel(buf, x, y, packRGBA(sky[1], sky[2], sky[3]))
				end
			else
				setBufPixel(buf, x, y, C_SILHOUETTE)
			end
		end
	end

	-- Grounded far-right cliff & broken ruin arches
	for x = 186, W - 1 do
		local rx = (x - 186) / 53.0
		local h = math.max(0, math.floor(rx ^ 1.15 * 19 + 2.2 * math.sin(x * 0.28)))
		for dy = 0, h - 1 do
			setBufPixel(buf, x, HORIZON_Y - 1 - dy, C_SILHOUETTE)
		end
	end
	for _, px in { 200, 201, 208, 209, 216, 217 } do
		local top = HORIZON_Y - (if px < 210 then 19 else 16)
		for y = top, HORIZON_Y - 1 do
			setBufPixel(buf, px, y, C_SILHOUETTE)
		end
	end
	for x = 200, 209 do
		setBufPixel(buf, x, HORIZON_Y - 19, C_SILHOUETTE)
		setBufPixel(buf, x, HORIZON_Y - 18, C_SILHOUETTE)
	end
	setBufPixel(buf, 229, HORIZON_Y - 16, C_QUARTZ)
	setBufPixel(buf, 230, HORIZON_Y - 16, C_QUARTZ)
end

local function buildDynamicFrame(baseBuf: buffer, frameIdx: number): string
	local phase = (frameIdx / FRAMES) * 2.0 * math.pi
	local buf = buffer.create(W * H * 4)
	buffer.copy(buf, 0, baseBuf, 0, W * H * 4)

	-- 1. Subtle twinkling zenith stars
	for _, st in STARS do
		local tw = 0.5 + 0.5 * math.sin(phase + st[3])
		if tw > 0.35 then
			setBufPixel(buf, st[1], st[2], if tw > 0.72 then C_SUN_CORE else C_STAR_DIM)
		end
	end

	-- 2. Fluffy multi-puff coastal sunset clouds drifting gently
	for _, cl in CLOUDS do
		local bx: number = cl[1]
		local by: number = cl[2]
		local puffs: { { number } } = cl[3]
		local spd: number = cl[4]
		local cxBase = ((bx + frameIdx * 2 * spd) % (W + 80)) - 40
		for _, pf in puffs do
			local pcx = cxBase + pf[1]
			local pcy = by + pf[2]
			local rx = pf[3]
			local ry = pf[4]
			for dy = -ry, ry do
				local py = math.floor(pcy + dy)
				if py >= 2 and py < HORIZON_Y - 2 and py <= by + 1 then
					local span = math.floor(rx * math.sqrt(math.max(0.0, 1.0 - (dy / (ry + 0.55)) ^ 2)))
					for dx = -span, span do
						local px = math.floor(pcx + dx)
						if px >= 0 and px < W then
							local pCol = C_CLOUD_MID
							if py >= by - 1 then
								pCol = C_CLOUD_LIT
							elseif dy <= -ry + 1 then
								pCol = C_CLOUD_TOP
							end
							setBufPixel(buf, px, py, pCol)
						end
					end
				end
			end
		end
	end

	-- 3. Silhouettes crisp in front of clouds
	overlayArchipelago(buf)

	-- 4. Warm shimmering horizon waterline sparkle
	for wy = 0, 2 do
		local py = HORIZON_Y + wy
		for x = 0, W - 1 do
			if ((x + wy + frameIdx) % 2 == 0) then
				setBufPixel(buf, x, py, C_GOLD_WARM_P)
			end
		end
	end

	-- 5. Sleek horizontal rolling pixel wave crests
	for _, wb in WAVE_BARS do
		local bx, py, blen, spd = wb[1], wb[2], wb[3], wb[4]
		local startX = math.floor(bx + frameIdx * spd * 2)
		for k = 0, blen - 1 do
			local px = (startX + k) % W
			local isEdge = (k == 0 or k == blen - 1)
			setBufPixel(buf, px, py, if isEdge then C_WAVE_SOFT else C_WAVE_HI)
		end
	end

	-- 6. Crisp horizontal shimmering golden sunset reflection bars beneath setting sun
	local oceanH = H - HORIZON_Y - 1
	for _, sg in SUN_GLINTS do
		local wy, halfW, rseed = sg[1], sg[2], sg[3]
		if not (wy % 2 == 1 and wy > 5) then
			local py = HORIZON_Y + wy
			local v = wy / oceanH
			local sway = math.sin(phase + wy * 0.35 + rseed) * (2.5 + v * 4.5)
			local barW = math.floor(halfW * (0.62 + 0.38 * math.abs(math.sin(phase + rseed))))
			local cx = math.floor(SUN_X + sway)
			for x = cx - barW, cx + barW do
				if x >= 0 and x < W then
					local norm = math.abs(x - cx) / math.max(1, barW)
					local spark = math.sin(x * 0.55 + frameIdx * 1.57 + rseed)
					if norm < 0.38 or (norm < 0.65 and spark > -0.2) then
						setBufPixel(buf, x, py, if norm < 0.34 then C_GOLD_BRIGHT else C_GOLD_MID)
					elseif norm < 0.92 and spark > 0.35 then
						setBufPixel(buf, x, py, if wy < 22 then C_GOLD_MID else C_GOLD_WARM_P)
					end
				end
			end
		end
	end

	local img = DynamicImage.new(Vector2.new(W, H))
	img:WritePixels(buf)
	table.insert(frameImages, img)
	return img.Asset or ""
end

function SunsetBackdrop.Prewarm()
	if built then
		return
	end
	built = true
	local base = buildStaticBase()
	staticBaseBuf = base
	-- Build frame 1 immediately so the CRT screen shows the sunset ocean right after boot!
	frameAssets[1] = buildDynamicFrame(base, 0)
	-- Build frames 2..8 asynchronously with 1 yield per frame (0 instruction-budget risk!)
	task.spawn(function()
		for i = 1, FRAMES - 1 do
			task.wait()
			frameAssets[i + 1] = buildDynamicFrame(base, i)
		end
		print(string.format("[GlassTide] SunsetBackdrop ready (%d/%d frames, %dx%d pixel art)", #frameAssets, FRAMES, W, H))
	end)
end

function SunsetBackdrop.GetFrameCount(): number
	return #frameAssets
end

function SunsetBackdrop.GetFrameAsset(idx1Based: number): string
	if not built then
		SunsetBackdrop.Prewarm()
	end
	local n = #frameAssets
	if n == 0 then
		return ""
	end
	local wrapped = ((idx1Based - 1) % n) + 1
	return frameAssets[wrapped]
end

return SunsetBackdrop
