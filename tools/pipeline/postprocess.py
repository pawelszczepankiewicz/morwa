"""Turn raw Blender renders into game-ready pixel art.

- binary alpha (no soft edges)
- one shared palette for ALL sprites (consistency across characters and props)
- 1 px dark outline
- characters packed into one sprite sheet + JSON metadata for Godot

Run: python3 postprocess.py <job.json>
     python3 postprocess.py <job.json> icon1 icon2…   only these icons, in the palette of the last full run
"""
import json, os, sys, glob, shutil
from PIL import Image
import numpy as np

JOB_PATH = os.path.abspath(sys.argv[1])
TOOLS = os.path.dirname(JOB_PATH)
JOB = json.load(open(JOB_PATH))
RAW = os.path.join(TOOLS, JOB["raw_out"])
GAME = os.path.normpath(os.path.join(TOOLS, ".."))
OUT_CHARS = os.path.join(GAME, "assets/sprites/characters")
OUT_PROPS = os.path.join(GAME, "assets/sprites/props")
PP = JOB["postprocess"]
OUTLINE = tuple(int(PP["outline"][i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def load(path):
    a = np.array(Image.open(path).convert("RGBA"))
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    return a


def build_palette(groups, n, per_group=6000):
    """groups: list of lists of arrays (one list per asset). Each asset gets equal weight,
    so a small tree is not drowned out by a character with 100 frames."""
    rng = np.random.default_rng(1)
    parts = []
    for arrays in groups:
        px = np.concatenate([a[a[..., 3] == 255][:, :3] for a in arrays])
        if len(px) == 0:
            continue
        parts.append(px[rng.choice(len(px), per_group, replace=len(px) < per_group)])
    px = np.concatenate(parts)
    side = int(np.ceil(np.sqrt(len(px))))
    buf = np.zeros((side * side, 3), np.uint8)
    buf[:len(px)] = px
    buf[len(px):] = px[0]
    img = Image.fromarray(buf.reshape(side, side, 3))
    return img.quantize(colors=n, method=Image.MEDIANCUT, dither=0)


def apply_palette(a, pal):
    rgb = Image.fromarray(np.ascontiguousarray(a[..., :3])).quantize(palette=pal, dither=0).convert("RGB")
    out = np.dstack([np.array(rgb), a[..., 3]])
    out[out[..., 3] == 0] = 0
    return out


def outline(a):
    op = a[..., 3] == 255
    nb = np.zeros_like(op)
    nb[1:, :] |= op[:-1, :]; nb[:-1, :] |= op[1:, :]
    nb[:, 1:] |= op[:, :-1]; nb[:, :-1] |= op[:, 1:]
    edge = nb & ~op
    a = a.copy()
    a[edge] = OUTLINE
    return a


def icons_only(names):
    """New icons without touching the other sprites: the palette saved by the last full run."""
    rgb = np.array(Image.open(os.path.join(RAW, "palette_preview.png")).convert("RGB"))[0, ::8]
    pal = Image.new("P", (1, 1))
    pal.putpalette([int(v) for v in np.concatenate([rgb, np.repeat(rgb[:1], 256 - len(rgb), 0)]).flatten()])
    for n in names:
        px = outline(apply_palette(load(os.path.join(RAW, "icons", n + ".png")), pal))
        Image.fromarray(px).save(os.path.join(GAME, "assets/sprites/icons", n + ".png"))
        print("icon", n)


def main():
    chars = JOB.get("characters", [])
    props = JOB.get("props", [])
    raw_chars = {c["name"]: sorted(glob.glob(os.path.join(RAW, "characters", c["name"], "*.png"))) for c in chars}
    raw_props = {p["name"]: os.path.join(RAW, "props", p["name"] + ".png") for p in props}
    arrays = {f: load(f) for fs in raw_chars.values() for f in fs}
    arrays.update({f: load(f) for f in raw_props.values() if os.path.exists(f)})
    groups = [[arrays[f] for f in fs] for fs in raw_chars.values()]
    groups += [[arrays[f]] for f in raw_props.values() if f in arrays]
    raw_icons = {ic["name"]: os.path.join(RAW, "icons", ic["name"] + ".png") for ic in JOB.get("icons", [])}
    arrays.update({f: load(f) for f in raw_icons.values() if os.path.exists(f)})
    groups += [[arrays[f]] for f in raw_icons.values() if f in arrays]
    pal = build_palette(groups, PP["colors"])
    pal_rgb = np.array(pal.getpalette()[:PP["colors"] * 3], np.uint8).reshape(-1, 3)
    Image.fromarray(np.repeat(np.repeat(pal_rgb[None], 8, 0), 8, 1)).save(os.path.join(RAW, "palette_preview.png"))

    for c in chars:
        name = c["name"]
        fw, fh = c["canvas"]
        dirs = c.get("dirs", ["down", "right", "up", "left"])
        cols = max(an["frames"] for an in c["anims"])
        rows = len(c["anims"]) * len(dirs)
        sheet = np.zeros((rows * fh, cols * fw, 4), np.uint8)
        meta = {"frame_size": [fw, fh], "anchor": [fw // 2, c["foot_y"]], "columns": cols, "anims": {}}
        r = 0
        for an in c["anims"]:
            info = {"frames": an["frames"], "fps": an["fps"], "loop": an["loop"], "rows": {}}
            for d in dirs:
                for i in range(an["frames"]):
                    f = os.path.join(RAW, "characters", name, f"{an['name']}_{d}_{i:02d}.png")
                    px = outline(apply_palette(arrays[f], pal))
                    sheet[r * fh:(r + 1) * fh, i * fw:(i + 1) * fw] = px
                info["rows"][d] = r
                r += 1
            meta["anims"][an["name"]] = info
        d_out = os.path.join(OUT_CHARS, name)
        os.makedirs(d_out, exist_ok=True)
        Image.fromarray(sheet).save(os.path.join(d_out, f"{name}.png"))
        json.dump(meta, open(os.path.join(d_out, f"{name}.json"), "w"), indent=1)
        print("sheet", name, sheet.shape[1], "x", sheet.shape[0])

    os.makedirs(OUT_PROPS, exist_ok=True)
    for p in props:
        f = raw_props[p["name"]]
        px = outline(apply_palette(arrays[f], pal))
        Image.fromarray(px).save(os.path.join(OUT_PROPS, p["name"] + ".png"))
        meta = json.load(open(f.replace(".png", ".json")))
        meta.update({k: p[k] for k in ("collision",) if k in p})
        json.dump(meta, open(os.path.join(OUT_PROPS, p["name"] + ".json"), "w"))
        print("prop", p["name"], px.shape[1], "x", px.shape[0])

    out_icons = os.path.join(GAME, "assets/sprites/icons")
    os.makedirs(out_icons, exist_ok=True)
    for name, f in raw_icons.items():
        if f in arrays:
            Image.fromarray(outline(apply_palette(arrays[f], pal))).save(os.path.join(out_icons, name + ".png"))
    print("icons", len(raw_icons))


if len(sys.argv) > 2:
    icons_only(sys.argv[2:])
else:
    main()
