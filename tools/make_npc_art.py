"""Generates charming 6-face pixel-art NPC skin sets for crystalminer.

Writes 126 PNGs (21 skins x 6 faces) into mods/crystalminer/textures/:
  crystalminer_<skin>_top.png     (32 x 32, +Y)
  crystalminer_<skin>_bottom.png  (32 x 32, -Y)
  crystalminer_<skin>_front.png   (32 x 64, +X face)
  crystalminer_<skin>_back.png    (32 x 64, -X back)
  crystalminer_<skin>_side_l.png  (32 x 64, +Z left side, front toward x=0)
  crystalminer_<skin>_side_r.png  (32 x 64, -Z right side, front toward x=31)

Matches visual_size = { x = 1, y = 2, z = 1 } with 1:1 square texels in both
Luanti and the Three.js museum renderer. Requires Pillow.
"""
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "mods", "crystalminer", "textures")


def _shade(rgb, factor):
    return tuple(max(0, min(255, int(c * factor))) for c in rgb)


def _blend(a, b, t):
    return tuple(int(a[i] * (1.0 - t) + b[i] * t) for i in range(3))


def _rect(draw, x0, y0, x1, y1, col):
    if x1 >= x0 and y1 >= y0:
        draw.rectangle([x0, y0, x1, y1], fill=col)


def _draw_hair_top(draw, spec):
    """Draws the 32x32 +Y top face: hair crown or hat top."""
    hat = spec.get("hat")
    hair = spec["hair"]
    hi = _shade(hair, 1.18)
    lo = _shade(hair, 0.78)
    _rect(draw, 0, 0, 31, 31, hair)
    _rect(draw, 0, 0, 31, 1, lo)
    _rect(draw, 0, 30, 31, 31, lo)
    _rect(draw, 0, 0, 1, 31, lo)
    _rect(draw, 30, 0, 31, 31, lo)

    if hat == "straw":
        straw = (224, 192, 108)
        straw_lo = (182, 148, 72)
        ribbon = (224, 102, 142)
        _rect(draw, 0, 0, 31, 31, straw)
        _rect(draw, 0, 0, 31, 1, straw_lo)
        _rect(draw, 0, 30, 31, 31, straw_lo)
        _rect(draw, 0, 0, 1, 31, straw_lo)
        _rect(draw, 30, 0, 31, 31, straw_lo)
        _rect(draw, 4, 4, 27, 27, ribbon)
        _rect(draw, 6, 6, 25, 25, _shade(straw, 1.06))
        for i in range(8, 24, 4):
            draw.line([(i, 6), (i, 25)], fill=straw_lo)
        # Pink flower perched on brim.
        _rect(draw, 22, 5, 26, 9, (242, 124, 164))
        _rect(draw, 23, 6, 25, 8, (250, 220, 74))
    elif hat == "bucket":
        khaki = (196, 178, 134)
        khaki_lo = (152, 136, 98)
        _rect(draw, 0, 0, 31, 31, khaki)
        draw.rectangle([2, 2, 29, 29], outline=khaki_lo, width=2)
        _rect(draw, 6, 6, 25, 25, _shade(khaki, 1.07))
        draw.rectangle([6, 6, 25, 25], outline=(68, 128, 126))
    elif hat == "flatcap":
        cap = (58, 62, 72)
        _rect(draw, 0, 0, 31, 31, cap)
        draw.rectangle([1, 1, 30, 30], outline=(38, 42, 50), width=2)
        for y in range(4, 28, 4):
            draw.line([(3, y), (28, y)], fill=(72, 76, 88))
        _rect(draw, 14, 14, 17, 17, (38, 42, 50))
    elif hat == "beanie":
        green = (46, 114, 72)
        _rect(draw, 0, 0, 31, 31, green)
        for x in range(2, 30, 4):
            draw.line([(x, 1), (x, 30)], fill=(34, 86, 54))
        _rect(draw, 12, 12, 19, 19, (226, 206, 152))  # knit pom-pom
    elif hat == "beret":
        red = (176, 42, 54)
        _rect(draw, 0, 0, 31, 31, red)
        draw.rectangle([1, 1, 30, 30], outline=(124, 26, 36), width=2)
        _rect(draw, 14, 13, 17, 18, (88, 22, 28))  # beret stem
    elif hat == "headset":
        # Hair crown with sleek teal/silver comms headband across top.
        for x in range(4, 28, 5):
            draw.line([(x, 3), (x, 28)], fill=hi)
        _rect(draw, 12, 0, 19, 31, (38, 46, 58))
        _rect(draw, 14, 0, 17, 31, (78, 212, 224))
    elif hat in ("hardhat", "miner_helmet"):
        shell = (224, 178, 54) if hat == "hardhat" else (46, 108, 178)
        shell_lo = _shade(shell, 0.75)
        shell_hi = _shade(shell, 1.15)
        _rect(draw, 0, 0, 31, 31, shell)
        draw.rectangle([1, 1, 30, 30], outline=shell_lo, width=2)
        _rect(draw, 13, 2, 18, 29, shell_hi)  # central ridge
        _rect(draw, 12, 2, 19, 6, (248, 226, 108))  # headlamp top
    elif hat == "toque":
        white = (246, 244, 238)
        shade = (212, 208, 200)
        _rect(draw, 0, 0, 31, 31, white)
        draw.rectangle([1, 1, 30, 30], outline=shade, width=2)
        for i in range(6, 28, 6):
            draw.line([(i, 3), (i, 28)], fill=shade)
    elif hat == "explorer":
        brim = (94, 72, 48)
        crown = (118, 92, 62)
        _rect(draw, 0, 0, 31, 31, brim)
        draw.rectangle([1, 1, 30, 30], outline=(68, 50, 34), width=2)
        _rect(draw, 5, 5, 26, 26, (38, 124, 122))  # teal hatband
        _rect(draw, 7, 7, 24, 24, crown)
        _rect(draw, 13, 7, 18, 24, _shade(crown, 0.85))
    else:
        # Hair crown texture with part or bun highlight.
        for i in range(4, 28, 4):
            draw.line([(i, 3), (i, 28)], fill=hi)
        if spec.get("hair_style") == "bun":
            _rect(draw, 9, 10, 22, 21, lo)
            _rect(draw, 11, 12, 20, 19, hi)
            _rect(draw, 7, 15, 24, 16, (212, 174, 74))  # brass hairpin
        elif spec.get("hair_style") == "curls":
            for cy in range(4, 28, 6):
                for cx in range(4, 28, 6):
                    _rect(draw, cx, cy, cx + 2, cy + 2, hi)
        elif spec.get("hair_style") == "star_pin":
            _rect(draw, 21, 9, 25, 13, (238, 202, 86))
            _rect(draw, 23, 10, 25, 12, hair)
        else:
            draw.line([(12, 2), (12, 29)], fill=lo, width=2)


def _draw_bottom(draw, spec):
    """Draws the 32x32 -Y bottom face (shoe soles)."""
    shoe = spec["shoe"]
    sole = _shade(shoe, 0.65)
    _rect(draw, 0, 0, 31, 31, (32, 34, 40))
    _rect(draw, 4, 5, 27, 13, sole)
    _rect(draw, 4, 18, 27, 26, sole)
    _rect(draw, 6, 7, 25, 11, shoe)
    _rect(draw, 6, 20, 25, 24, shoe)


def _draw_front_head(draw, spec):
    """Draws y=0..23 of the 32x64 front face (+X)."""
    skin = spec["skin"]
    skin_lo = _shade(skin, 0.86)
    hair = spec["hair"]
    hair_lo = _shade(hair, 0.78)
    hair_hi = _shade(hair, 1.18)
    eye = spec["eye"]
    hat = spec.get("hat")

    # Base face fill.
    _rect(draw, 0, 0, 31, 23, skin)
    # Subtle side shading and chin shadow.
    _rect(draw, 0, 8, 1, 23, skin_lo)
    _rect(draw, 30, 8, 31, 23, skin_lo)
    _rect(draw, 2, 22, 29, 23, skin_lo)

    # Side hair framing the cheeks.
    style = spec.get("hair_style", "short")
    if style in ("bob", "long", "braid", "wavy"):
        _rect(draw, 0, 6, 3, 23, hair)
        _rect(draw, 28, 6, 31, 23, hair)
        _rect(draw, 1, 7, 2, 22, hair_hi)
        _rect(draw, 29, 7, 30, 22, hair_hi)
    else:
        _rect(draw, 0, 6, 2, 13, hair)
        _rect(draw, 29, 6, 31, 13, hair)

    # Hair crown or hat on rows 0..7.
    if hat == "straw":
        _rect(draw, 0, 0, 31, 5, (224, 192, 108))
        _rect(draw, 0, 4, 31, 5, (224, 102, 142))  # pink flower band
        _rect(draw, 0, 6, 31, 7, (198, 164, 82))   # brim shadow
        _rect(draw, 23, 3, 27, 6, (246, 134, 174))
        _rect(draw, 24, 4, 26, 5, (250, 222, 76))
    elif hat == "bucket":
        _rect(draw, 0, 0, 31, 4, (196, 178, 134))
        _rect(draw, 0, 5, 31, 5, (68, 128, 126))
        _rect(draw, 0, 6, 31, 7, (164, 146, 106))
    elif hat == "flatcap":
        _rect(draw, 0, 0, 31, 5, (58, 62, 72))
        _rect(draw, 2, 5, 29, 7, (38, 42, 50))     # visor brim
        _rect(draw, 4, 2, 27, 2, (78, 84, 96))
    elif hat == "beanie":
        _rect(draw, 0, 0, 31, 5, (46, 114, 72))
        _rect(draw, 0, 5, 31, 7, (34, 88, 56))
        for x in range(2, 30, 4):
            _rect(draw, x, 5, x + 1, 7, (58, 134, 86))
    elif hat == "beret":
        _rect(draw, 0, 0, 31, 6, (176, 42, 54))
        _rect(draw, 0, 5, 24, 7, (140, 30, 40))    # tilted beret rim
        _rect(draw, 24, 6, 31, 8, hair)
    elif hat in ("hardhat", "miner_helmet"):
        shell = (224, 178, 54) if hat == "hardhat" else (46, 108, 178)
        _rect(draw, 0, 0, 31, 6, shell)
        _rect(draw, 0, 6, 31, 7, _shade(shell, 0.72))
        _rect(draw, 12, 2, 19, 6, (44, 48, 58))     # headlamp housing
        _rect(draw, 13, 3, 18, 5, (254, 232, 118))  # glowing headlamp lens
    elif hat == "toque":
        _rect(draw, 0, 0, 31, 6, (246, 244, 238))
        for x in range(4, 28, 6):
            draw.line([(x, 0), (x, 5)], fill=(214, 210, 202))
        _rect(draw, 0, 6, 31, 7, (226, 222, 214))
    elif hat == "explorer":
        _rect(draw, 0, 0, 31, 4, (118, 92, 62))
        _rect(draw, 0, 4, 31, 5, (38, 124, 122))    # teal hatband
        _rect(draw, 0, 6, 31, 7, (94, 72, 48))      # wide brim
        _rect(draw, 22, 3, 25, 5, (236, 198, 76))   # brass compass pin
    else:
        _rect(draw, 0, 0, 31, 6, hair)
        _rect(draw, 0, 0, 31, 1, hair_lo)
        # Fringe / bangs styling.
        if style == "part":
            _rect(draw, 0, 6, 11, 8, hair)
            _rect(draw, 14, 6, 31, 7, hair)
            _rect(draw, 4, 2, 26, 3, hair_hi)
        elif style == "curls":
            for x in range(2, 30, 4):
                _rect(draw, x, 6, x + 2, 8, hair)
                _rect(draw, x + 1, 3, x + 2, 4, hair_hi)
        elif style == "bun":
            _rect(draw, 10, 0, 21, 2, hair_hi)
            _rect(draw, 7, 1, 24, 1, (212, 174, 74))
            _rect(draw, 0, 6, 6, 8, hair)
            _rect(draw, 25, 6, 31, 8, hair)
        elif style == "messy":
            for x, h in ((3, 9), (8, 8), (13, 9), (19, 8), (24, 9)):
                _rect(draw, x, 6, x + 3, h, hair)
        else:
            _rect(draw, 0, 6, 31, 7, hair)
            _rect(draw, 4, 2, 27, 3, hair_hi)

    # Extra forehead accessories.
    if hat == "headset":
        _rect(draw, 0, 7, 2, 14, (44, 52, 66))
        _rect(draw, 1, 9, 2, 12, (78, 212, 224))
        _rect(draw, 29, 7, 31, 14, (44, 52, 66))
        # Slim microphone boom curving toward mouth.
        draw.line([(2, 14), (7, 18), (11, 19)], fill=(44, 52, 66), width=1)
        _rect(draw, 11, 18, 13, 20, (78, 212, 224))
    elif spec.get("goggles"):
        # Portal scout visor goggles pushed up on forehead.
        _rect(draw, 2, 4, 29, 7, (54, 48, 72))
        _rect(draw, 5, 3, 13, 8, (182, 192, 210))
        _rect(draw, 18, 3, 26, 8, (182, 192, 210))
        _rect(draw, 6, 4, 12, 7, (76, 222, 240))
        _rect(draw, 19, 4, 25, 7, (176, 114, 242))
        _rect(draw, 7, 4, 8, 5, (238, 252, 255))
        _rect(draw, 20, 4, 21, 5, (242, 228, 255))
    elif spec.get("hair_style") == "star_pin":
        _rect(draw, 22, 4, 26, 7, (238, 202, 86))
        _rect(draw, 24, 5, 26, 6, hair)
    elif spec.get("hair_clip"):
        _rect(draw, 23, 5, 27, 6, spec["hair_clip"])

    # Eyebrows (y = 10).
    brow = _shade(hair, 0.85)
    _rect(draw, 7, 10, 12, 10, brow)
    _rect(draw, 19, 10, 24, 10, brow)

    # Expressive eyes (y = 11..15): white sclera, colored iris, dark pupil, bright catchlight.
    for ex in (7, 19):
        _rect(draw, ex, 11, ex + 5, 15, (250, 252, 255))
        _rect(draw, ex + 1, 12, ex + 4, 15, eye)
        _rect(draw, ex + 2, 13, ex + 3, 14, (24, 26, 34))
        draw.point((ex + 1, 12), fill=(255, 255, 255))

    # Glasses / spectacles.
    glasses = spec.get("glasses")
    if glasses:
        gcol = glasses
        draw.rectangle([5, 10, 13, 16], outline=gcol)
        draw.rectangle([18, 10, 26, 16], outline=gcol)
        draw.line([(14, 12), (17, 12)], fill=gcol)
        draw.line([(2, 12), (4, 12)], fill=gcol)
        draw.line([(27, 12), (29, 12)], fill=gcol)

    # Warm rosy cheeks or freckles.
    blush = _blend(skin, (232, 116, 128), 0.35)
    _rect(draw, 5, 17, 7, 18, blush)
    _rect(draw, 24, 17, 26, 18, blush)
    if spec.get("freckles"):
        fcol = _shade(skin, 0.72)
        for pt in [(6, 16), (8, 17), (23, 17), (25, 16)]:
            draw.point(pt, fill=fcol)

    # Mouth, smile, mustache, or beard (y = 18..22).
    mouth_col = _shade(skin, 0.56)
    facial = spec.get("facial_hair")
    if facial == "mustache":
        _rect(draw, 10, 17, 21, 19, hair)
        _rect(draw, 9, 18, 10, 19, hair_lo)
        _rect(draw, 21, 18, 22, 19, hair_lo)
        _rect(draw, 12, 20, 19, 20, mouth_col)
    elif facial == "beard":
        _rect(draw, 7, 18, 24, 23, hair)
        _rect(draw, 11, 19, 20, 20, (246, 242, 234))  # friendly smile inside beard
    elif spec.get("smile") == "big":
        _rect(draw, 10, 18, 21, 20, mouth_col)
        _rect(draw, 11, 18, 20, 19, (250, 248, 244))
    else:
        _rect(draw, 11, 19, 20, 20, mouth_col)
        draw.point((10, 18), fill=mouth_col)
        draw.point((21, 18), fill=mouth_col)


def _draw_front_body(draw, spec):
    """Draws y=24..63 of the 32x64 front face (+X)."""
    skin = spec["skin"]
    shirt = spec["shirt"]
    coat = spec.get("coat")
    accent = spec["accent"]
    pants = spec["pants"]
    shoe = spec["shoe"]
    outfit = spec["outfit"]

    # Neck & collar band (y=24..28).
    _rect(draw, 0, 24, 31, 28, coat or shirt)
    _rect(draw, 11, 24, 20, 26, _shade(skin, 0.92))
    # Shirt collar triangles.
    _rect(draw, 9, 25, 11, 28, (244, 242, 236))
    _rect(draw, 20, 25, 22, 28, (244, 242, 236))

    # Torso (y=29..47).
    _rect(draw, 0, 29, 31, 47, coat or shirt)
    # Sleeves shading on outer edges.
    _rect(draw, 0, 29, 3, 46, _shade(coat or shirt, 0.86))
    _rect(draw, 28, 29, 31, 46, _shade(coat or shirt, 0.86))
    _rect(draw, 0, 44, 3, 47, skin)   # hands at bottom of sleeves
    _rect(draw, 28, 44, 31, 47, skin)

    if outfit == "concierge":
        # Museum teal blazer over cream shirt + gold crystal-star badge.
        _rect(draw, 11, 27, 20, 46, shirt)
        _rect(draw, 15, 29, 16, 46, _shade(shirt, 0.9))
        # Lapels.
        _rect(draw, 8, 27, 11, 37, _shade(coat, 1.15))
        _rect(draw, 20, 27, 23, 37, _shade(coat, 1.15))
        # Gold concierge star pin on left chest.
        _rect(draw, 21, 32, 25, 36, accent)
        _rect(draw, 22, 33, 24, 35, (118, 232, 242))
        # Neck scarf accent.
        _rect(draw, 12, 27, 19, 30, accent)
    elif outfit == "librarian":
        # Burgundy cardigan over cream blouse + emerald ribbon lanyard.
        _rect(draw, 12, 27, 19, 46, shirt)
        for by in (31, 36, 41):
            _rect(draw, 11, by, 11, by + 1, (226, 202, 134))
        # Emerald lanyard + archival ID card.
        draw.line([(12, 26), (15, 36)], fill=accent, width=2)
        draw.line([(19, 26), (16, 36)], fill=accent, width=2)
        _rect(draw, 13, 36, 18, 42, (244, 238, 220))
        _rect(draw, 14, 37, 17, 38, accent)
    elif outfit == "barista":
        # Crisp white rolled-sleeve shirt + espresso brown apron with latte cup emblem.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 0, 39, 3, 47, skin)   # rolled sleeves showing forearms
        _rect(draw, 28, 39, 31, 47, skin)
        _rect(draw, 6, 30, 25, 49, coat)
        _rect(draw, 8, 24, 10, 31, coat)  # apron neck straps
        _rect(draw, 21, 24, 23, 31, coat)
        # Golden coffee cup emblem on apron chest.
        _rect(draw, 12, 34, 19, 39, accent)
        _rect(draw, 19, 35, 21, 38, accent)
        _rect(draw, 13, 32, 14, 33, (242, 238, 228))
        _rect(draw, 16, 31, 17, 33, (242, 238, 228))
        # Apron front pocket + striped barista towel.
        _rect(draw, 8, 42, 23, 46, _shade(coat, 0.82))
        _rect(draw, 19, 43, 22, 48, (238, 234, 224))
    elif outfit == "scout":
        # Slate-purple portal vest + diagonal utility sash + glowing cyan compass badge.
        _rect(draw, 0, 29, 5, 45, shirt)
        _rect(draw, 26, 29, 31, 45, shirt)
        _rect(draw, 5, 26, 26, 47, coat)
        draw.line([(6, 27), (25, 46)], fill=(122, 82, 48), width=3)
        # Glowing cyan crystal compass badge.
        _rect(draw, 19, 31, 24, 36, (44, 48, 64))
        _rect(draw, 20, 32, 23, 35, accent)
        _rect(draw, 21, 33, 22, 34, (245, 255, 255))
    elif outfit == "shop":
        # Forest-green shirt under ochre-and-cream striped shopkeeper apron.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 6, 31, 25, 48, accent)
        for sx in range(8, 25, 4):
            _rect(draw, sx, 31, sx + 1, 48, (246, 236, 206))
        _rect(draw, 8, 24, 10, 31, (246, 236, 206))
        _rect(draw, 21, 24, 23, 31, (246, 236, 206))
        _rect(draw, 19, 33, 23, 37, (216, 174, 68))  # brass unit-cell pin
    elif outfit == "curator":
        # Charcoal tweed blazer + cream shirt + crimson bowtie + gold pocket-watch chain.
        _rect(draw, 11, 26, 20, 46, shirt)
        _rect(draw, 11, 27, 20, 30, accent)           # crimson bowtie
        _rect(draw, 14, 28, 17, 29, _shade(accent, 0.72))
        _rect(draw, 8, 27, 11, 38, _shade(coat, 1.15))
        _rect(draw, 20, 27, 23, 38, _shade(coat, 1.15))
        # Gold pocket watch chain.
        draw.arc([8, 37, 23, 45], start=10, end=170, fill=(228, 188, 78), width=1)
        _rect(draw, 21, 33, 24, 34, (242, 238, 228))  # pocket square
    elif outfit == "scientist":
        # Crisp white lab coat over cobalt turtleneck + pocket pens & crystal badge.
        _rect(draw, 11, 24, 20, 46, shirt)
        _rect(draw, 11, 24, 20, 28, _shade(shirt, 1.15))  # turtleneck
        _rect(draw, 0, 27, 11, 51, coat)
        _rect(draw, 20, 27, 31, 51, coat)
        draw.line([(11, 27), (11, 51)], fill=(198, 206, 218))
        draw.line([(20, 27), (20, 51)], fill=(198, 206, 218))
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
        # Pocket protector with colored pens.
        _rect(draw, 21, 34, 26, 40, (226, 232, 240))
        _rect(draw, 22, 32, 22, 35, (212, 54, 62))
        _rect(draw, 24, 32, 24, 35, (36, 168, 184))
        _rect(draw, 25, 33, 25, 35, (238, 184, 52))
        # ID badge on right lapel.
        _rect(draw, 6, 33, 10, 37, accent)
    elif outfit == "gardener":
        # Sage-green shirt + denim gardening overalls + sunflower peeking from chest pocket.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 6, 31, 25, 49, coat)
        _rect(draw, 8, 25, 11, 31, coat)
        _rect(draw, 20, 25, 23, 31, coat)
        _rect(draw, 9, 31, 10, 32, (224, 184, 72))    # brass overall buttons
        _rect(draw, 21, 31, 22, 32, (224, 184, 72))
        # Chest pocket with yellow sunflower.
        _rect(draw, 11, 35, 20, 42, _shade(coat, 0.84))
        _rect(draw, 13, 31, 18, 36, accent)
        _rect(draw, 15, 33, 16, 34, (104, 62, 32))
    elif outfit == "tourist":
        # Vibrant coral & teal floral Hawaiian shirt + hanging black camera.
        _rect(draw, 0, 25, 31, 47, shirt)
        for fx, fy in ((5, 30), (24, 31), (8, 41), (22, 42), (16, 34)):
            _rect(draw, fx, fy, fx + 3, fy + 3, accent)
            _rect(draw, fx + 1, fy + 1, fx + 2, fy + 2, (248, 224, 88))
        # Camera neck strap & camera body.
        draw.line([(10, 25), (12, 37)], fill=(34, 36, 42), width=2)
        draw.line([(21, 25), (19, 37)], fill=(34, 36, 42), width=2)
        _rect(draw, 10, 36, 21, 43, (36, 38, 46))
        _rect(draw, 13, 37, 18, 42, (168, 178, 190))  # camera lens
        _rect(draw, 14, 38, 17, 41, (48, 86, 128))
        _rect(draw, 15, 39, 15, 39, (224, 242, 255))
    elif outfit == "student":
        # Cozy university maroon hoodie + drawstrings + gold unit-cell crest + satchel strap.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 9, 25, 22, 28, _shade(shirt, 0.78))
        _rect(draw, 13, 28, 13, 36, (238, 236, 228))  # hoodie drawstrings
        _rect(draw, 18, 28, 18, 36, (238, 236, 228))
        # Gold geometric unit-cell emblem.
        draw.rectangle([12, 34, 19, 41], outline=accent)
        draw.line([(12, 34), (19, 41)], fill=accent)
        # Diagonal satchel strap.
        draw.line([(5, 26), (26, 47)], fill=(122, 82, 48), width=2)
    elif outfit == "astronomer":
        # Midnight-indigo star-embroidered robe + teal scarf.
        _rect(draw, 0, 25, 31, 52, coat)
        _rect(draw, 8, 25, 23, 30, accent)            # cozy teal scarf
        _rect(draw, 18, 30, 22, 41, accent)           # hanging scarf tail
        # Embroidered gold diffraction stars across robe.
        for sx, sy in ((7, 34), (13, 38), (24, 35), (9, 45), (16, 46), (25, 44)):
            draw.point((sx, sy), fill=(242, 206, 94))
            draw.point((sx + 1, sy), fill=(210, 172, 72))
            draw.point((sx, sy + 1), fill=(210, 172, 72))
        _rect(draw, 14, 31, 17, 52, (206, 168, 72))   # central gold trim
        _rect(draw, 15, 31, 16, 52, _shade(coat, 0.8))
    elif outfit == "scholar":
        # Olive knit sweater vest over pale blue oxford shirt & burgundy knit tie + satchel strap.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 6, 28, 25, 47, coat)
        _rect(draw, 11, 26, 20, 32, shirt)            # V-neck opening
        _rect(draw, 15, 27, 16, 36, accent)           # burgundy tie
        draw.line([(7, 26), (24, 47)], fill=(128, 78, 42), width=2)
    elif outfit == "hiker":
        # Red-and-black plaid flannel + mustard puffer vest + backpack straps.
        for y in range(25, 47):
            for x in range(0, 32):
                plaid = (x % 6 < 2) ^ (y % 6 < 2)
                draw.point((x, y), fill=shirt if plaid else (36, 32, 34))
        _rect(draw, 6, 27, 25, 47, coat)              # mustard puffer vest
        for qy in (32, 38, 43):
            draw.line([(6, qy), (25, qy)], fill=_shade(coat, 0.8))
        _rect(draw, 8, 26, 10, 46, (56, 66, 74))      # backpack straps
        _rect(draw, 21, 26, 23, 46, (56, 66, 74))
        _rect(draw, 10, 35, 21, 36, (56, 66, 74))     # sternum buckle
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "artist":
        # Cream & cobalt painter's smock speckled with vibrant crystal paint flecks.
        _rect(draw, 0, 26, 31, 49, coat)
        _rect(draw, 9, 25, 22, 28, shirt)
        # Colorful paint splatters.
        for px, py, col in (
            (7, 33, (64, 206, 226)), (12, 37, (242, 192, 56)), (20, 32, (216, 72, 168)),
            (23, 41, (62, 194, 118)), (9, 43, (236, 94, 68)), (16, 44, (84, 142, 232)),
        ):
            _rect(draw, px, py, px + 2, py + 1, col)
        # Wooden palette badge on chest.
        _rect(draw, 18, 35, 24, 39, (186, 134, 78))
        draw.point((19, 36), fill=(224, 58, 62))
        draw.point((21, 36), fill=(58, 184, 212))
        draw.point((23, 37), fill=(242, 204, 62))
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "mirror_twin":
        # Symmetric split cyan & pearl crystal tunic with gleaming gold central mirror axis!
        _rect(draw, 0, 26, 15, 47, coat)
        _rect(draw, 16, 26, 31, 47, coat)
        _rect(draw, 6, 28, 14, 46, shirt)
        _rect(draw, 17, 28, 25, 46, shirt)
        _rect(draw, 15, 25, 16, 49, accent)           # central vertical gold mirror axis
        # Twin symmetric diamonds across the mirror line.
        for dx, dy in ((0, -3), (1, -2), (-1, -2), (2, -1), (-2, -1), (3, 0), (-3, 0),
                       (2, 1), (-2, 1), (1, 2), (-1, 2), (0, 3)):
            draw.point((15 + dx, 36 + dy), fill=accent)
            draw.point((16 + dx, 36 + dy), fill=accent)
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "geologist":
        # Rugged tan field vest over slate shirt + Mohs hardness kit & rock hammer lapel pin.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 5, 26, 26, 47, coat)
        _rect(draw, 12, 26, 19, 47, shirt)
        _rect(draw, 6, 34, 11, 41, _shade(coat, 0.82))
        _rect(draw, 20, 34, 25, 41, _shade(coat, 0.82))
        _rect(draw, 21, 30, 24, 33, accent)         # brass Mohs compass pin
        _rect(draw, 7, 30, 10, 32, (164, 174, 188)) # rock hammer head
        draw.line([(8, 32), (8, 36)], fill=(122, 82, 48), width=1)
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "miner":
        # Heavy slate overalls over warm flannel + glowing amethyst crystal tucked in chest pocket.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 6, 31, 25, 49, coat)
        _rect(draw, 8, 25, 10, 31, coat)
        _rect(draw, 21, 25, 23, 31, coat)
        _rect(draw, 9, 31, 10, 32, (226, 184, 72))
        _rect(draw, 21, 31, 22, 32, (226, 184, 72))
        _rect(draw, 11, 35, 20, 42, _shade(coat, 0.82))
        _rect(draw, 13, 31, 18, 36, accent)         # glowing amethyst cluster
        _rect(draw, 15, 32, 16, 34, (238, 198, 255))
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "clockmaker":
        # Burgundy velvet waistcoat over crisp white rolled-sleeve shirt + golden gear & watch chain.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 0, 39, 3, 47, skin)
        _rect(draw, 28, 39, 31, 47, skin)
        _rect(draw, 6, 27, 25, 47, coat)
        _rect(draw, 12, 26, 19, 32, shirt)
        for by in (34, 38, 42):
            _rect(draw, 15, by, 16, by + 1, accent)
        draw.arc([8, 37, 23, 45], start=10, end=170, fill=accent, width=1)
        _rect(draw, 19, 32, 23, 36, accent)         # brass pocket gear emblem
        _rect(draw, 20, 33, 22, 35, _shade(coat, 0.8))
    elif outfit == "lapidary":
        # Indigo jeweler's apron over silver-grey tunic + emerald & cyan faceted gem crest.
        _rect(draw, 0, 24, 31, 47, shirt)
        _rect(draw, 6, 30, 25, 49, coat)
        _rect(draw, 8, 24, 10, 30, coat)
        _rect(draw, 21, 24, 23, 30, coat)
        _rect(draw, 12, 34, 15, 39, accent)         # emerald gem
        _rect(draw, 17, 34, 20, 39, (92, 222, 238)) # cyan fluorite gem
        _rect(draw, 8, 42, 23, 46, _shade(coat, 0.82))
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "baker":
        # Crisp white double-breasted baker's coat + crimson neckerchief + warm gold hex-cookie badge.
        _rect(draw, 0, 24, 31, 48, coat)
        _rect(draw, 10, 25, 21, 29, accent)         # crimson neckerchief
        _rect(draw, 14, 29, 17, 32, accent)
        for by in (33, 38, 43):
            _rect(draw, 11, by, 12, by + 1, (54, 58, 68))
            _rect(draw, 19, by, 20, by + 1, (54, 58, 68))
        _rect(draw, 22, 33, 26, 37, (226, 174, 68)) # golden hex-pastry badge
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)
    elif outfit == "cartographer":
        # Forest-teal surveyor coat + leather cross-strap + brass compass rose badge.
        _rect(draw, 11, 26, 20, 46, shirt)
        _rect(draw, 7, 27, 11, 38, _shade(coat, 1.15))
        _rect(draw, 20, 27, 24, 38, _shade(coat, 1.15))
        draw.line([(6, 27), (25, 46)], fill=(124, 82, 46), width=2)
        _rect(draw, 19, 31, 25, 37, (44, 52, 62))
        _rect(draw, 21, 32, 23, 36, accent)         # compass rose N-S
        _rect(draw, 20, 33, 24, 35, accent)         # compass rose E-W
        _rect(draw, 0, 44, 3, 47, skin)
        _rect(draw, 28, 44, 31, 47, skin)

    # Belt / waist (y=48..49) unless long coat/robe overrides.
    if outfit not in ("scientist", "astronomer", "artist"):
        belt = spec.get("belt", (64, 46, 32))
        _rect(draw, 2, 48, 29, 49, belt)
        _rect(draw, 14, 48, 17, 49, (218, 182, 82))

    # Legs / skirt (y=50..58).
    _rect(draw, 0, 50, 31, 58, pants)
    if outfit != "librarian" and outfit != "astronomer":
        # Center trouser seam.
        _rect(draw, 15, 51, 16, 58, _shade(pants, 0.72))
    else:
        # Pleated skirt / robe hem.
        for x in (6, 12, 19, 25):
            draw.line([(x, 50), (x, 58)], fill=_shade(pants, 0.8))

    # Shoes / boots (y=59..63).
    _rect(draw, 0, 59, 31, 63, shoe)
    _rect(draw, 15, 59, 16, 63, _shade(shoe, 0.6))
    _rect(draw, 2, 59, 13, 60, _shade(shoe, 1.18))
    _rect(draw, 18, 59, 29, 60, _shade(shoe, 1.18))
    _rect(draw, 0, 62, 31, 63, _shade(shoe, 0.68))


def _draw_back(draw, spec):
    """Draws the 32x64 -X back face."""
    hair = spec["hair"]
    hair_lo = _shade(hair, 0.78)
    hair_hi = _shade(hair, 1.16)
    coat = spec.get("coat") or spec["shirt"]
    shirt = spec["shirt"]
    pants = spec["pants"]
    shoe = spec["shoe"]
    hat = spec.get("hat")
    outfit = spec["outfit"]

    # Back of head (y=0..23).
    _rect(draw, 0, 0, 31, 23, hair)
    for x in range(4, 28, 4):
        draw.line([(x, 6), (x, 22)], fill=hair_hi)
    _rect(draw, 0, 21, 31, 23, hair_lo)
    if spec.get("hair_style") in ("short", "part", "messy", "curls"):
        _rect(draw, 6, 19, 25, 23, _shade(spec["skin"], 0.9))

    # Back of hat (y=0..7) matching front height.
    if hat == "straw":
        _rect(draw, 0, 0, 31, 5, (224, 192, 108))
        _rect(draw, 0, 4, 31, 5, (224, 102, 142))
        _rect(draw, 0, 6, 31, 7, (198, 164, 82))
    elif hat == "bucket":
        _rect(draw, 0, 0, 31, 4, (196, 178, 134))
        _rect(draw, 0, 5, 31, 5, (68, 128, 126))
        _rect(draw, 0, 6, 31, 7, (164, 146, 106))
    elif hat == "flatcap":
        _rect(draw, 0, 0, 31, 6, (58, 62, 72))
        _rect(draw, 0, 6, 31, 7, (38, 42, 50))
    elif hat == "beanie":
        _rect(draw, 0, 0, 31, 7, (46, 114, 72))
        _rect(draw, 11, 12, 20, 23, hair_hi)          # ponytail below beanie
    elif hat == "beret":
        _rect(draw, 0, 0, 31, 7, (176, 42, 54))
    elif hat == "headset":
        _rect(draw, 0, 7, 2, 14, (44, 52, 66))
        _rect(draw, 29, 7, 31, 14, (44, 52, 66))
    elif hat in ("hardhat", "miner_helmet"):
        shell = (224, 178, 54) if hat == "hardhat" else (46, 108, 178)
        _rect(draw, 0, 0, 31, 7, shell)
        _rect(draw, 0, 6, 31, 7, _shade(shell, 0.72))
    elif hat == "toque":
        _rect(draw, 0, 0, 31, 7, (246, 244, 238))
    elif hat == "explorer":
        _rect(draw, 0, 0, 31, 4, (118, 92, 62))
        _rect(draw, 0, 4, 31, 5, (38, 124, 122))
        _rect(draw, 0, 6, 31, 7, (94, 72, 48))

    if spec.get("hair_style") == "bun":
        _rect(draw, 10, 6, 21, 15, hair_lo)
        _rect(draw, 12, 8, 19, 13, hair_hi)
        _rect(draw, 7, 10, 24, 11, (212, 174, 74))
    elif spec.get("hair_style") == "braid":
        for by in range(8, 28, 4):
            _rect(draw, 13, by, 18, by + 2, hair_hi if (by // 4) % 2 == 0 else hair_lo)
        _rect(draw, 14, 28, 17, 29, (224, 102, 142))

    # Back of torso (y=24..47).
    torso_col = shirt if outfit in ("barista", "shop", "gardener") else coat
    _rect(draw, 0, 24, 31, 47, torso_col)
    _rect(draw, 0, 24, 3, 47, _shade(torso_col, 0.86))
    _rect(draw, 28, 24, 31, 47, _shade(torso_col, 0.86))

    if outfit == "hiker":
        # Hiking backpack on back!
        pack = (62, 104, 82)
        _rect(draw, 5, 26, 26, 46, pack)
        draw.rectangle([5, 26, 26, 46], outline=(38, 66, 52))
        _rect(draw, 7, 28, 24, 34, _shade(pack, 1.15))
        _rect(draw, 9, 36, 22, 43, (214, 176, 78))    # bedroll / pocket
    elif outfit in ("barista", "shop"):
        # Apron waist ties knotted at back.
        tie_col = coat if outfit == "barista" else spec["accent"]
        _rect(draw, 4, 41, 27, 43, tie_col)
        _rect(draw, 13, 41, 18, 47, _shade(tie_col, 0.85))
    elif outfit == "student":
        # Hoodie hood resting across shoulders.
        _rect(draw, 5, 24, 26, 33, _shade(shirt, 0.82))
        draw.rectangle([5, 24, 26, 33], outline=_shade(shirt, 0.65))
    elif outfit == "astronomer":
        # Starry cape back.
        for sx, sy in ((8, 30), (22, 32), (14, 39), (10, 46), (24, 44)):
            draw.point((sx, sy), fill=(242, 206, 94))
    elif outfit == "mirror_twin":
        _rect(draw, 15, 24, 16, 49, spec["accent"])   # mirror axis continues down back
    elif outfit == "cartographer":
        # Rolled parchment atlas tube slung diagonally across back.
        draw.line([(6, 26), (25, 45)], fill=(224, 206, 162), width=5)
        draw.line([(6, 26), (25, 45)], fill=(124, 82, 46), width=1)

    # Belt (y=48..49), legs (y=50..58), shoes (y=59..63).
    belt = spec.get("belt", (64, 46, 32))
    _rect(draw, 0, 48, 31, 49, belt if outfit not in ("scientist", "astronomer", "artist") else coat)
    _rect(draw, 0, 50, 31, 58, pants)
    _rect(draw, 15, 51, 16, 58, _shade(pants, 0.72))
    _rect(draw, 0, 59, 31, 63, shoe)
    _rect(draw, 0, 62, 31, 63, _shade(shoe, 0.68))


def _draw_side_left(draw, spec):
    """Draws the 32x64 +Z left side face (NPC front +X is on the LEFT at x=0)."""
    skin = spec["skin"]
    hair = spec["hair"]
    hair_hi = _shade(hair, 1.16)
    coat = spec.get("coat") or spec["shirt"]
    shirt = spec["shirt"]
    pants = spec["pants"]
    shoe = spec["shoe"]
    hat = spec.get("hat")
    outfit = spec["outfit"]

    # Head side (y=0..23): face profile on left (x=0..10), hair on right (x=10..31).
    _rect(draw, 0, 0, 31, 23, hair)
    _rect(draw, 0, 7, 10, 23, skin)
    if spec.get("hair_style") in ("bob", "long", "braid", "wavy"):
        _rect(draw, 8, 7, 31, 23, hair)
    else:
        _rect(draw, 9, 13, 14, 18, _shade(skin, 0.92))  # ear
    for x in range(14, 30, 4):
        draw.line([(x, 6), (x, 22)], fill=hair_hi)

    # Hat band matching front/back (y=0..7).
    if hat == "straw":
        _rect(draw, 0, 0, 31, 5, (224, 192, 108))
        _rect(draw, 0, 4, 31, 5, (224, 102, 142))
        _rect(draw, 0, 6, 31, 7, (198, 164, 82))
    elif hat == "bucket":
        _rect(draw, 0, 0, 31, 4, (196, 178, 134))
        _rect(draw, 0, 5, 31, 5, (68, 128, 126))
        _rect(draw, 0, 6, 31, 7, (164, 146, 106))
    elif hat == "flatcap":
        _rect(draw, 0, 0, 31, 5, (58, 62, 72))
        _rect(draw, 0, 5, 14, 7, (38, 42, 50))
    elif hat == "beanie":
        _rect(draw, 0, 0, 31, 7, (46, 114, 72))
    elif hat == "beret":
        _rect(draw, 0, 0, 31, 6, (176, 42, 54))
        _rect(draw, 0, 5, 24, 7, (140, 30, 40))
    elif hat == "headset":
        _rect(draw, 11, 0, 17, 15, (44, 52, 66))
        _rect(draw, 12, 8, 16, 14, (78, 212, 224))
        if spec.get("_mic_on_this_side"):
            draw.line([(12, 14), (0, 18)], fill=(44, 52, 66), width=2)
    elif hat in ("hardhat", "miner_helmet"):
        shell = (224, 178, 54) if hat == "hardhat" else (46, 108, 178)
        _rect(draw, 0, 0, 31, 7, shell)
        _rect(draw, 0, 6, 31, 7, _shade(shell, 0.72))
        _rect(draw, 0, 2, 3, 6, (254, 232, 118))
    elif hat == "toque":
        _rect(draw, 0, 0, 31, 7, (246, 244, 238))
    elif hat == "explorer":
        _rect(draw, 0, 0, 31, 4, (118, 92, 62))
        _rect(draw, 0, 4, 31, 5, (38, 124, 122))
        _rect(draw, 0, 6, 31, 7, (94, 72, 48))

    if spec.get("glasses"):
        draw.line([(0, 12), (12, 12)], fill=spec["glasses"], width=1)
        draw.point((12, 13), fill=spec["glasses"])

    # Torso & arm sleeve (y=24..47).
    sleeve = shirt if outfit in ("barista", "shop", "gardener", "scout", "scholar", "geologist", "miner", "clockmaker", "lapidary") else coat
    if outfit == "hiker":
        # Plaid flannel sleeves matching front arms.
        for y in range(24, 48):
            for x in range(0, 32):
                plaid = (x % 6 < 2) ^ (y % 6 < 2)
                draw.point((x, y), fill=shirt if plaid else (36, 32, 34))
        draw.rectangle([9, 27, 22, 46], outline=(28, 24, 26))
    else:
        _rect(draw, 0, 24, 31, 47, sleeve)
        # Arm outline down center of side face.
        _rect(draw, 9, 27, 22, 46, _shade(sleeve, 1.08))
        draw.rectangle([9, 27, 22, 46], outline=_shade(sleeve, 0.72))
    # Hand at bottom of sleeve.
    hand_y0 = 39 if outfit == "barista" else 43
    _rect(draw, 10, hand_y0, 21, 47, skin)

    if outfit == "hiker":
        _rect(draw, 24, 26, 31, 46, (62, 104, 82))    # backpack profile on back edge
    elif outfit in ("student", "scholar"):
        _rect(draw, 12, 40, 24, 49, (128, 78, 42))    # leather book satchel on hip

    # Belt, pants, shoe side profile.
    belt = spec.get("belt", (64, 46, 32))
    _rect(draw, 0, 48, 31, 49, belt if outfit not in ("scientist", "astronomer", "artist") else coat)
    _rect(draw, 0, 50, 31, 58, pants)
    _rect(draw, 12, 50, 19, 58, _shade(pants, 1.06))
    _rect(draw, 0, 59, 31, 63, shoe)
    _rect(draw, 0, 59, 8, 61, _shade(shoe, 1.18))     # toe box toward front (x=0)
    _rect(draw, 0, 62, 31, 63, _shade(shoe, 0.68))


# Complete roster of 15 distinct crystalminer NPC skins.
SKINS = {
    "npc_support": {
        "skin": (214, 166, 132), "hair": (34, 46, 78), "hair_style": "bob",
        "hat": "headset", "eye": (48, 126, 152), "shirt": (244, 238, 224),
        "coat": (24, 124, 134), "accent": (232, 190, 74), "pants": (36, 48, 72),
        "shoe": (46, 40, 42), "outfit": "concierge",
    },
    "npc_librarian": {
        "skin": (238, 196, 174), "hair": (118, 62, 38), "hair_style": "bun",
        "glasses": (214, 174, 72), "eye": (64, 112, 74), "shirt": (244, 236, 218),
        "coat": (146, 42, 56), "accent": (38, 134, 96), "pants": (106, 94, 82),
        "shoe": (88, 54, 36), "outfit": "librarian",
    },
    "npc_barista": {
        "skin": (216, 170, 132), "hair": (52, 36, 26), "hair_style": "wavy",
        "hat": "flatcap", "facial_hair": "beard", "eye": (78, 54, 36),
        "shirt": (244, 240, 232), "coat": (92, 56, 36), "accent": (228, 178, 72),
        "pants": (48, 46, 52), "shoe": (74, 46, 30), "outfit": "barista",
    },
    "npc_scout": {
        "skin": (122, 78, 52), "hair": (32, 26, 26), "hair_style": "curls",
        "goggles": True, "eye": (58, 148, 164), "shirt": (62, 66, 86),
        "coat": (86, 56, 118), "accent": (72, 224, 238), "pants": (146, 132, 98),
        "shoe": (76, 54, 38), "outfit": "scout", "smile": "big",
    },
    "npc_shop": {
        "skin": (240, 198, 166), "hair": (182, 134, 72), "hair_style": "messy",
        "eye": (64, 118, 152), "shirt": (46, 108, 72), "coat": (46, 108, 72),
        "accent": (208, 142, 54), "pants": (94, 72, 52), "shoe": (66, 46, 34),
        "outfit": "shop", "smile": "big",
    },
    "npc_curator": {
        "skin": (236, 202, 180), "hair": (216, 218, 224), "hair_style": "part",
        "glasses": (118, 72, 38), "facial_hair": "mustache", "eye": (66, 98, 132),
        "shirt": (244, 240, 230), "coat": (58, 66, 82), "accent": (168, 36, 48),
        "pants": (44, 48, 58), "shoe": (34, 34, 38), "outfit": "curator",
    },
    "npc_scientist": {
        "skin": (176, 124, 86), "hair": (32, 30, 36), "hair_style": "part",
        "glasses": (38, 148, 162), "eye": (54, 46, 40), "shirt": (42, 86, 152),
        "coat": (240, 244, 248), "accent": (52, 196, 214), "pants": (48, 56, 72),
        "shoe": (54, 58, 66), "outfit": "scientist",
    },
    "npc_gardener": {
        "skin": (206, 152, 114), "hair": (154, 68, 38), "hair_style": "braid",
        "hat": "straw", "eye": (68, 128, 66), "shirt": (118, 162, 112),
        "coat": (66, 104, 152), "accent": (246, 204, 58), "pants": (62, 98, 146),
        "shoe": (62, 104, 58), "outfit": "gardener", "smile": "big",
    },
    "npc_tourist": {
        "skin": (244, 202, 178), "hair": (206, 96, 44), "hair_style": "short",
        "hat": "bucket", "freckles": True, "eye": (64, 134, 168),
        "shirt": (232, 94, 84), "accent": (48, 186, 184), "pants": (198, 180, 142),
        "shoe": (232, 234, 238), "outfit": "tourist", "smile": "big",
    },
    "npc_student": {
        "skin": (228, 184, 154), "hair": (74, 52, 38), "hair_style": "messy",
        "glasses": (44, 46, 54), "eye": (82, 68, 52), "shirt": (132, 42, 56),
        "accent": (234, 192, 74), "pants": (64, 92, 136), "shoe": (58, 64, 76),
        "outfit": "student",
    },
    "npc_astronomer": {
        "skin": (236, 208, 196), "hair": (158, 164, 194), "hair_style": "star_pin",
        "glasses": (212, 176, 78), "eye": (74, 102, 176), "shirt": (46, 56, 104),
        "coat": (36, 46, 94), "accent": (46, 164, 174), "pants": (30, 38, 76),
        "shoe": (40, 42, 56), "outfit": "astronomer",
    },
    "npc_scholar": {
        "skin": (136, 88, 58), "hair": (36, 28, 24), "hair_style": "curls",
        "glasses": (194, 134, 56), "eye": (58, 44, 34), "shirt": (182, 208, 228),
        "coat": (92, 114, 64), "accent": (144, 44, 54), "pants": (112, 82, 56),
        "shoe": (66, 44, 30), "outfit": "scholar",
    },
    "npc_hiker": {
        "skin": (204, 156, 122), "hair": (62, 44, 32), "hair_style": "short",
        "hat": "beanie", "eye": (76, 112, 64), "shirt": (176, 48, 44),
        "coat": (214, 166, 54), "accent": (46, 114, 72), "pants": (86, 92, 98),
        "shoe": (106, 68, 42), "outfit": "hiker", "smile": "big",
    },
    "npc_artist": {
        "skin": (212, 168, 134), "hair": (54, 40, 34), "hair_style": "wavy",
        "hat": "beret", "eye": (94, 62, 44), "shirt": (46, 86, 154),
        "coat": (236, 228, 210), "accent": (176, 42, 54), "pants": (56, 62, 78),
        "shoe": (74, 48, 36), "outfit": "artist",
    },
    "npc_twin_l": {
        "skin": (202, 154, 116), "hair": (28, 32, 42), "hair_style": "part",
        "hair_clip": (72, 214, 226), "eye": (36, 148, 162), "shirt": (240, 244, 246),
        "coat": (28, 142, 158), "accent": (236, 194, 72), "pants": (48, 58, 72),
        "shoe": (34, 118, 132), "outfit": "mirror_twin", "smile": "big",
    },
    "npc_geologist": {
        "skin": (218, 176, 144), "hair": (186, 188, 196), "hair_style": "short",
        "hat": "hardhat", "facial_hair": "beard", "glasses": (162, 126, 62),
        "eye": (64, 102, 128), "shirt": (72, 86, 106), "coat": (178, 148, 102),
        "accent": (236, 192, 68), "pants": (86, 74, 58), "shoe": (66, 48, 36),
        "outfit": "geologist",
    },
    "npc_miner": {
        "skin": (236, 194, 168), "hair": (146, 78, 42), "hair_style": "messy",
        "hat": "miner_helmet", "freckles": True, "eye": (62, 134, 112),
        "shirt": (184, 96, 54), "coat": (54, 72, 108), "accent": (182, 104, 244),
        "pants": (48, 64, 98), "shoe": (64, 46, 36), "outfit": "miner", "smile": "big",
    },
    "npc_clockmaker": {
        "skin": (234, 198, 176), "hair": (204, 206, 212), "hair_style": "part",
        "glasses": (222, 182, 68), "facial_hair": "mustache", "eye": (72, 106, 142),
        "shirt": (244, 240, 232), "coat": (124, 34, 52), "accent": (234, 190, 68),
        "pants": (46, 44, 54), "shoe": (42, 34, 36), "outfit": "clockmaker",
    },
    "npc_lapidary": {
        "skin": (168, 118, 84), "hair": (32, 30, 38), "hair_style": "bob",
        "glasses": (196, 206, 218), "eye": (58, 92, 118), "shirt": (196, 204, 214),
        "coat": (48, 62, 122), "accent": (46, 196, 128), "pants": (44, 50, 66),
        "shoe": (46, 42, 48), "outfit": "lapidary", "smile": "big",
    },
    "npc_baker": {
        "skin": (232, 188, 158), "hair": (112, 74, 44), "hair_style": "short",
        "hat": "toque", "facial_hair": "mustache", "eye": (86, 62, 42),
        "shirt": (246, 244, 238), "coat": (244, 242, 236), "accent": (188, 44, 54),
        "pants": (72, 76, 88), "shoe": (58, 46, 42), "outfit": "baker", "smile": "big",
    },
    "npc_cartographer": {
        "skin": (196, 148, 112), "hair": (68, 44, 32), "hair_style": "braid",
        "hat": "explorer", "eye": (56, 126, 124), "shirt": (238, 228, 206),
        "coat": (38, 108, 104), "accent": (236, 194, 72), "pants": (118, 94, 68),
        "shoe": (76, 52, 36), "outfit": "cartographer", "smile": "big",
    },
}


def generate_skin(skin_name, spec):
    """Generates and saves all 6 faces for one NPC skin."""
    top = Image.new("RGB", (32, 32))
    _draw_hair_top(ImageDraw.Draw(top), spec)
    top.save(os.path.join(OUT, f"crystalminer_{skin_name}_top.png"), optimize=True)

    bottom = Image.new("RGB", (32, 32))
    _draw_bottom(ImageDraw.Draw(bottom), spec)
    bottom.save(os.path.join(OUT, f"crystalminer_{skin_name}_bottom.png"), optimize=True)

    front = Image.new("RGB", (32, 64))
    df = ImageDraw.Draw(front)
    _draw_front_head(df, spec)
    _draw_front_body(df, spec)
    front.save(os.path.join(OUT, f"crystalminer_{skin_name}_front.png"), optimize=True)

    back = Image.new("RGB", (32, 64))
    _draw_back(ImageDraw.Draw(back), spec)
    back.save(os.path.join(OUT, f"crystalminer_{skin_name}_back.png"), optimize=True)

    side_l = Image.new("RGB", (32, 64))
    _draw_side_left(ImageDraw.Draw(side_l), spec)
    side_l.save(os.path.join(OUT, f"crystalminer_{skin_name}_side_l.png"), optimize=True)

    # Right side (-Z) has front (+X) on the RIGHT (x=31); include headset mic boom on right side to meet front.
    side_r_base = Image.new("RGB", (32, 64))
    _draw_side_left(ImageDraw.Draw(side_r_base), {**spec, "_mic_on_this_side": True})
    side_r = side_r_base.transpose(Image.FLIP_LEFT_RIGHT)
    side_r.save(os.path.join(OUT, f"crystalminer_{skin_name}_side_r.png"), optimize=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for skin_name, spec in SKINS.items():
        generate_skin(skin_name, spec)
    print(f"wrote {len(SKINS) * 6} NPC textures for {len(SKINS)} skins to {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
