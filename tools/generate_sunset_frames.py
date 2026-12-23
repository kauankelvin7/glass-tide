#!/usr/bin/env python3
"""
Glass Tide (v1.3.14) — Deterministic 8-Frame 16-Bit Pixel-Art Sunset Ocean Backdrop Generator.
ZERO AI-generated images, ZERO external deps (pure Python stdlib zlib/struct).
Renders at crisp retro 240x135 grid and upscales 4x NEAREST to 960x540 RGBA PNGs:
  assets/icons/arcade_sunset_0.png .. arcade_sunset_7.png
Fixed seed = 42. Seamless 8-frame cyclic wave/cloud/glint animation.
"""

import math
import os
import random
import struct
import zlib

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT_DIR, "assets", "icons")

W, H = 240, 135
UPSCALE = 4
FRAMES = 8
HORIZON_Y = 78
SUN_X, SUN_Y = 120.0, 82.0
SUN_R = 22.0

BAYER_4X4 = [
    [0,  8,  2, 10],
    [12, 4, 14,  6],
    [3, 11,  1,  9],
    [15, 7, 13,  5],
]

SKY_STOPS = [
    (0.00, (0x1A, 0x15, 0x38)),  # deep twilight indigo
    (0.28, (0x4A, 0x25, 0x4F)),  # warm dusk plum
    (0.56, (0xB8, 0x43, 0x55)),  # burnt coral-rose
    (0.80, (0xEB, 0x7A, 0x3C)),  # glowing tangerine
    (1.00, (0xFF, 0xD2, 0x7D)),  # luminous golden-amber horizon
]

OCEAN_STOPS = [
    (0.00, (0x1C, 0x40, 0x5A)),
    (0.38, (0x13, 0x36, 0x4E)),
    (1.00, (0x0A, 0x1F, 0x33)),
]

SUN_CORE = (0xFF, 0xF3, 0xB8)
SUN_RIM = (0xFF, 0xBE, 0x55)
SUN_HALO = (0xFF, 0x9F, 0x4A)
GOLD_BRIGHT = (0xFF, 0xF3, 0xB8)
GOLD_MID = (0xFF, 0xBA, 0x52)
GOLD_WARM = (0xD9, 0x6E, 0x3A)
CLOUD_TOP = (0x3D, 0x1E, 0x49)
CLOUD_MID = (0x9B, 0x3F, 0x58)
CLOUD_LIT = (0xFF, 0xC9, 0x6B)
SILHOUETTE = (0x11, 0x0C, 0x1C)
SILHOUETTE_DARK = (0x09, 0x08, 0x12)
WAVE_HI = (0x2D, 0x62, 0x80)
WAVE_SOFT = (0x1E, 0x47, 0x62)
LANTERN_AMBER = (0xFF, 0xBE, 0x4A)
QUARTZ_CYAN = (0x38, 0xD9, 0xC8)


def lerp_rgb(a, b, t):
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def dithered_ramp(stops, u: float, x: int, y: int):
    u = max(0.0, min(1.0, u))
    bayer = (BAYER_4X4[y & 3][x & 3] + 0.5) / 16.0
    for i in range(len(stops) - 1):
        u0, c0 = stops[i]
        u1, c1 = stops[i + 1]
        if u <= u1:
            local_t = (u - u0) / max(1e-5, (u1 - u0))
            return c1 if local_t > bayer else c0
    return stops[-1][1]


def build_stars():
    rng = random.Random(42)
    return [(rng.randint(8, W - 9), rng.randint(4, 28), rng.random() * 6.283) for _ in range(30)]


def build_archipelago_mask():
    mask = {}
    # Grounded far-left rocky cliff (x = 0..56)
    for x in range(0, 56):
        t = x / 55.0
        h = int(19 * (1.0 - t) ** 1.35 + 2.0 * math.sin(x * 0.22) + (3 if x < 28 else 0))
        h = max(0, h)
        for dy in range(h):
            mask[(x, HORIZON_Y - 1 - dy)] = SILHOUETTE
    # Grounded Bell Tower rising solidly from cliff down to horizon
    for x in range(16, 25):
        for y in range(HORIZON_Y - 31, HORIZON_Y):
            if y < HORIZON_Y - 26:
                if abs(x - 20.0) <= (y - (HORIZON_Y - 31)):
                    mask[(x, y)] = SILHOUETTE
            elif HORIZON_Y - 23 <= y <= HORIZON_Y - 19 and 19 <= x <= 21:
                if y in (HORIZON_Y - 21, HORIZON_Y - 20) and x == 20:
                    mask[(x, y)] = LANTERN_AMBER
                elif (x, y) in mask:
                    del mask[(x, y)]
            else:
                mask[(x, y)] = SILHOUETTE

    # Grounded far-right rocky cliff & broken aqueduct arches (x = 186..239)
    for x in range(186, W):
        rx = (x - 186) / 53.0
        h = max(0, int(rx ** 1.15 * 19 + 2.2 * math.sin(x * 0.28)))
        for dy in range(h):
            mask[(x, HORIZON_Y - 1 - dy)] = SILHOUETTE
    for px in (200, 201, 208, 209, 216, 217):
        top = HORIZON_Y - (19 if px < 210 else 16)
        for y in range(top, HORIZON_Y):
            mask[(px, y)] = SILHOUETTE
    for x in range(200, 210):
        mask[(x, HORIZON_Y - 19)] = SILHOUETTE
        mask[(x, HORIZON_Y - 18)] = SILHOUETTE
    mask[(229, HORIZON_Y - 16)] = QUARTZ_CYAN
    mask[(230, HORIZON_Y - 16)] = QUARTZ_CYAN
    return mask


# Multi-puff organic coastal sunset clouds: list of (baseX, baseY, puffs[(dx, dy, rx, ry)], speed)
CLOUDS = [
    (28,  26, [(-16, 0, 12, 3), (-4, -3, 14, 5), (10, -2, 12, 4), (22, 0, 9, 3)], 1.0),
    (176, 24, [(-18, 0, 13, 3), (-4, -4, 15, 5), (12, -2, 13, 4), (24, 0, 10, 3)], 1.0),
    (66,  44, [(-22, 0, 14, 3), (-8, -3, 14, 4), (6, -4, 13, 5), (18, -1, 14, 3), (30, 0, 9, 2)], 0.5),
    (198, 48, [(-18, 0, 12, 3), (-4, -3, 13, 4), (10, -2, 11, 4), (22, 0, 10, 2)], 0.5),
    (14,  60, [(-12, 0, 10, 2), (0, -2, 12, 3), (12, 0, 10, 2)], 0.5),
    (222, 62, [(-12, 0, 10, 2), (0, -2, 11, 3), (12, 0, 10, 2)], 0.5),
]

STARS = build_stars()
ARCH_MASK = build_archipelago_mask()


def build_wave_bars():
    rng = random.Random(42)
    bars = []
    # Perspective horizontal wave lines across ocean (more dense near horizon)
    for wy in range(3, H - HORIZON_Y - 1, 3):
        v = wy / (H - HORIZON_Y - 1)
        count = max(3, int(9 - v * 5))
        for _ in range(count):
            bx = rng.randint(0, W - 1)
            blen = rng.randint(int(6 + v * 12), int(12 + v * 26))
            spd = 1 if (wy % 6 == 0) else -1
            bars.append((bx, HORIZON_Y + wy, blen, spd))
    return bars


def build_sun_glints():
    rng = random.Random(101)
    rows = []
    for wy in range(0, H - HORIZON_Y):
        v = wy / max(1, H - HORIZON_Y - 1)
        half_w = int(17 + v * 26)
        row_seed = rng.random() * 6.283
        rows.append((wy, half_w, row_seed))
    return rows


WAVE_BARS = build_wave_bars()
SUN_GLINTS = build_sun_glints()


def render_frame(frame: int):
    phase = (frame / FRAMES) * 2.0 * math.pi
    buf = [[(0, 0, 0) for _ in range(W)] for _ in range(H)]

    # 1. Sky + almost-submerged setting sun + warm halo
    for y in range(HORIZON_Y):
        u = y / max(1, HORIZON_Y - 1)
        for x in range(W):
            col = dithered_ramp(SKY_STOPS, u, x, y)
            dx = x - SUN_X
            dy = y - SUN_Y
            d = math.sqrt(dx * dx + dy * dy)
            if d < SUN_R - 3.0:
                col = SUN_CORE
            elif d < SUN_R:
                col = SUN_RIM
            elif d < SUN_R + 20.0:
                ht = 1.0 - (d - SUN_R) / 20.0
                bayer = (BAYER_4X4[y & 3][x & 3] + 0.5) / 16.0
                if ht * 0.72 > bayer:
                    col = lerp_rgb(col, SUN_HALO, 0.62)
            buf[y][x] = col

    # 2. Subtle twinkling zenith stars
    for sx, sy, s_ph in STARS:
        tw = 0.5 + 0.5 * math.sin(phase + s_ph)
        if tw > 0.35:
            buf[sy][sx] = SUN_CORE if tw > 0.72 else (0xC9, 0xB8, 0xD8)

    # 3. Fluffy multi-puff coastal sunset clouds drifting gently
    for bx, by, puffs, spd in CLOUDS:
        cx_base = (bx + frame * 2 * spd) % (W + 80) - 40
        for dx0, dy0, rx, ry in puffs:
            pcx = cx_base + dx0
            pcy = by + dy0
            for dy in range(-ry, ry + 1):
                py = int(pcy + dy)
                if not (2 <= py < HORIZON_Y - 2):
                    continue
                if py > by + 1:
                    continue  # crisp flat atmospheric cloud base!
                span = int(rx * math.sqrt(max(0.0, 1.0 - (dy / (ry + 0.55)) ** 2)))
                for dx in range(-span, span + 1):
                    px = int(pcx + dx)
                    if not (0 <= px < W):
                        continue
                    if py >= by - 1:
                        c = CLOUD_LIT
                    elif dy <= -ry + 1:
                        c = CLOUD_TOP
                    else:
                        c = CLOUD_MID
                    buf[py][px] = c

    # 4. Grounded distant Vitreous Archipelago silhouettes
    for (ax, ay), acol in ARCH_MASK.items():
        if 0 <= ax < W and 0 <= ay < HORIZON_Y:
            buf[ay][ax] = acol

    # 5. Deep twilight teal-navy ocean base + subtle horizontal water shading
    for y in range(HORIZON_Y, H):
        wy = y - HORIZON_Y
        v = wy / max(1, (H - HORIZON_Y - 1))
        for x in range(W):
            col = dithered_ramp(OCEAN_STOPS, v, x, y)
            if wy < 3 and ((x + wy + frame) & 1) == 0:
                col = lerp_rgb(col, GOLD_WARM, 0.42 * (1.0 - wy / 3.0))
            if wy < 14 and (x < 34 or x > 206):
                col = lerp_rgb(col, SILHOUETTE_DARK, 0.42 * (1.0 - wy / 14.0))
            buf[y][x] = col

    # 6. Sleek horizontal rolling pixel wave crests
    for bx, py, blen, spd in WAVE_BARS:
        start_x = int(bx + frame * spd * 2)
        for k in range(blen):
            px = (start_x + k) % W
            if 0 <= py < H:
                edge = (k == 0 or k == blen - 1)
                buf[py][px] = WAVE_SOFT if edge else WAVE_HI

    # 7. Crisp horizontal shimmering golden sunset reflection bars beneath setting sun
    for wy, half_w, rseed in SUN_GLINTS:
        py = HORIZON_Y + wy
        if wy % 2 == 1 and wy > 5:
            continue  # clean crisp pixel water-bar spacing!
        v = wy / max(1, H - HORIZON_Y - 1)
        sway = math.sin(phase + wy * 0.35 + rseed) * (2.5 + v * 4.5)
        bar_w = int(half_w * (0.62 + 0.38 * abs(math.sin(phase * 1.0 + rseed))))
        cx = int(SUN_X + sway)
        for x in range(cx - bar_w, cx + bar_w + 1):
            if not (0 <= x < W):
                continue
            dx = abs(x - cx)
            norm = dx / max(1, bar_w)
            # Break up edges organically into glittering sparkles!
            spark = math.sin(x * 0.55 + frame * 1.57 + rseed)
            if norm < 0.38 or (norm < 0.65 and spark > -0.2):
                buf[py][x] = GOLD_BRIGHT if norm < 0.34 else GOLD_MID
            elif norm < 0.92 and spark > 0.35:
                buf[py][x] = GOLD_MID if wy < 22 else GOLD_WARM

    return buf


def write_png(path: str, buf) -> None:
    raw = bytearray()
    for y in range(H):
        row = bytearray([0])
        for x in range(W):
            r, g, b = buf[y][x]
            row.extend(bytes((r, g, b, 255)) * UPSCALE)
        raw.extend(row * UPSCALE)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", W * UPSCALE, H * UPSCALE, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for f_idx in range(FRAMES):
        buf = render_frame(f_idx)
        out_path = os.path.join(OUT_DIR, f"arcade_sunset_{f_idx}.png")
        write_png(out_path, buf)
        print(f"  arcade_sunset_{f_idx}.png ({W*UPSCALE}x{H*UPSCALE} px, {os.path.getsize(out_path)//1024} KB)")
    print(f"Generated {FRAMES} deterministic pixel-art sunset frames in {OUT_DIR}")


if __name__ == "__main__":
    main()
