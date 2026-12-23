#!/usr/bin/env python3
"""Deterministic 8-frame 16-bit pixel-art Stage 2 Obsidian Cavern CRT backdrop generator.
Renders 240x135 retro grid, upscaled 4x NEAREST to 960x540 PNGs in assets/icons/arcade_cavern_0..7.png.
ZERO AI art, fixed seed 42, pure Python stdlib."""
import math
import os
import struct
import zlib

W, H = 240, 135
SCALE = 4
FRAMES = 8
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icons")

C_VOID = (4, 4, 6)
C_ROCK_DARK = (11, 9, 16)
C_ROCK_MID = (20, 16, 28)
C_ROCK_RIM = (34, 24, 40)
C_CYAN_DIM = (28, 128, 132)
C_CYAN_HI = (84, 232, 224)
C_EYE_HALO = (58, 4, 8)
C_EYE_AURA = (138, 8, 12)
C_EYE_CORE = (255, 24, 24)
C_EYE_GLINT = (255, 198, 198)


def write_png(path, w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b = pixels[y * w + x]
            raw.extend((r, g, b, 255))

    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def make_base():
    buf = [C_VOID] * (W * H)
    # Jagged stalactites hanging from ceiling
    for x in range(W):
        depth = int(12 + 7 * math.sin(x * 0.14) + 5 * abs(math.sin(x * 0.37 + 1.1)))
        for spike_x, spike_h, spike_w in [(28, 34, 11), (68, 28, 9), (120, 22, 10), (174, 31, 10), (212, 36, 12)]:
            dx = abs(x - spike_x)
            if dx < spike_w:
                depth = max(depth, int(spike_h * (1.0 - dx / spike_w)))
        for y in range(min(H, depth)):
            col = C_ROCK_RIM if y == depth - 1 else (C_ROCK_MID if y >= depth - 4 else C_ROCK_DARK)
            buf[y * W + x] = col

    # Jagged side cliffs & rocky cavern floor
    for y in range(H):
        left_w = int(14 + 6 * math.sin(y * 0.11) + 4 * abs(math.cos(y * 0.25)))
        right_w = int(14 + 6 * math.cos(y * 0.10) + 4 * abs(math.sin(y * 0.27)))
        for x in range(left_w):
            buf[y * W + x] = C_ROCK_RIM if x == left_w - 1 else (C_ROCK_MID if x >= left_w - 4 else C_ROCK_DARK)
        for x in range(W - right_w, W):
            buf[y * W + x] = C_ROCK_RIM if x == W - right_w else (C_ROCK_MID if x <= W - right_w + 3 else C_ROCK_DARK)

    for x in range(W):
        fh = int(12 + 5 * math.sin(x * 0.12 + 0.5) + 4 * abs(math.cos(x * 0.29)))
        for dy in range(fh):
            y = H - 1 - dy
            buf[y * W + x] = C_ROCK_RIM if dy == fh - 1 else (C_ROCK_MID if dy >= fh - 3 else C_ROCK_DARK)
    return buf


def draw_eye_pair(buf, cx, cy, sep, rw, rh, slant, pupil_dx, blink_factor, main_pair):
    if blink_factor <= 0.12:
        # Narrow closed crimson slit
        for side in (-1, 1):
            ex = int(cx + side * sep)
            for dx in range(-rw, rw + 1):
                px = ex + dx
                py = int(cy + side * dx * slant * 0.25)
                if 0 <= px < W and 0 <= py < H:
                    buf[py * W + px] = C_EYE_AURA if abs(dx) > rw - 2 else C_EYE_CORE
        return

    eff_h = max(1.2, rh * blink_factor)
    for side in (-1, 1):
        ex = cx + side * sep
        for dy in range(-int(eff_h + 5), int(eff_h + 6)):
            for dx in range(-int(rw + 6), int(rw + 7)):
                px = int(ex + dx)
                py = int(cy + dy)
                if not (0 <= px < W and 0 <= py < H):
                    continue
                sy = dy - side * dx * slant
                nd = (dx / rw) ** 2 + (sy / eff_h) ** 2
                if nd <= 1.0:
                    if nd <= 0.58:
                        buf[py * W + px] = C_EYE_CORE
                    else:
                        buf[py * W + px] = C_EYE_AURA
                elif nd <= 2.3 and main_pair:
                    buf[py * W + px] = C_EYE_HALO
                elif nd <= 1.9:
                    buf[py * W + px] = C_EYE_HALO
        # Pinpoint glint
        gx = int(ex + pupil_dx)
        gy = int(cy - max(0.0, eff_h * 0.22))
        if 0 <= gx < W and 0 <= gy < H:
            buf[gy * W + gx] = C_EYE_GLINT
            if main_pair and gx + 1 < W:
                buf[gy * W + gx + 1] = C_EYE_GLINT


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    base = make_base()
    crystals = [(32, 92), (46, 108), (196, 88), (210, 106), (62, 118), (178, 117)]
    # Blink profiles across 8 frames
    main_blink = [1.0, 0.92, 0.65, 0.10, 0.72, 1.0, 0.85, 0.96]
    left_blink = [0.75, 0.95, 1.0, 0.82, 0.10, 0.10, 0.78, 0.92]
    right_blink = [0.10, 0.70, 0.95, 1.0, 0.90, 0.65, 0.10, 0.55]
    pupil_shift = [0, 1, 1, 0, -1, -1, 0, 1]

    for f in range(FRAMES):
        pix = list(base)
        # Subtle breathing cyan crystal glints deep in cavern shadows
        bright = (f % 4 == 0 or f % 4 == 1)
        for cx, cy in crystals:
            c = C_CYAN_HI if bright else C_CYAN_DIM
            for dy, dx in [(0, 0), (-1, 0), (1, 0), (0, -1)]:
                px, py = cx + dx, cy + dy
                if 0 <= px < W and 0 <= py < H:
                    pix[py * W + px] = c

        # 2 smaller flanking pairs lurking deeper in the darkness
        draw_eye_pair(pix, 56, 62, 8, 5, 2.6, -0.18, pupil_shift[f], left_blink[f], False)
        draw_eye_pair(pix, 186, 56, 8, 5, 2.6, -0.16, -pupil_shift[f], right_blink[f], False)
        # 1 huge central glaring pair
        draw_eye_pair(pix, 120, 68, 22, 14, 5.8, -0.18, pupil_shift[f] * 2, main_blink[f], True)

        # Upscale 4x NEAREST
        up = [C_VOID] * (W * SCALE * H * SCALE)
        for y in range(H):
            for x in range(W):
                col = pix[y * W + x]
                for sy in range(SCALE):
                    row_off = (y * SCALE + sy) * (W * SCALE) + x * SCALE
                    for sx in range(SCALE):
                        up[row_off + sx] = col
        out_path = os.path.join(OUT_DIR, f"arcade_cavern_{f}.png")
        write_png(out_path, W * SCALE, H * SCALE, up)
    print(f"Generated {FRAMES} Stage 2 cavern CRT PNGs in {OUT_DIR}")


if __name__ == "__main__":
    main()
