"""Generate ground tiles, small UI graphics and the demo map layout (pure Python, no AI/external tools).

Ground tiles use the "corner" method: each tile is defined by the terrain at its
4 corners, so 16 tiles per terrain pair cover every transition. Edges are made
organic with tileable noise and always line up between neighbouring tiles.

Outputs (inside the Godot project):
  assets/tiles/terrain.png      tile atlas (32 px tiles)
  assets/tiles/terrain.json     atlas description
  assets/sprites/fx/shadow.png  soft drop shadow for characters
  assets/ui/*.png               dialog panel, hearts
  data/map.json                 island layout (tiles, tide, props, NPCs, spawns, nav grid)

Run: python3 make_world.py
"""
import json, math, os, random
import numpy as np
from PIL import Image

GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
T = 32  # tile size in px


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.uint8)


C = {
    "grass_dk": hexc("#3b6233"), "grass": hexc("#4a7a3d"), "grass_lt": hexc("#5e9147"),
    "grass_hl": hexc("#7bae57"), "flower_y": hexc("#f2d16b"), "flower_w": hexc("#e8ecf0"),
    "flower_r": hexc("#d9645a"),
    "dirt_dk": hexc("#7a563a"), "dirt": hexc("#9c744e"), "dirt_lt": hexc("#b89266"),
    "water_dk": hexc("#2c5c8c"), "water": hexc("#3a78aa"), "water_lt": hexc("#60a0c8"),
    "foam": hexc("#bfe3ec"), "bank": hexc("#5b4430"),
}


# ---------- noise ----------
def tileable_noise(cells, seed, size=T):
    """Smooth value noise that repeats every `size` px (so tiles are seamless)."""
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    p = (np.arange(size) + 0.5) / size * cells
    i0 = np.floor(p).astype(int)
    t = p - i0
    t = t * t * (3 - 2 * t)
    i1 = (i0 + 1) % cells
    i0 = i0 % cells
    ty, tx = t[:, None], t[None, :]
    a = g[np.ix_(i0, i0)]; b = g[np.ix_(i0, i1)]
    c = g[np.ix_(i1, i0)]; d = g[np.ix_(i1, i1)]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def fbm(seed):
    return 0.6 * tileable_noise(4, seed) + 0.4 * tileable_noise(8, seed + 1)


EDGE_NOISE = (0.65 * tileable_noise(2, 100) + 0.35 * tileable_noise(4, 101)) * 2 - 1   # [-1,1]


def interior_weight(margin=5, ramp=4):
    """0 near tile borders, 1 in the middle: lets variants differ inside but keep identical edges."""
    i = np.arange(T)
    d = np.minimum(i, T - 1 - i)
    dd = np.minimum(d[:, None], d[None, :])
    return np.clip((dd - margin) / ramp, 0, 1)


IW = interior_weight()


def varied(base_noise, seed):
    return base_noise * (1 - IW) + tileable_noise(8, seed) * IW


# ---------- base textures ----------
def tex_grass(variant=0):
    n = fbm(1) if variant == 0 else varied(fbm(1), 200 + variant)
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = C["grass"]
    img[n < 0.36] = C["grass_dk"]
    img[n > 0.64] = C["grass_lt"]
    rnd = random.Random(10 + variant)
    tufts = [3, 2, 4, 3, 2, 2][variant]
    for _ in range(tufts):            # little "v" grass blades, kept away from edges
        x, y = rnd.randint(3, 27), rnd.randint(3, 27)
        img[y, x] = C["grass_hl"]; img[y, x + 2] = C["grass_hl"]; img[y + 1, x + 1] = C["grass_hl"]
        img[y + 2, x + 1] = C["grass_dk"]
    if variant >= 4:                  # flowers
        cols = [C["flower_y"], C["flower_w"], C["flower_r"]]
        for k in range(3):
            x, y = rnd.randint(3, 28), rnd.randint(3, 28)
            col = cols[(variant + k) % 3]
            img[y, x] = col; img[y - 1, x] = col; img[y + 1, x] = col
            img[y, x - 1] = col; img[y, x + 1] = col; img[y, x] = C["flower_y"] if col is not C["flower_y"] else C["dirt_lt"]
    return img


def dirt_noise():
    return 0.55 * tileable_noise(8, 2) + 0.45 * tileable_noise(16, 3)


def tex_dirt(variant=0):
    n = dirt_noise()
    if variant:
        n = n * (1 - IW) + (0.55 * tileable_noise(8, 300 + variant) + 0.45 * tileable_noise(16, 310 + variant)) * IW
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = C["dirt"]
    img[n < 0.33] = C["dirt_dk"]
    img[n > 0.7] = C["dirt_lt"]
    rnd = random.Random(20 + variant)
    for _ in range(4 + 2 * variant):  # pebbles
        x, y = rnd.randint(2, 29), rnd.randint(2, 29)
        img[y, x] = C["dirt_lt"]; img[y + 1, x] = C["dirt_dk"]
    return img


def tex_water(variant=0):
    n = tileable_noise(4, 3)
    if variant:
        n = n * (1 - IW) + tileable_noise(4, 400 + variant) * IW
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = C["water"]
    img[n < 0.36] = C["water_dk"]
    rnd = random.Random(30 + variant)
    for _ in range(4):                # ripple highlights
        x, y = rnd.randint(6, 21), rnd.randint(6, 25)
        ln = rnd.randint(3, 5)
        img[y, x:x + ln] = C["water_lt"]
    return img


# ---------- transitions ----------
def corner_mask(corners):
    """corners = (TL, TR, BL, BR) booleans -> mask (T+2, T+2) incl. 1px ring, True = terrain B."""
    tl, tr, bl, br = [float(c) for c in corners]
    idx = np.arange(-1, T + 1)
    u = np.clip((idx + 0.5) / T, 0, 1)
    U, V = u[None, :], u[:, None]
    f = tl * (1 - U) * (1 - V) + tr * U * (1 - V) + bl * (1 - U) * V + br * U * V
    noise = np.pad(EDGE_NOISE, 1, mode="wrap")
    return f + noise * 0.28 > 0.5


def neighbours(mask):
    nb = np.zeros_like(mask)
    nb[1:, :] |= mask[:-1, :]; nb[:-1, :] |= mask[1:, :]
    nb[:, 1:] |= mask[:, :-1]; nb[:, :-1] |= mask[:, 1:]
    return nb


# ---------- sand & sea ----------
C.update({"sand": hexc("#d4bf8c"), "sand_dk": hexc("#b9a472"), "sand_lt": hexc("#e4d6a6"), "wet": hexc("#a38a5e"),
          "shell": hexc("#f2ece0"), "sea": hexc("#2d6696"), "sea_dk": hexc("#22527a"), "sea_lt": hexc("#5590bd"),
          "surf": hexc("#e6f2f2")})


def tex_sand(variant=0):
    n = 0.55 * tileable_noise(8, 50) + 0.45 * tileable_noise(16, 51)
    if variant:
        n = n * (1 - IW) + (0.55 * tileable_noise(8, 500 + variant) + 0.45 * tileable_noise(16, 510 + variant)) * IW
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = C["sand"]
    img[n < 0.3] = C["sand_dk"]
    img[n > 0.72] = C["sand_lt"]
    rnd = random.Random(60 + variant)
    for _ in range(1 + variant):
        x, y = rnd.randint(5, 26), rnd.randint(5, 26)
        img[y, x] = C["shell"]; img[y + 1, x] = C["sand_dk"]
    return img


def tex_sea(variant=0):
    n = tileable_noise(4, 70)
    if variant:
        n = n * (1 - IW) + tileable_noise(4, 700 + variant) * IW
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = C["sea"]
    img[n < 0.38] = C["sea_dk"]
    rnd = random.Random(80 + variant)
    for _ in range(3):
        x, y = rnd.randint(6, 22), rnd.randint(7, 25)
        img[y, x:x + 5] = C["sea_lt"]
        img[y - 1, x + 1:x + 4] = C["sea_lt"]
    return img


TEX = {"grass": tex_grass(0), "dirt": tex_dirt(0), "water": tex_water(0), "sand": tex_sand(0), "sea": tex_sea(0)}
TERRAINS = ["grass", "dirt", "water", "sand", "sea"]
TID = {n: i for i, n in enumerate(TERRAINS)}
SETS = [("grass", "dirt"), ("grass", "water"), ("grass", "sand"), ("sand", "sea"), ("dirt", "sand")]

def transition(corners, a, b):
    """corners (TL, TR, BL, BR) booleans (True = terrain b) -> tile image."""
    m = corner_mask(corners)
    inner = m[1:-1, 1:-1]
    near_b = neighbours(m)[1:-1, 1:-1]           # pixels touching terrain b
    near_a = neighbours(~m)[1:-1, 1:-1]          # pixels touching terrain a
    img = TEX[a].copy()
    img[inner] = TEX[b][inner]
    if (a, b) == ("grass", "dirt"):
        img[inner & near_a] = C["dirt_dk"]
    elif (a, b) == ("grass", "water"):
        img[inner & near_a] = C["foam"]
        img[~inner & near_b] = C["bank"]
    elif (a, b) == ("grass", "sand"):
        img[~inner & near_b] = C["grass_dk"]
        img[inner & near_a] = C["sand_dk"]
    elif (a, b) == ("sand", "sea"):
        img[inner & near_a] = C["surf"]
        img[~inner & near_b] = C["wet"]
    elif (a, b) == ("dirt", "sand"):
        img[inner & near_a] = C["sand_dk"]
    return img


VARIANT_ROWS = 3


def build_atlas():
    cols, rows = 8, 2 * len(SETS) + VARIANT_ROWS
    atlas = np.zeros((rows * T, cols * T, 4), np.uint8)

    def put(img, cx, cy):
        atlas[cy * T:(cy + 1) * T, cx * T:(cx + 1) * T, :3] = img
        atlas[cy * T:(cy + 1) * T, cx * T:(cx + 1) * T, 3] = 255

    for k, (a, b) in enumerate(SETS):
        for i in range(16):
            corners = (i & 1, (i >> 1) & 1, (i >> 2) & 1, (i >> 3) & 1)
            put(transition(corners, a, b), i % 8, 2 * k + i // 8)
    r = 2 * len(SETS)
    variants = {"grass": [], "dirt": [], "water": [], "sand": [], "sea": []}
    for v in range(6):
        put(tex_grass(v), v, r); variants["grass"].append([v, r])
    for v, c in [(1, 6), (2, 7)]:
        put(tex_dirt(v), c, r); variants["dirt"].append([c, r])
    for v in range(3):
        put(tex_dirt(3 + v), v, r + 1); variants["dirt"].append([v, r + 1])
    for v in range(4):
        put(tex_water(1 + v), 3 + v, r + 1); variants["water"].append([3 + v, r + 1])
    for v in range(4):
        put(tex_sand(v), v, r + 2); variants["sand"].append([v, r + 2])
        put(tex_sea(v), 4 + v, r + 2); variants["sea"].append([4 + v, r + 2])
    os.makedirs(os.path.join(GAME, "assets/tiles"), exist_ok=True)
    Image.fromarray(atlas).save(os.path.join(GAME, "assets/tiles/terrain.png"))
    meta = {"tile_size": T, "rows": rows, "terrains": TERRAINS,
            "corner_bits": "index = TL*1 + TR*2 + BL*4 + BR*8 (bit set = terrain b)",
            "sets": [{"a": a, "b": b, "row": 2 * k} for k, (a, b) in enumerate(SETS)],
            "variants": variants, "solid": ["water", "sea"]}
    json.dump(meta, open(os.path.join(GAME, "assets/tiles/terrain.json"), "w"), indent=1)
    return meta

def ellipse_img(w, h, rgba):
    yy, xx = np.mgrid[0:h, 0:w]
    m = ((xx + 0.5 - w / 2) / (w / 2)) ** 2 + ((yy + 0.5 - h / 2) / (h / 2)) ** 2 <= 1
    a = np.zeros((h, w, 4), np.uint8)
    a[m] = rgba
    return Image.fromarray(a)


def build_fx_ui():
    fx = os.path.join(GAME, "assets/sprites/fx"); os.makedirs(fx, exist_ok=True)
    ellipse_img(22, 8, (20, 16, 28, 90)).save(os.path.join(fx, "shadow.png"))
    ellipse_img(40, 14, (20, 16, 28, 80)).save(os.path.join(fx, "shadow_big.png"))
    ui = os.path.join(GAME, "assets/ui"); os.makedirs(ui, exist_ok=True)
    # 9-slice dialog panel 24x24 (8px borders)
    p = np.zeros((24, 24, 4), np.uint8)
    p[:] = (28, 24, 38, 235)
    p[0, :] = p[-1, :] = p[:, 0] = p[:, -1] = (12, 10, 18, 255)
    p[1, 1:-1] = p[-2, 1:-1] = (214, 196, 150, 255)
    p[1:-1, 1] = p[1:-1, -2] = (214, 196, 150, 255)
    p[2, 2:-2] = p[-3, 2:-2] = (120, 104, 80, 255)
    p[2:-2, 2] = p[2:-2, -3] = (120, 104, 80, 255)
    for (y, x) in [(0, 0), (0, 23), (23, 0), (23, 23)]:
        p[y, x] = (0, 0, 0, 0)
    Image.fromarray(p).save(os.path.join(ui, "panel.png"))
    heart = [".XX.XX.", "XRRXRRX", "XRWRRRX", "XRRRRRX", ".XRRRX.", "..XRX..", "...X..."]
    for name, fill, hl in [("heart_full", (222, 64, 74, 255), (255, 190, 190, 255)),
                           ("heart_empty", (60, 44, 60, 255), (80, 64, 80, 255))]:
        a = np.zeros((7, 7, 4), np.uint8)
        for y, row in enumerate(heart):
            for x, ch in enumerate(row):
                if ch == "X": a[y, x] = (20, 14, 24, 255)
                elif ch == "R": a[y, x] = fill
                elif ch == "W": a[y, x] = hl
        Image.fromarray(a).save(os.path.join(ui, name + ".png"))


def build_flame():
    """4-frame pixel flame strip (16x22 per frame) for campfires."""
    w, h, n = 16, 22, 4
    strip = np.zeros((h, w * n, 4), np.uint8)
    cols = [(255, 246, 196), (255, 214, 90), (245, 140, 40), (196, 64, 30)]
    rng = np.random.default_rng(7)
    for f in range(n):
        yy, xx = np.mgrid[0:h, 0:w]
        cx = w / 2 - 0.5 + np.sin(yy / 3.0 + f * 1.6) * (1.0 - yy / h) * 1.6
        width = (yy / h) ** 0.8 * 6.5 + 0.6                     # narrow at top, wide at bottom
        d = np.abs(xx - cx) / width
        flick = rng.random((h, w)) * 0.25
        v = 1.0 - d - flick * (1 - yy / h)
        v[yy < 2 + (f % 2)] = -1
        img = np.zeros((h, w, 4), np.uint8)
        for i, thr in enumerate([0.75, 0.5, 0.25, 0.02]):
            m = (v > thr) & (img[..., 3] == 0)
            img[m] = cols[i] + (255,)
        strip[:, f * w:(f + 1) * w] = img
    Image.fromarray(strip).save(os.path.join(GAME, "assets/sprites/fx/flame.png"))
    # soft radial light texture for 2D lights
    s = 128
    yy, xx = np.mgrid[0:s, 0:s]
    r = np.sqrt((xx - s / 2 + 0.5) ** 2 + (yy - s / 2 + 0.5) ** 2) / (s / 2)
    a = np.clip(1 - r, 0, 1) ** 1.6
    light = np.dstack([np.full((s, s), 255, np.uint8)] * 3 + [(a * 255).astype(np.uint8)])
    Image.fromarray(light).save(os.path.join(GAME, "assets/sprites/fx/light.png"))


# ---------- demo map ----------
GULL = {
    "sit0": ["................", "................", "................", "..........KKK...", ".........KWWWK..", ".........KWWWKYY",
             "...KKKKKKKWWWK..", "..KGGGGGWWWWK...", ".KDGGGGGWWWWK...", "..KKWWWWWWWK....", "....KKKKKKK.....", "......O..O......"],
    "sit1": ["................", "................", "................", "................", "..........KKK...", ".........KWWWK..",
             "...KKKKKKKWWWKYY", "..KGGGGGWWWWWK..", ".KDGGGGGWWWWK...", "..KKWWWWWWWK....", "....KKKKKKK.....", "......O..O......"],
    "up": ["................", ".D............D.", ".GD..........DG.", "..GG........GG..", "...GG......GG...", "....GGKKKKGG....",
           ".....KWWWWK.....", "....YKWWWWK.....", ".....KWWWWK.....", "......KGGK......", ".......KK.......", "................"],
    "mid": ["................", "................", "................", "................", "................", "DGGGGGKKKKGGGGGD",
            ".....KWWWWK.....", "....YKWWWWK.....", ".....KWWWWK.....", "......KGGK......", ".......KK.......", "................"],
    "down": ["................", "................", "................", "................", "................", ".....GKKKKG.....",
             "....GKWWWWKG....", "...GGKWWWWKGG...", "..GG.KWWWWK.GG..", ".GD...KGGK...DG.", ".D.....KK.....D.", "................"],
}
GULL_COL = {"K": (42, 38, 48, 255), "W": (242, 242, 236, 255), "G": (154, 160, 168, 255), "D": (58, 58, 64, 255),
            "Y": (240, 192, 64, 255), "O": (224, 128, 64, 255)}


def build_birds():
    order = ["sit0", "sit1", "up", "mid", "down", "mid"]
    strip = np.zeros((12, 16 * len(order), 4), np.uint8)
    for f, name in enumerate(order):
        for y, row in enumerate(GULL[name]):
            for x, ch in enumerate(row):
                if ch in GULL_COL:
                    strip[y, f * 16 + x] = GULL_COL[ch]
    Image.fromarray(strip).save(os.path.join(GAME, "assets/sprites/fx/seagull.png"))


# ---------- island map ----------
W, H = 80, 56
NAV = 16                       # navigation cell size in px
TREES = ("tree_round_1", "tree_round_2", "tree_round_3", "pine_1")
NO_COLLISION = ("bush_1", "bush_2", "driftwood", "pier", "rowboat", "grobla", "bone_boat", "royal_ship", "royal_flagship",
                "royal_flagship_burnt")
SPECIAL = ("campfire", "lantern", "alchemy_table")


def road_y(x):
    return 15 + 1.5 * math.sin(x / 6.0)


def in_ellipse(x, y, cx, cy, rx, ry):
    return ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1


def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy + 1e-9)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


ROADS = [
    ([(x, road_y(x)) for x in range(0, 41)], 1.1),                                   # Przystań main road
    ([(40, road_y(40)), (45, 17.0), (50, 19.2), (54.5, 22.5), (57.5, 25.5)], 1.05),   # to Zatoka Wraków
    ([(17, road_y(17)), (17.4, 20), (18.6, 25), (20.5, 30), (22.5, 35), (24, 39.6)], 0.95),  # down to Łachy
    ([(6, road_y(6)), (6.4, 22), (7.2, 28), (8.0, 33.6)], 0.95),                             # to Wieża Odpływu
    ([(48.5, 18.5), (52.0, 16.8), (55.5, 15.6), (59.0, 14.2)], 0.75),                        # forest trail to Kamienne Kręgi
]
REGIONS = [("Wieża Odpływu", (1, 32, 16, 19)), ("Kamienne Kręgi", (52, 2, 15, 15)), ("Przystań", (3, 2, 35, 23)), ("Zatoka Wraków", (53, 21, 23, 19)),
           ("Łachy", (12, 40, 46, 16)), ("Skraj Mglistego Lasu", (40, 0, 40, 20))]


def coast_s(x):
    return 49.5 + 1.1 * math.sin(x / 5.0) + 0.6 * math.sin(x / 2.3)


def coast_e(y):
    return 75.5 + 1.0 * math.sin(y / 4.0)


def is_flats(x, y):
    return 17 <= x <= 53 and y >= 43.4 + 0.7 * math.sin(x / 3.5)


def terrain_grids():
    """Terrain at tile corners: base (low tide) and high tide."""
    gw, gh = W + 1, H + 1
    sea = np.zeros((gh, gw), bool)
    flats = np.zeros((gh, gw), bool)
    for y in range(gh):
        for x in range(gw):
            sea[y, x] = y >= coast_s(x) or x >= coast_e(y) or in_ellipse(x, y, 70, 31, 8, 6.5)
            flats[y, x] = not sea[y, x] and is_flats(x, y)
    # distance (in corners) to permanent sea, chamfer approximation
    dist = np.where(sea, 0.0, 1e9)
    for _ in range(2):
        for y in range(gh):
            for x in range(gw):
                for dx, dy, c in [(-1, 0, 1), (0, -1, 1), (-1, -1, 1.41), (1, -1, 1.41)]:
                    if 0 <= x + dx < gw and 0 <= y + dy < gh:
                        dist[y, x] = min(dist[y, x], dist[y + dy, x + dx] + c)
        for y in range(gh - 1, -1, -1):
            for x in range(gw - 1, -1, -1):
                for dx, dy, c in [(1, 0, 1), (0, 1, 1), (1, 1, 1.41), (-1, 1, 1.41)]:
                    if 0 <= x + dx < gw and 0 <= y + dy < gh:
                        dist[y, x] = min(dist[y, x], dist[y + dy, x + dx] + c)
    base = np.full((gh, gw), TID["grass"], int)
    for y in range(gh):
        for x in range(gw):
            road = any(seg_dist(x, y, *pts[i], *pts[i + 1]) <= r for pts, r in ROADS for i in range(len(pts) - 1))
            road |= abs(x - 20) <= 1 and 9 <= y <= road_y(20)                       # village branch
            road |= in_ellipse(x, y, 20, 8.5, 5.2, 2.6)                             # plaza
            road |= in_ellipse(x, y, 59.8, 29.6, 3.6, 3.3)                          # Zatoka trodden ground
            road |= 4 <= x <= 14 and 36 <= y <= 44                                  # fortress yard
            near_flats = 16 <= x <= 54 and y >= 41.8 + 0.7 * math.sin(x / 3.5)
            if sea[y, x]:
                t = "sea"
            elif in_ellipse(x, y, 31, 21.5, 5.5, 3.2):
                t = "water"
            elif road and dist[y, x] >= 2.6 and not flats[y, x]:
                t = "dirt"
            elif dist[y, x] <= 2.4 or flats[y, x] or near_flats:
                t = "sand"
            else:
                t = "grass"
            base[y, x] = TID[t]
    high = base.copy()
    high[flats] = TID["sea"]
    return base, high, flats


SET_OF = {}


def tile_for(c4, rnd, variants):
    """Pick an atlas tile for 4 corner terrains."""
    kinds = list(dict.fromkeys(c4))
    if len(kinds) > 2:                                 # rare 3-terrain corner: keep the two most common
        counts = sorted(kinds, key=lambda k: -c4.count(k))
        keep = counts[:2]
        c4 = tuple(k if k in keep else keep[0] for k in c4)
        kinds = keep
    if len(kinds) == 1:
        name = TERRAINS[kinds[0]]
        opts = variants[name]
        return opts[0] if rnd.random() < 0.45 else rnd.choice(opts)
    a, b = kinds
    if (a, b) not in SET_OF:
        a, b = b, a
    if (a, b) not in SET_OF:                           # no set for this pair (should not happen)
        return variants[TERRAINS[a]][0]
    row = SET_OF[(a, b)]
    idx = sum(1 << i for i, v in enumerate(c4) if v == b)
    return [idx % 8, row + idx // 8]


# Planks over the sea, in px: x0, y0, x1, y1 – the pier in Zatoka Wraków. The water under them does not stop anybody;
# the rest of the same tiles is fenced off with invisible walls.
BRIDGES = [(1992, 1018, 2206, 1046)]


def bridges(solid_quads):
    """(tiles that lose their own collision, walls instead of it, water quads that stay impassable for pathfinding)"""
    cells, walls, left = set(), [], []
    touches = lambda qx, qy, b: qx < b[2] and qx + 16 > b[0] and qy < b[3] and qy + 16 > b[1]
    for b in BRIDGES:
        cells |= {(qx // T, qy // T) for qx, qy in solid_quads if touches(qx, qy, b)}
    for qx, qy in solid_quads:
        b = next((b for b in BRIDGES if touches(qx, qy, b)), None)
        if b is None or not (b[1] <= qy + 8 <= b[3] and b[0] <= qx + 8 <= b[2]):
            left.append([qx, qy])
        if (qx // T, qy // T) not in cells:
            continue
        x0, y0, x1, y1 = qx, qy, qx + 16, qy + 16
        if b is None:
            walls.append([x0, y0, 16, 16])
            continue
        mx0, mx1 = max(x0, b[0]), min(x1, b[2])
        for r in ((x0, y0, b[0], y1), (b[2], y0, x1, y1), (mx0, y0, mx1, b[1]), (mx0, b[3], mx1, y1)):
            if r[2] > r[0] and r[3] > r[1]:
                walls.append([r[0], r[1], r[2] - r[0], r[3] - r[1]])
    walls.sort(key=lambda r: (r[1], r[3], r[0]))
    joined = []
    for r in walls:                                      # one long wall instead of many short ones
        j = joined[-1] if joined else None
        if j and j[1] == r[1] and j[3] == r[3] and j[0] + j[2] == r[0]:
            j[2] += r[2]
        else:
            joined.append(list(r))
    polys = []
    for x, y, w, h in joined:                            # at the shore the corners are cut: one slides onto the planks
        long_top = any(y + h == b[1] for b in BRIDGES) and w > 32
        long_bottom = any(y == b[3] for b in BRIDGES) and w > 32
        polys.append([[x + (h if long_bottom else 0), y], [x + w, y], [x + w, y + h], [x + (h if long_top else 0), y + h]])
    return sorted([int(x), int(y)] for x, y in cells), polys, left


def nav_solid(props, solid_quads):
    gw, gh = W * T // NAV, H * T // NAV
    grid = np.zeros((gh, gw), bool)
    for qx, qy in solid_quads:
        grid[qy // NAV, qx // NAV] = True
    meta_cache = {}
    for p in props:
        kind = p["type"]
        if kind in NO_COLLISION:
            continue
        if kind not in meta_cache:
            meta_cache[kind] = json.load(open(os.path.join(GAME, "assets/sprites/props", kind + ".json")))
        if kind in TREES:
            w, h = 12, 8
        elif kind == "campfire":
            w, h = 30, 14
        elif kind == "lantern":
            w, h = 6, 4
        else:
            w, h = (v * 0.85 for v in meta_cache[kind]["footprint_px"])
        pad = 6
        x0, x1 = p["pos"][0] - w / 2 - pad, p["pos"][0] + w / 2 + pad
        y0, y1 = p["pos"][1] - h / 2 - pad, p["pos"][1] + h / 2 + pad
        for cy in range(max(0, int(y0 // NAV)), min(gh, int(y1 // NAV) + 1)):
            for cx in range(max(0, int(x0 // NAV)), min(gw, int(x1 // NAV) + 1)):
                if x0 < (cx + 0.5) * NAV < x1 and y0 < (cy + 0.5) * NAV < y1:
                    grid[cy, cx] = True
    return [[int(x), int(y)] for y, x in zip(*np.nonzero(grid))]


MINI = 2      # minimap: pixels per tile


def build_minimap(base, props):
    """The island drawn like an ink-and-wash map: Wit's notebook reveals it piece by piece."""
    colors = {"grass": (156, 170, 112), "dirt": (176, 142, 96), "water": (110, 150, 170), "sand": (222, 204, 150), "sea": (96, 132, 158)}
    img = np.zeros((H * MINI, W * MINI, 3), np.uint8)
    for ty in range(H):
        for tx in range(W):
            c4 = [base[ty, tx], base[ty, tx + 1], base[ty + 1, tx], base[ty + 1, tx + 1]]
            t = max(set(c4), key=c4.count)
            img[ty * MINI:(ty + 1) * MINI, tx * MINI:(tx + 1) * MINI] = colors[TERRAINS[t]]
    for p in props:
        x, y = int(p["pos"][0] / T * MINI), int(p["pos"][1] / T * MINI)
        if not (0 <= x < W * MINI and 0 <= y < H * MINI):
            continue
        if p["type"] in TREES:
            img[y, x] = (96, 118, 74)
        elif p["type"] in ("house_a", "house_b", "lighthouse", "barracks", "hull_hut", "hull_hut_b", "ziemianka", "castle", "tower_small"):
            img[max(0, y - 2):y + 2, max(0, x - 2):x + 2] = (110, 70, 48)
        elif p["type"].startswith("wall"):
            img[y, x] = (90, 88, 92)
        elif p["type"].startswith("menhir"):
            img[y, x] = (80, 84, 96)
    Image.fromarray(img).save(os.path.join(GAME, "assets/ui/minimap.png"))


def build_map(meta):
    for s in meta["sets"]:
        SET_OF[(TID[s["a"]], TID[s["b"]])] = s["row"]
    base, high, flats = terrain_grids()
    rnd = random.Random(42)
    corners4 = lambda g, tx, ty: (g[ty, tx], g[ty, tx + 1], g[ty + 1, tx], g[ty + 1, tx + 1])
    tiles = [[tile_for(corners4(base, tx, ty), rnd, meta["variants"]) for tx in range(W)] for ty in range(H)]
    tide_tiles = []
    for ty in range(H):
        for tx in range(W):
            hc = corners4(high, tx, ty)
            if hc != corners4(base, tx, ty):
                tide_tiles.append([tx, ty] + tile_for(hc, rnd, meta["variants"]))
    solid_t = (TID["water"], TID["sea"])
    solid_quads, tide_cells = [], []
    for ty in range(H):
        for tx in range(W):
            for dx, dy in [(0, 0), (1, 0), (0, 1), (1, 1)]:
                q = [tx * T + dx * 16, ty * T + dy * 16]
                if base[ty + dy, tx + dx] in solid_t:
                    solid_quads.append(q)
                elif high[ty + dy, tx + dx] in solid_t:
                    tide_cells.append([q[0] // NAV, q[1] // NAV])

    def terrain_at(x, y):
        """All 4 corners of the tile under (x, y) tile coords."""
        tx, ty = int(x), int(y)
        if not (0 <= tx < W and 0 <= ty < H):
            return set()
        return set(corners4(base, tx, ty))

    props, used = [], []

    def free(x, y, r):
        return all((x - ux) ** 2 + (y - uy) ** 2 >= (r + ur) ** 2 for ux, uy, ur in used)

    def add(kind, tx, ty, r=0.8, force=False):
        if force or free(tx, ty, r):
            props.append({"type": kind, "pos": [round(tx * T), round(ty * T)]})
            used.append((tx, ty, r))
            return True
        return False

    # ---------------- places used by NPC schedules
    spot_tiles = {
        "campfire": (21.2, 10.0),
        "fire_l": (19.9, 10.1), "fire_r": (22.5, 10.1), "fire_f": (21.2, 11.0), "fire_b": (20.6, 9.2),
        "ilma_post": (17.6, 9.6), "ilma_bed": (16.4, 11.3),
        "brog_work": (24.4, 9.8), "brog_bed": (27.8, 10.7),
        "kostek_post": (13.4, 9.5), "kostek_bed": (11.6, 10.9),
        "waclaw_bed": (23.6, 11.5), "plaza_s": (20.0, 11.8), "road_w": (11.0, round(road_y(11.0), 2)),
        "road_e": (29.0, round(road_y(29.0), 2)), "plaza_n": (18.6, 7.9),
        "pond_n": (29.8, 17.4), "marta_post": (18.8, 11.4), "marta_bed": (15.0, 11.6),
        # Zatoka Wraków
        "bay_fire": (59.6, 30.4), "bay_fire_l": (58.4, 30.5), "bay_fire_r": (60.9, 30.6), "bay_fire_f": (59.6, 31.5),
        "jagna_post": (58.4, 28.4), "jagna_bed": (57.4, 28.6),
        "teo_work": (61.8, 31.6), "teo_bed": (59.4, 35.0),
        "mila_post": (61.0, 27.6), "mila_bed": (56.0, 32.6), "bay_road": (56.6, 25.4), "bay_shore": (61.8, 34.2),
        # Wieża Odpływu (fortress yard)
        "fort_fire": (9.4, 42.6), "fort_fire_l": (8.2, 42.7), "fort_fire_r": (10.6, 42.8), "fort_fire_f": (9.4, 43.6),
        "kamien_gate": (8.0, 33.6), "kamien_bed": (12.6, 42.8),
        "door_karczma_out": (26.2, 9.9), "door_wieza_out": (6.0, 42.4),
        # Kamienne Kręgi (Lud Mgieł)
        "kleszcz_work": (55.4, 30.6), "kleszcz_bed": (53.8, 32.2),
        "mgla_fire": (60.0, 9.6), "oskolm_post": (60.0, 8.3), "oskolm_bed": (55.4, 8.6),
        "tarn_a": (57.4, 14.8), "tarn_b": (63.6, 14.4), "tarn_c": (64.6, 10.4), "tarn_bed": (65.2, 8.4),
        "ivi_post": (62.6, 7.6), "ivi_bed": (55.4, 14.8),
        "mgla_fire_l": (58.8, 9.8), "mgla_fire_r": (61.2, 9.9), "mgla_fire_f": (60.0, 10.8),
        "mist_1": (64.2, 12.6), "mist_2": (67.8, 11.0), "mist_3": (70.6, 7.8), "mist_4": (73.2, 4.6), "mist_end": (73.8, 5.4),
        # chapter II: night patrol, the tide song, the sunken stairs
        "golebnik": (30.6, 9.6), "kregi_out": (58.8, 15.9), "lodka_brzeg": (9.0, 45.4), "ord_post": (48.7, 31.2),
        "patrol_1": (15.0, 45.6), "patrol_2": (8.0, 45.9), "patrol_3": (2.6, 46.6),
        "piesn_1": (35.5, 47.4), "piesn_2": (8.8, 46.2), "piesn_3": (66.0, 32.3), "schody": (52.6, 46.4),
        "defense_a": (7.4, 47.0), "defense_b": (8.6, 48.2), "defense_c": (9.8, 47.2), "defense_d": (6.8, 48.6), "defense_e": (10.4, 48.8),
    }
    spots = {k: [round(v[0] * T), round(v[1] * T)] for k, v in spot_tiles.items()}
    npcs = [{"id": "ilma", "pos": spots["ilma_post"]}, {"id": "kostek", "pos": spots["kostek_post"]},
            {"id": "brog", "pos": spots["brog_work"]}, {"id": "waclaw", "pos": spots["plaza_s"]},
            {"id": "marta", "pos": spots["pond_n"]}, {"id": "jagna", "pos": spots["jagna_post"]},
            {"id": "teo", "pos": spots["teo_work"]}, {"id": "mila", "pos": spots["mila_post"]},
            {"id": "kamien", "pos": spots["kamien_gate"]},
            {"id": "halbor", "pos": spots["fort_fire_l"]}, {"id": "bodo", "pos": spots["fort_fire_r"]},
            {"id": "kleszcz", "pos": spots["kleszcz_work"]},
            {"id": "oskolm", "pos": spots["oskolm_post"]}, {"id": "tarn", "pos": spots["tarn_a"]}, {"id": "ivi", "pos": spots["ivi_post"]},
            {"id": "lucek", "pos": spots["golebnik"]}, {"id": "ord", "pos": spots["ord_post"]}]          # Lucek lives in the tavern; outside only at dawn in chapter III
    for n in npcs:
        n["facing"] = "down"

    enemy_tiles = [
        ((33, 9.5), "przystan"), ((36.5, 11), "przystan"), ((8, 21), "przystan"), ((12.5, 22.5), "przystan"),
        ((24.0, 21.5), "przystan"), ((34.5, 17.0), "przystan"),
        ((19.5, 46.8), "lachy"), ((29.5, 47.0), "lachy"), ((44.0, 45.2), "lachy"), ((49.5, 47.0), "lachy"),
        ((34.2, 45.0), "wrak"), ((38.6, 47.6), "wrak"),
        ((47.0, 18.0), "las"), ((45.5, 8.5), "las"), ((72.5, 17.5), "las"),
    ]
    enemies = [{"type": "topielec", "pos": [round(x * T), round(y * T)], "tag": tag} for (x, y), tag in enemy_tiles]
    enemies[4]["loot_extra"] = {"siec_marty": 1, "obraczka_josta": 1}          # the one tangled in Marta's net
    enemies.append({"type": "topielec_kapitan", "pos": [round(44.2 * T), round(47.6 * T)], "tag": "wrak_krolewski"})
    # rock crabs: out on the flats and beaches at low tide, in groups
    for gx, gy in [(26.5, 44.2), (40.0, 46.6), (46.5, 44.0), (57.5, 41.2), (13.6, 47.6)]:
        for k, (dx, dy) in enumerate([(0, 0), (1.1, 0.5), (-0.9, 0.7)]):
            enemies.append({"type": "krab", "pos": [round((gx + dx) * T), round((gy + dy) * T)], "tag": "kraby"})
    # chapter II: drowned in old royal armour come out of the sea at night (the sunken stairs, the Przystań beach)
    for x, y in [(50.4, 45.6), (48.4, 44.8), (54.0, 45.0), (28.0, 41.6)]:
        enemies.append({"type": "topielec_zbrojny", "pos": [round(x * T), round(y * T)], "tag": "zbrojni"})
    # the drowned walk out of the sea at night
    for x, y in [(20.5, 41.0), (33.0, 41.5), (45.0, 41.0), (52.5, 38.5), (30.0, 30.5), (11.5, 27.0)]:
        enemies.append({"type": "topielec_noc", "pos": [round(x * T), round(y * T)], "tag": "noc"})
    birds = [[round(x * T), round(y * T)] for x, y in [(21.0, 41.6), (21.8, 42.0), (22.4, 41.4), (36.0, 41.2), (36.7, 41.6),
                                                          (49.0, 41.4), (49.6, 41.9), (50.2, 41.3), (63.0, 37.2), (63.6, 37.8)]]

    pickups = [{"id": "p_napar_staw", "item": "napar_z_mchu", "amount": 1, "pos": [27.0, 17.6]},
               {"id": "p_bursztyn_las", "item": "bursztyn", "amount": 15, "pos": [5.5, 7.5]},
               {"id": "p_ryby_beczki", "item": "suszona_ryba", "amount": 2, "pos": [10.9, 9.5]},
               {"id": "p_esencja_las", "item": "esencja_plywow", "amount": 1, "pos": [36.5, 4.6]},
               {"id": "p_bursztyn_2", "item": "bursztyn", "amount": 10, "pos": [1.6, 22.0]},
               {"id": "p_bursztyn_3", "item": "bursztyn", "amount": 12, "pos": [19.5, 23.6]},
               {"id": "p_bursztyn_4", "item": "bursztyn", "amount": 8, "pos": [33.5, 6.0]},
               {"id": "p_ziele_1", "item": "ziele_mgly", "amount": 1, "pos": [7.2, 4.2]},
               {"id": "p_ziele_2", "item": "ziele_mgly", "amount": 1, "pos": [22.5, 27.0]},
               {"id": "p_ziele_3", "item": "ziele_mgly", "amount": 1, "pos": [38.2, 19.5]},
               {"id": "p_ziele_4", "item": "ziele_mgly", "amount": 1, "pos": [16.0, 18.5]},
               {"id": "p_ziele_5", "item": "ziele_mgly", "amount": 1, "pos": [29.5, 3.8]},
               {"id": "p_ziele_6", "item": "ziele_mgly", "amount": 1, "pos": [52.0, 6.5]},
               {"id": "p_ziele_7", "item": "ziele_mgly", "amount": 1, "pos": [68.0, 4.0]},
               {"id": "p_ziele_8", "item": "ziele_mgly", "amount": 1, "pos": [44.5, 30.0]},
               # amber washes ashore – best found at low tide
               {"id": "p_b_lachy_1", "item": "bursztyn", "amount": 6, "pos": [25.6, 46.5]},
               {"id": "p_b_lachy_2", "item": "bursztyn", "amount": 9, "pos": [31.0, 47.6]},
               {"id": "p_b_lachy_3", "item": "bursztyn", "amount": 7, "pos": [41.5, 45.6]},
               {"id": "p_b_lachy_4", "item": "bursztyn", "amount": 12, "pos": [50.5, 46.4]},
               {"id": "p_b_plaza_1", "item": "bursztyn", "amount": 5, "pos": [55.5, 41.6]},
               {"id": "p_b_plaza_2", "item": "bursztyn", "amount": 4, "pos": [66.0, 39.5]},
               # Ivi's singing stones, hidden in the misty forest
               {"id": "p_kamien_1", "item": "spiewajacy_kamien", "amount": 1, "pos": [45.6, 4.4]},
               {"id": "p_kamien_2", "item": "spiewajacy_kamien", "amount": 1, "pos": [71.8, 15.6]},
               {"id": "p_kamien_3", "item": "spiewajacy_kamien", "amount": 1, "pos": [50.4, 10.2]}]
    for pk in pickups:
        pk["pos"] = [round(pk["pos"][0] * T), round(pk["pos"][1] * T)]
    containers = [
        {"id": "c_skrzynia_chata", "kind": "chest", "label": "Skrzynia", "pos": [28.3, 5.3],
         "loot": {"suszona_ryba": 3, "napar_z_mchu": 1, "bursztyn": 20}},
        {"id": "c_cialo_poszukiwacza", "kind": "body", "label": "Martwy poszukiwacz", "pos": [3.2, 9.8],
         "loot": {"kartka_z_dziennika": 1, "klucz_poszukiwacza": 1, "bursztyn": 7}},
        {"id": "c_skrytka_sosny", "kind": "chest", "label": "Skrytka pod sosnami", "pos": [37.6, 23.0],
         "requires": "klucz_poszukiwacza", "loot": {"pierscien_mgly": 1, "esencja_plywow": 1, "bursztyn": 30}},
        {"id": "c_szczupak", "kind": "chest", "label": "Skrzynia z „Szczupaka”", "pos": [36.6, 47.4],
         "loot": {"kufer_kapitana": 1, "napar_z_mchu": 2, "bursztyn": 15}},
        {"id": "c_skrzynia_las", "kind": "chest", "label": "Porzucona skrzynia", "pos": [66.5, 7.2],
         "loot": {"esencja_plywow": 1, "topor_wrakarza": 1, "bursztyn": 25}},
        {"id": "c_cialo_orda", "kind": "body_guard", "label": "Martwy kusznik", "pos": [51.0, 47.6],
         "loot": {"medalion_orda": 1, "bursztyn": 12}},
        {"id": "c_beczka_studnia", "kind": "hidden", "label": "beczka przy studni", "pos": [21.4, 8.4], "flag": "golebie_lucek",
         "loot": {"list_do_s": 1, "grog": 1}},
        {"id": "c_wieloryb", "kind": "hidden", "label": "żebra wieloryba", "verb": "Wyłam", "work": 2.5, "pos": [23.6, 47.0],
         "loot": {"zebro_wieloryba": 3}},
        {"id": "c_czapla_zagiel", "kind": "hidden", "label": "żagiel „Białej Czapli”", "verb": "Odetnij", "work": 2.0,
         "pos": [44.0, 47.9], "chapter": 2, "loot": {"zagiel_czapli": 1}},
        {"id": "c_krolewski_wrak", "kind": "chest", "label": "Skrzynia z pieczęcią", "pos": [46.6, 47.6], "chapter": 2,
         "loot": {"pieczec_seweryna": 1, "bursztyn": 60, "esencja_plywow": 1}},
        # chapter V: the Lud Mgieł's part of the Key – in Oskolm's hut, or left on the Old Stone if he walked into the mist
        {"id": "c_ziemianka_oskolma", "kind": "hidden", "label": "ziemianka Oskolma", "pos": [54.6, 8.5],
         "owner": "oskolm", "faction": "mgla", "watch": 260, "flag": "fleet_here&!oskolm_gone&!kamien_piesni_given",
         "loot": {"kamien_piesni": 1}},
        # the chancellor's chest from the burnt flagship, if nobody opened it there
        {"id": "c_kufer_fala", "kind": "chest", "label": "Skrzynia kanclerza", "pos": [24.4, 43.8], "flag": "kufer_fala",
         "loot": {"rozkaz_mistrz": 1, "bursztyn": 60}},
        {"id": "c_stary_kamien", "kind": "hidden", "label": "Stary Kamień", "verb": "Obejrzyj", "pos": [73.8, 5.9],
         "flag": "fleet_here&oskolm_gone", "loot": {"kamien_piesni": 1}}]
    for c in containers:
        c["pos"] = [round(c["pos"][0] * T), round(c["pos"][1] * T)]
    player = [round(25.0 * T), round(42.4 * T)]           # prologue: on Łachy at dawn

    keep_clear = [(25.0, 42.4, 2.0)] + [(v[0], v[1], 1.0) for v in spot_tiles.values()] \
        + [(e["pos"][0] / T, e["pos"][1] / T, 1.8) for e in enemies] + [(p["pos"][0] / T, p["pos"][1] / T, 1.0) for p in pickups] \
        + [(c["pos"][0] / T, c["pos"][1] / T, 1.2) for c in containers]

    # ---------------- Przystań
    add("campfire", 21.2, 10.0, 0.8, True)
    add("alchemy_table", 16.3, 9.9, 0.7, True)
    add("lantern", 15.9, 8.6, 0.4, True)
    add("lantern", 24.6, 8.4, 0.4, True)
    add("lantern", 21.6, 13.0, 0.4, True)
    add("house_a", 14.2, 7.2, 2.2, True)
    add("house_b", 26.2, 7.4, 2.4, True)
    add("well", 20, 7.6, 1.2, True)
    add("barrel", 21.4, 7.9, 0.4, True)                       # the letter drop (chapter III)
    add("dovecote", 30.6, 8.7, 0.6, True)
    add("barrel", 11.6, 8.6, 0.5, True); add("barrel", 12.2, 9.0, 0.5, True)
    add("crate", 16.9, 8.9, 0.5, True); add("bucket", 21.4, 8.6, 0.4, True)
    add("crate", 28.8, 9.4, 0.5, True); add("barrel", 29.4, 8.9, 0.5, True)
    for x in range(5, 11):
        add("fence", x + 0.5, 12.0, 0.5, True)
    for x in range(25, 31):
        add("fence", x + 0.5, 12.4, 0.5, True)
    for dx, dy in [(-1.3, -0.5), (1.3, -0.6), (0.0, -1.5)]:      # "pod trzema sosnami za stawem"
        add("pine_1", 37.6 + dx, 23.0 + dy, 0.6, True)

    # ---------------- Wieża Odpływu (Strażnicy Grobli) on the south-west cape
    for x in (4, 6, 10, 12, 14):
        add("wall", x, 35.0, 0.9, True)
    add("wall_gate", 8, 35.0, 0.9, True)
    for x in (4, 6, 10, 12, 14):
        add("wall", x, 45.0, 0.9, True)
    for y in (36.5, 38.5, 40.5, 42.5, 44.0):
        add("wall_v", 3.0, y, 0.9, True)
        add("wall_v", 15.0, y, 0.9, True)
    add("tower_small", 3.0, 35.0, 1.4, True)
    add("tower_small", 15.0, 35.0, 1.4, True)
    add("lighthouse", 6.0, 40.4, 2.0, True)
    add("barracks", 11.8, 39.4, 2.2, True)
    add("campfire", 9.4, 42.6, 0.8, True)
    add("lantern", 7.0, 36.4, 0.4, True); add("lantern", 10.8, 36.4, 0.4, True)
    add("barrel", 13.8, 41.6, 0.4, True); add("crate", 13.6, 43.2, 0.5, True); add("crate", 4.4, 43.6, 0.5, True)
    for i in range(8):                                  # the Grobla: a stone causeway disappearing under the sea
        props.append({"type": "grobla", "pos": [round(8.0 * T), round((46.3 + i * 1.25) * T)], "alpha": max(0.25, 1.0 - max(0, i - 2) * 0.16)})
    doors = []

    def door_in_front(kind, tx, ty, door_id, label, target, guard=""):
        fp = json.load(open(os.path.join(GAME, "assets/sprites/props", kind + ".json")))["footprint_px"]
        doors.append({"id": door_id, "label": label, "target": target, "spawn": "entrance", "guard": guard,
                      "pos": [round(tx * T), round(ty * T + fp[1] * 0.85 / 2 + 10)]})

    door_in_front("lighthouse", 6.0, 40.4, "door_wieza", "Wieża Odpływu", "wieza", guard="kamien")
    door_in_front("house_b", 26.2, 7.4, "door_karczma", "Karczma „Pod Mokrym Wiosłem”", "karczma")
    # chapter IV: the Deep under the island – under the last stair at low tide, and the passage under the Circles
    doors.append({"id": "door_glebia", "label": "Głębia", "verb": "Zejdź", "target": "glebia", "spawn": "entrance",
                  "pos": [round(52.6 * T), round(47.3 * T)], "show_if": [["chapter", 4], ["!quest", "zejscie", "none"]],
                  "enter_if": [["low_tide"]],
                  "closed_text": "Woda stoi nad ostatnim stopniem. Drzwi pod schodami odsłoni dopiero odpływ."})
    doors.append({"id": "door_kregi_glebia", "label": "Przejście do Głębi", "verb": "Zejdź", "target": "glebia",
                  "spawn": "passage", "pos": [round(58.8 * T), round(14.9 * T)], "show_if": [["flag", "glebia_passage"]]})

    # ---------------- Kamienne Kręgi (Lud Mgieł)
    add("campfire", 60.0, 9.6, 0.8, True)
    for i in range(9):                                   # the stone circle
        a = i / 9 * 6.283 + 0.35
        add("menhir" if i % 2 == 0 else "menhir_b", 60.0 + 3.6 * math.cos(a), 9.4 + 2.7 * math.sin(a), 0.5, True)
    add("ziemianka", 54.6, 7.2, 1.6, True)
    # Oskolm's reef map on a drying rack by his hut ("Kradzież map"); gone once taken or hidden
    if add("skin_map", 52.6, 8.4, 0.7, True):
        props[-1].update({"station": "mapa_raf", "entry": "start", "verb": "Obejrzyj", "flag": "!mapa_raf_gone"})
    add("ziemianka", 65.8, 6.6, 1.6, True)
    add("ziemianka", 56.4, 12.6, 1.6, True)
    add("bone_arch", 58.8, 14.4, 0.6, True)
    for k in (1, 2, 3, 4):                               # Ścieżka Mgły: stones leading to the Old Stone
        x, y = spot_tiles["mist_%d" % k]
        add("menhir_b", x + 0.9, y - 0.4, 0.5, True)
    add("menhir", 74.4, 4.0, 0.6, True)

    # ---------------- Chapter II: the royal wreck "Biała Czapla" (hidden until the chapter starts)
    props.append({"type": "wreck_royal", "pos": [round(45.6 * T), round(46.2 * T)], "chapter": 2})
    props.append({"type": "royal_flag", "pos": [round(43.6 * T), round(46.9 * T)], "chapter": 2})
    # the four old tide Signs (carved by the Lud Mgieł long before the Crown came)
    for sid, x, y in [("znak_wieza", 5.2, 45.8), ("znak_zatoka", 61.3, 30.4), ("znak_las", 73.6, 15.0), ("znak_lachy", 31.0, 48.6)]:
        props.append({"type": "tide_sign", "pos": [round(x * T), round(y * T)], "station": sid, "entry": sid, "verb": "Obejrzyj"})
    props.append({"type": "whale_bones", "pos": [round(23.6 * T), round(46.0 * T)]})
    props.append({"type": "stone_stairs", "pos": [round(52.6 * T), round(47.7 * T)], "tide": True})
    props.append({"type": "bone_boat", "pos": [round(62.6 * T), round(34.6 * T)], "flag": "boat_built"})
    # chapter V: a muffled rowing boat at the head of the Grobla for "Ogień na flagowcu"
    props.append({"type": "lodka", "pos": [round(10.0 * T), round(46.4 * T)], "flag": "ogien_boat",
                  "station": "lodka", "entry": "start", "verb": "Wsiądź"})
    # chapter V: the royal fleet at anchor beyond the reefs; the flagship burns if Wit sets it on fire
    for x, y in [(33.0, 53.4), (58.5, 53.7), (69.0, 53.2)]:
        props.append({"type": "royal_ship", "pos": [round(x * T), round(y * T)], "flag": "fleet_here"})
    props.append({"type": "royal_flagship", "pos": [round(46.5 * T), round(53.9 * T)], "flag": "fleet_here&!flagship_burned"})
    props.append({"type": "royal_flagship_burnt", "pos": [round(46.5 * T), round(53.9 * T)], "flag": "flagship_burned"})
    used.append((45.6, 46.2, 2.4))

    # ---------------- Zatoka Wraków
    add("anvil", 55.4, 29.5, 0.6, True)
    add("campfire", 59.6, 30.4, 0.8, True)
    add("lantern", 57.6, 31.4, 0.4, True)
    add("lantern", 61.6, 28.8, 0.4, True)
    add("hull_hut", 56.6, 27.2, 1.6, True)
    add("hull_hut", 58.2, 34.0, 1.6, True)
    add("hull_hut_b", 62.4, 25.2, 1.2, True)
    for i in range(5):                                   # neighbours share a post; the planks can be walked (see BRIDGES)
        add("pier", (2020 + 41 * i) / T, 1044 / T, 0.4, True)
    add("rowboat", 65.2, 34.0, 0.5, True); add("rowboat", 67.4, 30.2, 0.5, True); add("rowboat", 54.6, 38.6, 0.5, True)
    add("net_rack", 61.0, 35.2, 0.7, True); add("net_rack", 60.4, 24.4, 0.7, True)
    add("mast_flag", 55.4, 24.6, 0.4, True); add("mast_flag", 55.2, 34.6, 0.4, True)
    add("barrel", 57.9, 29.4, 0.4, True); add("barrel", 58.4, 29.8, 0.4, True); add("crate", 61.9, 26.6, 0.5, True)
    add("crate", 56.8, 30.2, 0.5, True)

    # ---------------- Łachy: the wreck of "Szczupak" and the beach
    add("wreck", 36.0, 46.2, 2.2, True)
    used.extend(keep_clear)
    for _ in range(400):
        x, y = rnd.uniform(1, W - 2), rnd.uniform(38, H - 2)
        if terrain_at(x, y) == {TID["sand"]} and not is_flats(x, y):
            if len([p for p in props if p["type"] in ("driftwood", "rock_a", "rock_c")]) < 28:
                add(rnd.choice(["driftwood", "driftwood", "rock_a", "rock_c"]), x, y, 0.7)

    # ---------------- forests
    def blocked(x, y):
        if terrain_at(x, y) != {TID["grass"]}:
            return True
        if any(seg_dist(x, y, *pts[i], *pts[i + 1]) < r + 1.3 for pts, r in ROADS for i in range(len(pts) - 1)):
            return True
        if 9 <= x <= 31 and 3.5 <= y <= 12.5:          # Przystań village
            return True
        if 1.5 <= x <= 16.5 and 32 <= y <= 46.5:        # fortress
            return True
        if in_ellipse(x, y, 60.0, 9.6, 7.5, 5.8):       # clearing of Kamienne Kręgi
            return True
        if any(seg_dist(x, y, *spot_tiles["mist_%d" % k], *spot_tiles["mist_%d" % (k + 1)]) < 1.4 for k in (1, 2, 3)):
            return True                                  # keep Ścieżka Mgły walkable
        if 52.5 <= x <= 66 and 21.5 <= y <= 38:         # Zatoka Wraków
            return True
        if in_ellipse(x, y, 31, 21.5, 7.2, 4.6):
            return True
        if abs(x - 20) < 2.2 and 9 <= y <= road_y(20):
            return True
        return False

    def density(x, y):     # thicker forest in the north-east (edge of the Misty Forest)
        return 0.45 + 0.35 * math.sin(x / 7.0) * math.cos(y / 6.0) + (0.25 if x > 40 and y < 22 else 0.0)

    tree_types = ["tree_round_1", "tree_round_2", "tree_round_3", "pine_1"]
    for _ in range(9000):
        x, y = rnd.uniform(0, W), rnd.uniform(0, H)
        if blocked(x, y) or rnd.random() > density(x, y):
            continue
        if y < 2.6 or x < 1.8:                            # map edge: dense border
            add(rnd.choice(tree_types), x, y, 1.1)
        else:
            add(rnd.choice(tree_types + ["pine_1"] if x > 40 else tree_types), x, y, 1.35)
    for kind, n, r in [("bush", 260, 0.6), ("rock", 90, 0.5)]:
        placed = 0
        for _ in range(8000):
            if placed >= n:
                break
            x, y = rnd.uniform(1, W - 1), rnd.uniform(1, H - 1)
            if blocked(x, y):
                continue
            k = {"bush": rnd.choice(["bush_1", "bush_2"]), "rock": rnd.choice(["rock_a", "rock_c", "rock_e"])}[kind]
            if add(k, x, y, r):
                placed += 1
    for x, y in [(25.8, 20.2), (36.4, 22.6), (27.5, 24.4)]:
        add(rnd.choice(["rock_a", "rock_c"]), x, y, 0.4, True)

    bridge_cells, bridge_walls, solid_quads = bridges(solid_quads)
    solid = nav_solid(props, solid_quads)
    build_minimap(base, props)
    # everyone who sleeps under the open sky has a bedroll there ("bed": the spot of the schedule, see npc.gd)
    for kind, owners in [("poslanie", "ilma brog kostek waclaw marta"), ("poslanie_zatoka", "jagna teo mila kleszcz"),
                         ("poslanie_wieza", "kamien"), ("poslanie_mgla", "oskolm tarn ivi")]:
        for who in owners.split():
            x, y = spots[who + "_bed"]
            props.append({"type": kind, "pos": [x - 19 if who == "jagna" else x, y], "bed": who + "_bed", "walk": True})   # (barrels)
    regions = [{"name": n, "rect": [r[0] * T, r[1] * T, r[2] * T, r[3] * T]} for n, r in REGIONS]
    os.makedirs(os.path.join(GAME, "data"), exist_ok=True)
    json.dump({"size": [W, H], "tile_size": T, "tiles": tiles, "tide_tiles": tide_tiles, "tide_cells": tide_cells,
               "nav_cell": NAV, "nav_solid": solid, "spots": spots, "regions": regions,
               "props": props, "npcs": npcs, "enemies": enemies, "pickups": pickups, "containers": containers, "doors": doors,
               "birds": birds, "bridge_cells": bridge_cells, "bridge_walls": bridge_walls,
               "player": player}, open(os.path.join(GAME, "data/map.json"), "w"))
    print("map: %dx%d tiles, %d props, %d tide tiles, %d tide cells" % (W, H, len(props), len(tide_tiles), len(tide_cells)))


meta = build_atlas()
build_fx_ui()
build_flame()
build_birds()
build_map(meta)
