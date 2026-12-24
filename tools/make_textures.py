"""Generates the game's textures: plain 16x16 and 32x32 PNGs, written with the standard library only."""
import math
import os
import random
import struct
import zlib

OUT = os.path.join(os.path.dirname(__file__), "..", "mods", "crystalminer", "textures")

COLOURS = {
    "white": (233, 236, 236), "light_grey": (142, 142, 134), "grey": (62, 68, 71), "black": (20, 21, 25),
    "brown": (114, 71, 40), "red": (160, 39, 34), "orange": (240, 118, 19), "yellow": (248, 197, 39),
    "lime": (112, 185, 25), "green": (84, 109, 27), "cyan": (21, 137, 145), "light_blue": (58, 175, 217),
    "blue": (53, 57, 157), "purple": (121, 42, 172), "magenta": (189, 68, 179), "pink": (237, 141, 172),
}


def png(path, pixels, size=16):
    raw = b"".join(b"\x00" + bytes(c for px in pixels[y * size:(y + 1) * size] for c in px) for y in range(size))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def framed(rgb, edge_factor=0.75, alpha=255, inner_alpha=None):
    edge = tuple(min(255, int(c * edge_factor)) for c in rgb)
    px = []
    for y in range(16):
        for x in range(16):
            on_edge = x in (0, 15) or y in (0, 15)
            px.append((*(edge if on_edge else rgb), alpha if on_edge or inner_alpha is None else inner_alpha))
    return px


# 5x7 pixel letters for the operation levers at the Try-it Pad.
GLYPHS = {
    "T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
}


def lettered(rgb, letter):
    px = framed(rgb, 0.6)
    rows = GLYPHS[letter]
    for gy, row in enumerate(rows):
        for gx, ch in enumerate(row):
            if ch == "#":
                for dy in range(2):
                    for dx in range(2):
                        x, y = 3 + 2 * gx + dx, 1 + 2 * gy + dy
                        px[y * 16 + x] = (255, 255, 255, 255)
    return px


def shape(inside, hole=None):
    """White symbol on transparent background, from inside(x, y) tests on pixel centres (0..1)."""
    px = []
    for y in range(16):
        for x in range(16):
            u, v = (x + 0.5) / 16, (y + 0.5) / 16
            on = inside(u, v) and not (hole and hole(u, v))
            px.append((255, 255, 255, 255) if on else (0, 0, 0, 0))
    return px


def lens(u, v, w=0.46, h=0.22):
    return ((u - 0.5) / w) ** 2 + ((v - 0.5) / h) ** 2 <= 1


def triangle(u, v):
    # Equilateral, pointing up, inside the square.
    return 0.12 <= v <= 0.9 and abs(u - 0.5) <= (v - 0.12) * 0.62


def square(u, v):
    return 0.12 <= u <= 0.88 and 0.12 <= v <= 0.88


def open_square(u, v, outer=0.44, inner=0.34):
    a = max(abs(u - 0.5), abs(v - 0.5))
    return inner < a <= outer


def hexagon(u, v):
    return abs(v - 0.5) <= 0.38 and abs(u - 0.5) + abs(v - 0.5) * 0.5 <= 0.45


def open_hexagon(u, v, inner=0.76, outer=1.0):
    d = max(abs(v - 0.5) / 0.44, (abs(u - 0.5) + abs(v - 0.5) * 0.5) / 0.48)
    return inner < d <= outer


def inner_triangle(u, v, r=0.24):
    # Centered filled upward equilateral triangle for ITVolA -6 (3/m) axis symbols.
    top = 0.5 - r
    bot = 0.5 + 0.5 * r
    return top <= v <= bot and abs(u - 0.5) <= (v - top) / (3 ** 0.5)


def ring():
    """Inversion-centre marker: white disc with a dark rim, readable against sky and floor."""
    px = []
    for y in range(16):
        for x in range(16):
            d = ((x - 7.5) ** 2 + (y - 7.5) ** 2) ** 0.5
            if d <= 4.5:
                px.append((255, 255, 255, 255))
            elif d <= 7.5:
                px.append((30, 30, 30, 255))
            else:
                px.append((0, 0, 0, 0))
    return px


def noisy(base, spread, seed, speckle=None):
    """Natural-looking surface: per-pixel brightness noise, optional darker speckles. No border."""
    rnd = random.Random(seed)
    px = []
    for _ in range(256):
        f = 1 + rnd.uniform(-spread, spread)
        c = tuple(max(0, min(255, int(v * f))) for v in base)
        if speckle and rnd.random() < speckle[1]:
            c = speckle[0]
        px.append((*c, 255))
    return px


def bricks(mortar, brick, seed):
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            row = y // 4
            off = 4 if row % 2 else 0
            if y % 4 == 3 or (x + off) % 8 == 7:
                px.append((*mortar, 255))
            else:
                f = 1 + rnd.uniform(-0.08, 0.08)
                px.append((*(int(min(255, v * f)) for v in brick), 255))
    return px


def framed_rgb(inner, edge, alpha=255, inner_alpha=None):
    px = []
    for y in range(16):
        for x in range(16):
            on_edge = x in (0, 15) or y in (0, 15)
            px.append((*(edge if on_edge else inner), alpha if on_edge or inner_alpha is None else inner_alpha))
    return px


def tiles(a, b, seed, grout=(196, 188, 174)):
    """Checkered plaza paving: 8x8 squares with thin grout."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            if x in (0, 8) or y in (0, 8):
                px.append((*grout, 255))
            else:
                base = a if ((x // 8) + (y // 8)) % 2 == 0 else b
                f = 1 + rnd.uniform(-0.04, 0.04)
                px.append((*(int(min(255, v * f)) for v in base), 255))
    return px


def pillar(seed, main_rgb=(232, 224, 208), edge_rgb=(184, 175, 160), flute_rgb=(206, 198, 182)):
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            base = main_rgb
            if x in (0, 15):
                base = edge_rgb
            elif x % 4 == 2:
                base = flute_rgb
            f = 1 + rnd.uniform(-0.03, 0.03)
            px.append((*(int(min(255, v * f)) for v in base), 255))
    return px


def light_strip():
    """Charcoal-slate block with a centered 4px vertical warm-white glowing strip."""
    px = bricks((42, 46, 54), (68, 74, 84), 23)
    for y in range(16):
        for x in range(5, 11):
            if x in (5, 10):
                px[y * 16 + x] = (140, 134, 120, 255)
            else:
                px[y * 16 + x] = (255, 240, 200, 255)
    return px


def planks(seed):
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            if y % 4 == 3:
                px.append((90, 60, 35, 255))
            else:
                f = 1 + rnd.uniform(-0.1, 0.1)
                px.append((int(160 * f), int(112 * f), int(66 * f), 255))
    return px


def flower(petal):
    px = [(0, 0, 0, 0)] * 256
    for y in range(8, 16):
        px[y * 16 + 7] = (60, 130, 40, 255)
    for x, y in [(6, 11), (5, 10), (8, 12), (9, 11)]:
        px[y * 16 + x] = (70, 145, 45, 255)
    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)]:
        px[(5 + dy) * 16 + 7 + dx] = (*petal, 255)
    px[5 * 16 + 7] = (250, 220, 60, 255)
    return px


def crystal(rgb):
    """Three translucent shards for a plantlike crystal cluster."""
    px = [(0, 0, 0, 0)] * 256
    for cx, top, w in [(4, 6, 2), (8, 1, 3), (12, 8, 2)]:
        for y in range(top, 16):
            half = w if y > top + 2 else (y - top) * w // 3
            for x in range(cx - half, cx + half + 1):
                if 0 <= x < 16:
                    light = 1.25 if x <= cx else 0.85
                    px[y * 16 + x] = (*(min(255, int(v * light)) for v in rgb), 210)
    return px


def _clamp_rgb(r, g, b):
    return (max(0, min(255, int(r))), max(0, min(255, int(g))), max(0, min(255, int(b))))


def wood_beam(seed=31):
    """Dark roasted oak structural timber (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        band = -10 if y in (0, 15) else (-6 if y in (5, 11) else (6 if y in (3, 8, 13) else 0))
        for x in range(16):
            k = rnd.uniform(-6, 6)
            edge = -10 if x in (0, 15) else 0
            r = 86 + band + edge + k
            g = 56 + (band + edge) * 0.7 + k * 0.7
            b = 34 + (band + edge) * 0.5 + k * 0.5
            px.append((*_clamp_rgb(r, g, b), 255))
    return px


def brick_warm(seed=32):
    """Warm honey-terracotta staggered brick courses (16x16)."""
    rnd = random.Random(seed)
    palette = [(206, 128, 82), (194, 114, 74), (214, 142, 92), (186, 108, 72)]
    mortar = (214, 200, 178)
    px = []
    for y in range(16):
        row = y // 4
        off = 4 if row % 2 else 0
        for x in range(16):
            if y % 4 == 3 or (x + off) % 8 == 7:
                k = rnd.uniform(-5, 5)
                px.append((*_clamp_rgb(mortar[0] + k, mortar[1] + k, mortar[2] + k), 255))
            else:
                b_idx = (row * 3 + ((x + off) // 8)) % len(palette)
                base = palette[b_idx]
                top_hi = 8 if y % 4 == 0 else (-6 if y % 4 == 2 else 0)
                k = rnd.uniform(-7, 7)
                px.append((*_clamp_rgb(base[0] + top_hi + k, base[1] + top_hi * 0.7 + k,
                                       base[2] + top_hi * 0.5 + k), 255))
    return px


def bookshelf(seed=33):
    """Oak shelves packed with colourful bound volumes (16x16)."""
    rnd = random.Random(seed)
    px = wood_beam(seed)
    spines_top = [
        (158, 42, 46), (158, 42, 46),
        (32, 118, 126), (32, 118, 126),
        (206, 152, 54),
        (56, 72, 134), (56, 72, 134),
        (68, 126, 68),
        (134, 62, 126), (134, 62, 126),
        (178, 88, 52),
        (46, 98, 132), (46, 98, 132),
        (168, 52, 62),
    ]
    spines_bot = [
        (48, 86, 128), (48, 86, 128),
        (172, 118, 48),
        (146, 44, 52), (146, 44, 52),
        (58, 124, 92), (58, 124, 92),
        (114, 58, 124),
        (194, 146, 64), (194, 146, 64),
        (36, 108, 116),
        (162, 74, 54), (162, 74, 54),
        (66, 82, 118),
    ]
    # Heights: 0 means full 6px tall, 1 means 5px tall (1px dark shelf shadow above).
    gaps_top = [0, 0, 1, 1, 0, 0, 0, 1, 0, 0, 1, 0, 0, 0]
    gaps_bot = [1, 1, 0, 0, 0, 1, 1, 0, 0, 0, 1, 0, 0, 1]
    bands_top = [2, 2, 3, 3, 4, 2, 2, 4, 3, 3, 2, 4, 4, 3]
    bands_bot = [11, 11, 10, 12, 12, 11, 11, 13, 10, 10, 12, 11, 11, 13]
    for shelf_y, spines, gaps, bands in (
        (1, spines_top, gaps_top, bands_top),
        (9, spines_bot, gaps_bot, bands_bot),
    ):
        for i, col in enumerate(spines):
            x = 1 + i
            for dy in range(6):
                y = shelf_y + dy
                if dy < gaps[i]:
                    px[y * 16 + x] = (34, 24, 18, 255)
                elif y == bands[i]:
                    px[y * 16 + x] = (224, 194, 116, 255)
                else:
                    shade = 1.08 if (i == 0 or spines[i - 1] != col) else 0.88
                    k = rnd.uniform(-6, 6)
                    px[y * 16 + x] = (*_clamp_rgb(col[0] * shade + k, col[1] * shade + k,
                                                  col[2] * shade + k), 255)
    return px


def chalkboard(seed=34):
    """Framed 32x32 slate board with decorative lattice and Bragg chalk sketches."""
    rnd = random.Random(seed)
    size = 32
    px = [(0, 0, 0, 255)] * (size * size)
    for y in range(size):
        for x in range(size):
            if x < 2 or x >= size - 2 or y < 2 or y >= size - 2:
                k = rnd.uniform(-6, 6)
                outer = x in (0, 31) or y in (0, 31)
                base = (78, 50, 30) if outer else (112, 74, 44)
                px[y * size + x] = (*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255)
            else:
                # Subtle chalk-dust mottling on deep green-slate board.
                dust = 6 * math.sin(x * 0.25) * math.cos(y * 0.2) + rnd.uniform(-4, 4)
                px[y * size + x] = (*_clamp_rgb(34 + dust, 56 + dust, 48 + dust), 255)

    def put(x, y, col):
        if 2 <= x < size - 2 and 2 <= y < size - 2:
            px[y * size + x] = (*col, 255)

    chalk = (232, 236, 228)
    cyan_chalk = (146, 218, 226)
    amber_chalk = (236, 202, 122)

    # Upper-left: 3x3 2D crystal lattice dots + subtle cyan unit cell parallelogram.
    for row in range(3):
        for col_i in range(3):
            lx = 5 + col_i * 4 + (row % 2)
            ly = 5 + row * 4
            put(lx, ly, chalk)
            put(lx + 1, ly, chalk)
    for step in range(4):
        put(6 + step, 5, cyan_chalk)
        put(5 + step, 9, cyan_chalk)
        put(5, 6 + step, cyan_chalk)
        put(9, 6 + step, cyan_chalk)

    # Upper-right: miniature Bragg reflection diagram (two planes + V-ray).
    for x in range(18, 29):
        put(x, 12, cyan_chalk)
        put(x, 16, cyan_chalk)
    for i in range(6):
        put(18 + i, 6 + i, amber_chalk)
        put(28 - i, 6 + i, amber_chalk)
    put(23, 12, chalk)
    put(23, 16, chalk)
    put(23, 14, amber_chalk)

    # Lower half: neat chalk formula strokes & small 4-fold diamond motif.
    for seg_x0, seg_x1 in ((5, 10), (12, 16), (18, 22), (24, 27)):
        for x in range(seg_x0, seg_x1):
            put(x, 21, chalk)
    for seg_x0, seg_x1 in ((5, 13), (15, 20)):
        for x in range(seg_x0, seg_x1):
            put(x, 24, (198, 208, 202))
    # Small diamond crystal symbol bottom-right.
    for dx, dy in ((0, -2), (1, -1), (-1, -1), (2, 0), (-2, 0), (1, 1), (-1, 1), (0, 2)):
        put(25 + dx, 25 + dy, cyan_chalk)
    put(25, 25, amber_chalk)

    # Tiny chalk pieces resting on the bottom wooden tray (row 29).
    for x in range(6, 10):
        px[29 * size + x] = (238, 238, 234, 255)
    for x in range(12, 15):
        px[29 * size + x] = (158, 218, 226, 255)
    return px


def water_tile(seed=35):
    """Translucent museum-pool teal water with soft sunlit ripples (16x16, alpha ~155)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            wave = math.sin((x + y * 0.5) * math.pi / 4.0) + 0.5 * math.cos((y - x * 0.25) * math.pi / 4.0)
            glint = 1.0 if ((x + y * 3) % 11 == 0 and y % 4 in (1, 2)) else 0.0
            k = rnd.uniform(-5, 5)
            r = 38 + wave * 18 + glint * 72 + k
            g = 148 + wave * 20 + glint * 58 + k
            b = 172 + wave * 18 + glint * 48 + k
            alpha = max(140, min(178, int(154 + wave * 10 + glint * 18)))
            px.append((*_clamp_rgb(r, g, b), alpha))
    return px


def _travertine_base(x, y, rnd_val):
    """Warm cream travertine stone pixel color from deterministic noise value in [-1, 1]."""
    k = rnd_val * 7.0
    return _clamp_rgb(228 + k, 218 + k * 0.9, 198 + k * 0.8)


def mosaic_2(seed=36):
    """32x32 travertine inlay with EXACT 2-fold (C2) rotational symmetry (non-4-fold, chiral S-scroll)."""
    rnd = random.Random(seed)
    size = 32
    px = [(0, 0, 0, 255)] * (size * size)
    # Generate only the top half (y = 0..15) and mirror through the center (x, y) <-> (31-x, 31-y)
    # so 180-degree rotational symmetry is mathematically exact across every pixel.
    for y in range(size // 2):
        for x in range(size):
            u = (x - 15.5) / 15.5
            v = (y - 15.5) / 15.5
            # Diagonal lens axis rotated +35 degrees (not 0 or 45, breaking both 4-fold and axis mirrors).
            ang = math.radians(35.0)
            ca, sa = math.cos(ang), math.sin(ang)
            p = u * ca + v * sa      # long axis of lens
            q = -u * sa + v * ca     # short axis of lens

            noise = rnd.uniform(-1.0, 1.0)
            col = _travertine_base(x, y, noise)

            # Stone grout edge and inner inlaid gold frame.
            if x in (0, 31) or y in (0, 31):
                col = (176, 166, 146)
            elif (x in (2, 29) and 2 <= y <= 29) or (y in (2, 29) and 2 <= x <= 29):
                col = (196, 162, 86)

            # Diagonal corner scroll flourishes strictly along +p/-p ends (2-fold only).
            if abs(p) > 0.72 and abs(q) < 0.24 and 2 < x < 29 and 2 < y < 29:
                col = (176, 86, 58)

            # Outer pointed 2-fold lens medallion.
            lens_r = (p / 0.84) ** 2 + (q / 0.44) ** 2
            if lens_r <= 1.0:
                if lens_r >= 0.78:
                    col = (212, 174, 78)   # warm gold lens bezel
                else:
                    col = (24, 108, 122)   # deep museum teal body
                    # Chiral S-scroll inside the lens: bends toward +q for p>0 and -q for p<0.
                    s_center = 0.16 * math.sin(p * math.pi / 0.72)
                    if abs(q - s_center) <= 0.085 and abs(p) <= 0.66:
                        col = (240, 212, 134)
                    # Twin spiral dots in opposite lobes (breaks mirror symmetry across lens axis -> pure C2).
                    d_lobe = min(math.hypot(p - 0.36, q + 0.12), math.hypot(p + 0.36, q - 0.12))
                    if d_lobe <= 0.11:
                        col = (194, 88, 56)
                    elif d_lobe <= 0.16:
                        col = (224, 188, 96)
                    # Center jewel.
                    if math.hypot(p, q) <= 0.13:
                        col = (242, 232, 204)

            rgba = (*col, 255)
            px[y * size + x] = rgba
            px[(size - 1 - y) * size + (size - 1 - x)] = rgba
    return px


def mosaic_3(seed=37):
    """32x32 travertine ornamental equilateral 3-fold triangle medallion."""
    rnd = random.Random(seed)
    size = 32
    px = []
    # Unit outward normals of an upward equilateral triangle centered at (0, 0).
    normals = [
        (0.0, 1.0),
        (math.sqrt(3) / 2.0, -0.5),
        (-math.sqrt(3) / 2.0, -0.5),
    ]
    for y in range(size):
        for x in range(size):
            dx = x - 15.5
            dy = y - 15.5
            r = math.hypot(dx, dy)
            col = _travertine_base(x, y, rnd.uniform(-1.0, 1.0))

            if x in (0, 31) or y in (0, 31):
                col = (176, 166, 146)
            elif 12.2 <= r <= 13.6:
                col = (30, 96, 88)        # deep teal outer ring
            elif 11.3 <= r < 12.2:
                col = (212, 174, 78)      # gold inner ring
            elif r < 11.3:
                # Subtle cream inlay disc behind the triangle.
                col = (236, 228, 210)
                # Signed distance to upward equilateral triangle (inradius 5.4 -> circumradius 10.8).
                tri_d = max(dx * nx + dy * ny for nx, ny in normals)
                inv_d = max(-(dx * nx + dy * ny) for nx, ny in normals)
                if tri_d <= 5.5:
                    if tri_d >= 4.2:
                        col = (214, 176, 78)  # gold triangle border
                    else:
                        col = (34, 128, 96)   # lush emerald-teal triangle body
                        if inv_d <= 2.3:
                            col = (240, 230, 206)  # inverted central triangle
                        if r <= 1.3:
                            col = (190, 86, 56)    # terracotta center jewel
                else:
                    # Three symmetric terracotta trefoil accents in the outer arcs.
                    for nx, ny in normals:
                        if math.hypot(dx - nx * 8.2, dy - ny * 8.2) <= 1.7:
                            col = (184, 86, 58)
            px.append((*col, 255))
    return px


def mosaic_4(seed=38):
    """32x32 travertine inlay with EXACT 4mm (D4) 4-point compass star symmetry."""
    rnd = random.Random(seed)
    size = 32
    # Pre-sample noise strictly over canonical octant keys (lo, hi) so all 8 D4 symmetries are pixel-exact.
    octant_noise = {}
    for lo in range(16):
        for hi in range(lo, 16):
            octant_noise[(lo, hi)] = rnd.uniform(-1.0, 1.0)

    px = []
    for y in range(size):
        for x in range(size):
            # Canonical D4 coordinates in [0.5 .. 15.5]: u >= v >= 0.5.
            dx = abs(x - 15.5)
            dy = abs(y - 15.5)
            u = max(dx, dy)
            v = min(dx, dy)
            r = math.hypot(u, v)
            lo = min(min(x, 31 - x), min(y, 31 - y))
            hi = max(min(x, 31 - x), min(y, 31 - y))

            col = _travertine_base(lo, hi, octant_noise[(lo, hi)])

            # Outer stone edge & mitered gold inlay frame.
            if lo == 0:
                col = (176, 166, 146)
            elif lo == 2 and hi >= 2:
                col = (196, 162, 86)
            elif lo == 1 and hi <= 3:
                col = (38, 78, 94)

            # Circular medallion ring.
            if 11.6 <= r <= 13.0:
                col = (24, 102, 118)
            elif 10.7 <= r < 11.6:
                col = (212, 174, 78)
            elif r < 10.7:
                col = (236, 228, 210)

            # Secondary diagonal terracotta rays (45-degree points).
            if u <= 8.0 and (u - v) <= 2.3 and (u + v) <= 13.6:
                col = (182, 84, 56) if (u - v) <= 1.4 else (136, 58, 38)

            # Primary 4-point cardinal compass star (extends along u axis to r = 12.8).
            if u <= 12.8 and v <= 0.34 * (12.8 - u):
                if v <= 0.20 * (11.5 - u):
                    col = (234, 192, 86)   # luminous gold star core
                else:
                    col = (28, 84, 104)    # crisp navy-teal star outline

            # Central 4-fold diamond boss.
            if (u + v) <= 3.1:
                col = (244, 236, 214) if (u + v) <= 1.8 else (188, 148, 62)

            px.append((*col, 255))
    return px


def mosaic_6(seed=39):
    """32x32 travertine ornamental 6-fold hexagon/snowflake medallion."""
    rnd = random.Random(seed)
    size = 32
    px = []
    hex_axes = [(math.cos(k * math.pi / 3.0), math.sin(k * math.pi / 3.0)) for k in range(3)]
    spoke_dirs = [(math.cos(k * math.pi / 3.0), math.sin(k * math.pi / 3.0)) for k in range(6)]
    for y in range(size):
        for x in range(size):
            dx = x - 15.5
            dy = y - 15.5
            r = math.hypot(dx, dy)
            col = _travertine_base(x, y, rnd.uniform(-1.0, 1.0))

            if x in (0, 31) or y in (0, 31):
                col = (176, 166, 146)
            else:
                hex_d = max(abs(dx * ax + dy * ay) for ax, ay in hex_axes)
                if hex_d <= 12.8:
                    if hex_d >= 11.4:
                        col = (212, 174, 78)   # gold hexagon bezel
                    else:
                        col = (30, 84, 124)    # deep sapphire-teal hexagon field
                        # 6-spoke crystal snowflake star with side chevrons.
                        on_spoke = False
                        on_gold = False
                        for sx, sy in spoke_dirs:
                            along = dx * sx + dy * sy
                            perp = abs(-dx * sy + dy * sx)
                            if 0.0 <= along <= 10.6 and perp <= 0.95:
                                on_spoke = True
                            # Small 60-degree side barbs near r = 6.2.
                            if 4.6 <= along <= 8.2 and abs(perp - (along - 4.4) * 0.85) <= 0.8:
                                on_gold = True
                        if on_gold:
                            col = (232, 192, 92)
                        if on_spoke:
                            col = (242, 238, 224)
                        if hex_d <= 3.0:
                            col = (74, 190, 206) if hex_d <= 2.0 else (232, 192, 92)
            px.append((*col, 255))
    return px


def lantern_cap(seed=40):
    """Wrought-iron lantern cap/base with antique brass finial boss (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            k = rnd.uniform(-5, 5)
            d = math.hypot(x - 7.5, y - 7.5)
            if d <= 2.4:
                base = (204, 168, 76)
            elif x in (0, 15) or y in (0, 15):
                base = (30, 34, 40)
            else:
                base = (50, 54, 62)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def lantern_side(seed=41):
    """Lantern side texture (16x16), mapped cleanly to nodebox height slices (row = 0.5 - y)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            k = rnd.uniform(-4, 4)
            if y <= 2:
                # Top finial with brass collar.
                base = (196, 160, 72) if y == 2 else (44, 48, 56)
            elif y <= 4 or y >= 14:
                # Iron cap overhang and base plinth.
                base = (62, 66, 74) if y in (3, 14) else (36, 40, 46)
            else:
                # Lantern glass core (rows 5..13, visible pane cols 5..10, iron corner struts at 4 & 11).
                if x <= 4 or x >= 11:
                    base = (42, 46, 54)
                elif y == 9:
                    base = (140, 108, 52)   # slender brass horizontal muntin
                else:
                    d = math.hypot(x - 7.5, (y - 9.0) * 0.85)
                    t = min(1.0, d / 4.2)
                    r = 255
                    g = 248 - t * 44
                    b = 212 - t * 114
                    base = (r, g, b)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def display_case():
    """Clear museum vitrine glass (alpha ~35) with 1px antique brass edge frame (16x16)."""
    px = []
    for y in range(16):
        for x in range(16):
            on_edge = x in (0, 15) or y in (0, 15)
            if on_edge:
                corner = (x in (0, 15) and y in (0, 15))
                col = (224, 190, 96) if corner else (190, 152, 66)
                px.append((*col, 255))
            elif (x - y == 0 and x in (3, 4)) or (x - y == 1 and x in (4, 5)) or (x in (11, 12) and y == x):
                px.append((255, 255, 255, 72))
            else:
                px.append((224, 242, 250, 35))
    return px


def copper_roof(seed=42):
    """Patinated verdigris standing-seam copper roof panels (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            k = rnd.uniform(-8, 8)
            seam = x % 4
            if seam == 0:
                base = (118, 192, 172)     # raised standing-seam highlight
            elif seam == 3:
                base = (56, 114, 102)      # standing-seam shadow
            else:
                base = (84, 158, 140)      # verdigris patina field
                if rnd.random() < 0.08:
                    base = (138, 104, 76)  # warm bronze weathering fleck
                elif y % 8 == 0:
                    base = (72, 140, 124)  # subtle horizontal sheet overlap
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def basalt(seed=51):
    """Columnar dark volcanic basalt with crisp vertical cleavage ribs (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            col = x % 4
            band = -16 if col == 0 else (10 if col == 1 else (-4 if col == 3 else 0))
            step = -12 if ((x // 4) % 2 == 0 and y == 7) or ((x // 4) % 2 == 1 and y == 13) else 0
            k = rnd.uniform(-6, 6)
            r = 50 + band + step + k
            g = 53 + band + step + k
            b = 60 + band + step + k
            px.append((*_clamp_rgb(r, g, b), 255))
    return px


def limestone_raw(seed=52):
    """Natural warm stratified limestone cliff rock matching crystalminer's stone palette (16x16)."""
    rnd = random.Random(seed)
    strata = [
        (206, 196, 176), (200, 189, 169), (190, 179, 158), (212, 203, 184),
        (198, 188, 168), (186, 175, 154), (208, 198, 178), (202, 192, 172),
    ]
    px = []
    for y in range(16):
        for x in range(16):
            wobble = int(round(0.6 * math.sin(x * 0.45 + y * 0.2)))
            row_idx = ((y + wobble) // 2) % len(strata)
            base = strata[row_idx]
            seam = -14 if ((y + wobble) % 4 == 3 and rnd.random() < 0.72) else 0
            k = rnd.uniform(-7, 7)
            px.append((*_clamp_rgb(base[0] + seam + k, base[1] + seam + k, base[2] + seam + k), 255))
    return px


def granite(seed=53):
    """Speckled pink-grey igneous granite with feldspar, quartz, and biotite flecks (16x16)."""
    rnd = random.Random(seed)
    px = []
    for _ in range(256):
        p = rnd.random()
        if p < 0.16:
            base = (164, 134, 122)   # pink potassium feldspar
        elif p < 0.30:
            base = (180, 178, 174)   # pale quartz grain
        elif p < 0.44:
            base = (62, 60, 66)      # dark biotite mica fleck
        else:
            base = (126, 120, 116)   # medium grey granite matrix
        k = rnd.uniform(-8, 8)
        px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def sandstone(seed=54):
    """Warm golden-ochre canyon sandstone with fine sedimentary bedding lines (16x16)."""
    rnd = random.Random(seed)
    bands = [(214, 186, 134), (204, 174, 122), (222, 196, 146), (194, 162, 110)]
    px = []
    for y in range(16):
        for x in range(16):
            wave = int(round(0.5 * math.sin(x * 0.4 + y * 0.15)))
            base = bands[((y + wave) // 2) % len(bands)]
            ripple = -10 if (y % 4 == 2 and (x + y) % 5 < 3) else 0
            k = rnd.uniform(-6, 6)
            px.append((*_clamp_rgb(base[0] + ripple + k, base[1] + ripple + k, base[2] + ripple * 0.8 + k), 255))
    return px


def gravel_mineral(seed=55):
    """Rounded river-bed mineral gravel pebbles with subtle quartz glints (16x16)."""
    rnd = random.Random(seed)
    pebbles = [
        (3, 3, 2.3, (148, 144, 136)), (9, 2, 2.5, (118, 114, 110)), (14, 4, 2.2, (162, 156, 146)),
        (2, 9, 2.4, (114, 110, 106)), (7, 8, 2.6, (156, 152, 144)), (13, 10, 2.4, (132, 128, 124)),
        (4, 14, 2.4, (160, 154, 142)), (10, 14, 2.5, (124, 122, 118)), (15, 14, 2.1, (142, 138, 132)),
    ]
    px = []
    for y in range(16):
        for x in range(16):
            base = (90, 86, 82)
            for cx, cy, rad, col in pebbles:
                dx = min(abs(x - cx), 16 - abs(x - cx))
                dy = min(abs(y - cy), 16 - abs(y - cy))
                d = math.hypot(dx, dy)
                if d <= rad:
                    shade = 1.08 if (x - cx) + (y - cy) < 0 else 0.90
                    base = (col[0] * shade, col[1] * shade, col[2] * shade)
                    break
            if rnd.random() < 0.04:
                base = (196, 212, 216)  # subtle quartz mineral glint
            k = rnd.uniform(-6, 6)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def calcite_snow(seed=56):
    """Gleaming alpine calcite-snow with cool crystalline highlights (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            drift = 5 * math.sin((x + y * 0.5) * 0.45)
            p = rnd.random()
            if p < 0.09:
                base = (252, 254, 255)   # bright crystal sparkle
            elif p < 0.26:
                base = (212, 228, 242)   # cool alpine shadow facet
            else:
                base = (238, 244, 248)   # alabaster calcite snow
            k = rnd.uniform(-4, 4) + drift * 0.6
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k * 0.8), 255))
    return px


def moss_stone(seed=57):
    """Weathered monolith stone laced with emerald-green moss patches (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            seam = (y % 8 == 7) or ((x + (4 if (y // 8) % 2 else 0)) % 8 == 7)
            moss_field = math.sin(x * 0.55 + 0.4) * math.cos(y * 0.5 - 0.3) + (0.45 if y < 4 else 0.0)
            if moss_field + rnd.uniform(-0.35, 0.35) > 0.32 or (seam and rnd.random() < 0.65):
                base = (68, 126, 54) if rnd.random() < 0.55 else (88, 148, 66)
            elif seam:
                base = (82, 86, 82)
            else:
                base = (126, 128, 122)
            k = rnd.uniform(-7, 7)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def pine_bark(seed=58):
    """Deep reddish-brown furrowed conifer bark, distinct from oak bark (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            furrow = (x % 4 == 0) or (x % 4 == 2 and (y + x) % 6 == 0)
            if furrow:
                base = (48, 32, 24)
            elif x % 4 == 1:
                base = (94, 62, 44)
            else:
                base = (76, 50, 36)
            k = rnd.uniform(-6, 6)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k * 0.8, base[2] + k * 0.7), 255))
    return px


def pine_leaves(seed=59):
    """Deep evergreen blue-green spruce/pine needle tufts (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            tuft = (x + y * 2) % 5
            if tuft == 0 or rnd.random() < 0.22:
                base = (22, 58, 38)      # deep needle shadow
            elif tuft == 2 or rnd.random() < 0.20:
                base = (56, 118, 76)     # sunlit evergreen tip
            else:
                base = (36, 86, 56)      # rich pine green
            k = rnd.uniform(-6, 6)
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def crystal_ore(rgb, highlight, seed):
    """Dark host rock studded with crisp faceted glowing crystal ore inclusions (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            band = -6 if (x + y * 2) % 7 == 0 else (4 if (x * 2 - y) % 9 == 0 else 0)
            k = rnd.uniform(-6, 6)
            px.append((*_clamp_rgb(66 + band + k, 68 + band + k, 76 + band + k), 255))
    # 5 faceted crystal vein clusters embedded at well-spaced positions.
    veins = [
        (3, 3, [(0, 0, 2), (1, 0, 1), (0, 1, 1), (-1, 1, 0), (1, 1, 0)]),
        (11, 2, [(0, 0, 2), (1, 0, 1), (0, 1, 1), (1, 1, 0), (2, 1, 0)]),
        (7, 8, [(0, 0, 2), (-1, 0, 1), (1, 0, 1), (0, -1, 1), (0, 1, 1), (1, 1, 0)]),
        (2, 12, [(0, 0, 2), (1, 0, 1), (0, 1, 0), (1, 1, 1), (2, 1, 0)]),
        (12, 12, [(0, 0, 2), (-1, 0, 1), (0, -1, 1), (1, 0, 0), (0, 1, 0)]),
    ]
    dark_rim = tuple(int(c * 0.55) for c in rgb)
    for vx, vy, offsets in veins:
        for dx, dy, tier in offsets:
            x, y = vx + dx, vy + dy
            if 0 <= x < 16 and 0 <= y < 16:
                col = highlight if tier == 2 else (rgb if tier == 1 else dark_rim)
                px[y * 16 + x] = (*_clamp_rgb(*col), 255)
    return px


def awning(stripe_rgb, seed):
    """Woven market-stall awning with 4px alternating stripes and shaded scalloped hem (16x16)."""
    rnd = random.Random(seed)
    cream = (236, 228, 210)
    px = []
    for y in range(16):
        for x in range(16):
            base = stripe_rgb if (x // 4) % 2 == 0 else cream
            weave = 5 if (x + y) % 2 == 0 else -5
            hem = 0.72 if y == 15 else (0.86 if y == 14 else (1.06 if y == 0 else 1.0))
            if y == 15 and x % 4 in (0, 3):
                hem = 0.56
            k = rnd.uniform(-4, 4)
            px.append((*_clamp_rgb(base[0] * hem + weave + k, base[1] * hem + weave + k,
                                   base[2] * hem + weave + k), 255))
    return px


def clock_face(seed=66):
    """Illuminated brass-rimmed astronomical clock dial with crisp cardinal ticks and hands (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            dx, dy = x - 7.5, y - 7.5
            r = math.hypot(dx, dy)
            k = rnd.uniform(-3, 3)
            if x in (0, 15) or y in (0, 15):
                col = (46, 50, 58)          # dark bronze-slate bezel
            elif r >= 6.4:
                col = (64, 68, 78)          # outer housing corner
            elif r >= 5.4:
                col = (212, 174, 78)        # gilded brass dial rim
            else:
                col = (248, 242, 224)       # warm glowing ivory face
            px.append((*_clamp_rgb(col[0] + k, col[1] + k, col[2] + k), 255))
    # Cardinal 12, 3, 6, 9 hour ticks + subtle 45-deg ticks.
    for tx, ty in ((7, 2), (8, 2), (13, 7), (13, 8), (7, 13), (8, 13), (2, 7), (2, 8)):
        px[ty * 16 + tx] = (40, 44, 52, 255)
    for tx, ty in ((4, 4), (11, 4), (4, 11), (11, 11)):
        px[ty * 16 + tx] = (146, 128, 86, 255)
    # Wrought-iron minute hand (toward 2 o'clock) and hour hand (toward 10 o'clock).
    for hx, hy in ((8, 6), (9, 5), (10, 4), (11, 4), (6, 6), (5, 5), (4, 5)):
        px[hy * 16 + hx] = (30, 34, 42, 255)
    # Brass central pivot pin.
    for cx, cy in ((7, 7), (8, 7), (7, 8), (8, 8)):
        px[cy * 16 + cx] = (206, 162, 62, 255)
    return px


def mine_rail(seed=67):
    """Top-down minecart track with roasted-oak ties and parallel steel rails on clip alpha (16x16)."""
    rnd = random.Random(seed)
    px = [(0, 0, 0, 0)] * 256
    # 4 oak crossties spanning x = 1..14.
    for y in (1, 2, 5, 6, 9, 10, 13, 14):
        shade = 1.06 if y % 4 == 1 else 0.86
        for x in range(1, 15):
            k = rnd.uniform(-5, 5)
            px[y * 16 + x] = (*_clamp_rgb(104 * shade + k, 70 * shade + k, 42 * shade + k), 255)
    # Twin continuous brushed-steel rails running N-S at x = 3..4 and x = 11..12.
    for y in range(16):
        k = rnd.uniform(-4, 4)
        for rx in (3, 11):
            px[y * 16 + rx] = (*_clamp_rgb(198 + k, 206 + k, 218 + k), 255)
            px[y * 16 + rx + 1] = (*_clamp_rgb(122 + k, 130 + k, 144 + k), 255)
        if y in (1, 5, 9, 13):
            for bx in (2, 5, 10, 13):
                px[y * 16 + bx] = (54, 58, 66, 255)  # iron rail spikes
    return px


def beamline_magnet(seed=68):
    """Synchrotron dipole/quadrupole magnet block with copper coils and glowing X-ray band (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            k = rnd.uniform(-4, 4)
            if x in (0, 15) or y in (0, 15):
                base = (38, 44, 54)        # heavy slate-steel housing rim
            elif x in (1, 14) and y in (1, 14):
                base = (214, 178, 82)      # brass alignment bolt
            elif y in (6, 9):
                base = (72, 214, 236)      # cyan X-ray viewport bezel
            elif y in (7, 8):
                glow = 1.0 if 2 <= x <= 13 else 0.7
                base = (206 * glow, 248 * glow, 255 * glow)  # bright synchrotron beamline core
            elif y in (2, 3, 4, 11, 12, 13) and 2 <= x <= 13:
                # Warm wound copper magnet coils with vertical turns.
                coil = 1.12 if x % 2 == 0 else 0.86
                base = (198 * coil, 116 * coil, 58 * coil)
            else:
                base = (66, 74, 86)        # brushed steel yoke
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def waystone_top(seed=69):
    """Carved limestone waystone cap with antique gold octagon and glowing cyan compass core (16x16)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            dx, dy = abs(x - 7.5), abs(y - 7.5)
            oct_d = max(dx, dy, (dx + dy) * 0.72)
            k = rnd.uniform(-4, 4)
            if x in (0, 15) or y in (0, 15):
                base = (52, 58, 68)        # dark slate outer bezel
            elif oct_d <= 2.2:
                base = (214, 250, 255)     # luminous cyan crystal core
            elif oct_d <= 3.6:
                base = (74, 218, 240)      # glowing cyan compass ring
            elif oct_d <= 4.7:
                base = (214, 176, 78)      # inlaid gold octagonal border
            elif dx <= 0.6 or dy <= 0.6:
                base = (186, 152, 70)      # cardinal gold compass ticks
            else:
                base = (218, 208, 188)     # carved warm limestone cap
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def waystone_side(seed=70):
    """Carved waystone obelisk side mapped to nodebox slices: crown (0-2), rune shaft (3-11), plinth (12-15)."""
    rnd = random.Random(seed)
    px = []
    for y in range(16):
        for x in range(16):
            k = rnd.uniform(-4, 4)
            if y <= 1:
                # Glowing crystal jewel cap (rows 0..1)
                base = (94, 232, 248) if 5 <= x <= 10 else (206, 168, 74)
            elif y == 2:
                # Gilded capital collar
                base = (214, 176, 78) if 2 <= x <= 13 else (56, 62, 72)
            elif y >= 12:
                # Heavy stepped charcoal-slate base plinth (rows 12..15)
                shade = 1.15 if y == 12 else (0.85 if y == 15 else 1.0)
                base = (56 * shade, 62 * shade, 72 * shade)
            else:
                # Carved travertine shaft (rows 3..11) with central glowing cyan lattice rune.
                if x <= 3 or x >= 12:
                    base = (58, 64, 74)    # dark slate corner pilasters
                elif x in (7, 8) and 4 <= y <= 10:
                    base = (212, 250, 255) if y in (5, 7, 9) else (76, 222, 242)
                elif x in (6, 9) and y in (5, 7, 9):
                    base = (76, 222, 242)  # diamond rune points
                elif x in (5, 10) and 4 <= y <= 10:
                    base = (194, 158, 72)  # slender brass rune framing
                else:
                    base = (220, 210, 190) # warm carved limestone body
            px.append((*_clamp_rgb(base[0] + k, base[1] + k, base[2] + k), 255))
    return px


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, rgb in COLOURS.items():
        png(os.path.join(OUT, f"crystalminer_{name}.png"), framed(rgb))
    png(os.path.join(OUT, "crystalminer_glass.png"), framed((200, 230, 240), 1.0, 255, 40))
    png(os.path.join(OUT, "crystalminer_frame.png"), framed((170, 220, 255), 1.0, 220, 0))
    png(os.path.join(OUT, "crystalminer_floor.png"), framed((225, 222, 214), 0.92))
    png(os.path.join(OUT, "crystalminer_floor_alt.png"), framed((196, 210, 228), 0.92))
    png(os.path.join(OUT, "crystalminer_ground.png"), noisy((92, 150, 62), 0.12, 1, ((70, 120, 45), 0.12)))
    png(os.path.join(OUT, "crystalminer_dirt.png"), noisy((115, 84, 58), 0.12, 2))
    png(os.path.join(OUT, "crystalminer_path.png"), noisy((168, 160, 146), 0.10, 3, ((135, 128, 116), 0.15)))
    png(os.path.join(OUT, "crystalminer_brick.png"), bricks((120, 112, 104), (176, 104, 84), 4))
    png(os.path.join(OUT, "crystalminer_stone_brick.png"), bricks((174, 166, 150), (218, 208, 188), 5))
    png(os.path.join(OUT, "crystalminer_plaza.png"), tiles((234, 227, 212), (226, 218, 201), 6, (196, 188, 174)))
    png(os.path.join(OUT, "crystalminer_pillar.png"), pillar(7))
    png(os.path.join(OUT, "crystalminer_plaster.png"), noisy((224, 214, 192), 0.03, 21))
    png(os.path.join(OUT, "crystalminer_slate.png"), bricks((42, 46, 54), (68, 74, 84), 22))
    png(os.path.join(OUT, "crystalminer_slate_tile.png"), framed((58, 63, 72), 0.76))
    png(os.path.join(OUT, "crystalminer_slate_grid.png"), framed_rgb((54, 59, 68), (152, 160, 172)))
    png(os.path.join(OUT, "crystalminer_slate_pillar.png"), pillar(24, (72, 78, 88), (44, 48, 56), (54, 59, 68)))
    png(os.path.join(OUT, "crystalminer_light_strip.png"), light_strip())
    for i, rgb in enumerate([(85, 215, 232), (92, 205, 118), (245, 174, 62), (188, 110, 238)], start=1):
        png(os.path.join(OUT, f"crystalminer_tier_lamp_{i}.png"), framed_rgb(rgb, (44, 48, 56)))
    png(os.path.join(OUT, "crystalminer_planks.png"), planks(8))
    png(os.path.join(OUT, "crystalminer_hedge.png"), noisy((52, 112, 46), 0.22, 9, ((34, 82, 30), 0.25)))
    png(os.path.join(OUT, "crystalminer_leaves.png"), noisy((70, 140, 58), 0.25, 10, ((44, 98, 36), 0.25)))
    png(os.path.join(OUT, "crystalminer_bark.png"), noisy((104, 76, 50), 0.15, 11, ((80, 58, 38), 0.2)))
    png(os.path.join(OUT, "crystalminer_lamp.png"), framed_rgb((255, 228, 165), (76, 80, 90)))
    for name, rgb in {"flower_pink": (236, 110, 170), "flower_blue": (110, 150, 240), "flower_white": (245, 245, 245)}.items():
        png(os.path.join(OUT, f"crystalminer_{name}.png"), flower(rgb))
    for name, rgb in {"crystal_cyan": (90, 220, 240), "crystal_purple": (180, 110, 240), "crystal_pink": (245, 130, 200)}.items():
        png(os.path.join(OUT, f"crystalminer_{name}.png"), crystal(rgb))
        png(os.path.join(OUT, f"crystalminer_{name.replace('crystal', 'crystal_block')}.png"),
            framed(tuple(int(v * 0.8) for v in rgb), 1.25, 230, 150))
    png(os.path.join(OUT, "crystalminer_dot.png"), [(255, 255, 255, 255)] * 256)
    png(os.path.join(OUT, "crystalminer_blank.png"), [(0, 0, 0, 0)] * 256)
    png(os.path.join(OUT, "crystalminer_hand.png"), framed((214, 170, 140), 0.85))
    png(os.path.join(OUT, "crystalminer_centre.png"), ring())
    # International Tables symbols for symmetry axes seen end-on (coloured in game).
    png(os.path.join(OUT, "crystalminer_sym_2.png"), shape(lens))
    png(os.path.join(OUT, "crystalminer_sym_3.png"), shape(triangle))
    png(os.path.join(OUT, "crystalminer_sym_4.png"), shape(square))
    png(os.path.join(OUT, "crystalminer_sym_-4.png"),
        shape(lambda u, v: open_square(u, v, 0.44, 0.34) or lens(u, v, 0.25, 0.11)))
    png(os.path.join(OUT, "crystalminer_sym_-3.png"),
        shape(triangle, lambda u, v: ((u - 0.5) ** 2 + (v - 0.62) ** 2) <= 0.1 ** 2))
    png(os.path.join(OUT, "crystalminer_sym_6.png"), shape(hexagon))
    png(os.path.join(OUT, "crystalminer_sym_-6.png"),
        shape(lambda u, v: open_hexagon(u, v, 0.78, 1.0) or inner_triangle(u, v, 0.24)))
    # Textures for the International Tables-style diagram drawn by stereo.lua: background disc
    # (128 px), filled dots (5 px) and enclosing open rings (11 px) for the copies of a general
    # point (so coincident +z/-z poles under horizontal mirrors form a concentric dot+ring), axis
    # symbols (13 px), and small marks tracing mirror planes (3 px).
    def sized(n, inside, colour=(255, 255, 255, 255)):
        out = []
        for y in range(n):
            for x in range(n):
                u, v = (x + 0.5) / n, (y + 0.5) / n
                out.append(colour if inside(u, v) else (0, 0, 0, 0))
        return out
    bg = []
    for y in range(128):
        for x in range(128):
            d = ((x - 63.5) ** 2 + (y - 63.5) ** 2) ** 0.5
            if 57 <= d <= 59:
                bg.append((235, 235, 235, 255))
            elif d < 57:
                bg.append((20, 24, 36, 190))
            else:
                bg.append((0, 0, 0, 0))
    png(os.path.join(OUT, "crystalminer_st_bg.png"), bg, 128)
    yellow_dot = (255, 200, 50, 255)
    ivory_ring = (255, 245, 195, 255)
    png(os.path.join(OUT, "crystalminer_st_above.png"),
        sized(5, lambda u, v: (u - .5) ** 2 + (v - .5) ** 2 <= .21, yellow_dot), 5)
    png(os.path.join(OUT, "crystalminer_st_below.png"),
        sized(11, lambda u, v: .135 <= (u - .5) ** 2 + (v - .5) ** 2 <= .245, ivory_ring), 11)
    png(os.path.join(OUT, "crystalminer_st_mirror.png"), sized(3, lambda u, v: True, (110, 200, 255, 255)), 3)
    png(os.path.join(OUT, "crystalminer_st_rim.png"), sized(3, lambda u, v: True, (110, 200, 255, 255)), 3)
    red, green, gold, purple = (255, 90, 90, 255), (110, 220, 110, 255), (255, 215, 0, 255), (190, 120, 255, 255)
    png(os.path.join(OUT, "crystalminer_st_2.png"), sized(13, lens, gold), 13)
    png(os.path.join(OUT, "crystalminer_st_3.png"), sized(13, triangle, green), 13)
    png(os.path.join(OUT, "crystalminer_st_4.png"), sized(13, square, red), 13)
    png(os.path.join(OUT, "crystalminer_st_6.png"), sized(13, hexagon, red), 13)
    png(os.path.join(OUT, "crystalminer_st_m4.png"),
        sized(13, lambda u, v: open_square(u, v, 0.44, 0.34) or lens(u, v, 0.27, 0.11), purple), 13)
    png(os.path.join(OUT, "crystalminer_st_m3.png"),
        sized(13, lambda u, v: triangle(u, v) and not ((u - .5) ** 2 + (v - .62) ** 2 <= .012), green), 13)
    png(os.path.join(OUT, "crystalminer_st_m6.png"),
        sized(13, lambda u, v: open_hexagon(u, v, 0.74, 1.0) or inner_triangle(u, v, 0.23), purple), 13)
    png(os.path.join(OUT, "crystalminer_hud_bg.png"), [(15, 18, 30, 200)] * 256)
    # Clue crystal (gold, translucent) and teleporter pad (a glowing ring on dark stone).
    png(os.path.join(OUT, "crystalminer_clue.png"), framed((255, 200, 40), 0.8, 240, 170))
    tele = []
    for y in range(16):
        for x in range(16):
            d = ((x - 7.5) ** 2 + (y - 7.5) ** 2) ** 0.5
            tele.append((120, 230, 255, 255) if 4.5 <= d <= 6.5 else (200, 250, 255, 255) if d < 2 else (40, 44, 60, 255))
    png(os.path.join(OUT, "crystalminer_teleporter.png"), tele)
    for letter, rgb in {"T": (60, 140, 60), "R": (170, 60, 50), "M": (50, 110, 190), "I": (150, 130, 40)}.items():
        png(os.path.join(OUT, f"crystalminer_lever_{letter}.png"), lettered(rgb, letter))
    for i, rgb in enumerate([(255, 255, 255), (91, 192, 235), (125, 200, 80), (240, 150, 40), (200, 90, 200)]):
        png(os.path.join(OUT, f"crystalminer_border_{i}.png"), framed(rgb, 0.8))
    # New scenery, mosaic, crystal, lantern, chalkboard, water, vitrine, and copper roof textures.
    png(os.path.join(OUT, "crystalminer_wood_beam.png"), wood_beam())
    png(os.path.join(OUT, "crystalminer_brick_warm.png"), brick_warm())
    png(os.path.join(OUT, "crystalminer_bookshelf.png"), bookshelf())
    png(os.path.join(OUT, "crystalminer_chalkboard.png"), chalkboard(), 32)
    png(os.path.join(OUT, "crystalminer_water_tile.png"), water_tile())
    png(os.path.join(OUT, "crystalminer_mosaic_2.png"), mosaic_2(), 32)
    png(os.path.join(OUT, "crystalminer_mosaic_3.png"), mosaic_3(), 32)
    png(os.path.join(OUT, "crystalminer_mosaic_4.png"), mosaic_4(), 32)
    png(os.path.join(OUT, "crystalminer_mosaic_6.png"), mosaic_6(), 32)
    png(os.path.join(OUT, "crystalminer_lantern_cap.png"), lantern_cap())
    png(os.path.join(OUT, "crystalminer_lantern_side.png"), lantern_side())
    png(os.path.join(OUT, "crystalminer_display_case.png"), display_case())
    png(os.path.join(OUT, "crystalminer_copper_roof.png"), copper_roof())
    for name, rgb in {"crystal_amber": (245, 180, 50), "crystal_emerald": (52, 200, 118)}.items():
        png(os.path.join(OUT, f"crystalminer_{name}.png"), crystal(rgb))
        png(os.path.join(OUT, f"crystalminer_{name.replace('crystal', 'crystal_block')}.png"),
            framed(tuple(int(v * 0.8) for v in rgb), 1.25, 230, 150))
    # World-scale expansion terrain, pine, crystal ore, town, mine, beamline, and waystone textures (16x16).
    png(os.path.join(OUT, "crystalminer_basalt.png"), basalt())
    png(os.path.join(OUT, "crystalminer_limestone_raw.png"), limestone_raw())
    png(os.path.join(OUT, "crystalminer_granite.png"), granite())
    png(os.path.join(OUT, "crystalminer_sandstone.png"), sandstone())
    png(os.path.join(OUT, "crystalminer_gravel_mineral.png"), gravel_mineral())
    png(os.path.join(OUT, "crystalminer_calcite_snow.png"), calcite_snow())
    png(os.path.join(OUT, "crystalminer_moss_stone.png"), moss_stone())
    png(os.path.join(OUT, "crystalminer_pine_bark.png"), pine_bark())
    png(os.path.join(OUT, "crystalminer_pine_leaves.png"), pine_leaves())
    for name, (rgb, hi, seed) in {
        "crystal_ore_cyan": ((70, 225, 245), (186, 250, 255), 60),
        "crystal_ore_purple": ((178, 96, 245), (234, 188, 255), 61),
        "crystal_ore_amber": ((245, 178, 46), (255, 234, 146), 62),
        "crystal_ore_emerald": ((46, 206, 116), (164, 252, 200), 63),
    }.items():
        png(os.path.join(OUT, f"crystalminer_{name}.png"), crystal_ore(rgb, hi, seed))
    png(os.path.join(OUT, "crystalminer_awning_red.png"), awning((178, 46, 44), 64))
    png(os.path.join(OUT, "crystalminer_awning_teal.png"), awning((30, 128, 134), 65))
    png(os.path.join(OUT, "crystalminer_clock_face.png"), clock_face())
    png(os.path.join(OUT, "crystalminer_mine_rail.png"), mine_rail())
    png(os.path.join(OUT, "crystalminer_beamline_magnet.png"), beamline_magnet())
    png(os.path.join(OUT, "crystalminer_waystone_top.png"), waystone_top())
    png(os.path.join(OUT, "crystalminer_waystone_side.png"), waystone_side())


if __name__ == "__main__":
    main()
