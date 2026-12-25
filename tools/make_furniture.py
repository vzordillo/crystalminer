"""Textures for the museum's furniture: carpet, marble plinths, plant pots, plants and brass."""
import math
import os
import random

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "mods", "crystalminer", "textures")


def noise(base, spread, seed, size=16):
    rnd = random.Random(seed)
    img = Image.new("RGBA", (size, size))
    for x in range(size):
        for y in range(size):
            k = rnd.uniform(-spread, spread)
            img.putpixel((x, y), tuple(max(0, min(255, int(c + k))) for c in base) + (255,))
    return img


def main():
    carpet = noise((142, 24, 34), 8, 1)
    d = ImageDraw.Draw(carpet)
    for i in range(0, 16, 4):
        d.point([(i + 1, 3), (i + 3, 11)], fill=(212, 176, 84, 255))
    carpet.save(os.path.join(OUT, "crystalminer_carpet.png"))

    # Seamlessly tileable Carrara marble (period-16 trigonometric veining, zero tile-edge hair seams).
    marble = Image.new("RGBA", (16, 16))
    rnd_m = random.Random(2)
    m_grid = [[rnd_m.uniform(-3.5, 3.5) for _ in range(16)] for _ in range(16)]
    for y in range(16):
        for x in range(16):
            # Smooth 2x2 wrapped noise + exact period-16 abs(sin(pi * (...) / 16)) marble veins.
            k = 0.5 * m_grid[y][x] + 0.25 * m_grid[y][(x + 1) % 16] + 0.25 * m_grid[(y + 1) % 16][x]
            tau = 2.0 * math.pi
            v1 = abs(math.sin(math.pi * (x + y) / 16.0 + 0.42 * math.sin(tau * y / 16.0)))
            v2 = abs(math.sin(math.pi * (x - 2 * y) / 16.0 + 0.35 * math.cos(tau * x / 16.0)))
            vein = 0.0
            if v1 < 0.22:
                vein = max(vein, (1.0 - v1 / 0.22) * 38.0)
            if v2 < 0.14:
                vein = max(vein, (1.0 - v2 / 0.14) * 22.0)
            cloud = 3.5 * math.sin(tau * x / 16.0) * math.cos(tau * y / 16.0)
            r = max(0, min(255, int(round(234 - vein + cloud + k))))
            g = max(0, min(255, int(round(232 - vein + cloud + k))))
            b = max(0, min(255, int(round(226 - vein * 0.92 + cloud + k))))
            marble.putpixel((x, y), (r, g, b, 255))
    marble.save(os.path.join(OUT, "crystalminer_marble.png"))

    noise((178, 92, 52), 10, 3).save(os.path.join(OUT, "crystalminer_pot.png"))
    noise((196, 160, 70), 12, 4).save(os.path.join(OUT, "crystalminer_brass.png"))
    noise((40, 30, 24), 4, 6).save(os.path.join(OUT, "crystalminer_soil.png"))

    plant = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(plant)
    rnd = random.Random(5)
    for k in range(9):
        x0 = 16 + rnd.randint(-2, 2)
        x1 = rnd.randint(1, 30)
        y1 = rnd.randint(0, 14)
        col = (40 + rnd.randint(0, 30), 120 + rnd.randint(0, 50), 40 + rnd.randint(0, 20), 255)
        d.line([(x0, 31), ((x0 + x1) // 2, (31 + y1) // 2 + 3), (x1, y1)], fill=col, width=2)
    plant.save(os.path.join(OUT, "crystalminer_plant.png"))

    # Woven museum teal rug (16x16): rich teal weave with cream/gold geometric border.
    rug_teal = noise((24, 114, 122), 7, 11)
    d = ImageDraw.Draw(rug_teal)
    d.rectangle([0, 0, 15, 15], outline=(16, 78, 86, 255))
    d.rectangle([1, 1, 14, 14], outline=(218, 190, 116, 255))
    for i in range(3, 13, 2):
        d.point([(i, 2), (i, 13), (2, i), (13, i)], fill=(18, 90, 98, 255))
    for y in range(4, 12):
        for x in range(4, 12):
            dist = abs(x - 7.5) + abs(y - 7.5)
            if 2.5 <= dist <= 3.5:
                d.point((x, y), fill=(224, 206, 150, 255))
            elif dist < 1.8:
                d.point((x, y), fill=(212, 166, 72, 255))
    rug_teal.save(os.path.join(OUT, "crystalminer_rug_teal.png"))

    # Warm amber geometric woven rug (16x16): golden-amber field with terracotta & cream motif.
    rug_amber = noise((198, 132, 46), 8, 12)
    d = ImageDraw.Draw(rug_amber)
    d.rectangle([0, 0, 15, 15], outline=(126, 62, 28, 255))
    d.rectangle([1, 1, 14, 14], outline=(240, 220, 168, 255))
    for i in range(3, 13, 2):
        d.point([(i, 2), (i, 13), (2, i), (13, i)], fill=(158, 82, 34, 255))
    for y in range(4, 12):
        for x in range(4, 12):
            dist = abs(x - 7.5) + abs(y - 7.5)
            if 2.5 <= dist <= 3.5:
                d.point((x, y), fill=(148, 56, 36, 255))
            elif dist < 1.8:
                d.point((x, y), fill=(242, 224, 174, 255))
    rug_amber.save(os.path.join(OUT, "crystalminer_rug_amber.png"))

    # Polished honey-oak table top (16x16): mitered trim and fine horizontal grain.
    table_top = Image.new("RGBA", (16, 16))
    rnd_t = random.Random(13)
    for y in range(16):
        grain = -8 if y % 3 == 0 else (5 if y % 5 == 0 else 0)
        for x in range(16):
            k = rnd_t.uniform(-5, 5)
            on_edge = x in (0, 15) or y in (0, 15)
            on_inlay = (x in (2, 13) and 2 <= y <= 13) or (y in (2, 13) and 2 <= x <= 13)
            if on_edge:
                base = (88, 56, 32)
            elif on_inlay:
                base = (126, 86, 48)
            else:
                base = (164 + grain, 114 + grain // 2, 66 + grain // 3)
            c = tuple(max(0, min(255, int(v + k))) for v in base)
            table_top.putpixel((x, y), c + (255,))
    table_top.save(os.path.join(OUT, "crystalminer_table_top.png"))

    # Chair cushion + backrest oak top (16x16):
    # Rows 12..15 correspond to -Z backrest top (dark oak); seat interior (x=2..13, y=2..11) is warm tufted cushion.
    chair = noise((88, 56, 34), 5, 14)
    d = ImageDraw.Draw(chair)
    rnd_c = random.Random(15)
    for y in range(2, 12):
        for x in range(2, 14):
            edge = x in (2, 13) or y in (2, 11)
            base = (138, 44, 52) if edge else (168, 58, 66)
            k = rnd_c.uniform(-6, 6)
            c = tuple(max(0, min(255, int(v + k))) for v in base)
            chair.putpixel((x, y), c + (255,))
    # Subtle brass/gold tuft buttons on the upholstered seat.
    for pt in [(5, 5), (10, 5), (5, 8), (10, 8)]:
        d.point(pt, fill=(214, 178, 92, 255))
    chair.save(os.path.join(OUT, "crystalminer_chair_cushion.png"))

    # Topiary side texture (16x16), mapped cleanly to nodebox height slices (row = 0.5 - y):
    # rows 0..6: trimmed boxwood crown; rows 7..8: woody stem; rows 9..15: terracotta planter.
    topiary = Image.new("RGBA", (16, 16))
    rnd_tp = random.Random(16)
    for y in range(16):
        for x in range(16):
            k = rnd_tp.uniform(-12, 12)
            if y <= 6:
                edge = y in (0, 6) or x in (2, 13)
                base = (42, 98, 44) if edge else ((64, 134, 58) if (x + y) % 3 == 0 else (50, 114, 48))
                if rnd_tp.random() < 0.16:
                    base = (82, 152, 68)
            elif y <= 8:
                base = (94, 66, 40)
            elif y <= 10:
                base = (196, 108, 64) if y == 9 else (154, 78, 44)
            else:
                shade = -10 if x in (4, 11) else 0
                base = (176 + shade, 92 + shade // 2, 52 + shade // 3)
            c = tuple(max(0, min(255, int(v + k))) for v in base)
            topiary.putpixel((x, y), c + (255,))
    topiary.save(os.path.join(OUT, "crystalminer_topiary.png"))

    # Topiary crown top texture (16x16): geometric trimmed boxwood foliage.
    topiary_top = Image.new("RGBA", (16, 16))
    rnd_tt = random.Random(17)
    for y in range(16):
        for x in range(16):
            k = rnd_tt.uniform(-10, 10)
            border = x in (2, 13) or y in (2, 13)
            base = (44, 100, 44) if border else ((70, 140, 62) if (x * 3 + y * 5) % 4 == 0 else (52, 118, 50))
            c = tuple(max(0, min(255, int(v + k))) for v in base)
            topiary_top.putpixel((x, y), c + (255,))
    topiary_top.save(os.path.join(OUT, "crystalminer_topiary_top.png"))

    # Cafe / help-desk counter front/side (16x16), mapped to nodebox height slices:
    # rows 0..2: cream marble overhang; row 3: brass molding; rows 4..13: oak wainscoting; rows 14..15: brass kickplate.
    cafe = Image.new("RGBA", (16, 16))
    rnd_cf = random.Random(18)
    for y in range(16):
        for x in range(16):
            k = rnd_cf.uniform(-6, 6)
            if y <= 2:
                base = (228, 225, 218) if y < 2 else (196, 192, 184)
            elif y == 3:
                base = (206, 170, 78)
            elif y >= 14:
                base = (182, 146, 62) if y == 14 else (142, 110, 44)
            else:
                panel_border = x in (1, 7, 8, 14) or y in (5, 12)
                panel_inner = (2 <= x <= 6 or 9 <= x <= 13) and 6 <= y <= 11
                if panel_border:
                    base = (76, 48, 28)
                elif panel_inner:
                    base = (128, 86, 48)
                else:
                    base = (104, 68, 38)
            c = tuple(max(0, min(255, int(v + k))) for v in base)
            cafe.putpixel((x, y), c + (255,))
    cafe.save(os.path.join(OUT, "crystalminer_cafe_front.png"))

    # Lectern top (32x32): dark oak desk border (0..5 & 26..31, 0..7 & 24..31) with brushed brass
    # inlay framing an open leather-bound cream book strictly inside (6..25, 8..23).
    lectern = noise((88, 56, 32), 4, 19, size=32)
    rnd_l = random.Random(20)
    for y in range(32):
        grain = -6 if y % 3 == 0 else (4 if y % 5 == 0 else 0)
        for x in range(32):
            r, g, b, _ = lectern.getpixel((x, y))
            k = rnd_l.uniform(-3, 3)
            lectern.putpixel(
                (x, y),
                (
                    max(0, min(255, int(r + grain + k))),
                    max(0, min(255, int(g + grain // 2 + k))),
                    max(0, min(255, int(b + grain // 3 + k))),
                    255,
                ),
            )
    d = ImageDraw.Draw(lectern)
    # Chamfered dark oak outer desk edge (desk spans x=2..29, y=3..28 at 32x32).
    d.rectangle([0, 0, 31, 31], outline=(56, 34, 18, 255))
    d.rectangle([2, 3, 29, 28], outline=(62, 38, 20, 255))
    d.line([(3, 4), (28, 4)], fill=(116, 78, 46, 255))
    d.line([(3, 4), (3, 27)], fill=(116, 78, 46, 255))
    # Brushed brass perimeter inlay on the oak desk margin outside the book.
    d.rectangle([4, 6, 27, 25], outline=(192, 156, 76, 255))
    # Deep crimson leather book cover strictly inside the book nodebox (6..25, 8..23).
    d.rectangle([6, 8, 25, 23], fill=(118, 30, 34, 255))
    d.rectangle([6, 8, 25, 23], outline=(84, 20, 24, 255))
    # Open cream parchment pages (left page 7..14, right page 17..24, center gutter 15..16).
    d.rectangle([7, 9, 24, 22], fill=(248, 240, 218, 255))
    # Page edge depth shading along outer and bottom margins.
    d.line([(7, 9), (7, 22)], fill=(224, 214, 188, 255))
    d.line([(24, 9), (24, 22)], fill=(224, 214, 188, 255))
    d.line([(7, 22), (24, 22)], fill=(216, 204, 178, 255))
    # Center binding gutter shadow & leather spine caps.
    d.line([(15, 9), (15, 22)], fill=(182, 170, 144, 255))
    d.line([(16, 9), (16, 22)], fill=(214, 202, 176, 255))
    d.point([(15, 9), (16, 9), (15, 22), (16, 22)], fill=(118, 30, 34, 255))
    # Illuminated mineral-teal drop-cap and crisp miniature ink lines on both open pages.
    d.rectangle([9, 11, 10, 12], fill=(28, 122, 134, 255))
    d.line([(12, 11), (13, 11)], fill=(72, 64, 56, 255))
    d.line([(12, 13), (13, 13)], fill=(72, 64, 56, 255))
    for row_y in (15, 17, 19):
        d.line([(9, row_y), (13, row_y)], fill=(76, 68, 60, 255))
    for row_y in (11, 13, 15, 17, 19):
        end_x = 21 if row_y == 19 else 22
        d.line([(18, row_y), (end_x, row_y)], fill=(76, 68, 60, 255))
    # Crimson silk bookmark ribbon along the lower center spine (strictly inside 6..25, 8..23).
    d.line([(15, 20), (15, 23)], fill=(188, 36, 44, 255))
    lectern.save(os.path.join(OUT, "crystalminer_lectern_top.png"))

    print("furniture textures written")


if __name__ == "__main__":
    main()
