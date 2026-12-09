#!/usr/bin/env python3
"""Where people sleep: bedrolls for those who have no bed (assets/sprites/props/poslanie*.png) and, for every sleeper,
a two-frame picture of them under the blanket (assets/sprites/characters/<look>/<look>_bed.png), drawn over their bed.
Run after the character sprites: python3 tools/pipeline/make_beds.py
"""
import json
import os

from PIL import Image

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PROPS = os.path.join(GAME, "assets/sprites/props")
CHARS = os.path.join(GAME, "assets/sprites/characters")
INK = (0x1F, 0x1A, 0x24, 255)
W, H, ANCHOR = 32, 48, [16, 30]                   # the same picture and anchor as f_bed
# blanket, its stripes (one camp, one kind of wool)
BEDROLLS = {"poslanie": ("6e4a3a", "8f6a4a"), "poslanie_zatoka": ("626869", "7f868b"),
            "poslanie_wieza": ("365552", "4a6e68"), "poslanie_mgla": ("55573f", "6f7050")}
BED_OF = {"hela": "f_bed", "halbor": "f_bed", "bodo": "f_bed",
          "mage": "poslanie", "brog": "poslanie", "kostek": "poslanie", "knight": "poslanie", "marta": "poslanie", "tobiasz": "poslanie",
          "jagna": "poslanie_zatoka", "teo": "poslanie_zatoka", "mila": "poslanie_zatoka", "kleszcz": "poslanie_zatoka",
          "kamien": "poslanie_wieza", "oskolm": "poslanie_mgla", "tarn": "poslanie_mgla", "ivi": "poslanie_mgla"}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


def shade(c, k):
    return tuple(max(0, min(255, round(v * k))) for v in c[:3]) + (255,)


def bedroll(blanket, stripe):
    im = Image.new("RGBA", (W, H))
    px = im.load()
    straw, wool, band = rgb("92805f"), rgb(blanket), rgb(stripe)
    x0, x1, y0, y1 = 5, 26, 9, 41
    for y in range(y0, y1 + 1):
        inset = 2 if y in (y0, y1) else 1 if y in (y0 + 1, y1 - 1) else 0
        for x in range(x0 + inset, x1 - inset + 1):
            edge = x in (x0 + inset, x1 - inset) or y in (y0, y1) or (inset and x in (x0 + 1, x1 - 1))
            c = straw
            if (x * 7 + y * 3) % 11 == 0:
                c = shade(straw, 0.86)                  # stalks showing through the sacking
            if x >= x1 - 2 or y >= y1 - 2:
                c = shade(straw, 0.78)
            px[x, y] = INK if edge else c
    for y in range(11, 19):                             # a rolled-up cloth for a pillow
        for x in range(8, 24):
            if (y in (11, 18)) and x in (8, 23):
                continue
            px[x, y] = shade(rgb("bbae8f"), 0.72 if y >= 17 else 0.86 if x > 18 else 1.0)
    for x in range(9, 24):
        px[x, 19] = shade(straw, 0.66)
    for y in range(20, 39):                             # the blanket hangs a little over both edges
        for x in range(x0 - 1, x1 + 2):
            if x in (x0 - 1, x1 + 1):
                px[x, y] = INK
                continue
            c = band if y in (20, 21, 34, 36) else wool
            px[x, y] = shade(c, 1.08 if x < 9 else 0.84 if x > 21 else 1.0)
    for x in range(x0, x1 + 1):
        px[x, 39] = shade(wool, 0.6)
    return im


def sleeper(look, bed):
    """Head on the pillow (the standing figure's head, eyes shut), body as a mound under the blanket."""
    meta = json.load(open(os.path.join(CHARS, look, look + ".json")))
    sheet = Image.open(os.path.join(CHARS, look, look + ".png")).convert("RGBA")
    fw, fh = meta["frame_size"]
    row = meta["anims"]["idle"]["rows"]["down"]
    src = sheet.crop((0, row * fh, fw, (row + 1) * fh)).load()
    base = bed.load()
    out = Image.new("RGBA", (W * 2, H))
    px = out.load()
    for f in range(2):
        for y in range(43, 61):
            wide = (53, 74) if y <= 55 else (57, 70) if y <= 58 else (59, 68)      # no shoulders
            for x in range(wide[0], wide[1] + 1):
                c = src[x, y]
                if c[3] == 0:
                    continue
                if y == 57 and x in (61, 66) and sum(c[:3]) < 150:                  # eyes shut: a soft line
                    c = (0x86, 0x62, 0x48, 255)
                px[f * W + x - 48, y - 40] = c
        for y in range(21, 38):
            half = 5.5 + min(y - 20, 4) * 0.6 if y < 30 else 7.6 - (y - 30) * 0.22   # shoulders, then legs
            for x in range(4, 28):
                d = x - 15.5
                if abs(d) > half:
                    continue
                k = 1.0
                if abs(d) > half - 1.2:
                    k = 1.0 if d < 0 else 0.7
                elif d < -half * 0.35:
                    k = 1.13
                elif d > half * 0.45:
                    k = 0.88
                if f and 23 <= y <= 28 and abs(d) < half * 0.5:                    # breathing
                    k *= 1.07
                if y == 21:
                    k = 0.72                                                         # the chin's shadow
                if y >= 36:
                    k *= 0.86
                px[f * W + x, y] = shade(base[x, y], k)
    return out


for name, (blanket, stripe) in BEDROLLS.items():
    bedroll(blanket, stripe).save(os.path.join(PROPS, name + ".png"))
    json.dump({"anchor": ANCHOR, "footprint_px": [25.6, 27.5]}, open(os.path.join(PROPS, name + ".json"), "w"))
beds = {b: Image.open(os.path.join(PROPS, b + ".png")).convert("RGBA") for b in set(BED_OF.values())}
for look, bed in BED_OF.items():
    sleeper(look, beds[bed]).save(os.path.join(CHARS, look, look + "_bed.png"))
print("beds: %d bedrolls, %d sleepers" % (len(BEDROLLS), len(BED_OF)))
