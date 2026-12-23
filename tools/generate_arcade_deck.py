#!/usr/bin/env python3
"""Deterministic pixel-art Arcade Control Deck sprites: Joystick + 4 Convex Push-Buttons.
ZERO AI art, pure Python stdlib PNG output (4x NEAREST)."""
import os
import struct
import zlib

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "icons")


def write_png(path, w, h, grid, palette, scale=4):
    uw, uh = w * scale, h * scale
    raw = bytearray()
    for y in range(uh):
        raw.append(0)
        sy = y // scale
        row = grid[sy]
        for x in range(uw):
            ch = row[x // scale]
            r, g, b, a = palette.get(ch, (0, 0, 0, 0))
            raw.extend((r, g, b, a))

    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", uw, uh, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


JOY_PAL = {
    ".": (0, 0, 0, 0),
    "O": (12, 10, 18, 255),
    "R": (218, 44, 48, 255),
    "H": (255, 168, 152, 255),
    "D": (124, 18, 24, 255),
    "S": (146, 156, 174, 255),
    "W": (224, 232, 242, 255),
    "M": (64, 70, 86, 255),
    "K": (28, 28, 38, 255),
    "G": (96, 104, 122, 255),
}

JOY_GRID = [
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
]

BTN_PAL = {
    ".": (0, 0, 0, 0),
    "O": (12, 10, 18, 255),
    "K": (32, 30, 44, 255),
    "C": (48, 212, 198, 255),
    "c": (166, 255, 248, 255),
    "d": (20, 118, 118, 255),
    "A": (240, 174, 58, 255),
    "a": (255, 238, 158, 255),
    "b": (152, 92, 22, 255),
    "R": (228, 52, 56, 255),
    "r": (255, 168, 164, 255),
    "q": (132, 22, 28, 255),
    "E": (54, 206, 118, 255),
    "e": (176, 255, 206, 255),
    "f": (24, 114, 64, 255),
}

BTN_GRID = [
    "...OOOOOO......OOOOOO......OOOOOO......OOOOOO...",
    "..OKKKKKKO....OKKKKKKO....OKKKKKKO....OKKKKKKO..",
    ".OKccCCCCKO..OKaaAAAAKO..OKrrRRRRKO..OKeeEEEEKO.",
    ".OKcCCCCCdO..OKaAAAAAbO..OKrRRRRRqO..OKeEEEEEOO.",
    ".OKCCCCCCdO..OKAAAAAAbO..OKRRRRRRqO..OKEEEEEEOO.",
    "..OKddddKO....OKbbbbKO....OKqqqqKO....OKffffKO..",
    "...OOOOOO......OOOOOO......OOOOOO......OOOOOO...",
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    write_png(os.path.join(OUT_DIR, "arcade_joystick.png"), len(JOY_GRID[0]), len(JOY_GRID), JOY_GRID, JOY_PAL, scale=4)
    write_png(os.path.join(OUT_DIR, "arcade_buttons.png"), len(BTN_GRID[0]), len(BTN_GRID), BTN_GRID, BTN_PAL, scale=4)
    print(f"Generated arcade_joystick.png & arcade_buttons.png in {OUT_DIR}")


if __name__ == "__main__":
    main()
