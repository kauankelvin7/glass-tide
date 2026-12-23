#!/usr/bin/env python3
"""
Glass Tide (v1.0.1) — Deterministic Pixel-Art HUD Icon & Animated Hourglass Generator.
Pure Python standard library (zlib, struct) — ZERO external deps, ZERO AI-generated art.
Outputs:
  1. assets/icons/*.png  (8x NEAREST-upscaled transparent RGBA PNGs)
  2. scripts/client/PixelIcons.client.luau (native DynamicImage sprites for zero-import runtime)
"""

import os
import struct
import zlib

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT_DIR, "assets", "icons")
LUAU_OUT = os.path.join(ROOT_DIR, "scripts", "client", "PixelIcons.client.luau")
UPSCALE = 8

# Unified Vitreous Twilight Pixel Palette
PALETTE = {
    ".": (0, 0, 0, 0),
    "O": (0x1E, 0x14, 0x24, 255),  # Dark plum-obsidian outline
    "B": (0xC8, 0x7A, 0x4B, 255),  # Warm weathered brass
    "H": (0xF5, 0xC7, 0x8E, 255),  # Brass highlight specular
    "D": (0x7A, 0x3F, 0x32, 255),  # Brass shadow
    "G": (0x2A, 0x78, 0xC5, 255),  # Vitreous blue glass
    "L": (0x7A, 0xD7, 0xFF, 255),  # Glass highlight
    "W": (0xEB, 0xF9, 0xFF, 255),  # Crisp white-cyan glint
    "S": (0xF2, 0xB8, 0x72, 255),  # Golden sand
    "A": (0xD6, 0x88, 0x42, 255),  # Sand shadow
    "C": (0x38, 0xD9, 0xC8, 255),  # Glowing abyssal cyan
    "Q": (0xA6, 0xFF, 0xF5, 255),  # Bright cyan glint
    "F": (0xFF, 0xBE, 0x4A, 255),  # Warm lantern amber flame
    "K": (0xFF, 0xEA, 0x9C, 255),  # Flame core highlight
    "R": (0xF0, 0x62, 0x5D, 255),  # Danger coral red
    "M": (0x46, 0x52, 0x63, 255),  # Unlit slate
    "N": (0x2B, 0x34, 0x42, 255),  # Unlit shadow
    "V": (0x4A, 0x06, 0x0D, 230),  # Panic vein dark crimson outline
    "E": (0xA8, 0x10, 0x1F, 245),  # Panic vein arterial blood-red
    "P": (0xF0, 0x26, 0x38, 255),  # Panic vein bright pulsing core
    "U": (0x72, 0x08, 0x14, 155),  # Panic vein soft capillary tendril
    "T": (0x1B, 0x45, 0x52, 255),  # Unlit dark-teal visor glass
    "Z": (0x12, 0x2C, 0x35, 255),  # Unlit deep-teal visor shadow
    "X": (0x04, 0x03, 0x06, 255),  # Pitch-black horror void
    "Y": (0x8B, 0x0E, 0x14, 255),  # Dark blood crimson
    "J": (0xFF, 0x1C, 0x1C, 255),  # Vivid glowing monster eye red
    "I": (0xFF, 0xA8, 0xA8, 255),  # Hot red-white eye glint
    "s": (0x04, 0x06, 0x0A, 96),   # Subtle CRT scanline bar (semi-transparent dark)
    "k": (0x0D, 0x0B, 0x12, 255),  # Fullscreen arcade cabinet outer bezel (#0D0B12)
    "q": (0x1C, 0x2A, 0x38, 255),  # Recessed CRT inner bezel rim
    "g": (0xA6, 0xFF, 0xF5, 72),   # Subtle curved CRT glass specular highlight
    "d": (0x04, 0x06, 0x0A, 148),  # CRT inner corner shadow vignette
}


def write_png(path: str, grid: list[str], scale: int = UPSCALE) -> None:
    h0 = len(grid)
    w0 = len(grid[0])
    w = w0 * scale
    h = h0 * scale

    raw = bytearray()
    for y in range(h0):
        row = bytearray([0])  # filter type 0 (None)
        for x in range(w0):
            r, g, b, a = PALETTE[grid[y][x]]
            row.extend(bytes((r, g, b, a)) * scale)
        raw.extend(row * scale)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def make_hourglass_frame(frame_idx: int) -> list[str]:
    """16x20 brass-framed vitreous blue-glass hourglass with flowing golden sand (8 frames)."""
    base = [
        "..OOOOOOOOOOOO..",  # 0
        ".OHHHHHHHHHHHBO.",  # 1  top brass cap highlight
        ".OBBBBBBBBBBBDO.",  # 2  top brass cap body
        "..OODDDDDDDDOO..",  # 3  cap shadow rim
        "..OBOGGGGGGO.O..",  # 4  upper bulb row 0 (placeholder)
        "..OBOGGGGGGO.O..",  # 5
        "..OBOGGGGGGO.O..",  # 6
        "..OBOGGGGGGO.O..",  # 7
        "..OBOOGGGGOO.O..",  # 8
        "..OBOOOGGOOO.O..",  # 9  neck top
        "..OBOOOGGOOO.O..",  # 10 neck bottom
        "..OBOOGGGGOO.O..",  # 11
        "..OBOGGGGGGO.O..",  # 12
        "..OBOGGGGGGO.O..",  # 13
        "..OBOGGGGGGO.O..",  # 14
        "..OBOGGGGGGO.O..",  # 15 lower bulb bottom
        "..OOHHHHHHHHOO..",  # 16 bottom cap highlight
        ".OBBBBBBBBBBBDO.",  # 17 bottom brass cap
        ".ODDDDDDDDDDDDO.",  # 18 cap shadow
        "..OOOOOOOOOOOO..",  # 19
    ]
    # Build cleanly with symmetrical twin brass pillars at x=2 and x=13
    g = [list("." * 16) for _ in range(20)]

    def put(x: int, y: int, ch: str) -> None:
        g[y][x] = ch

    # Top brass cap
    for x in range(2, 14):
        put(x, 0, "O")
    put(1, 1, "O"); put(14, 1, "O")
    put(1, 2, "O"); put(14, 2, "O")
    for x in range(2, 14):
        put(x, 1, "H" if x <= 9 else "B")
        put(x, 2, "B" if x <= 11 else "D")
        put(x, 3, "O" if (x == 2 or x == 13) else "D")
    put(1, 3, "O"); put(14, 3, "O")

    # Bottom brass cap
    for x in range(2, 14):
        put(x, 16, "O" if (x == 2 or x == 13) else "H")
        put(x, 17, "B" if x <= 11 else "D")
        put(x, 18, "D")
        put(x, 19, "O")
    put(1, 16, "O"); put(14, 16, "O")
    put(1, 17, "O"); put(14, 17, "O")
    put(1, 18, "O"); put(14, 18, "O")

    # Twin vertical brass side pillars (x=2,13) with crisp outline (x=1,14)
    for y in range(4, 16):
        put(1, y, "O"); put(2, y, "H" if y in (5, 6, 12, 13) else "B"); put(3, y, "D")
        put(12, y, "D"); put(13, y, "B"); put(14, y, "O")

    # Upper & lower vitreous glass bulb interior spans (row -> (x0, x1))
    upper_spans = {
        4: (4, 11),
        5: (4, 11),
        6: (4, 11),
        7: (5, 10),
        8: (6, 9),
        9: (7, 8),
    }
    lower_spans = {
        10: (7, 8),
        11: (6, 9),
        12: (5, 10),
        13: (4, 11),
        14: (4, 11),
        15: (4, 11),
    }
    all_spans = {**upper_spans, **lower_spans}
    for y, (x0, x1) in all_spans.items():
        # Dark outline hug around bulb edges
        if x0 - 1 >= 3:
            put(x0 - 1, y, "O")
        if x1 + 1 <= 12:
            put(x1 + 1, y, "O")
        for x in range(x0, x1 + 1):
            put(x, y, "G")
        # Glass specular highlights along left curve
        if x0 <= 6:
            put(x0, y, "L")

    # Upper glass glint dot
    put(5, 5, "W"); put(5, 6, "L")
    put(5, 13, "W")

    # Sand progression across frames 0..7
    # Frames 0..6: top sand drains from row 4 -> empty, bottom pile rises 0 -> full
    # Frame 7: flip glint moment (ready to reset cleanly into frame 0)
    top_fill_rows = {
        0: [4, 5, 6, 7, 8, 9],
        1: [5, 6, 7, 8, 9],
        2: [6, 7, 8, 9],
        3: [7, 8, 9],
        4: [8, 9],
        5: [9],
        6: [],
        7: [],
    }[frame_idx]

    for y in top_fill_rows:
        x0, x1 = upper_spans[y]
        for x in range(x0, x1 + 1):
            # Subtle surface highlight on top sand row, shadow on right edge
            if y == top_fill_rows[0]:
                put(x, y, "S" if x < x1 else "A")
            else:
                put(x, y, "A" if x >= x1 - 1 else "S")
    # Preserve faint glass glint on top sand edge
    if 5 in top_fill_rows:
        put(5, 5, "W")

    # Falling 1px golden sand stream through neck while draining (frames 0..6)
    if frame_idx <= 5:
        stream_x = 7 if (frame_idx % 2 == 0) else 8
        for sy in range(9, 15):
            if sy == 10 or sy == 11 or sy == 12 or sy == 13 or sy == 14:
                if (sy + frame_idx) % 2 == 0 or sy in (9, 10, 11):
                    put(stream_x, sy, "S")
        # Neck glow grain
        put(7, 9, "S"); put(8, 9, "A")
    elif frame_idx == 6:
        # Final falling grains
        put(7, 11, "S")
        put(8, 12, "S")

    # Bottom growing golden sand mound
    bottom_pile = {
        0: [],
        1: [(15, 7, 8)],
        2: [(15, 6, 9)],
        3: [(14, 7, 8), (15, 5, 10)],
        4: [(14, 6, 9), (15, 4, 11)],
        5: [(13, 7, 8), (14, 5, 10), (15, 4, 11)],
        6: [(13, 6, 9), (14, 4, 11), (15, 4, 11)],
        7: [(12, 7, 8), (13, 5, 10), (14, 4, 11), (15, 4, 11)],
    }[frame_idx]

    for y, px0, px1 in bottom_pile:
        for x in range(px0, px1 + 1):
            put(x, y, "A" if x >= px1 - 1 else "S")
    # Crisp glint on top of sand mound
    if bottom_pile:
        top_y, tx0, tx1 = bottom_pile[0]
        put(tx0, top_y, "H")

    # Frame 7 subtle flash glint indicating upcoming tide flip
    if frame_idx == 7:
        put(7, 6, "W"); put(8, 6, "L")
        put(6, 5, "L")

    return ["".join(row) for row in g]


ICON_SHARD = [
    ".......OO.......",
    "......OQCO......",
    ".....OQCCCO.....",
    ".....OQCCGO.....",
    "....OQCCCGLO....",
    "....OQCWCCGO....",
    "...OQCCCCCGGO...",
    "...OCCCCCCGGO...",
    "...OCCCCCGGGO...",
    "...OCCCCCGGGO...",
    "....OCCCCGGO....",
    "....OCCCCGGO....",
    ".....OCCGGO.....",
    ".....OCCGGO.....",
    "......OGGO......",
    ".......OO.......",
]

ICON_LANTERN_ON = [
    "......OOOO......",
    ".....O.HH.O.....",
    "......OBBO......",
    "....OOHHHHOO....",
    "...OBBBBBBBDO...",
    "..OODDDDDDDDOO..",
    "..OBOFKKKKFOBO..",
    "..OBOFKFFKFOBO..",
    "..OBOFFKKFFOBO..",
    "..OBOFFFFFFOBO..",
    "..OBOFAFFAFOBO..",
    "..OBOAAAAAAOBO..",
    "..OOBBBBBBBDOO..",
    "...ODDDDDDDDO...",
    "....OOOOOOOO....",
    "................",
]

ICON_LANTERN_OFF = [
    "......OOOO......",
    ".....O.BB.O.....",
    "......ODDO......",
    "....OOBBBBOO....",
    "...OBBBBBBBDO...",
    "..OODDDDDDDDOO..",
    "..OBOMMMMMMOBO..",
    "..OBOMNNNMNOBO..",
    "..OBOMMNNMMOBO..",
    "..OBOMNNNNMOBO..",
    "..OBONNNNNNOBO..",
    "..OBONNNNNNOBO..",
    "..OOBBBBBBBDOO..",
    "...ODDDDDDDDO...",
    "....OOOOOOOO....",
    "................",
]

ICON_PULSE = [
    "....OOOOOOOO....",
    "..OOCQQQQQQCOO..",
    ".OCQ........QCO.",
    ".OQ..OO..OO..QO.",
    "OC..OQCCCCQO..CO",
    "OQ.OQ..OO..QO.QO",
    "OQ.Q..OQQO..Q.QO",
    "OQ.Q.OQWWQO.Q.QO",
    "OQ.Q.OQWWQO.Q.QO",
    "OQ.Q..OQQO..Q.QO",
    "OQ.OQ..OO..QO.QO",
    "OC..OQCCCCQO..CO",
    ".OQ..OO..OO..QO.",
    ".OCQ........QCO.",
    "..OOCQQQQQQCOO..",
    "....OOOOOOOO....",
]

ICON_GRAPPLE = [
    ".............OO.",
    "............OBHO",
    "...........OHBO.",
    "..........OBO...",
    ".........OHO....",
    "........OBO.....",
    "....O..OBO..O...",
    "...OHOOBBO.OHO..",
    "..OHBOBBBO.OBO..",
    "..OBBBBHBBOBBO..",
    "...OO.OBBBOOO...",
    ".....OBBDO......",
    "....OBBDO.......",
    "...OBDDO........",
    "..OBDO..........",
    "...OO...........",
]

ICON_WAVE = [
    "................",
    "................",
    "......OOOOOO....",
    "....OOWWLLWWOO..",
    "...OWWLLCCLLWWO.",
    "..OWWLCCOOCCLWWO",
    "..OWCCOO..OOCLO.",
    ".OOGCO......OO..",
    ".OGGCO...OOOO...",
    "OGGGCLLWWLLGGO..",
    "OGGGGCCCCCGGGGO.",
    "OGGGGGGGGGGGGGO.",
    "OGGGGGGGGGGGGGO.",
    ".ODGGGGGGGGGGDO.",
    "..OOOOOOOOOOOO..",
    "................",
]

ICON_BELL = [
    ".......OO.......",
    "......OHHO......",
    "......OBBO......",
    ".....OHHHHO.....",
    "....OHHBBHDO....",
    "....OBHBBBDO....",
    "...OBHBBBBBDDO..",
    "...OBHBBBBBBDO..",
    "...OBBBBBBBBDO..",
    "..OHBBBBBBBBBDO.",
    "..OBBBBBBBBBBDO.",
    ".OOHHHHHHHHHHDOO",
    ".ODDDDDDDDDDDDDO",
    "..OOOOOOHHOOOOO.",
    ".......OBDO.....",
    "........OO......",
]

ICON_MUTE_ON = [
    "................",
    "......OO...OO...",
    ".....OBHO..OCO..",
    "....OBBHO...OCO.",
    ".OOOBBBHO.O.OCO.",
    "OHBBBBBHOCO.OCO.",
    "OBBBBBBHOCO.OCO.",
    "OBBBBBBHOCO.OCO.",
    "OBBBBBBHOCO.OCO.",
    "OBBBBBBHOCO.OCO.",
    "ODBBBBBHOCO.OCO.",
    ".OOODDDDO.O.OCO.",
    "....ODDDO...OCO.",
    ".....ODDO..OCO..",
    "......OO...OO...",
    "................",
]

ICON_MUTE_OFF = [
    "................",
    "......OO........",
    ".....OBHO.......",
    "....OBBHO.......",
    ".OOOBBBHO.O...O.",
    "OHBBBBBH.ORO.ORO",
    "OBBBBBBH..ORORO.",
    "OBBBBBBH...ORO..",
    "OBBBBBBH..ORORO.",
    "OBBBBBBH.ORO.ORO",
    "ODBBBBBH..O...O.",
    ".OOODDDDO.......",
    "....ODDDO.......",
    ".....ODDO.......",
    "......OO........",
    "................",
]


def emit_luau_module(sprites: dict[str, list[str]]) -> None:
    lines = [
        "--!strict",
        "-- Glass Tide (v1.0.1) — Generated deterministically by tools/generate_pixel_icons.py.",
        "-- ZERO external asset downloads, ZERO AI art: renders razor-sharp DynamicImage pixel sprites",
        "-- using UIImageScale.ResampleMode = \"Pixelated\".",
        "",
        "local PixelIcons = {}",
        "",
        "local PALETTE: { [string]: Color } = {",
    ]
    for ch, (r, g, b, a) in PALETTE.items():
        if ch == ".":
            continue
        lines.append(f'\t["{ch}"] = Color.fromRGB({r}, {g}, {b}, {a}),')
    lines.append("}")
    lines.append("")
    lines.append("local GRIDS: { [string]: { string } } = {")
    for name, grid in sprites.items():
        lines.append(f'\t["{name}"] = {{')
        for row in grid:
            lines.append(f'\t\t"{row}",')
        lines.append("\t},")
    lines.append("}")
    lines.append("")
    lines.append("local cache: { [string]: DynamicImage } = {}")
    lines.append("local assetCache: { [string]: string } = {}")
    lines.append("")
    lines.append("function PixelIcons.GetAsset(name: string): string")
    lines.append("\tlocal existing = assetCache[name]")
    lines.append("\tif existing ~= nil then")
    lines.append("\t\treturn existing")
    lines.append("\tend")
    lines.append("\tlocal grid = GRIDS[name]")
    lines.append("\tif not grid or #grid == 0 then")
    lines.append('\t\treturn ""')
    lines.append("\tend")
    lines.append("\tlocal h = #grid")
    lines.append("\tlocal w = #grid[1]")
    lines.append("\tlocal img = DynamicImage.new(Vector2.new(w, h))")
    lines.append("\tfor y = 1, h do")
    lines.append("\t\tlocal row = grid[y]")
    lines.append("\t\tfor x = 1, w do")
    lines.append("\t\t\tlocal ch = string.sub(row, x, x)")
    lines.append("\t\t\tlocal col = PALETTE[ch]")
    lines.append("\t\t\tif col ~= nil then")
    lines.append("\t\t\t\timg:SetPixel(Vector2.new(x - 1, y - 1), col)")
    lines.append("\t\t\tend")
    lines.append("\t\tend")
    lines.append("\tend")
    lines.append("\tcache[name] = img")
    lines.append('\tlocal assetId = img.Asset or ""')
    lines.append("\tassetCache[name] = assetId")
    lines.append("\treturn assetId")
    lines.append("end")
    lines.append("")
    lines.append("PixelIcons.HOURGLASS_FRAMES = {")
    lines.append('\t"hourglass_0", "hourglass_1", "hourglass_2", "hourglass_3",')
    lines.append('\t"hourglass_4", "hourglass_5", "hourglass_6", "hourglass_7",')
    lines.append("}")
    lines.append("")
    lines.append("-- Pre-warm all sprites so frame swaps in Update(dt) are instant and zero-alloc.")
    lines.append("function PixelIcons.Prewarm()")
    lines.append("\tfor name in GRIDS do")
    lines.append("\t\tPixelIcons.GetAsset(name)")
    lines.append("\tend")
    lines.append("end")
    lines.append("")
    lines.append("return PixelIcons")
    lines.append("")

    os.makedirs(os.path.dirname(LUAU_OUT), exist_ok=True)
    with open(LUAU_OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


ICON_RETICLE_VALID = [
    "......OOOO......",
    ".....OCCCCO.....",
    ".....OCQQCO.....",
    "......OCCO......",
    "......OCCO......",
    ".OOOO..OO..OOOO.",
    "OCCCCO.OO.OCCCCO",
    "OCQQCOOCCOOCQQCO",
    "OCQQCOOCCOOCQQCO",
    "OCCCCO.OO.OCCCCO",
    ".OOOO..OO..OOOO.",
    "......OCCO......",
    "......OCCO......",
    ".....OCQQCO.....",
    ".....OCCCCO.....",
    "......OOOO......",
]

ICON_RETICLE_INVALID = [
    "......OOOO......",
    ".....OMMMMO.....",
    ".....OMNNMO.....",
    "......OMMO......",
    "......OMMO......",
    ".OOOO..OO..OOOO.",
    "OMMMMO....OMMMMO",
    "OMNNMO.OO.OMNNMO",
    "OMNNMO.OO.OMNNMO",
    "OMMMMO....OMMMMO",
    ".OOOO..OO..OOOO.",
    "......OMMO......",
    "......OMMO......",
    ".....OMNNMO.....",
    ".....OMMMMO.....",
    "......OOOO......",
]

ICON_RETICLE_FLASH = [
    "OO............OO",
    "ORO..........ORO",
    ".ORO........ORO.",
    "..ORO..OO..ORO..",
    "...ORO.OO.ORO...",
    "....ORROORRO....",
    ".....ORFFRO.....",
    "...OORFKFFROO...",
    "...OORFKFFROO...",
    ".....ORFFRO.....",
    "....ORROORRO....",
    "...ORO.OO.ORO...",
    "..ORO..OO..ORO..",
    ".ORO........ORO.",
    "ORO..........ORO",
    "OO............OO",
]


ICON_HELMET_ON = [
    "......OOOO......",
    ".....OHHHHO.....",
    "....OBBBBBBO....",
    "..OOHHHHHHHHOO..",
    ".OHBBBBBBBBBBDO.",
    ".OBBBKKKKKKBBDO.",
    ".OBOFKWWWWKFOOO.",
    ".OBOFKWWWWKFOBO.",
    ".OBOFFFFFFFOBDO.",
    ".OBOFAFFFFAOBDO.",
    ".OOBOAAAAAAOBOO.",
    "..OBBBBBBBBBDO..",
    "..ODDDDDDDDDDO..",
    ".OOHHHHHHHHHHOO.",
    ".ODDDDDDDDDDDDO.",
    "..OOOOOOOOOOOO..",
]

ICON_HELMET_OFF = [
    "......OOOO......",
    ".....OBBBBO.....",
    "....ODDDDDDO....",
    "..OOBBBBBBBBOO..",
    ".OHBBBBBBBBBBDO.",
    ".OBBBTTTTTTBBDO.",
    ".OBOTTTLLTTTOOO.",
    ".OBOTTTTTTTTOBO.",
    ".OBOTTTTTTTTBDO.",
    ".OBOZTTTTZZOBDO.",
    ".OOBOZZZZZZOBOO.",
    "..OBBBBBBBBBDO..",
    "..ODDDDDDDDDDO..",
    ".OOBBBBBBBBBBOO.",
    ".ODDDDDDDDDDDDO.",
    "..OOOOOOOOOOOO..",
]


def make_corner_veins_tl() -> list[str]:
    """Deterministic 48x48 pixel-art crimson adrenaline/panic veins creeping inward from top-left."""
    size = 48
    # Priority levels so thicker cores never get overwritten by thin fringes
    rank = {".": 0, "U": 1, "V": 2, "E": 3, "P": 4}
    grid = [["." for _ in range(size)] for _ in range(size)]

    def put(x: int, y: int, ch: str) -> None:
        if 0 <= x < size and 0 <= y < size:
            if rank[ch] > rank[grid[y][x]]:
                grid[y][x] = ch

    def draw_vein(pts: list[tuple[int, int]], start_thick: float, end_thick: float) -> None:
        total_segs = max(1, len(pts) - 1)
        for seg_idx in range(total_segs):
            x0, y0 = pts[seg_idx]
            x1, y1 = pts[seg_idx + 1]
            steps = max(1, abs(x1 - x0), abs(y1 - y0))
            for s in range(steps + 1):
                u = (seg_idx + s / steps) / total_segs
                px = int(round(x0 + (x1 - x0) * (s / steps)))
                py = int(round(y0 + (y1 - y0) * (s / steps)))
                thick = start_thick + (end_thick - start_thick) * u
                if thick >= 1.55:
                    # Thick arterial trunk: dark crimson shadow + arterial body + bright pulsing core
                    for dy in (-2, -1, 0, 1, 2):
                        for dx in (-2, -1, 0, 1, 2):
                            d2 = dx * dx + dy * dy
                            if d2 == 0:
                                put(px + dx, py + dy, "P")
                            elif d2 <= 2:
                                put(px + dx, py + dy, "E")
                            elif d2 <= 5:
                                put(px + dx, py + dy, "V")
                elif thick >= 0.95:
                    put(px, py, "P" if (s % 2 == 0) else "E")
                    for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                        put(px + dx, py + dy, "E" if thick >= 1.25 else "V")
                elif thick >= 0.55:
                    put(px, py, "E")
                    put(px + 1, py, "V")
                    put(px, py + 1, "V")
                else:
                    put(px, py, "U")

    # Corner dark crimson bleed anchor
    for y in range(10):
        for x in range(10):
            d = x + y
            if d <= 5:
                put(x, y, "V")
            elif d <= 8:
                put(x, y, "U")

    # Main diagonal panic artery creeping deeply from (0,0)
    draw_vein([(0, 0), (4, 3), (9, 8), (13, 14), (19, 18), (24, 24), (29, 27), (34, 32), (38, 35)], 1.8, 0.35)
    # Forks off main diagonal
    draw_vein([(9, 8), (15, 7), (21, 10), (26, 9), (32, 13), (36, 12)], 1.2, 0.3)
    draw_vein([(13, 14), (11, 20), (15, 26), (14, 32), (18, 37)], 1.15, 0.3)
    draw_vein([(19, 18), (25, 16), (30, 19), (35, 18), (40, 21)], 0.95, 0.25)
    draw_vein([(24, 24), (21, 30), (24, 35), (23, 40)], 0.85, 0.25)

    # Top-edge creeping veins (creeping downward from top border)
    draw_vein([(12, 0), (16, 3), (22, 4), (28, 7), (34, 6), (41, 9), (45, 8)], 1.45, 0.3)
    draw_vein([(22, 4), (24, 10), (28, 13), (27, 17)], 0.85, 0.25)
    draw_vein([(28, 0), (33, 2), (39, 3), (44, 5)], 1.1, 0.3)
    draw_vein([(16, 3), (18, 8), (16, 12)], 0.7, 0.25)

    # Left-edge creeping veins (creeping rightward from left border)
    draw_vein([(0, 12), (3, 16), (4, 22), (7, 28), (6, 35), (9, 41), (8, 46)], 1.45, 0.3)
    draw_vein([(4, 22), (10, 24), (13, 28), (17, 29)], 0.85, 0.25)
    draw_vein([(0, 28), (2, 33), (3, 39), (5, 44)], 1.1, 0.3)
    draw_vein([(3, 16), (8, 18), (12, 17)], 0.7, 0.25)

    # Fine jagged capillary micro-branches
    draw_vein([(29, 27), (33, 25), (37, 27)], 0.6, 0.2)
    draw_vein([(15, 26), (19, 28), (20, 32)], 0.55, 0.2)
    draw_vein([(34, 6), (37, 10), (41, 13)], 0.55, 0.2)
    draw_vein([(6, 35), (11, 38), (13, 42)], 0.55, 0.2)

    return ["".join(row) for row in grid]


def mirror_h(grid: list[str]) -> list[str]:
    return [row[::-1] for row in grid]


def mirror_v(grid: list[str]) -> list[str]:
    return list(reversed(grid))


def make_hud_eyes_frame(variant: int) -> list[str]:
    """28x10 animated pixel-art crimson monster eyes for Stage 2 Horror HUD.
    0: open glare | 1: narrowed glare | 2: blink closed | 3: glance left | 4: glance right."""
    g = [["." for _ in range(28)] for _ in range(10)]

    def put(x: int, y: int, ch: str) -> None:
        if 0 <= x < 28 and 0 <= y < 10:
            g[y][x] = ch

    def draw_eye(cx: int, cy: int, slant_dir: int, pupil_dx: int, state: int) -> None:
        # state 2 = blink closed thin crimson slit
        if state == 2:
            for dx in range(-4, 5):
                put(cx + dx, cy + 1, "Y")
            for dx in range(-2, 3):
                put(cx + dx, cy + 1, "J")
            return
        # state 1 = narrowed glare
        if state == 1:
            for dx in range(-4, 5):
                sy = 0 if (dx * slant_dir > 1) else 1
                put(cx + dx, cy + sy, "Y")
                put(cx + dx, cy + sy + 1, "J")
                put(cx + dx, cy + sy + 2, "Y")
            put(cx + pupil_dx, cy + 2, "I")
            return
        # open glaring angled monster eye
        for dx in range(-5, 6):
            top = -2 + (1 if dx * slant_dir < -2 else (2 if dx * slant_dir > 2 else 0))
            bot = 2 + (1 if dx * slant_dir > 2 else (0 if dx * slant_dir > -2 else -1))
            for dy in range(top, bot + 1):
                if abs(dx) == 5 or dy == top or dy == bot:
                    put(cx + dx, cy + dy, "Y")
                else:
                    put(cx + dx, cy + dy, "J")
        # sharp hot glint pupil
        put(cx + pupil_dx, cy, "I")
        put(cx + pupil_dx, cy + 1, "I")
        put(cx + pupil_dx + slant_dir, cy, "W")

    pdx = -2 if variant == 3 else (2 if variant == 4 else 0)
    draw_eye(7, 4, -1, pdx, variant)
    draw_eye(20, 4, 1, pdx, variant)
    return ["".join(r) for r in g]


def make_jumpscare_stalker() -> list[str]:
    """48x36 pixel-art pitch-black Shadow Stalker jumpscare face with glaring crimson eyes & shriek mouth."""
    w, h = 48, 36
    g = [["X" for _ in range(w)] for _ in range(h)]

    def put(x: int, y: int, ch: str) -> None:
        if 0 <= x < w and 0 <= y < h:
            g[y][x] = ch

    # Radiating jagged crimson horror streaks around the edges
    streaks = [
        (0, 2, 12, 8), (0, 18, 9, 17), (0, 33, 13, 27),
        (47, 3, 35, 9), (47, 19, 39, 18), (47, 32, 34, 26),
        (10, 0, 15, 7), (38, 0, 33, 7), (24, 0, 24, 5),
        (12, 35, 16, 29), (36, 35, 32, 29),
    ]
    for x0, y0, x1, y1 in streaks:
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for s in range(steps + 1):
            px = int(round(x0 + (x1 - x0) * (s / steps)))
            py = int(round(y0 + (y1 - y0) * (s / steps)))
            put(px, py, "Y" if s > steps // 2 else "J")
            if s < steps // 3:
                put(px, py + 1, "Y")

    # Enlarged menacing crimson monster eyes with blazing white-pink pupils
    def giant_eye(cx: int, cy: int, slant: int) -> None:
        for dy in range(-5, 6):
            for dx in range(-8, 9):
                nx = dx / 8.2
                ny = (dy - slant * dx * 0.28) / 4.4
                r2 = nx * nx + ny * ny
                if r2 <= 1.0:
                    if r2 > 0.72:
                        put(cx + dx, cy + dy, "Y")
                    elif r2 > 0.24:
                        put(cx + dx, cy + dy, "J")
                    else:
                        put(cx + dx, cy + dy, "I")
        for dy in range(-2, 2):
            put(cx, cy + dy, "W")
            put(cx + slant, cy + dy, "I")

    giant_eye(15, 12, -1)
    giant_eye(33, 12, 1)

    # Terrifying distorted void shriek mouth lined with glowing red fangs/tears
    for y in range(20, 32):
        half_w = 10 if 22 <= y <= 28 else 7
        for x in range(24 - half_w, 25 + half_w):
            if y in (20, 31) or x in (24 - half_w, 24 + half_w):
                put(x, y, "J" if (x + y) % 2 == 0 else "Y")
            elif y == 21 and x % 3 == 0:
                put(x, y, "I")
                put(x, y + 1, "J")
            elif y == 30 and x % 3 == 1:
                put(x, y, "I")
                put(x, y - 1, "J")
            else:
                put(x, y, "X")

    # Red digital/horror drip lines under the eyes
    for dx in (11, 14, 18, 30, 33, 36):
        for y in range(16, 16 + (dx % 4) + 2):
            put(dx, y, "Y" if y % 2 == 0 else "J")

    return ["".join(r) for r in g]


def make_crt_corner_tl() -> list[str]:
    """24x24 stepped pixel-art CRT monitor corner bezel mask (top-left)
    with dark cabinet fill, recessed bezel rim, inner shadow, and tiny glass glint."""
    size = 24
    g = [["." for _ in range(size)] for _ in range(size)]
    # Curved pixel CRT mask radius anchored at (23, 23)
    cx, cy = 23.0, 23.0
    for y in range(size):
        for x in range(size):
            dx = cx - x
            dy = cy - y
            dist = (dx * dx + dy * dy) ** 0.5
            if dist >= 22.8:
                g[y][x] = "k"  # solid cabinet bezel corner
            elif dist >= 20.8:
                g[y][x] = "q"  # stepped inner CRT bezel rim
            elif dist >= 18.8:
                g[y][x] = "d"  # subtle CRT corner shadow vignette
    # Crisp tiny curved glass reflection glint inside the upper-left tube curve
    glints = [
        (5, 13), (5, 12), (6, 11), (6, 10), (7, 9), (8, 8), (9, 7), (10, 6), (11, 6), (12, 5), (13, 5),
        (7, 12), (8, 11), (9, 10), (10, 9), (11, 8), (12, 7),
    ]
    for gx, gy in glints:
        if 0 <= gx < size and 0 <= gy < size and g[gy][gx] in (".", "d"):
            g[gy][gx] = "g"
    return ["".join(r) for r in g]


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    sprites: dict[str, list[str]] = {}
    for i in range(8):
        sprites[f"hourglass_{i}"] = make_hourglass_frame(i)

    for i in range(5):
        sprites[f"hud_eyes_{i}"] = make_hud_eyes_frame(i)
    sprites["jumpscare_stalker"] = make_jumpscare_stalker()

    sprites["icon_shard"] = ICON_SHARD
    sprites["icon_lantern_on"] = ICON_LANTERN_ON
    sprites["icon_lantern_off"] = ICON_LANTERN_OFF
    sprites["icon_pulse"] = ICON_PULSE
    sprites["icon_grapple"] = ICON_GRAPPLE
    sprites["icon_wave"] = ICON_WAVE
    sprites["icon_bell"] = ICON_BELL
    sprites["icon_mute_on"] = ICON_MUTE_ON
    sprites["icon_mute_off"] = ICON_MUTE_OFF
    sprites["icon_reticle_valid"] = ICON_RETICLE_VALID
    sprites["icon_reticle_invalid"] = ICON_RETICLE_INVALID
    sprites["icon_reticle_flash"] = ICON_RETICLE_FLASH
    sprites["icon_helmet_on"] = ICON_HELMET_ON
    sprites["icon_helmet_off"] = ICON_HELMET_OFF

    veins_tl = make_corner_veins_tl()
    sprites["veins_tl"] = veins_tl
    sprites["veins_tr"] = mirror_h(veins_tl)
    sprites["veins_bl"] = mirror_v(veins_tl)
    sprites["veins_br"] = mirror_h(mirror_v(veins_tl))

    # Subtle CRT horizontal scanline overlay (32x64 grid scaled 4x -> 128x256, non-blocking)
    scan_rows = [("s" * 32 if (y % 2 == 0) else "." * 32) for y in range(64)]
    sprites["crt_scanlines"] = scan_rows

    # Stepped pixel-art CRT monitor corner-mask bezels (24x24 scaled 4x -> 96x96 px)
    crt_tl = make_crt_corner_tl()
    sprites["crt_corner_tl"] = crt_tl
    sprites["crt_corner_tr"] = mirror_h(crt_tl)
    sprites["crt_corner_bl"] = mirror_v(crt_tl)
    sprites["crt_corner_br"] = mirror_h(mirror_v(crt_tl))

    for name, grid in sprites.items():
        w0 = len(grid[0])
        assert all(len(r) == w0 for r in grid), f"Non-rectangular grid in {name}"
        assert all(c in PALETTE for r in grid for c in r), f"Unknown palette char in {name}"
        scale = 4 if (name.startswith("veins_") or name == "crt_scanlines" or name.startswith("crt_corner_")) else UPSCALE
        out_path = os.path.join(OUT_DIR, f"{name}.png")
        write_png(out_path, grid, scale)
        print(f"  {name:<18} -> {name}.png ({w0*scale}x{len(grid)*scale} px)")

    emit_luau_module(sprites)
    print(f"Generated {len(sprites)} pixel-art PNGs + {os.path.relpath(LUAU_OUT, ROOT_DIR)}")


if __name__ == "__main__":
    main()
