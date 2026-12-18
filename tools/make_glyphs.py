"""Glyph textures, glyph metrics and backgrounds for the in-game signs.

Lettering is rendered from DejaVu Sans, DejaVu Sans Bold and DejaVu Sans Condensed Bold (Bitstream
Vera / DejaVu licence: free to use and redistribute; see LICENSE.fonts). The fonts are proportional,
so besides one PNG per character this writes mods/crystalminer/sign_metrics.lua: for every glyph
set its line height and, per character, the advance width and the x offset of its image. The
layout in signs.lua reads those numbers.

Glyph sets, each in one ink (name: font, px size, line height, tracking, ink):
  b52 c44     banner titles (bold; condensed bold when the title is long)
  b34         board titles, lever-label letters
  b26         panel and plaque titles
  b17         meta lines ("## Symmetry m-3m · tier 3") in the accent colour
  r24         banner subtitles (muted)
  r20 r18 r16 body text (r18 and r16 also as smaller fallbacks when a text is long)
Files: crystalminer_<set>_<code>.png, e.g. crystalminer_r20_101.png. The image is cropped to the
ink horizontally and is as tall as the font (ascent + descent).

Backgrounds: crystalminer_sign_<format>_<height>.png, warm paper with a thin edge and a teal accent
bar, one per allowed height (heights are multiples of 32 px, 0.25 node at 128 px per node); a
72 x 4 rule under board titles; 8 x 32 bar tiles in the tier colours for portal plaques.
"""
import os
import sys
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from font_util import pop_font_dir_arg, resolve_font

MOD = os.path.join(HERE, "..", "mods", "crystalminer")
OUT = os.path.join(MOD, "textures")
FONT_FILES = {"r": "DejaVuSans.ttf", "b": "DejaVuSans-Bold.ttf", "c": "DejaVuSansCondensed-Bold.ttf"}
FONT_DIR = None

# Palette "Museum Slate & Brass".
SLATE_DARK = (32, 37, 45)
SLATE_MID = (48, 55, 66)
SLATE_HI = (72, 82, 96)
BRASS = (188, 152, 78)
BRASS_DARK = (138, 108, 52)
PAPER_TOP = (250, 246, 238)
PAPER_BOT = (238, 231, 218)
PAPER_LINE = (224, 214, 198)
BANNER_TOP = (252, 249, 242)
BANNER_BOT = (240, 234, 222)
TITLE, BODY, MUTED = (30, 34, 39), (48, 52, 58), (88, 93, 102)  # #1E2227, #30343A, #585D66
ACCENT = (25, 102, 112)
ACCENT_HI = (42, 134, 144)
ACCENT_DARK = (17, 74, 82)
TIERS = {1: (74, 174, 224), 2: (102, 182, 72), 3: (224, 136, 36), 4: (184, 80, 194)}

# name: (font, px, line height, tracking, ink)
SETS = {
    "b52": ("b", 52, 60, 2, TITLE), "c44": ("c", 44, 50, 1, TITLE),
    "b34": ("b", 34, 42, 0, TITLE), "b26": ("b", 26, 33, 0, TITLE),
    "b17": ("b", 17, 24, 0, ACCENT), "r24": ("r", 24, 30, 0, MUTED),
    "r20": ("r", 20, 29, 0, BODY), "r18": ("r", 18, 25, 0, BODY), "r16": ("r", 16, 22, 0, BODY),
}
# Printable ASCII, the accented letters and symbols in the texts, curly quotes and the minus sign
# (the layout turns ' into ‘ or ’, and a hyphen before a digit, as in m-3m, into a minus).
CODES = list(range(32, 127)) + [ord(c) for c in "üéöäÅåøàè°·–—‘’₁₂₃₄−"]

# Background heights per format, in px (128 px per node). No sign is larger than before the
# redesign: plaque 384 x 192, panel 576 x 384, board 768 x 576, banner 768 x 192, label 192 x 96.
HEIGHTS = {
    "board": (768, range(256, 577, 32)), "panel": (576, range(192, 385, 32)),
    "plaque": (384, range(128, 193, 32)), "banner": (768, range(160, 193, 32)), "label": (192, [96]),
}
EDGE_W, BAR = 3, {"board": ("top", 10), "panel": ("left", 8), "plaque": ("left", 8),
                  "banner": ("bottom", 8), "label": ("bottom", 6)}


def glyph(font, size, ch_code, ink):
    """(image or None, advance, x offset): the glyph cropped to its ink, full font height."""
    f = ImageFont.truetype(resolve_font(FONT_FILES[font], FONT_DIR), size)
    asc, desc = f.getmetrics()
    h = asc + desc
    if ch_code in (45, 8722):
        # A hyphen at least 2 px thick, so it survives being seen from a few steps away; the minus
        # (m-3m, -4) a wider and bolder bar at the height of the hyphen.
        adv = f.getlength("-") if ch_code == 45 else f.getlength("+") * 0.8
        th = max(2, round(size * (0.085 if ch_code == 45 else 0.13)))
        bw = round(adv * (0.62 if ch_code == 45 else 0.86))
        yc = asc - round(size * 0.33)
        mask = Image.new("L", (bw, h), 0)
        ImageDraw.Draw(mask).rectangle((0, yc - th // 2, bw - 1, yc - th // 2 + th - 1), fill=255)
        xoff = round((adv - bw) / 2)
    else:
        ch = chr(ch_code)
        adv = f.getlength(ch)
        pad = size
        mask = Image.new("L", (int(adv) + 2 * pad, h), 0)
        ImageDraw.Draw(mask).text((pad, asc), ch, font=f, fill=255, anchor="ls")
        bb = mask.getbbox()
        if bb is None:
            return None, adv, 0, h
        mask = mask.crop((bb[0], 0, bb[2], h))
        xoff = bb[0] - pad
    img = Image.new("RGBA", mask.size, ink + (0,))
    img.putalpha(mask)
    return img, adv, xoff, h


def shade(col, factor):
    return tuple(max(0, min(255, int(round(c * factor)))) for c in col)


def _vgrad(d, x0, y0, x1, y1, top_col, bot_col):
    span = max(1, y1 - y0)
    for y in range(y0, y1 + 1):
        t = (y - y0) / span
        c = tuple(int(round(a + (b - a) * t)) for a, b in zip(top_col, bot_col))
        d.line([(x0, y), (x1, y)], fill=c + (255,))


def _stud(d, x, y, size=4):
    d.rectangle((x, y, x + size - 1, y + size - 1), fill=BRASS + (255,))
    d.line([(x, y + size - 1), (x + size - 1, y + size - 1)], fill=BRASS_DARK + (255,))
    d.line([(x + size - 1, y), (x + size - 1, y + size - 1)], fill=BRASS_DARK + (255,))


def _vbar(d, x0, y0, y1, col_dark, col_hi, col_mid):
    d.line([(x0, y0), (x0, y1)], fill=col_dark + (255,))
    d.rectangle((x0 + 1, y0, x0 + 2, y1), fill=col_hi + (255,))
    d.rectangle((x0 + 3, y0, x0 + 6, y1), fill=col_mid + (255,))
    d.line([(x0 + 7, y0), (x0 + 7, y1)], fill=col_dark + (255,))


def _hbar(d, x0, x1, y0, h, col_hi, col_mid, col_dark):
    hi_end = y0 + (1 if h >= 8 else 0)
    d.rectangle((x0, y0, x1, hi_end), fill=col_hi + (255,))
    d.rectangle((x0, hi_end + 1, x1, y0 + h - 2), fill=col_mid + (255,))
    d.line([(x0, y0 + h - 1), (x1, y0 + h - 1)], fill=col_dark + (255,))


def background(fmt, w, h):
    img = Image.new("RGBA", (w, h), SLATE_MID + (255,))
    d = ImageDraw.Draw(img)
    if fmt == "board":
        # 10 px outer beveled charcoal-slate frame (0..7) + 2 px brass inner molding (8..9).
        d.rectangle((0, 0, w - 1, h - 1), outline=SLATE_DARK + (255,), width=2)
        d.line([(2, 2), (w - 3, 2)], fill=SLATE_HI + (255,))
        d.line([(2, 2), (2, h - 3)], fill=SLATE_HI + (255,))
        d.line([(2, h - 3), (w - 3, h - 3)], fill=SLATE_DARK + (255,))
        d.line([(w - 3, 2), (w - 3, h - 3)], fill=SLATE_DARK + (255,))
        d.rectangle((7, 7, w - 8, h - 8), outline=SLATE_DARK + (255,), width=1)
        d.rectangle((8, 8, w - 9, h - 9), outline=BRASS + (255,), width=2)
        d.line([(8, h - 9), (w - 9, h - 9)], fill=BRASS_DARK + (255,))
        d.line([(w - 9, 8), (w - 9, h - 9)], fill=BRASS_DARK + (255,))
        # 12 px shaded teal header fascia (10..21) + 2 px brass divider (22..23).
        d.rectangle((10, 10, w - 11, 11), fill=ACCENT_HI + (255,))
        d.rectangle((10, 12, w - 11, 19), fill=ACCENT + (255,))
        d.rectangle((10, 20, w - 11, 21), fill=ACCENT_DARK + (255,))
        d.rectangle((10, 22, w - 11, 23), fill=BRASS + (255,))
        _vgrad(d, 10, 24, w - 11, h - 11, PAPER_TOP, PAPER_BOT)
        d.rectangle((20, 30, w - 21, h - 20), outline=PAPER_LINE + (255,), width=1)
        for sx, sy in ((4, 4), (w - 8, 4), (4, h - 8), (w - 8, h - 8)):
            _stud(d, sx, sy, 4)
    elif fmt == "panel":
        # 6 px beveled charcoal-slate frame on top/right/bottom (0..5) + 2 px brass fillet (6..7).
        d.rectangle((0, 0, w - 1, h - 1), outline=SLATE_DARK + (255,), width=1)
        d.line([(8, 1), (w - 2, 1)], fill=SLATE_HI + (255,))
        d.line([(w - 2, 1), (w - 2, h - 2)], fill=SLATE_DARK + (255,))
        d.line([(8, h - 2), (w - 2, h - 2)], fill=SLATE_DARK + (255,))
        d.rectangle((8, 5, w - 6, h - 6), outline=SLATE_DARK + (255,), width=1)
        d.rectangle((8, 6, w - 7, h - 7), outline=BRASS + (255,), width=2)
        d.line([(8, h - 7), (w - 7, h - 7)], fill=BRASS_DARK + (255,))
        d.line([(w - 7, 6), (w - 7, h - 7)], fill=BRASS_DARK + (255,))
        _vgrad(d, 10, 8, w - 9, h - 9, PAPER_TOP, PAPER_BOT)
        d.rectangle((18, 16, w - 17, h - 17), outline=PAPER_LINE + (255,), width=1)
        _vbar(d, 0, 0, h - 1, ACCENT_DARK, ACCENT_HI, ACCENT)
        d.rectangle((8, 6, 9, h - 7), fill=BRASS + (255,))
        for sx, sy in ((w - 6, 2), (w - 6, h - 6)):
            _stud(d, sx, sy, 4)
    elif fmt == "plaque":
        # 5 px beveled charcoal-slate frame on top/right/bottom (0..4) + 1 px brass fillet (5).
        d.rectangle((0, 0, w - 1, h - 1), outline=SLATE_DARK + (255,), width=1)
        d.line([(8, 1), (w - 2, 1)], fill=SLATE_HI + (255,))
        d.line([(w - 2, 1), (w - 2, h - 2)], fill=SLATE_DARK + (255,))
        d.line([(8, h - 2), (w - 2, h - 2)], fill=SLATE_DARK + (255,))
        d.rectangle((8, 4, w - 5, h - 5), outline=SLATE_DARK + (255,), width=1)
        d.rectangle((8, 5, w - 6, h - 6), outline=BRASS + (255,), width=1)
        _vgrad(d, 10, 6, w - 7, h - 7, PAPER_TOP, PAPER_BOT)
        _vbar(d, 0, 0, h - 1, ACCENT_DARK, ACCENT_HI, ACCENT)
        d.rectangle((8, 5, 9, h - 6), fill=BRASS + (255,))
        for sx, sy in ((w - 5, 2), (w - 5, h - 5)):
            _stud(d, sx, sy, 3)
    elif fmt == "banner":
        # 8 px beveled charcoal-slate frame on top/left/right (0..7) + 2 px brass fillet (8..9).
        d.rectangle((0, 0, w - 1, h - 1), outline=SLATE_DARK + (255,), width=2)
        d.line([(2, 2), (w - 3, 2)], fill=SLATE_HI + (255,))
        d.line([(2, 2), (2, h - 9)], fill=SLATE_HI + (255,))
        d.line([(w - 3, 2), (w - 3, h - 9)], fill=SLATE_DARK + (255,))
        d.rectangle((7, 7, w - 8, h - 9), outline=SLATE_DARK + (255,), width=1)
        d.rectangle((8, 8, w - 9, h - 9), outline=BRASS + (255,), width=2)
        _vgrad(d, 10, 10, w - 11, h - 11, BANNER_TOP, BANNER_BOT)
        d.rectangle((8, h - 10, w - 9, h - 9), fill=BRASS + (255,))
        _hbar(d, 0, w - 1, h - 8, 8, ACCENT_HI, ACCENT, ACCENT_DARK)
        # Subtle 14 px L-shaped brass corner accents tucked at 14 px inset (pad=40, vpad=24).
        arm = 14
        d.rectangle((14, 14, 14 + arm, 15), fill=BRASS + (255,))
        d.rectangle((14, 14, 15, 14 + arm), fill=BRASS + (255,))
        d.rectangle((w - 15 - arm, 14, w - 15, 15), fill=BRASS + (255,))
        d.rectangle((w - 16, 14, w - 15, 14 + arm), fill=BRASS + (255,))
        d.rectangle((14, h - 16, 14 + arm, h - 15), fill=BRASS + (255,))
        d.rectangle((14, h - 15 - arm, 15, h - 15), fill=BRASS + (255,))
        d.rectangle((w - 15 - arm, h - 16, w - 15, h - 15), fill=BRASS + (255,))
        d.rectangle((w - 16, h - 15 - arm, w - 15, h - 15), fill=BRASS + (255,))
    else:
        # label: 4 px charcoal-slate frame on top/left/right (0..3) + 1 px brass trim (4).
        d.rectangle((0, 0, w - 1, h - 1), outline=SLATE_DARK + (255,), width=1)
        d.line([(1, 1), (w - 2, 1)], fill=SLATE_HI + (255,))
        d.line([(1, 1), (1, h - 7)], fill=SLATE_HI + (255,))
        d.line([(w - 2, 1), (w - 2, h - 7)], fill=SLATE_DARK + (255,))
        d.rectangle((3, 3, w - 4, h - 7), outline=SLATE_DARK + (255,), width=1)
        d.rectangle((4, 4, w - 5, h - 7), outline=BRASS + (255,), width=1)
        _vgrad(d, 5, 5, w - 6, h - 8, PAPER_TOP, PAPER_BOT)
        d.line([(4, h - 7), (w - 5, h - 7)], fill=BRASS + (255,))
        _hbar(d, 0, w - 1, h - 6, 6, ACCENT_HI, ACCENT, ACCENT_DARK)
    return img


def make_rule():
    img = Image.new("RGBA", (72, 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 43, 3), fill=ACCENT + (255,))
    d.rectangle((48, 0, 63, 3), fill=BRASS + (255,))
    d.rectangle((68, 0, 71, 3), fill=BRASS + (255,))
    return img


def make_tier_bar(col):
    img = Image.new("RGBA", (8, 32), (0, 0, 0, 0))
    _vbar(ImageDraw.Draw(img), 0, 0, 31, shade(col, 0.72), shade(col, 1.18), col)
    return img


def make_tier_hbar(col):
    img = Image.new("RGBA", (32, 8), (0, 0, 0, 0))
    _hbar(ImageDraw.Draw(img), 0, 31, 0, 8, shade(col, 1.18), col, shade(col, 0.72))
    return img


def make_sign_back():
    img = Image.new("RGBA", (32, 32), SLATE_MID + (255,))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 31, 31), outline=SLATE_DARK + (255,), width=3)
    d.line([(3, 3), (28, 3)], fill=SLATE_HI + (255,))
    d.line([(3, 3), (3, 28)], fill=SLATE_HI + (255,))
    seam = (40, 46, 55, 255)
    d.line([(15, 4), (15, 27)], fill=seam)
    d.line([(4, 15), (27, 15)], fill=seam)
    return img


def write_backgrounds():
    bgs = 0
    for fmt, (w, hs) in HEIGHTS.items():
        for h in hs:
            background(fmt, w, h).save(os.path.join(OUT, "crystalminer_sign_%s_%d.png" % (fmt, h)), optimize=True)
            bgs += 1
    make_rule().save(os.path.join(OUT, "crystalminer_sign_rule.png"), optimize=True)
    for t, col in TIERS.items():
        make_tier_bar(col).save(os.path.join(OUT, "crystalminer_sign_bar_%d.png" % t), optimize=True)
        make_tier_hbar(col).save(os.path.join(OUT, "crystalminer_sign_hbar_%d.png" % t), optimize=True)
    make_sign_back().save(os.path.join(OUT, "crystalminer_sign_back.png"), optimize=True)
    return bgs


def main(backgrounds_only=False):
    files = 0
    if not backgrounds_only:
        lua = ["-- Generated by tools/make_glyphs.py: do not edit. Glyph metrics for the sign lettering.",
               "-- Per set: line height, image height, tracking; per code point: advance (px) and x offset.",
               "return {"]
        for name, (font, size, lh, track, ink) in SETS.items():
            adv, xoff, height = [], [], 0
            for code in CODES:
                img, a, x, height = glyph(font, size, code, ink)
                adv.append("[%d]=%s" % (code, ("%.2f" % a).rstrip("0").rstrip(".")))
                if img is not None:
                    xoff.append("[%d]=%d" % (code, x))
                    img.save(os.path.join(OUT, "crystalminer_%s_%d.png" % (name, code)), optimize=True)
                    files += 1
            lua.append("\t%s = { lh = %d, h = %d, track = %d," % (name, lh, height, track))
            lua.append("\t\tadv = { " + ", ".join(adv) + " },")
            lua.append("\t\txoff = { " + ", ".join(xoff) + " } },")
        lua.append("}")
        with open(os.path.join(MOD, "sign_metrics.lua"), "w") as f:
            f.write("\n".join(lua) + "\n")
    bgs = write_backgrounds()
    if backgrounds_only:
        print(bgs, "backgrounds, 1 rule,", len(TIERS), "tier bars,", len(TIERS), "tier hbars, 1 sign back")
    else:
        print(files, "glyphs in", len(SETS), "sets,", bgs, "backgrounds, 1 rule,", len(TIERS), "tier bars,", len(TIERS), "tier hbars, 1 sign back")


if __name__ == "__main__":
    FONT_DIR = pop_font_dir_arg()
    BG_ONLY = "--backgrounds-only" in sys.argv[1:]
    main(backgrounds_only=BG_ONLY)
