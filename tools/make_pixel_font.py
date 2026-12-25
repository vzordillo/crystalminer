"""Generates the pixel font and the screen of Prism's billboard (billboard.lua): DejaVu Sans Mono Bold drawn without anti-aliasing at 11 px, each pixel then made 3 x 3, so the letters look like the dots of an LED screen.

Needs Pillow and DejaVu Sans Mono Bold (Vera / DejaVu licence, see LICENSE.fonts). Writes, into mods/crystalminer:
  textures/crystalminer_px_<ink>_<code point>.png   one glyph per character and ink
  textures/crystalminer_billboard_screen.png         the empty screen with its frame
  pixel_font.lua                                     the cell size and the characters that exist
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from font_util import pop_font_dir_arg, resolve_font

ROOT = os.path.join(HERE, "..", "mods", "crystalminer")
OUT = os.path.join(ROOT, "textures")
FONT_DIR = None
SIZE, SCALE = 11, 3

# Inks: answer text, the question, Prism's name, highlighted words, notes.
INKS = {"w": (236, 240, 255), "c": (120, 220, 255), "v": (208, 128, 255), "y": (255, 206, 92), "g": (128, 136, 160)}
EXTRA = "°·—–‘’“”…•×÷±≈→←²³₁₂₃₄₆éèêëáàâäöüçñÅ"

# The billboard's screen: 12 x 7 nodes at 128 px per node.
W, H = 1536, 896
HEADER = 84


def font(px_size=SIZE):
    return ImageFont.truetype(resolve_font("DejaVuSansMono-Bold.ttf", FONT_DIR), px_size)


def cell(f):
    asc, desc = f.getmetrics()
    return round(f.getlength("M")), asc + desc, asc


def glyph(f_probe, f_hi, ch, cw, ch_h, asc, ink):
    """Anti-aliased full-resolution (21x42) glyph so 0.5x downsampling stays uniform and crisp."""
    probe = Image.new("L", (cw, ch_h), 0)
    dp = ImageDraw.Draw(probe)
    dp.fontmode = "1"
    if ch == "-":
        top = asc - round(f_probe.getbbox("x")[3] - f_probe.getbbox("x")[1]) // 2 - 1
        dp.rectangle([1, top, cw - 2, top + 1], fill=255)
    else:
        dp.text((0, asc), ch, font=f_probe, fill=255, anchor="ls")
    if probe.getbbox() is None:
        return None

    W_cell, H_cell = cw * SCALE, ch_h * SCALE
    mask = Image.new("L", (W_cell, H_cell), 0)
    d = ImageDraw.Draw(mask)
    if ch == "-":
        xh = f_hi.getbbox("x")
        mid = asc * SCALE - (xh[3] - xh[1]) // 2
        d.rectangle([3, mid - 2, W_cell - 4, mid + 1], fill=255)
    else:
        adv = f_hi.getlength(ch)
        xo = max(0, int(round((W_cell - adv) / 2.0)))
        d.text((xo, asc * SCALE), ch, font=f_hi, fill=255, anchor="ls")
    if mask.getbbox() is None:
        mask = probe.resize((W_cell, H_cell), Image.NEAREST)
    # Slight gamma boost keeps 0.5x nearest-neighbor decimation bright with even 2px stem weights.
    mask = mask.point(lambda a: min(255, int(round(((a / 255.0) ** 0.72) * 255.0))) if a > 20 else 0)
    img = Image.new("RGBA", (W_cell, H_cell), (0, 0, 0, 0))
    img.paste((*ink, 255), (0, 0), mask)
    return img


def screen():
    """Obsidian screen with subtle scan lines inside a beveled dark-slate & violet-gold frame."""
    img = Image.new("RGBA", (W, H), (12, 16, 30, 255))
    d = ImageDraw.Draw(img)
    for y in range(0, H, 4):
        d.line([(0, y), (W - 1, y)], fill=(16, 22, 40, 255), width=2)
    # Rich header banner strip and double accent divider.
    d.rectangle([0, 0, W - 1, HEADER], fill=(34, 28, 58, 255))
    d.rectangle([0, 0, W - 1, 26], fill=(42, 34, 70, 255))
    d.line([(0, HEADER - 2), (W - 1, HEADER - 2)], fill=(148, 108, 234, 255), width=2)
    d.line([(0, HEADER), (W - 1, HEADER)], fill=(214, 178, 96, 255), width=2)
    # Multi-stepped beveled architectural frame (even-width bands for crisp 0.5x downsample).
    d.rectangle([0, 0, W - 1, H - 1], outline=(24, 20, 42, 255), width=4)
    d.rectangle([4, 4, W - 5, H - 5], outline=(62, 48, 108, 255), width=10)
    # Top/left bevel highlight vs bottom/right bevel shadow.
    d.rectangle([4, 4, W - 5, 7], fill=(96, 76, 162, 255))
    d.rectangle([4, 4, 7, H - 5], fill=(96, 76, 162, 255))
    d.rectangle([4, H - 8, W - 5, H - 5], fill=(38, 28, 70, 255))
    d.rectangle([W - 8, 4, W - 5, H - 5], fill=(38, 28, 70, 255))
    # Brushed brass/violet inner molding + recessed dark bezel shadow.
    d.rectangle([14, 14, W - 15, H - 15], outline=(168, 134, 236, 255), width=2)
    d.rectangle([16, 16, W - 17, H - 17], outline=(214, 178, 96, 255), width=2)
    d.rectangle([18, 18, W - 19, H - 19], outline=(8, 10, 20, 255), width=2)
    # Status indicator LEDs on lower bezel corners.
    for x, y in ((28, H - 40), (W - 40, H - 40)):
        d.rectangle([x - 2, y - 2, x + 13, y + 13], fill=(24, 34, 54, 255))
        d.rectangle([x, y, x + 11, y + 11], fill=(120, 230, 255, 255))
    return img


def main():
    f_probe = font(SIZE)
    f_hi = font(SIZE * SCALE)
    cw, ch_h, asc = cell(f_probe)
    codes = [c for c in range(32, 127)] + [ord(c) for c in EXTRA]
    have = []
    for code in codes:
        ch = chr(code)
        drew = False
        for ink, rgb in INKS.items():
            img = glyph(f_probe, f_hi, ch, cw, ch_h, asc, rgb)
            if img is not None:
                img.save(os.path.join(OUT, "crystalminer_px_%s_%d.png" % (ink, code)), optimize=True)
                drew = True
        if drew or code == 32:
            have.append(code)
    screen().save(os.path.join(OUT, "crystalminer_billboard_screen.png"), optimize=True)
    with open(os.path.join(ROOT, "pixel_font.lua"), "w", encoding="utf-8", newline="\n") as out:
        out.write("-- Generated by tools/make_pixel_font.py: the pixel font of Prism's billboard. Do not edit.\n")
        out.write("return {\n")
        out.write("\tw = %d, h = %d, scale = %d, screen = { w = %d, h = %d, header = %d },\n" % (cw * SCALE, ch_h * SCALE, SCALE, W, H, HEADER))
        out.write("\tinks = { %s },\n" % ", ".join('"%s"' % k for k in INKS))
        out.write("\thave = {\n")
        for i in range(0, len(have), 16):
            out.write("\t\t" + " ".join("[%d] = true," % c for c in have[i:i + 16]) + "\n")
        out.write("\t},\n}\n")
    print("%d characters, cell %d x %d px" % (len(have), cw * SCALE, ch_h * SCALE))


if __name__ == "__main__":
    FONT_DIR = pop_font_dir_arg()
    main()
