"""Interiors: tile atlas (floors, walls) + room layouts (furniture, NPCs, owned chests, exits).

Outputs:
  assets/tiles/interior.png        8x3 atlas of 32 px tiles
  data/interiors/<id>.json         one file per room (built into scenes/interiors/<id>.tscn by Godot)

Run: python3 make_interiors.py   (after the props were rendered – reads their footprints)
"""
import json, os, random
import numpy as np
from PIL import Image

GAME = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
T = 32
NAV = 16


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.uint8)


# ------------------------------------------------------------------ tiles
def wood_floor(v):
    rnd = random.Random(10 + v)
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#7a5536")
    for row in range(4):
        y0 = row * 8
        shade = rgb("#835c3b") if (row + v) % 2 else rgb("#76512f")
        img[y0:y0 + 8] = shade
        img[y0 + 7] = rgb("#4f3420")                      # seam
        cut = (rnd.randint(4, 28) + row * 11 + v * 5) % 32
        img[y0:y0 + 7, cut] = rgb("#5a3b24")              # plank end
        if rnd.random() < 0.5:
            kx = rnd.randint(2, 29)
            img[y0 + 3, kx:kx + 2] = rgb("#5f3f26")      # knot
    return img


def stone_floor(v):
    rnd = random.Random(20 + v)
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#6d6c70")
    for (x0, y0, w, h) in [(0, 0, 16, 12), (16, 0, 16, 16), (0, 12, 10, 20), (10, 12, 6, 10), (16, 16, 16, 16), (10, 22, 6, 10)]:
        c = rgb("#7a797e") if rnd.random() < 0.5 else rgb("#666569")
        img[y0:y0 + h, x0:x0 + w] = c
        img[y0 + h - 1, x0:x0 + w] = rgb("#47464a")
        img[y0:y0 + h, x0 + w - 1] = rgb("#47464a")
    for _ in range(3 + v):
        x, y = rnd.randint(1, 30), rnd.randint(1, 30)
        img[y, x] = rgb("#5a595d")
    return img


def wall_top():
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#211a17")
    img[-2:] = rgb("#3a2f29")
    return img


def wall_face(kind, half):
    img = np.zeros((T, T, 3), np.uint8)
    if kind == "wood":
        img[:] = rgb("#5e3f27")
        for x in range(0, T, 8):
            img[:, x] = rgb("#47301d")
            img[:, x + 1] = rgb("#6b4a2f")
        if half == 0:
            img[0:5] = rgb("#3b2718")                        # beam under the ceiling
            img[5] = rgb("#2b1c12")
        else:
            img[-6:] = rgb("#3f2a1a")                        # skirting board
            img[-7] = rgb("#6b4a2f")
    else:
        img[:] = rgb("#5d5c61")
        for row in range(4):
            y0 = row * 8
            off = 0 if row % 2 else 8
            img[y0 + 7] = rgb("#3e3d42")
            for x in range(off, T, 16):
                img[y0:y0 + 8, x] = rgb("#3e3d42")
            img[y0, :] = rgb("#6c6b70")
        if half == 1:
            img[-4:] = rgb("#46454a")
    return img


def deep_floor(v):
    """Wet stone slabs of the sunken city: dark blue-grey, algae, puddles."""
    rnd = random.Random(40 + v)
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#3b474c")
    for (x0, y0, w, h) in [(0, 0, 20, 14), (20, 0, 12, 14), (0, 14, 12, 18), (12, 14, 20, 18)]:
        c = rgb("#435156") if rnd.random() < 0.5 else rgb("#37444a")
        img[y0:y0 + h, x0:x0 + w] = c
        img[y0 + h - 1, x0:x0 + w] = rgb("#252f33")
        img[y0:y0 + h, x0 + w - 1] = rgb("#252f33")
    for _ in range(4 + v * 2):
        x, y = rnd.randint(1, 29), rnd.randint(1, 29)
        img[y:y + 2, x:x + 2] = rgb("#3d6553")                # algae
    if v % 2 == 0:
        x, y = rnd.randint(4, 20), rnd.randint(4, 20)
        img[y:y + 3, x:x + 7] = rgb("#4f6f7a")                # puddle
        img[y, x + 1:x + 5] = rgb("#6d8f99")
    return img


def deep_face(half):
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#3a4a50")
    for row in range(4):
        y0 = row * 8
        off = 0 if row % 2 else 10
        img[y0 + 7] = rgb("#26333a")
        for x in range(off, T, 20):
            img[y0:y0 + 8, x] = rgb("#26333a")
        img[y0, :] = rgb("#47595f")
    if half == 0:
        for x in (5, 17, 27):                                  # old carvings: waves
            img[10:12, x:x + 4] = rgb("#5f8f96")
            img[12, x + 1:x + 3] = rgb("#5f8f96")
    else:
        img[-5:] = rgb("#2f4a45")                             # wet, green base
        img[-6, ::3] = rgb("#3d6553")
    return img


def deep_water():
    img = np.zeros((T, T, 3), np.uint8)
    img[:] = rgb("#16323b")
    rnd = random.Random(77)
    for _ in range(5):
        x, y = rnd.randint(2, 24), rnd.randint(2, 28)
        img[y, x:x + 6] = rgb("#2b5562")
    return img


def deep_steps():
    img = deep_floor(1)
    for i in range(4):
        img[i * 8:i * 8 + 7, 2:30] = rgb("#56666b") if i % 2 else rgb("#4c5c61")
        img[i * 8 + 7, 2:30] = rgb("#252f33")
    return img


def door_mat(kind):
    img = wood_floor(0) if kind == "wood" else stone_floor(0)
    img[6:26, 3:29] = rgb("#7b2e2a")
    img[8:24, 5:27] = rgb("#963a33")
    return img


def build_atlas():
    atlas = np.zeros((3 * T, 8 * T, 4), np.uint8)

    def put(img, cx, cy):
        atlas[cy * T:(cy + 1) * T, cx * T:(cx + 1) * T, :3] = img
        atlas[cy * T:(cy + 1) * T, cx * T:(cx + 1) * T, 3] = 255

    for v in range(4):
        put(wood_floor(v), v, 0)
        put(stone_floor(v), 4 + v, 0)
    put(wall_top(), 0, 1)
    put(wall_face("wood", 0), 1, 1); put(wall_face("wood", 1), 2, 1)
    put(wall_face("stone", 0), 3, 1); put(wall_face("stone", 1), 4, 1)
    put(door_mat("wood"), 5, 1); put(door_mat("stone"), 6, 1)
    for v in range(4):
        put(deep_floor(v), v, 2)
    put(deep_face(0), 4, 2); put(deep_face(1), 5, 2)
    put(deep_water(), 6, 2); put(deep_steps(), 7, 2)
    Image.fromarray(atlas).save(os.path.join(GAME, "assets/tiles/interior.png"))
    return {"floor": {"wood": [[v, 0] for v in range(4)], "stone": [[4 + v, 0] for v in range(4)],
                      "deep": [[v, 2] for v in range(4)]},
            "wall_top": [0, 1], "face": {"wood": [[1, 1], [2, 1]], "stone": [[3, 1], [4, 1]], "deep": [[4, 2], [5, 2]]},
            "mat": {"wood": [5, 1], "stone": [6, 1], "deep": [7, 2]}, "water": [6, 2],
            "solid": [[0, 1], [1, 1], [2, 1], [3, 1], [4, 1], [4, 2], [5, 2], [6, 2]]}


# ------------------------------------------------------------------ rooms
def footprint(kind):
    return json.load(open(os.path.join(GAME, "assets/sprites/props", kind + ".json")))["footprint_px"]


def room(rid, name, w, h, style, door_x, props, npcs, containers, spots, lights, exit_spawn, private=()):
    tiles = json.load(open(os.path.join(GAME, "assets/tiles/interior.json")))
    rnd = random.Random(sum(map(ord, rid)))
    floor, walls = [], []
    for y in range(h):
        for x in range(w):
            gap = y == h - 1 and door_x <= x <= door_x + 1
            if gap:
                floor.append([x, y] + tiles["mat"][style])
            elif x == 0 or x == w - 1 or y == 0 or y == h - 1:
                walls.append([x, y] + tiles["wall_top"])
            elif y in (1, 2):
                walls.append([x, y] + tiles["face"][style][y - 1])
            else:
                floor.append([x, y] + rnd.choice(tiles["floor"][style]))
    # navigation: walls + furniture with collision
    solid = set()
    for x, y, *_ in walls:
        for dx in (0, 1):
            for dy in (0, 1):
                solid.add((x * 2 + dx, y * 2 + dy))
    out_props = []
    for kind, tx, ty, *rest in props:
        p = {"type": kind, "pos": [round(tx * T), round(ty * T)]}
        if rest and isinstance(rest[0], dict):
            p.update(rest[0])                        # a station: {"station": npc id, "verb": ...}
        if rest and (rest[0] == "walk" or p.get("walk")):
            p["walk"] = True                         # rugs etc. – no collision
        else:
            fw, fh = (v * 0.85 for v in footprint(kind))
            x0, x1 = p["pos"][0] - fw / 2 - 4, p["pos"][0] + fw / 2 + 4
            y0, y1 = p["pos"][1] - fh / 2 - 4, p["pos"][1] + fh / 2 + 4
            for cy in range(int(y0 // NAV), int(y1 // NAV) + 1):
                for cx in range(int(x0 // NAV), int(x1 // NAV) + 1):
                    if x0 < (cx + 0.5) * NAV < x1 and y0 < (cy + 0.5) * NAV < y1:
                        solid.add((cx, cy))
        out_props.append(p)
    for c in containers:
        c["pos"] = [round(c["pos"][0] * T), round(c["pos"][1] * T)]
    data = {
        "id": rid, "name": name, "size": [w, h], "style": style,
        "floor": floor, "walls": walls, "props": out_props,
        "npcs": [{"id": n, "pos": [0, 0]} for n in npcs],
        "containers": containers,
        "spots": {k: [round(v[0] * T), round(v[1] * T)] for k, v in spots.items()},
        "lights": [{"pos": [round(l[0] * T), round(l[1] * T)], "energy": l[2], "scale": l[3]} for l in lights],
        "exit": {"pos": [round((door_x + 1) * T), round((h - 0.5) * T)], "target": "world", "spawn": exit_spawn},
        "nav_cell": NAV, "nav_solid": [list(c) for c in sorted(solid)],
        # private corners: the owner (or their people) chase intruders out; "allow" = faction that may be there
        "private": [{"rect": [round(v * T) for v in z["rect"]], "owner": z["owner"], "faction": z.get("faction", ""),
                     "allow": z.get("allow", ""), "warn": z["warn"]} for z in private],
    }
    os.makedirs(os.path.join(GAME, "data/interiors"), exist_ok=True)
    json.dump(data, open(os.path.join(GAME, "data/interiors", rid + ".json"), "w"), ensure_ascii=False)
    print("interior", rid, w, "x", h, len(out_props), "props")


def dungeon(rid, name, w, h, carve, pools, door_cells, props, npcs, containers, spots, lights, enemies, doors, ambient,
            style="deep", outside="rock"):
    """A cave-like level carved out of rock: rectangles of floor, two rows of wall face wherever the rock
    above is solid, water pools (solid), several doors with conditions, enemies and coloured lights."""
    tiles = json.load(open(os.path.join(GAME, "assets/tiles/interior.json")))
    rnd = random.Random(sum(map(ord, rid)))
    open_, water = set(), set()
    for x0, y0, cw, ch in carve:
        open_.update((x, y) for y in range(y0, y0 + ch) for x in range(x0, x0 + cw))
    for x0, y0, cw, ch in pools:
        water.update((x, y) for y in range(y0, y0 + ch) for x in range(x0, x0 + cw))
    floor, walls = [], []
    for y in range(h):
        for x in range(w):
            if (x, y) in door_cells:
                floor.append([x, y] + tiles["mat"][style])
            elif (x, y) not in open_:
                walls.append([x, y] + (tiles["water"] if outside == "sea" else tiles["wall_top"]))
            elif (x, y - 1) not in open_:
                walls.append([x, y] + tiles["face"][style][0])
            elif (x, y - 2) not in open_ and (x, y - 1) in open_ and (x, y - 2) not in door_cells:
                walls.append([x, y] + tiles["face"][style][1])
            elif (x, y) in water:
                walls.append([x, y] + tiles["water"])
            else:
                floor.append([x, y] + rnd.choice(tiles["floor"][style]))
    solid = set()
    for x, y, *_ in walls:
        for dx in (0, 1):
            for dy in (0, 1):
                solid.add((x * 2 + dx, y * 2 + dy))
    out_props = []
    for kind, tx, ty, *rest in props:
        p = {"type": kind, "pos": [round(tx * T), round(ty * T)]}
        if rest and isinstance(rest[0], dict):
            p.update(rest[0])
        fw, fh = (v * 0.85 for v in footprint(kind))
        x0, x1 = p["pos"][0] - fw / 2 - 4, p["pos"][0] + fw / 2 + 4
        y0, y1 = p["pos"][1] - fh / 2 - 4, p["pos"][1] + fh / 2 + 4
        for cy in range(int(y0 // NAV), int(y1 // NAV) + 1):
            for cx in range(int(x0 // NAV), int(x1 // NAV) + 1):
                if x0 < (cx + 0.5) * NAV < x1 and y0 < (cy + 0.5) * NAV < y1:
                    solid.add((cx, cy))
        out_props.append(p)
    for c in containers:
        c["pos"] = [round(c["pos"][0] * T), round(c["pos"][1] * T)]
    px = lambda v: [round(v[0] * T), round(v[1] * T)]
    data = {
        "id": rid, "name": name, "size": [w, h], "style": style, "ambient": ambient,
        "floor": floor, "walls": walls, "props": out_props,
        "npcs": [{"id": n, "pos": [0, 0]} for n in npcs],
        "containers": containers,
        "enemies": [dict(e, pos=px(e["pos"])) for e in enemies],
        "spots": {k: px(v) for k, v in spots.items()},
        "lights": [{"pos": px(l), "energy": l[2], "scale": l[3], "color": l[4]} for l in lights],
        "doors": [dict(d, pos=px(d["pos"])) for d in doors],
        "nav_cell": NAV, "nav_solid": [list(c) for c in sorted(solid)], "private": [],
    }
    json.dump(data, open(os.path.join(GAME, "data/interiors", rid + ".json"), "w"), ensure_ascii=False)
    print("dungeon", rid, w, "x", h, len(out_props), "props", len(enemies), "enemies")


def build_deep():
    """Głębia – the sunken city under Morwa (chapter IV): the Heart of Tides, its stone guardian,
    the ghost of the Last Builder, a flooded archive. Way in: the stairs on the Łachy at low tide;
    a narrow passage leads up to the Stone Circles."""
    W, H = 36, 30
    col = lambda x, y: ("ruin_column" if round(x + y) % 2 else "ruin_column_b", x, y)
    dungeon("glebia", "Głębia", W, H,
            carve=[(12, 2, 12, 9), (16, 11, 4, 3), (3, 14, 30, 9), (2, 4, 9, 8), (5, 12, 3, 2),
                   (25, 4, 9, 8), (28, 12, 3, 2), (16, 23, 4, 4), (13, 25, 10, 4)],
            pools=[(8, 18, 3, 3), (25, 18, 3, 3), (26, 7, 4, 3), (13, 5, 1, 5), (22, 5, 1, 5)],
            door_cells={(17, H - 1), (18, H - 1)},
            props=[("heart_of_tides", 18.0, 6.8), col(14.6, 4.8), col(21.4, 4.8), col(14.6, 9.8), col(21.4, 9.8),
                   col(5.0, 16.8), col(12.4, 16.4), col(23.6, 16.4), col(31.0, 16.8), col(5.0, 21.8), col(31.0, 21.8),
                   col(14.0, 21.4), col(22.0, 21.4), ("bone_arch", 3.4, 6.6), ("menhir_b", 9.6, 6.8),
                   ("menhir", 2.8, 11.0), col(26.2, 10.8), ("menhir_b", 32.4, 6.6), ("menhir", 25.6, 6.8)],
            npcs=["budowniczy"],
            containers=[{"id": "c_archiwum", "kind": "chest", "label": "Kamienna skrzynia", "pos": [31.6, 10.4],
                         "loot": {"tablica_budowniczych": 1, "bursztyn": 60, "esencja_plywow": 2}}],
            spots={"entrance": (18.0, 27.6), "passage": (4.4, 8.2), "budowniczy_post": (7.0, 8.6),
                   "heart": (18.0, 7.4), "guardian": (18.0, 9.6)},
            lights=[(18.0, 6.8, 1.1, 3.6, "#6fe3ff"), (6.5, 8.2, 0.7, 2.2, "#a8c8ff"), (10.0, 19.0, 0.45, 2.6, "#7fb8d0"),
                    (26.0, 19.0, 0.45, 2.6, "#7fb8d0"), (18.0, 27.6, 0.8, 2.2, "#ffe0b0"), (29.5, 9.0, 0.4, 2.0, "#7fb8d0")],
            enemies=[{"type": "topielec_glebi", "pos": (9.0, 16.8), "tag": "glebia"},
                     {"type": "topielec_glebi", "pos": (27.0, 21.2), "tag": "glebia"},
                     {"type": "topielec_glebi", "pos": (20.6, 19.4), "tag": "glebia"},
                     {"type": "topielec", "pos": (13.0, 19.8), "tag": "glebia"},
                     {"type": "topielec", "pos": (30.0, 9.8), "tag": "glebia"},
                     {"type": "straznik_serca", "pos": (18.0, 9.6), "tag": "guardian"}],
            doors=[{"id": "glebia_out", "label": "Schody na Łachy", "target": "world", "spawn": "schody",
                    "pos": (18.0, H - 0.5), "enter_if": [["low_tide"]],
                    "closed_text": "Nad schodami stoi woda. Trzeba zaczekać na odpływ – albo poszukać innej drogi."},
                   {"id": "glebia_passage", "label": "Wąskie przejście w górę", "target": "world", "spawn": "kregi_out",
                    "pos": (3.4, 7.6), "set_flag": "glebia_passage"}],
            ambient="#5f6d8c")


def build_flagship():
    """Chapter V, "Ogień na flagowcu": the deck of the royal flagship at night. Royal marines on watch,
    the chancellor's cabin at the stern, the powder room hatch at the bow, the rowing boat alongside."""
    W, H = 32, 16
    dungeon("flagowiec", "Flagowiec „Korona Pływów”", W, H,
            carve=[(7, 3, 20, 10), (27, 5, 2, 6), (2, 4, 4, 8), (6, 6, 1, 4), (15, 13, 2, 1)],
            pools=[], door_cells={(15, H - 2), (16, H - 2)},
            props=[("powder_kegs", 27.6, 8.4, {"station": "prochownia", "entry": "start", "verb": "Obejrzyj"}),
                   ("lantern", 10.0, 5.2), ("lantern", 22.0, 5.2), ("lantern", 16.0, 11.6),
                   ("barrel", 9.0, 11.4), ("barrel", 24.8, 11.2), ("crate", 20.0, 11.6), ("crate", 12.4, 5.0),
                   ("f_table", 3.6, 7.6), ("f_chair", 3.6, 6.6), ("f_bed", 2.8, 10.6)],
            npcs=[],
            containers=[{"id": "c_kajuta", "kind": "chest", "label": "Skrzynia kanclerza", "pos": [4.6, 10.8],
                         "flag": "!jagna_gone", "loot": {"rozkaz_mistrz": 1, "bursztyn": 120}},
                        {"id": "c_kajuta_jagna", "kind": "chest", "label": "Skrzynia kanclerza", "pos": [4.6, 10.8],
                         "flag": "jagna_gone", "loot": {"rozkaz_mistrz": 1, "bursztyn": 120, "roza_raf": 1}}],
            spots={"entrance": (16.0, 12.4), "prochownia": (26.8, 8.4)},
            lights=[(3.6, 7.4, 0.8, 1.8, "#ffbf73"), (27.6, 8.0, 0.5, 1.6, "#ffbf73")],
            enemies=[{"type": "zolnierz_korony", "pos": (11.0, 7.0), "tag": "flagowiec"},
                     {"type": "zolnierz_korony", "pos": (18.0, 6.0), "tag": "flagowiec"},
                     {"type": "zolnierz_korony", "pos": (23.0, 9.0), "tag": "flagowiec"},
                     {"type": "zolnierz_korony", "pos": (8.4, 9.8), "tag": "flagowiec"},
                     {"type": "kusznik_korony", "pos": (20.0, 9.6), "tag": "flagowiec"}],
            doors=[{"id": "flagowiec_out", "label": "Łódka przy burcie", "verb": "Zejdź", "target": "world",
                    "spawn": "lodka_brzeg", "pos": (16.0, H - 1.6)}],
            ambient="#4a5478", style="wood", outside="sea")


def build_rooms():
    # Karczma "Pod Mokrym Wiosłem" (Przystań) – Hela, Tobiasz, Lucek
    room("karczma", "Karczma „Pod Mokrym Wiosłem”", 16, 12, "wood", 7,
         props=[("fireplace", 3.2, 3.1), ("f_shelf", 7.0, 2.9), ("f_shelf_small", 9.6, 2.9),
                ("f_cabinet", 12.0, 4.4), ("f_cabinet", 13.6, 4.4), ("barrel", 14.4, 3.6), ("barrel", 11.2, 3.6),
                ("f_table", 4.2, 6.4), ("f_stool", 3.0, 6.6), ("f_stool", 5.4, 6.6),
                ("f_table", 9.4, 7.0), ("f_stool", 8.2, 7.2), ("f_stool", 10.6, 7.2),
                ("f_table_long", 4.6, 9.2), ("f_stool", 3.4, 9.4), ("f_stool", 5.8, 9.4),
                ("f_bed", 14.0, 8.6, {"bed": "hela_bed"}), ("poslanie", 2.2, 10.2, {"bed": "tobiasz_bed", "walk": True}),
                ("crate", 13.2, 10.2), ("f_rug_oval", 9.4, 9.8, "walk"),
                ("f_bed", 5.7, 3.55, {"station": "lozko", "entry": "start"})],      # for rent: Hela sells it to Wit
         npcs=["hela", "tobiasz", "lucek"],
         containers=[{"id": "c_karczma_skrzynia", "kind": "chest", "label": "Skrzynia Heli", "pos": [12.0, 10.3],
                      "owner": "hela", "faction": "przystan", "lock": "LRL",
                      "loot": {"bursztyn": 35, "esencja_plywow": 1}},
                     {"id": "c_siennik_tobiasza", "kind": "hidden", "label": "siennik Tobiasza", "pos": [2.2, 10.0],
                      "flag": "fleet_here", "loot": {"brudnopis_h": 1}}],
         spots={"entrance": (8.0, 10.2), "hela_work": (12.8, 5.6), "hela_bed": (14.6, 10.0),
                "tobiasz_seat": (3.0, 5.6), "tobiasz_bed": (2.2, 10.2),
                "lucek_seat": (8.2, 6.3), "lucek_floor": (6.6, 10.4), "fire": (3.2, 4.0)},
         lights=[(3.2, 3.4, 1.1, 2.6), (9.4, 6.6, 0.55, 1.6), (13.0, 4.2, 0.5, 1.4)],
         exit_spawn="door_karczma_out",
         private=[{"rect": (11.0, 8.6, 4.0, 2.4), "owner": "hela", "faction": "przystan",
                   "warn": "Ej! To mój kąt. Wracaj na salę, bo zawołam chłopaków."}])
    # Wieża Odpływu – Halbor's quarters and Bodo's store room
    room("wieza", "Wieża Odpływu", 14, 12, "stone", 6,
         props=[("fireplace", 7.0, 3.1), ("f_table_long", 3.4, 5.6), ("f_chair", 3.4, 4.6),
                ("f_books", 2.6, 5.2), ("f_shelf", 2.8, 2.9), ("f_bed", 1.9, 9.0, {"bed": "halbor_bed"}), ("f_rug", 4.4, 8.4, "walk"),
                ("f_shelf", 11.2, 2.9), ("f_cabinet", 11.6, 6.0), ("barrel", 12.6, 8.2), ("barrel", 12.2, 8.8),
                ("crate", 10.2, 9.6), ("crate", 12.4, 10.2), ("f_bed", 9.0, 5.4, {"bed": "bodo_bed"})],
         npcs=["halbor", "bodo"],
         containers=[{"id": "c_skrzynia_halbora", "kind": "chest", "label": "Skrzynia Halbora", "pos": [5.6, 9.6],
                      "owner": "halbor", "faction": "straznicy", "lock": "LRRLR",
                      "loot": {"mapa_plywow": 1, "bursztyn": 80}},
                     {"id": "c_magazyn_bodo", "kind": "chest", "label": "Skrzynia kwatermistrza", "pos": [10.6, 7.6],
                      "owner": "bodo", "faction": "straznicy", "lock": "RLR",
                      "loot": {"wytrych": 2, "napar_z_mchu": 3, "suszona_ryba": 4, "smola": 1}},
                     # chapter V: the Strażnicy's part of the Key of Tides – Halbor's paperweight
                     {"id": "c_klin", "kind": "hidden", "label": "kamienny klin na biurku", "verb": "Weź", "pos": [3.4, 5.3],
                      "owner": "halbor", "faction": "straznicy", "flag": "fleet_here&!klin_given", "loot": {"klin_grobli": 1}}],
         spots={"entrance": (7.0, 10.2), "halbor_desk": (3.4, 6.7), "halbor_bed": (2.0, 10.3),
                "bodo_post": (11.0, 7.4), "bodo_bed": (9.0, 6.9)},
         lights=[(7.0, 3.4, 1.0, 2.4), (3.4, 5.4, 0.5, 1.4)],
         exit_spawn="door_wieza_out",
         private=[{"rect": (1.0, 8.4, 5.2, 2.6), "owner": "halbor", "faction": "straznicy",
                   "warn": "Czego szukasz w mojej kwaterze? Wynoś się, zanim każę cię wychłostać."},
                  {"rect": (9.4, 8.4, 3.6, 2.6), "owner": "bodo", "faction": "straznicy", "allow": "straznicy",
                   "warn": "Magazyn nie dla obcych. Wynocha, ale już!"}])


if __name__ == "__main__":
    meta = build_atlas()
    json.dump(meta, open(os.path.join(GAME, "assets/tiles/interior.json"), "w"), indent=1)
    build_rooms()
    build_deep()
    build_flagship()
