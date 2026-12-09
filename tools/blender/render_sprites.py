"""Render 3D models (glTF) as pixel-art sprite frames.

Run:  Blender -b --factory-startup --python render_sprites.py -- <job.json> [name-filter]

Every character is rendered from one fixed orthographic camera, so all frames,
directions and characters share the same angle, light and pixel scale.
"""
import bpy, sys, json, math, os
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
JOB_PATH = os.path.abspath(args[0])
ONLY = args[1] if len(args) > 1 else None
JOB = json.load(open(JOB_PATH))
TOOLS = os.path.dirname(JOB_PATH)
OUT = os.path.join(TOOLS, JOB["raw_out"])

ELEV = math.radians(JOB["camera"]["elevation_deg"])
PPU = JOB["camera"]["ppu"]                       # pixels per Blender unit
LIGHT = Vector(JOB["light_dir"]).normalized()    # direction towards the light
RAMP = JOB["toon_ramp"]                          # [[position, brightness], ...]

# 4 directions: model faces -Y (towards camera) at 0 degrees.
DIRS = {"down": 0, "right": 90, "up": 180, "left": -90}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_scene(w, h, foot_y):
    """Ortho camera; world origin lands on pixel row foot_y (from top), column w/2."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    try:
        sc.render.filter_size = 0.0
    except Exception:
        pass
    try:
        sc.eevee.taa_render_samples = 1
    except Exception:
        pass
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("World")
    world.color = (0, 0, 0)
    sc.world = world

    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(w, h) / PPU
    cam_data.clip_start, cam_data.clip_end = 0.1, 500
    cam = bpy.data.objects.new("Cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    # Camera centre is pixel (w/2, h/2). Origin should appear (foot_y - h/2) px below it.
    target_z = (foot_y - h / 2) / (math.cos(ELEV) * PPU)
    dist = 100
    cam.location = (0, -dist * math.cos(ELEV), target_z + dist * math.sin(ELEV))
    cam.rotation_euler = (math.pi / 2 - ELEV, 0, 0)


TINT = None
STYLE = JOB.get("style", {})


def grit_images():
    """Muted, earthy colours for the whole cast: less saturation, a little darker, a touch of olive.
    A grim island of wreckers and soldiers, not a toy box."""
    g = STYLE.get("grit")
    if not g:
        return
    import numpy as np
    for img in bpy.data.images:
        if img.size[0] == 0:
            continue
        px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
        rgb = px[:, :3]
        lum = (rgb * np.array([0.299, 0.587, 0.114], np.float32)).sum(1, keepdims=True)
        rgb = (lum + (rgb - lum) * g.get("sat", 1.0)) * g.get("val", 1.0) * np.array(g.get("tint", [1, 1, 1]), np.float32)
        px[:, :3] = np.clip(rgb, 0, 1)
        img.pixels[:] = px.ravel()


def _lock_scale(pb, x, y, z):
    """Hold a bone's own scale whatever the animation keys (constraints run after the action)."""
    c = pb.constraints.new("LIMIT_SCALE")
    c.owner_space = "LOCAL"
    for ax, v in (("x", x), ("y", y), ("z", z)):
        setattr(c, "use_min_" + ax, True)
        setattr(c, "use_max_" + ax, True)
        setattr(c, "min_" + ax, v)
        setattr(c, "max_" + ax, v)


def adult_proportions(rig, ch):
    """Grown-up proportions for the chibi KayKit rigs: smaller head, longer legs and arms, a slimmer, taller body.
    Hands and feet keep their size (weapons too); the body is lifted so the longer legs still stand on the ground."""
    p = dict(STYLE.get("proportions", {}))
    p.update(ch.get("proportions", {}))
    if not p or "head" not in rig.pose.bones:
        return
    sx, sz = p.get("width", 1.0), p.get("height", 1.0)
    legs, arms, head = p.get("legs", 1.0), p.get("arms", 1.0), p.get("head", 1.0)
    bones = rig.pose.bones
    ground = _lowest_foot(rig)
    for side in ("l", "r"):
        if "upperleg." + side in bones and legs != 1.0:
            _lock_scale(bones["upperleg." + side], 1.0, legs, 1.0)
            rig.data.bones["foot." + side].inherit_scale = "NONE"
        if "upperarm." + side in bones and arms != 1.0:
            _lock_scale(bones["upperarm." + side], 1.0, arms, 1.0)
            rig.data.bones["wrist." + side].inherit_scale = "NONE"
    # bone axes of the head: Y along the neck (object Z), X and Z across (object X / Y): undo the body's stretch
    _lock_scale(bones["head"], head / sx, head / sz, head / sx)
    rig.scale = (rig.scale.x * sx, rig.scale.y * sx, rig.scale.z * sz)
    rig.location.z += ground - _lowest_foot(rig)       # longer legs reach below the floor: stand back on it


def _lowest_foot(rig):
    bpy.context.view_layer.update()
    zs = [(rig.matrix_world @ getattr(rig.pose.bones[n], end)).z
          for n in ("foot.l", "foot.r", "toes.l", "toes.r") if n in rig.pose.bones for end in ("head", "tail")]
    return min(zs) if zs else 0.0


def toonify(mat):
    """Replace material with flat cel shading: texture colour x stepped (N.L) ramp (x optional tint)."""
    if not mat.use_nodes:
        mat.use_nodes = True
    nt = mat.node_tree
    tex = next((n for n in nt.nodes if n.type == "TEX_IMAGE"), None)
    princ = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    base = tuple(princ.inputs["Base Color"].default_value) if princ else (1, 1, 1, 1)
    img = tex.image if tex else None
    nt.nodes.clear()
    N = nt.nodes.new
    out = N("ShaderNodeOutputMaterial")
    em = N("ShaderNodeEmission")
    geo = N("ShaderNodeNewGeometry")
    dot = N("ShaderNodeVectorMath"); dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = LIGHT
    remap = N("ShaderNodeMath"); remap.operation = "MULTIPLY_ADD"
    remap.inputs[1].default_value = 0.5; remap.inputs[2].default_value = 0.5
    ramp = N("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.interpolation = "CONSTANT"
    while len(cr.elements) > 1:
        cr.elements.remove(cr.elements[-1])
    cr.elements[0].position = RAMP[0][0]
    cr.elements[0].color = (RAMP[0][1],) * 3 + (1,)
    for pos, val in RAMP[1:]:
        e = cr.elements.new(pos); e.color = (val,) * 3 + (1,)
    mul = N("ShaderNodeVectorMath"); mul.operation = "MULTIPLY"
    L = nt.links.new
    L(geo.outputs["Normal"], dot.inputs[0])
    L(dot.outputs["Value"], remap.inputs[0])
    L(remap.outputs["Value"], ramp.inputs["Fac"])
    if img:
        t = N("ShaderNodeTexImage"); t.image = img; t.interpolation = "Closest"
        L(t.outputs["Color"], mul.inputs[0])
    else:
        mul.inputs[0].default_value = base[:3]
    L(ramp.outputs["Color"], mul.inputs[1])
    if TINT:
        tint = N("ShaderNodeVectorMath"); tint.operation = "MULTIPLY"
        tint.inputs[1].default_value = TINT
        L(mul.outputs["Vector"], tint.inputs[0])
        L(tint.outputs["Vector"], em.inputs["Color"])
    else:
        L(mul.outputs["Vector"], em.inputs["Color"])
    L(em.outputs["Emission"], out.inputs["Surface"])


def recolor_images(rules):
    """rules: [[hue_min, hue_max, hue_shift, sat_mul, val_mul], ...] applied to every texture (0..1 hue)."""
    import numpy as np
    done = set()
    for img in bpy.data.images:
        if img.name in done or img.size[0] == 0:
            continue
        done.add(img.name)
        px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
        rgb = px[:, :3]
        mx, mn = rgb.max(1), rgb.min(1)
        v = mx
        s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
        d = np.maximum(mx - mn, 1e-6)
        r, g, b = rgb[:, 0], rgb[:, 1], rgb[:, 2]
        h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6.0
        for rule in rules:
            hmin, hmax, shift, smul, vmul = rule[:5]
            if len(rule) > 5 and rule[5] not in img.name.lower():
                continue                       # rule limited to one texture (e.g. only the armour)
            m = (h >= hmin) & (h <= hmax) & (s > 0.15)
            h = np.where(m, (h + shift) % 1.0, h)
            s = np.where(m, np.clip(s * smul, 0, 1), s)
            v = np.where(m, np.clip(v * vmul, 0, 1), v)
        i = np.floor(h * 6).astype(int) % 6
        f = h * 6 - np.floor(h * 6)
        p_, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
        i = i[:, None]
        out = np.select([i == 0, i == 1, i == 2, i == 3, i == 4, i == 5],
                        [np.stack([v, t, p_], 1), np.stack([q, v, p_], 1), np.stack([p_, v, t], 1),
                         np.stack([p_, q, v], 1), np.stack([t, p_, v], 1), np.stack([v, p_, q], 1)])
        px[:, :3] = out
        img.pixels[:] = px.ravel()


def toonify_all():
    for m in bpy.data.materials:
        toonify(m)


def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def set_action(rig, act):
    ad = rig.animation_data or rig.animation_data_create()
    for tr in list(ad.nla_tracks):
        ad.nla_tracks.remove(tr)
    ad.action = act
    if hasattr(ad, "action_slot") and len(getattr(act, "slots", [])) and ad.action_slot is None:
        ad.action_slot = act.slots[0]


def render_character(ch):
    global TINT
    TINT = ch.get("tint")
    reset()
    setup_scene(ch["canvas"][0], ch["canvas"][1], ch["foot_y"])
    bpy.ops.import_scene.gltf(filepath=os.path.join(TOOLS, ch["model"]))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    keep = set(ch["visible"])
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = (o.parent is None) or (o.name not in keep and not o.name.startswith(ch["body_prefix"]))
    # extra props held in hand slots (e.g. a weapon from a separate file)
    for att in ch.get("attach", []):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(TOOLS, att["model"]))
        bone = rig.data.bones[att["bone"]]
        for o in set(bpy.data.objects) - before:
            if o.type == "MESH" and o.parent is None:
                o.parent = rig
                o.parent_type = "BONE"
                o.parent_bone = att["bone"]
                o.matrix_parent_inverse.identity()
                o.location = (0, -bone.length, 0)
                # same local orientation KayKit uses for its own hand-held weapons
                o.rotation_mode = "QUATERNION"
                o.rotation_quaternion = att.get("rot_quat", (0, 0, -0.7071, -0.7071))
                o.hide_render = False
    # body parts borrowed from another model with the same rig (e.g. armour from Knight on the hero)
    for part in ch.get("parts", []):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(TOOLS, part["model"]))
        wanted = set(part["meshes"])
        for o in set(bpy.data.objects) - before:
            if o.type != "MESH":
                continue
            if o.name in wanted:
                for m in o.modifiers:
                    if m.type == "ARMATURE":
                        m.object = rig
                o.parent = rig          # keeps bone parenting + local transform
                o.hide_render = False
            else:
                o.hide_render = True
    for name in ch.get("hide", []):
        if name in bpy.data.objects:
            bpy.data.objects[name].hide_render = True
    if "recolor" in ch:
        recolor_images(ch["recolor"])
    grit_images()
    toonify_all()
    if "scale" in ch:
        rig.scale = (ch["scale"],) * 3
    adult_proportions(rig, ch)
    rig.rotation_mode = "XYZ"
    base_rot = rig.rotation_euler.z
    out_dir = os.path.join(OUT, "characters", ch["name"])
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    dirs = ch.get("dirs", list(DIRS))
    for anim in ch["anims"]:
        act = bpy.data.actions[anim["action"]]
        set_action(rig, act)
        start, end = act.frame_range
        n, loop = anim["frames"], anim["loop"]
        for d in dirs:
            rig.rotation_euler.z = base_rot + math.radians(DIRS[d])
            for i in range(n):
                t = start + (end - start) * (i / n if loop else i / max(n - 1, 1))
                sc.frame_set(int(t), subframe=t - int(t))
                render_to(os.path.join(out_dir, f"{anim['name']}_{d}_{i:02d}.png"))
    print("DONE character", ch["name"])


def render_prop(p):
    global TINT
    TINT = p.get("tint")
    reset()
    if "procedural" in p:
        build_procedural(p["procedural"], p.get("seed", 0))
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.join(TOOLS, p["model"]))
    for obj_name, rot in p.get("pose", {}).items():      # e.g. open a chest lid
        o = bpy.data.objects[obj_name]
        o.rotation_mode = "XYZ"
        o.rotation_euler = [a + math.radians(r) for a, r in zip(o.rotation_euler, rot)]
    if "pose_action" in p:                                  # a character lying in a fixed pose
        rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        set_action(rig, bpy.data.actions[p["pose_action"]])
        bpy.context.scene.frame_set(0)
        keep = set(p.get("visible", []))
        for o in bpy.data.objects:
            if o.type == "MESH" and (o.parent is None or (o.name not in keep and not o.name.startswith(p.get("body_prefix", "@")))):
                bpy.data.objects.remove(o)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    root = bpy.data.objects.new("PropRoot", None)
    bpy.context.scene.collection.objects.link(root)
    for o in bpy.data.objects:
        if o.parent is None and o is not root:
            o.parent = root
    root.scale = (p["scale"],) * 3
    root.rotation_euler.z = math.radians(p.get("rot", 0))
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.evaluated_get(deps).bound_box]
    mn = Vector((min(v.x for v in pts), min(v.y for v in pts), min(v.z for v in pts)))
    mx = Vector((max(v.x for v in pts), max(v.y for v in pts), max(v.z for v in pts)))
    centre = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    root.location -= centre
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.evaluated_get(deps).bound_box]
    # screen-space extents in pixels relative to the origin (x right, up = y*sin + z*cos)
    xs = [v.x * PPU for v in pts]
    ups = [(v.y * math.sin(ELEV) + v.z * math.cos(ELEV)) * PPU for v in pts]
    m = 3
    half_w = math.ceil(max(abs(min(xs)), abs(max(xs)))) + m
    w = 2 * half_w
    top, bottom = math.ceil(max(ups)) + m, math.ceil(-min(ups)) + m
    h = top + bottom
    h += h % 2
    setup_scene(w, h, top)
    toonify_all()
    out_dir = os.path.join(OUT, "props")
    os.makedirs(out_dir, exist_ok=True)
    render_to(os.path.join(out_dir, f"{p['name']}.png"))
    meta = {"anchor": [half_w, top],
            "footprint_px": [round((mx.x - mn.x) * PPU, 1), round((mx.y - mn.y) * PPU * math.sin(ELEV), 1)]}
    json.dump(meta, open(os.path.join(out_dir, f"{p['name']}.json"), "w"))
    print("DONE prop", p["name"], w, h)


# ---------- procedural models (built from primitives, no external files) ----------
import random

def _mat(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    pr = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
    pr.inputs["Base Color"].default_value = (*rgb, 1)
    return m


def _add(obj, mat):
    obj.data.materials.append(mat)
    return obj


def _segment(p0, p1, r0, r1):
    """A tapered bone/stick between two points."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=r0, radius2=r1, depth=d.length, location=(a + b) / 2)
    o = bpy.context.object
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = d.normalized().to_track_quat("Z", "Y")
    return o


def build_procedural(kind, seed):
    rnd = random.Random(seed)
    objs = []
    if kind in ("tree_round", "bush"):
        big = kind == "tree_round"
        if big:
            bpy.ops.mesh.primitive_cylinder_add(vertices=7, radius=0.2, depth=1.3, location=(0, 0, 0.65))
            objs.append(_add(bpy.context.object, _mat("bark", (0.32, 0.17, 0.08))))
        greens = [(0.15, 0.38, 0.11), (0.30, 0.60, 0.16), (0.22, 0.49, 0.13)]
        blobs = 6 if big else 3
        for i in range(blobs):
            a = rnd.uniform(0, 6.28); r = rnd.uniform(0.25, 0.55) * (1 if big else 0.5)
            z = (rnd.uniform(1.45, 2.1) if big else rnd.uniform(0.3, 0.45))
            size = rnd.uniform(0.6, 0.85) if big else rnd.uniform(0.35, 0.45)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=size,
                location=(r * math.cos(a), r * math.sin(a), z))
            o = bpy.context.object
            o.rotation_euler = (rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3))
            objs.append(_add(o, _mat(f"leaf{i % 3}", greens[i % 3])))
        if big:  # top blob
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.7, location=(0, 0, 2.55))
            objs.append(_add(bpy.context.object, _mat("leaf1", greens[1])))
    elif kind == "campfire":
        for i in range(8):
            a = i / 8 * 6.283
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.22, location=(0.62 * math.cos(a), 0.62 * math.sin(a), 0.1))
            o = bpy.context.object; o.scale = (1, 1, 0.7)
            objs.append(_add(o, _mat("stone", (0.45, 0.45, 0.48))))
        for i, a in enumerate([0.3, 1.4, 2.5]):
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.09, depth=1.0, location=(0, 0, 0.18))
            o = bpy.context.object; o.rotation_euler = (math.radians(70), 0, a)
            objs.append(_add(o, _mat("log", (0.36, 0.2, 0.1))))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.42, depth=0.04, location=(0, 0, 0.02))
        objs.append(_add(bpy.context.object, _mat("ash", (0.16, 0.13, 0.12))))
    elif kind == "lantern":
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.07, depth=1.9, location=(0, 0, 0.95))
        objs.append(_add(bpy.context.object, _mat("post", (0.3, 0.18, 0.1))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.22, 0, 1.85))
        o = bpy.context.object; o.scale = (0.5, 0.08, 0.08)
        objs.append(_add(o, _mat("post", (0.3, 0.18, 0.1))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.42, 0, 1.6))
        o = bpy.context.object; o.scale = (0.24, 0.24, 0.3)
        objs.append(_add(o, _mat("lamp", (1.0, 0.85, 0.4))))
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.24, depth=0.15, location=(0.42, 0, 1.82))
        objs.append(_add(bpy.context.object, _mat("lamp_top", (0.2, 0.18, 0.18))))
    elif kind in ("hull_hut", "wreck", "rowboat"):
        # boat hull = half of a stretched UV sphere, planked colour; hut = upside down on the ground
        L, Wd, Hh = {"hull_hut": (3.2, 1.6, 1.4), "wreck": (4.2, 1.6, 1.5), "rowboat": (1.6, 0.7, 0.45)}[kind]
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=1.0)
        hull = bpy.context.object
        hull.scale = (L / 2, Wd / 2, Hh)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for v in hull.data.vertices:              # keep one half (cut at z = 0)
            v.select = v.co.z > 0.01 if kind != "hull_hut" else v.co.z < -0.01   # delete: boats lose top, hut loses bottom
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.delete(type="VERT")
        bpy.ops.object.mode_set(mode="OBJECT")
        objs.append(_add(hull, _mat("hull", (0.13, 0.075, 0.04))))
        if kind == "hull_hut":
            hull.location.z = 0.0                 # upside-down boat (dome) resting on the ground
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -Wd / 2 + 0.05, 0.45))
            o = bpy.context.object; o.scale = (0.55, 0.08, 0.9)
            objs.append(_add(o, _mat("door", (0.22, 0.14, 0.08))))
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.06, depth=0.9, location=(1.2, 0, Hh + 0.4))
            objs.append(_add(bpy.context.object, _mat("post", (0.3, 0.18, 0.1))))
            for i, x in enumerate([-1.3, 1.3]):
                bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -Wd / 2, 0.35))
                o = bpy.context.object; o.scale = (0.12, 0.12, 0.7)
                objs.append(_add(o, _mat("post", (0.3, 0.18, 0.1))))
        else:
            hull.location.z = Hh * (0.55 if kind == "wreck" else 0.6)
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, hull.location.z - 0.02))
            o = bpy.context.object; o.scale = (L * 0.8, Wd * 0.85, 0.05)
            objs.append(_add(o, _mat("deck", (0.24, 0.15, 0.08))))
            if kind == "wreck":
                hull.rotation_euler = (math.radians(14), 0, 0)
                o.rotation_euler = (math.radians(14), 0, 0)
                bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.1, depth=2.6, location=(0.4, 0.1, 2.0))
                m = bpy.context.object; m.rotation_euler = (math.radians(25), math.radians(-12), 0)
                objs.append(_add(m, _mat("mast", (0.36, 0.24, 0.14))))
                bpy.ops.mesh.primitive_plane_add(size=1, location=(0.75, -0.3, 2.6))
                sail = bpy.context.object; sail.scale = (0.7, 1, 0.9); sail.rotation_euler = (math.radians(95), math.radians(-12), math.radians(10))
                objs.append(_add(sail, _mat("sail", (0.42, 0.39, 0.3))))
                for i in range(4):
                    bpy.ops.mesh.primitive_cube_add(size=1, location=(-2.0 + i * 0.5, 0.95 + rnd.uniform(0, 0.3), 0.08))
                    o = bpy.context.object; o.scale = (0.35, 0.12, 0.06); o.rotation_euler.z = rnd.uniform(-0.6, 0.6)
                    objs.append(_add(o, _mat("deck", (0.24, 0.15, 0.08))))
    elif kind == "pier":
        for i in range(4):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(-0.75 + i * 0.5, 0, 0.42))
            o = bpy.context.object; o.scale = (0.46, 1.4, 0.07)
            objs.append(_add(o, _mat("plank" + str(i % 2), (0.26, 0.16, 0.08) if i % 2 else (0.22, 0.13, 0.07))))
        for x in (-0.9, 0.9):
            for y in (-0.6, 0.6):
                bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.09, depth=0.9, location=(x, y, 0.25))
                objs.append(_add(bpy.context.object, _mat("post", (0.3, 0.18, 0.1))))
    elif kind == "mast_flag":
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.08, depth=3.2, location=(0, 0, 1.6))
        objs.append(_add(bpy.context.object, _mat("mast", (0.36, 0.24, 0.14))))
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0.45, 0, 2.8))
        f = bpy.context.object; f.scale = (0.85, 1, 0.5); f.rotation_euler = (math.radians(90), 0, math.radians(-15))
        objs.append(_add(f, _mat("flag", (0.12, 0.1, 0.12))))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.12, location=(0.45, -0.06, 2.8))
        objs.append(_add(bpy.context.object, _mat("skull", (0.9, 0.88, 0.8))))
    elif kind == "net_rack":
        for x in (-0.8, 0.8):
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.06, depth=1.5, location=(x, 0, 0.75))
            objs.append(_add(bpy.context.object, _mat("post", (0.3, 0.18, 0.1))))
        for i in range(6):
            bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.025, depth=1.6, location=(0, 0, 0.35 + i * 0.2))
            o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
            objs.append(_add(o, _mat("rope", (0.62, 0.5, 0.3))))
        for i in range(7):
            bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.025, depth=1.1, location=(-0.6 + i * 0.2, 0, 0.85))
            objs.append(_add(bpy.context.object, _mat("rope", (0.62, 0.5, 0.3))))
        for x in (-0.5, 0.2, 0.6):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.09, location=(x, -0.05, 1.3))
            objs.append(_add(bpy.context.object, _mat("float", (0.85, 0.25, 0.2))))
    elif kind == "driftwood":
        bpy.ops.mesh.primitive_cylinder_add(vertices=7, radius=0.16, depth=2.0, location=(0, 0, 0.14))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(90), math.radians(rnd.uniform(-30, 30)))
        objs.append(_add(o, _mat("drift", (0.6, 0.55, 0.48))))
        bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.07, depth=0.7, location=(0.4, 0.25, 0.2))
        o = bpy.context.object; o.rotation_euler = (math.radians(70), 0, math.radians(40))
        objs.append(_add(o, _mat("drift", (0.6, 0.55, 0.48))))
    elif kind == "grobla":
        for i in range(5):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(rnd.uniform(-0.08, 0.08), -0.85 + i * 0.42, 0.06))
            o = bpy.context.object; o.scale = (1.5 + rnd.uniform(-0.1, 0.1), 0.38, 0.14); o.rotation_euler.z = rnd.uniform(-0.05, 0.05)
            objs.append(_add(o, _mat("grobla" + str(i % 2), (0.36, 0.38, 0.4) if i % 2 else (0.32, 0.34, 0.37))))
    elif kind == "fireplace":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.75))
        o = bpy.context.object; o.scale = (1.6, 0.7, 1.5)
        objs.append(_add(o, _mat("fp_stone", (0.4, 0.4, 0.42))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.33, 0.45))
        o = bpy.context.object; o.scale = (0.9, 0.1, 0.7)
        objs.append(_add(o, _mat("fp_hole", (0.05, 0.04, 0.04))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.05, 1.55))
        o = bpy.context.object; o.scale = (1.8, 0.85, 0.12)
        objs.append(_add(o, _mat("fp_mantle", (0.3, 0.18, 0.1))))
    elif kind == "alchemy":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.75))
        o = bpy.context.object; o.scale = (1.6, 0.8, 0.08)
        objs.append(_add(o, _mat("tabletop", (0.3, 0.19, 0.1))))
        for x in (-0.7, 0.7):
            for y in (-0.3, 0.3):
                bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, 0.36))
                o = bpy.context.object; o.scale = (0.08, 0.08, 0.72)
                objs.append(_add(o, _mat("tableleg", (0.24, 0.15, 0.08))))
        for i, (x, c) in enumerate([(-0.55, (0.3, 0.72, 0.25)), (-0.25, (0.2, 0.5, 0.95)), (0.05, (0.7, 0.25, 0.6))]):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=0.13, location=(x, -0.1, 0.92))
            objs.append(_add(bpy.context.object, _mat("potion%d" % i, c)))
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.045, depth=0.16, location=(x, -0.1, 1.08))
            objs.append(_add(bpy.context.object, _mat("glass", (0.78, 0.88, 0.9))))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.18, depth=0.16, location=(0.5, 0.05, 0.87))
        objs.append(_add(bpy.context.object, _mat("mortar", (0.55, 0.55, 0.58))))
        bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.035, depth=0.35, location=(0.58, 0.05, 1.0))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(30), 0)
        objs.append(_add(o, _mat("pestle", (0.45, 0.3, 0.18))))
        for i in range(3):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.09, location=(0.2 + i * 0.12, 0.25, 0.85))
            objs.append(_add(bpy.context.object, _mat("herbs", (0.4, 0.62, 0.32))))
    elif kind == "menhir":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 1.1))
        o = bpy.context.object; o.scale = (0.55, 0.42, 2.2)
        o.rotation_euler = (rnd.uniform(-0.06, 0.06), rnd.uniform(-0.08, 0.08), rnd.uniform(0, 3))
        objs.append(_add(o, _mat("menhir", (0.42, 0.43, 0.46))))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.3, location=(0, 0, 2.25))
        o = bpy.context.object; o.scale = (0.9, 0.7, 0.5)
        objs.append(_add(o, _mat("menhir", (0.42, 0.43, 0.46))))
        for i in range(3):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.18, location=(rnd.uniform(-0.25, 0.25), -0.2, rnd.uniform(0.3, 1.6)))
            o = bpy.context.object; o.scale = (1.0, 0.4, 0.8)
            objs.append(_add(o, _mat("moss", (0.25, 0.42, 0.22))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.22, 1.2))
        o = bpy.context.object; o.scale = (0.25, 0.02, 0.5)
        objs.append(_add(o, _mat("rune", (0.45, 0.75, 0.9))))
    elif kind == "ziemianka":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=1.0)
        o = bpy.context.object; o.scale = (1.6, 1.3, 0.85)
        objs.append(_add(o, _mat("turf", (0.27, 0.42, 0.2))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -1.15, 0.38))
        o = bpy.context.object; o.scale = (0.6, 0.3, 0.76)
        objs.append(_add(o, _mat("door_dark", (0.06, 0.05, 0.04))))
        for x in (-0.36, 0.36):
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.07, depth=0.85, location=(x, -1.25, 0.42))
            objs.append(_add(bpy.context.object, _mat("post", (0.3, 0.18, 0.1))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -1.25, 0.86))
        o = bpy.context.object; o.scale = (0.85, 0.12, 0.1)
        objs.append(_add(o, _mat("post", (0.3, 0.18, 0.1))))
    elif kind == "bone_arch":
        # two whale ribs leaning together like a gate
        for side in (-1, 1):
            for k, (z0, z1, x0, x1) in enumerate([(0.0, 1.4, 1.0, 0.85), (1.4, 2.5, 0.85, 0.15)]):
                h = math.hypot(z1 - z0, x1 - x0)
                bpy.ops.mesh.primitive_cone_add(vertices=7, radius1=0.16 - k * 0.05, radius2=0.11 - k * 0.06, depth=h,
                                                location=(side * (x0 + x1) / 2, 0, (z0 + z1) / 2))
                o = bpy.context.object
                o.rotation_euler = (0, side * math.atan2(x0 - x1, z1 - z0) * -1, 0)
                objs.append(_add(o, _mat("bone", (0.9, 0.86, 0.74))))
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.25, location=(side * 1.0, 0, 0.05))
            objs.append(_add(bpy.context.object, _mat("stone", (0.45, 0.45, 0.48))))
    elif kind == "anvil":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.3))
        o = bpy.context.object; o.scale = (0.5, 0.5, 0.6)
        objs.append(_add(o, _mat("stump", (0.32, 0.2, 0.1))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.72))
        o = bpy.context.object; o.scale = (0.9, 0.38, 0.24)
        objs.append(_add(o, _mat("iron", (0.3, 0.3, 0.34))))
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.2, depth=0.5, location=(0.62, 0, 0.74))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
        objs.append(_add(o, _mat("iron", (0.3, 0.3, 0.34))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(-1.0, 0.1, 0.45))
        o = bpy.context.object; o.scale = (0.7, 0.7, 0.9)
        objs.append(_add(o, _mat("furnace", (0.4, 0.38, 0.38))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(-1.0, -0.26, 0.4))
        o = bpy.context.object; o.scale = (0.35, 0.05, 0.3)
        objs.append(_add(o, _mat("embers", (1.0, 0.45, 0.1))))
    elif kind == "royal_flag":
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.08, depth=3.0, location=(0, 0, 1.5))
        o = bpy.context.object; o.rotation_euler = (math.radians(18), 0, 0)
        objs.append(_add(o, _mat("mast", (0.36, 0.24, 0.14))))
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0.42, -0.5, 2.55))
        f = bpy.context.object; f.scale = (0.8, 1, 0.55); f.rotation_euler = (math.radians(95), 0, math.radians(-10))
        objs.append(_add(f, _mat("royal", (0.12, 0.2, 0.55))))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.1, location=(0.42, -0.56, 2.55))
        objs.append(_add(bpy.context.object, _mat("gold", (0.9, 0.7, 0.2))))
    elif kind == "whale_bones":
        # a whale skeleton lying in the sand: spine, ribs spread to both sides, long flat skull with jaw bones
        bone = _mat("bone", (0.9, 0.86, 0.74))
        bone_old = _mat("bone_old", (0.74, 0.7, 0.58))
        for i in range(11):
            x = -2.6 + i * 0.46
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, 0.14))
            o = bpy.context.object; o.scale = (0.3, 0.3, 0.24)
            objs.append(_add(o, bone_old))
        for i in range(6):
            x = -1.9 + i * 0.62
            for side in (-1, 1):
                reach = 1.0 + (0.45 if abs(i - 2.5) < 2 else 0.2)
                if rnd.random() < 0.2:
                    pts = [(x, 0, 0.15), (x + 0.1, side * 0.8, 0.45)]            # broken rib
                else:
                    pts = [(x, 0, 0.15), (x + 0.05, side * 0.75, 0.62), (x + 0.25, side * reach, 0.5), (x + 0.45, side * (reach + 0.25), 0.12)]
                for k in range(len(pts) - 1):
                    objs.append(_add(_segment(pts[k], pts[k + 1], 0.1 - k * 0.02, 0.08 - k * 0.02), bone))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(2.45, 0, 0.22))
        o = bpy.context.object; o.scale = (1.0, 0.55, 0.3)
        objs.append(_add(o, bone_old))
        for side in (-1, 1):
            objs.append(_add(_segment((3.1, side * 0.3, 0.12), (4.4, side * 0.2, 0.08), 0.1, 0.05), bone_old))
    elif kind == "stone_stairs":
        # old stone steps going down under the water, framed by a broken gate with a rune
        wet = _mat("wet_stone", (0.32, 0.37, 0.38))
        dark = _mat("wet_stone_dk", (0.24, 0.28, 0.3))
        weed = _mat("seaweed", (0.16, 0.34, 0.22))
        for i in range(5):
            h = 0.9 - i * 0.2
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0.6 - i * 0.42, h / 2 - 0.1))
            o = bpy.context.object; o.scale = (1.7 - i * 0.05, 0.44, h)
            objs.append(_add(o, wet if i % 2 == 0 else dark))
            if rnd.random() < 0.7:
                bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14, location=(rnd.uniform(-0.6, 0.6), 0.45 - i * 0.42, h - 0.08))
                o = bpy.context.object; o.scale = (1.6, 0.8, 0.4)
                objs.append(_add(o, weed))
        for side, top in ((-1, 1.7), (1, 1.05)):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(side * 1.05, 0.75, top / 2))
            o = bpy.context.object; o.scale = (0.36, 0.36, top); o.rotation_euler = (0, side * 0.05, 0.1)
            objs.append(_add(o, dark))
            bpy.ops.mesh.primitive_cube_add(size=1, location=(side * 1.05, 0.56, top * 0.55))
            o = bpy.context.object; o.scale = (0.12, 0.02, 0.36)
            objs.append(_add(o, _mat("rune", (0.45, 0.75, 0.9))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(1.5, 0.2, 0.12))
        o = bpy.context.object; o.scale = (0.5, 0.4, 0.24); o.rotation_euler = (0.3, 0.2, 0.6)
        objs.append(_add(o, dark))
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.0, depth=0.02, location=(0, -1.55, 0.0))
        o = bpy.context.object; o.scale = (1.0, 0.45, 1)
        objs.append(_add(o, _mat("deep_water", (0.12, 0.22, 0.28))))
    elif kind == "bone_boat":
        # a light boat: whale-rib frame, tarred planks on the lower half, a short mast with a royal sail
        L, Wd, Hh = 3.4, 1.3, 0.5
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=1.0)
        hull = bpy.context.object
        hull.scale = (L / 2, Wd / 2, Hh)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for v in hull.data.vertices:
            v.select = v.co.z > 0.01
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.delete(type="VERT")
        bpy.ops.object.mode_set(mode="OBJECT")
        hull.location.z = Hh * 0.75
        objs.append(_add(hull, _mat("tar", (0.1, 0.08, 0.07))))
        bone = _mat("bone", (0.9, 0.86, 0.74))
        objs.append(_add(_segment((-L / 2 - 0.1, 0, 0.45), (L / 2 + 0.2, 0, 0.5), 0.07, 0.06), bone))
        for i in range(6):
            x = -1.25 + i * 0.5
            w = Wd / 2 * (1.0 - abs(x) / (L / 2)) ** 0.5
            for side in (-1, 1):
                objs.append(_add(_segment((x, 0, 0.2), (x, side * (w + 0.08), 0.55), 0.06, 0.05), bone))
                objs.append(_add(_segment((x, side * (w + 0.08), 0.55), (x, side * (w - 0.02), 0.95), 0.05, 0.03), bone))
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.06, depth=2.2, location=(0.2, 0, 1.4))
        objs.append(_add(bpy.context.object, _mat("mast", (0.36, 0.24, 0.14))))
        bpy.ops.mesh.primitive_plane_add(size=1, location=(0.55, -0.05, 1.75))
        sail = bpy.context.object; sail.scale = (0.7, 1, 0.75); sail.rotation_euler = (math.radians(92), 0, math.radians(8))
        objs.append(_add(sail, _mat("sail_royal", (0.86, 0.82, 0.7))))
    elif kind == "tide_sign":
        # an old stone post with tide notches carved one above another, a wave rune on top
        stone = _mat("sign_stone", (0.46, 0.46, 0.48))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 1.0))
        o = bpy.context.object; o.scale = (0.46, 0.36, 2.0); o.rotation_euler = (0.04, -0.05, 0.15)
        objs.append(_add(o, stone))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 2.05))
        o = bpy.context.object; o.scale = (0.4, 0.3, 0.12); o.rotation_euler = (0.04, -0.05, 0.15)
        objs.append(_add(o, _mat("sign_stone_dk", (0.36, 0.36, 0.38))))
        for i in range(7):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0.02 * i - 0.03, -0.19, 0.25 + i * 0.22))
            o = bpy.context.object; o.scale = (0.3 if i % 2 else 0.2, 0.03, 0.035)
            objs.append(_add(o, _mat("notch", (0.14, 0.14, 0.17))))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.1, minor_radius=0.025, location=(0.0, -0.19, 1.85))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        objs.append(_add(o, _mat("rune", (0.45, 0.75, 0.9))))
        for x in (-0.3, 0.25):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.16, location=(x, -0.15, 0.08))
            o = bpy.context.object; o.scale = (1.4, 0.8, 0.5)
            objs.append(_add(o, _mat("seaweed", (0.16, 0.34, 0.22))))
    elif kind == "dovecote":
        # a pigeon house on a pole: box, pitched roof, dark holes, two grey pigeons
        wood = _mat("post", (0.3, 0.18, 0.1))
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.08, depth=2.0, location=(0, 0, 1.0))
        objs.append(_add(bpy.context.object, wood))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 2.3))
        o = bpy.context.object; o.scale = (0.9, 0.6, 0.6)
        objs.append(_add(o, _mat("dove_box", (0.55, 0.42, 0.28))))
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.78, depth=0.45, location=(0, 0, 2.82))
        o = bpy.context.object; o.rotation_euler.z = math.radians(45); o.scale = (1.0, 0.75, 1)
        objs.append(_add(o, _mat("roof_dark", (0.25, 0.14, 0.09))))
        for x in (-0.22, 0.22):
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.1, depth=0.05, location=(x, -0.31, 2.3))
            o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
            objs.append(_add(o, _mat("hole", (0.05, 0.04, 0.04))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.42, 2.0))
        o = bpy.context.object; o.scale = (0.9, 0.25, 0.05)
        objs.append(_add(o, wood))
        for x in (-0.25, 0.3):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=0.11, location=(x, -0.45, 2.12))
            o = bpy.context.object; o.scale = (1.3, 0.9, 0.9)
            objs.append(_add(o, _mat("pigeon", (0.62, 0.64, 0.7))))
    elif kind in ("royal_ship", "royal_flagship", "royal_flagship_burnt"):
        # a royal ship riding at anchor beyond the reefs: dark hull with a blue band, stern castle,
        # cream sails with the fish-in-a-crown, blue pennants. The flagship has three masts; burnt = charred, smoking
        flag = kind != "royal_ship"
        burnt = kind == "royal_flagship_burnt"
        L, Wd, Hh = (7.0, 2.1, 1.0) if flag else (5.2, 1.7, 0.85)
        wood = _mat("ship_wood" + ("_burnt" if burnt else ""), (0.12, 0.08, 0.06) if burnt else (0.32, 0.2, 0.11))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1.0)
        hull = bpy.context.object
        hull.scale = (L / 2, Wd / 2, Hh)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for v in hull.data.vertices:
            v.select = v.co.z > 0.01
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.delete(type="VERT")
        bpy.ops.object.mode_set(mode="OBJECT")
        hull.location.z = Hh * 0.7
        objs.append(_add(hull, wood))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, Hh * 0.68))
        o = bpy.context.object; o.scale = (L * 0.86, Wd * 0.9, 0.06)
        objs.append(_add(o, _mat("deck_burnt" if burnt else "ship_deck", (0.07, 0.05, 0.04) if burnt else (0.2, 0.12, 0.06))))
        for side in (-1, 1):                                     # bulwarks along both sides
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0.05 * L, side * Wd * 0.44, Hh * 0.68 + 0.2))
            o = bpy.context.object; o.scale = (L * 0.78, 0.08, 0.42)
            objs.append(_add(o, wood))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -Wd / 2 + 0.02, Hh * 0.5))
        o = bpy.context.object; o.scale = (L * 0.8, 0.04, 0.16)
        objs.append(_add(o, _mat("band_burnt" if burnt else "band_blue", (0.08, 0.08, 0.1) if burnt else (0.18, 0.3, 0.62))))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(-L * 0.36, 0, Hh * 0.68 + 0.45))
        o = bpy.context.object; o.scale = (L * 0.2, Wd * 0.8, 0.9)
        objs.append(_add(o, wood))
        masts = [-0.05, 0.3] if not flag else [-0.12, 0.12, 0.34]
        sail_m = _mat("sail_burnt" if burnt else "sail_royal", (0.2, 0.18, 0.16) if burnt else (0.88, 0.84, 0.72))
        for i, mx in enumerate(masts):
            x = mx * L
            hgt = (4.2 if flag else 3.4) - (0.6 if i == len(masts) - 1 else 0)
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.09, depth=hgt, location=(x, 0, Hh * 0.68 + hgt / 2))
            m = bpy.context.object
            if burnt and i == 1:
                m.rotation_euler = (math.radians(18), math.radians(10), 0)
            objs.append(_add(m, _mat("mast", (0.1, 0.08, 0.06) if burnt else (0.36, 0.24, 0.14))))
            for k, (zf, w) in enumerate([(0.55, 1.0), (0.82, 0.75)]):
                if burnt and (i + k) % 2 == 0:
                    continue                                    # burnt away
                bpy.ops.mesh.primitive_plane_add(size=1, location=(x, -0.12, Hh * 0.68 + hgt * zf))
                sail = bpy.context.object
                sail.scale = (w * (1.5 if flag else 1.25) * (0.6 if burnt else 1), 1, 0.55 * (0.7 if burnt else 1))
                sail.rotation_euler = (math.radians(90), 0, 0)
                objs.append(_add(sail, sail_m))
                if k == 0 and not burnt:
                    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.22, depth=0.02, location=(x, -0.15, Hh * 0.68 + hgt * zf))
                    o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
                    objs.append(_add(o, _mat("seal_blue", (0.15, 0.25, 0.7))))
                    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -0.17, Hh * 0.68 + hgt * zf + 0.12))
                    o = bpy.context.object; o.scale = (0.18, 0.02, 0.08)
                    objs.append(_add(o, _mat("gold", (0.9, 0.68, 0.2))))
            if not burnt:
                bpy.ops.mesh.primitive_plane_add(size=1, location=(x + 0.3, 0, Hh * 0.68 + hgt + 0.05))
                pen = bpy.context.object; pen.scale = (0.6, 1, 0.14); pen.rotation_euler = (math.radians(90), 0, math.radians(-8))
                objs.append(_add(pen, _mat("pennant", (0.2, 0.35, 0.8))))
        if burnt:
            for j in range(12):                                 # smoke and the last flames
                x, z = rnd.uniform(-L * 0.35, L * 0.35), Hh + rnd.uniform(0.3, 3.2)
                bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=rnd.uniform(0.15, 0.32), location=(x, rnd.uniform(-0.3, 0.3), z))
                objs.append(_add(bpy.context.object, _mat("smoke", (0.25, 0.25, 0.27)) if j % 4 else _mat("ember", (0.95, 0.45, 0.12))))
    elif kind == "powder_kegs":
        # the open powder-room hatch at the bow: a grate, three black-powder kegs and a coiled fuse
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0.3, 0.05))
        o = bpy.context.object; o.scale = (1.6, 1.2, 0.1)
        objs.append(_add(o, _mat("hatch_dark", (0.06, 0.04, 0.03))))
        for i in range(5):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(-0.64 + i * 0.32, 0.3, 0.12))
            o = bpy.context.object; o.scale = (0.08, 1.2, 0.06)
            objs.append(_add(o, _mat("post", (0.3, 0.18, 0.1))))
        for x, y in [(-0.75, -0.55), (0.0, -0.75), (0.75, -0.5)]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.38, depth=0.75, location=(x, y, 0.38))
            objs.append(_add(bpy.context.object, _mat("keg", (0.45, 0.28, 0.14))))
            for z in (0.14, 0.62):
                bpy.ops.mesh.primitive_torus_add(major_radius=0.39, minor_radius=0.035, location=(x, y, z))
                objs.append(_add(bpy.context.object, _mat("hoop", (0.25, 0.25, 0.28))))
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.33, depth=0.04, location=(x, y, 0.76))
            objs.append(_add(bpy.context.object, _mat("powder", (0.08, 0.08, 0.09))))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.25, minor_radius=0.04, location=(0.2, -1.3, 0.05))
        objs.append(_add(bpy.context.object, _mat("rope", (0.62, 0.5, 0.3))))
        objs.append(_add(_segment((0.0, -0.75, 0.76), (0.2, -1.1, 0.06), 0.03, 0.03), _mat("rope", (0.62, 0.5, 0.3))))
    elif kind == "heart_of_tides":
        # a stone basin on three steps; in it a glowing heart-shaped crystal wrapped in stone rings,
        # three empty sockets around the rim (for the three parts of the Key of Tides)
        stone = _mat("deep_stone", (0.34, 0.4, 0.43))
        for i, (r, z) in enumerate([(1.9, 0.12), (1.6, 0.34), (1.3, 0.56)]):
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=0.22, location=(0, 0, z))
            o = bpy.context.object; o.scale = (1.0, 0.8, 1.0)
            objs.append(_add(o, stone if i != 1 else _mat("deep_stone_dk", (0.27, 0.32, 0.35))))
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.05, depth=0.1, location=(0, 0, 0.7))
        o = bpy.context.object; o.scale = (1.0, 0.8, 1.0)
        objs.append(_add(o, _mat("heart_water", (0.2, 0.7, 0.8))))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.55, location=(0, 0, 1.45))
        o = bpy.context.object; o.scale = (0.85, 0.7, 1.15)
        objs.append(_add(o, _mat("heart_glow", (0.55, 0.97, 1.0))))
        for k, rot in enumerate([(70, 0, 20), (70, 0, -40), (20, 70, 0)]):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.78, minor_radius=0.06, location=(0, 0, 1.45))
            o = bpy.context.object; o.rotation_euler = tuple(math.radians(a) for a in rot)
            objs.append(_add(o, _mat("ring_stone", (0.42, 0.48, 0.5))))
        for a in (90, 210, 330):
            x, y = 1.3 * math.cos(math.radians(a)), 1.04 * math.sin(math.radians(a))
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, 0.72))
            o = bpy.context.object; o.scale = (0.26, 0.26, 0.12); o.rotation_euler.z = math.radians(a)
            objs.append(_add(o, _mat("socket", (0.08, 0.1, 0.12))))
        for a in (30, 150, 270):
            x, y = 1.62 * math.cos(math.radians(a)), 1.3 * math.sin(math.radians(a))
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, 0.42))
            o = bpy.context.object; o.scale = (0.18, 0.04, 0.1); o.rotation_euler.z = math.radians(a + 90)
            objs.append(_add(o, _mat("rune", (0.45, 0.75, 0.9))))
    elif kind == "ruin_column":
        # a broken column of the sunken city: base, fluted shaft snapped off, wave runes, algae
        stone = _mat("deep_stone", (0.4, 0.46, 0.48))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0.12))
        o = bpy.context.object; o.scale = (0.9, 0.9, 0.24)
        objs.append(_add(o, _mat("deep_stone_dk", (0.3, 0.35, 0.38))))
        hgt = rnd.uniform(1.4, 2.4)
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.34, depth=hgt, location=(0, 0, 0.24 + hgt / 2))
        o = bpy.context.object
        for v in o.data.vertices:                          # snapped, uneven top
            if v.co.z > 0:
                v.co.z += rnd.uniform(-0.25, 0.1)
        objs.append(_add(o, stone))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.33, 0.9))
        o = bpy.context.object; o.scale = (0.22, 0.03, 0.05)
        objs.append(_add(o, _mat("rune", (0.45, 0.75, 0.9))))
        for x, z in [(-0.3, 0.35), (0.25, 0.5)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.14, location=(x, -0.3, z))
            o = bpy.context.object; o.scale = (1.3, 0.7, 0.8)
            objs.append(_add(o, _mat("seaweed", (0.16, 0.34, 0.22))))
        if rnd.random() < 0.6:                             # the fallen top lies next to it
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.3, depth=0.8, location=(0.75, 0.25, 0.3))
            o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, rnd.uniform(0.2, 1.2))
            objs.append(_add(o, stone))
    elif kind == "skin_map":
        # a drying rack of branches with a seal skin stretched on it: burnt lines of shore and reefs, pin holes
        wood = _mat("branch", (0.34, 0.22, 0.12))
        for x in (-0.85, 0.85):
            objs.append(_add(_segment((x, 0, 0), (x * 0.95, 0, 2.0), 0.07, 0.05), wood))
        for z in (0.35, 1.85):
            objs.append(_add(_segment((-1.0, 0, z), (1.0, 0, z + 0.04), 0.05, 0.05), wood))
        bpy.ops.mesh.primitive_circle_add(vertices=14, radius=1.0, fill_type="NGON", location=(0, -0.03, 1.1))
        skin = bpy.context.object
        skin.rotation_euler = (math.radians(90), 0, 0)
        skin.scale = (0.72, 0.68, 1)
        for i, v in enumerate(skin.data.vertices):          # lobes: flippers and head of the seal
            f = 1.0 + 0.18 * math.sin(i * 2.7) + (0.22 if i in (0, 7) else 0)
            v.co.x *= f
            v.co.y *= f
        objs.append(_add(skin, _mat("sealskin", (0.62, 0.5, 0.36))))
        ink = _mat("burnt", (0.16, 0.1, 0.07))
        for a, b in [((-0.5, 1.5), (-0.1, 1.2)), ((-0.1, 1.2), (0.2, 1.35)), ((0.2, 1.35), (0.5, 1.0)),
                     ((-0.45, 0.85), (0.0, 0.7)), ((0.0, 0.7), (0.45, 0.8)), ((-0.25, 1.05), (0.1, 0.95))]:
            objs.append(_add(_segment((a[0], -0.07, a[1]), (b[0], -0.07, b[1]), 0.025, 0.025), ink))
        for x, z in [(-0.3, 1.3), (0.05, 1.1), (0.3, 0.9), (-0.15, 0.8), (0.35, 1.2)]:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=4, radius=0.035, location=(x, -0.08, z))
            objs.append(_add(bpy.context.object, _mat("pinhole", (0.05, 0.04, 0.04))))
        for x, z in [(-0.75, 1.75), (0.75, 1.75), (-0.75, 0.45), (0.75, 0.45)]:
            objs.append(_add(_segment((x * 1.1, -0.02, z), (x * 0.8, -0.04, z + (-0.1 if z > 1 else 0.1)), 0.02, 0.02),
                             _mat("thong", (0.45, 0.32, 0.2))))
    elif kind == "pine":
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.16, depth=0.8, location=(0, 0, 0.4))
        objs.append(_add(bpy.context.object, _mat("bark", (0.32, 0.17, 0.08))))
        for i, (z, rad, h) in enumerate([(0.75, 1.0, 1.2), (1.45, 0.78, 1.05), (2.05, 0.55, 0.95)]):
            bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=rad, depth=h, location=(0, 0, z + h / 2))
            o = bpy.context.object; o.rotation_euler.z = rnd.uniform(0, 1)
            objs.append(_add(o, _mat("pine", (0.10, 0.36, 0.20))))
    return objs


# ---------- procedural creatures (no rig: every frame is posed by code) ----------
def _empty(name, parent=None, loc=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.parent = parent
    e.location = loc
    return e


def build_crab():
    root = _empty("root")
    body_pivot = _empty("body_pivot", root, (0, 0, 0.42))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.6)
    body = bpy.context.object
    body.scale = (1.0, 0.75, 0.36)
    body.parent = body_pivot
    _add(body, _mat("shell", (0.62, 0.22, 0.12)))
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.035, depth=0.25, location=(side * 0.16, -0.32, 0.2))
        st = bpy.context.object; st.parent = body_pivot
        _add(st, _mat("leg", (0.45, 0.16, 0.1)))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=4, radius=0.07, location=(side * 0.16, -0.32, 0.34))
        ey = bpy.context.object; ey.parent = body_pivot
        _add(ey, _mat("eye", (0.05, 0.05, 0.05)))
    parts = {"root": root, "body": body_pivot, "legs": [], "arms": []}
    for side in (-1, 1):
        for k in range(3):
            hip = _empty("hip", body_pivot, (side * 0.5, -0.18 + k * 0.24, -0.02))
            bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.045, depth=0.7)
            leg = bpy.context.object
            leg.parent = hip
            leg.location = (side * 0.3, 0, -0.18)
            leg.rotation_euler = (0, math.radians(90 - side * 35 * -1) if side > 0 else math.radians(90 - 35), 0)
            leg.rotation_euler = (0, math.radians(55) * side, 0)
            _add(leg, _mat("leg", (0.45, 0.16, 0.1)))
            parts["legs"].append((hip, side, k))
        arm = _empty("arm", body_pivot, (side * 0.4, -0.42, 0.02))
        bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.06, depth=0.34)
        seg = bpy.context.object
        seg.parent = arm
        seg.location = (side * 0.06, -0.12, 0.02)
        seg.rotation_euler = (math.radians(90), 0, math.radians(20) * side)
        _add(seg, _mat("leg", (0.45, 0.16, 0.1)))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.22)
        claw = bpy.context.object
        claw.parent = arm
        claw.location = (side * 0.12, -0.28, 0.05)
        claw.scale = (0.8, 1.3, 0.7)
        _add(claw, _mat("shell", (0.62, 0.22, 0.12)))
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.08, depth=0.3, location=(side * 0.18, -0.58, 0.1))
        tip = bpy.context.object; tip.parent = arm; tip.rotation_euler = (math.radians(-90), 0, 0)
        _add(tip, _mat("claw_tip", (0.15, 0.08, 0.06)))
        parts["arms"].append((arm, side))
    return parts


def pose_crab(parts, anim, t):
    body, legs, arms = parts["body"], parts["legs"], parts["arms"]
    body.location = (0, 0, 0.42)
    body.rotation_euler = (0, 0, 0)
    two_pi = 6.283
    for hip, side, k in legs:
        hip.rotation_euler = (0, 0, 0)
    for arm, side in arms:
        arm.rotation_euler = (0, 0, 0)
    if anim == "idle":
        body.location.z = 0.42 + 0.025 * math.sin(two_pi * t)
        for arm, side in arms:
            arm.rotation_euler.x = 0.12 * math.sin(two_pi * t + side)
    elif anim == "walk":
        for hip, side, k in legs:
            ph = two_pi * t + k * 2.1 + (math.pi if side > 0 else 0)
            hip.rotation_euler.z = 0.45 * math.sin(ph)
            hip.rotation_euler.y = 0.25 * max(0.0, math.cos(ph)) * side
        body.location.z = 0.42 + 0.03 * abs(math.sin(two_pi * t * 2))
        body.rotation_euler.y = 0.06 * math.sin(two_pi * t)
    elif anim == "warn":
        for arm, side in arms:
            arm.rotation_euler.x = 0.9 + 0.12 * math.sin(two_pi * t * 2)
            arm.rotation_euler.y = -0.35 * side
        body.location.z = 0.46
    elif anim == "attack":
        lift = math.sin(min(1.0, t / 0.4) * math.pi / 2) if t < 0.4 else max(0.0, 1.0 - (t - 0.4) / 0.15)
        slam = 0.0 if t < 0.4 else (min(1.0, (t - 0.4) / 0.15) if t < 0.7 else max(0.0, 1 - (t - 0.7) / 0.3))
        for arm, side in arms:
            arm.rotation_euler.x = 1.1 * lift - 0.6 * slam
        body.rotation_euler.x = -0.15 * slam
        body.location.y = -0.12 * slam
    elif anim == "hit":
        body.location.y = 0.12 * math.sin(math.pi * t)
        body.rotation_euler.x = 0.25 * math.sin(math.pi * t)
    elif anim == "death":
        body.rotation_euler.y = math.pi * min(1.0, t * 1.3)
        body.location.z = 0.42 + 0.3 * math.sin(math.pi * min(1.0, t * 1.3)) - 0.1 * t
        for hip, side, k in legs:
            hip.rotation_euler.y = -0.6 * side * t


CREATURES = {"crab": (build_crab, pose_crab)}


def render_creature(ch):
    reset()
    setup_scene(ch["canvas"][0], ch["canvas"][1], ch["foot_y"])
    build, pose = CREATURES[ch["creature"]]
    parts = build()
    parts["root"].scale = (ch.get("scale", 1.0),) * 3
    toonify_all()
    out_dir = os.path.join(OUT, "characters", ch["name"])
    os.makedirs(out_dir, exist_ok=True)
    for anim in ch["anims"]:
        n, loop = anim["frames"], anim["loop"]
        for d in ch.get("dirs", list(DIRS)):
            parts["root"].rotation_euler = (0, 0, math.radians(DIRS[d]))
            for i in range(n):
                t = i / n if loop else i / max(n - 1, 1)
                pose(parts, anim["name"], t)
                bpy.context.view_layer.update()
                render_to(os.path.join(out_dir, f"{anim['name']}_{d}_{i:02d}.png"))
    print("DONE creature", ch["name"])


# ---------- item icons ----------
def build_icon_procedural(kind, ic):
    col = tuple(ic.get("color", (0.8, 0.8, 0.8)))
    if kind == "amber":
        for loc, r in [((0, 0, 0), 1.0), ((0.9, 0.3, -0.3), 0.6), ((-0.7, -0.2, -0.4), 0.5)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=loc)
            o = bpy.context.object; o.scale = (1, 0.85, 0.75)
            _add(o, _mat("amber", (0.95, 0.52, 0.06)))
    elif kind == "potion":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=7, radius=0.8, location=(0, 0, 0))
        _add(bpy.context.object, _mat("liquid" + str(col), col))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.26, depth=0.6, location=(0, 0, 0.95))
        _add(bpy.context.object, _mat("glass", (0.78, 0.88, 0.9)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.2, depth=0.3, location=(0, 0, 1.35))
        _add(bpy.context.object, _mat("cork", (0.55, 0.36, 0.2)))
    elif kind == "fish":
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=(0, 0, 0))
        o = bpy.context.object; o.scale = (1.5, 0.4, 0.6)
        _add(o, _mat("fish" + str(ic.get("color", "")), tuple(ic.get("color", (0.78, 0.52, 0.26)))))
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.6, depth=0.8, location=(-1.7, 0, 0))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0); o.scale = (1, 0.3, 1)
        _add(o, _mat("fish_tail", (0.6, 0.38, 0.18)))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=4, radius=0.13, location=(1.0, -0.35, 0.15))
        _add(bpy.context.object, _mat("eye", (0.05, 0.05, 0.05)))
    elif kind == "bone":
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.17, depth=2.2, location=(0, 0, 0))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
        _add(o, _mat("bone", (0.9, 0.86, 0.74)))
        for x in (-1.1, 1.1):
            for y in (-0.2, 0.2):
                bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=0.3, location=(x, y, 0))
                _add(bpy.context.object, _mat("bone", (0.9, 0.86, 0.74)))
    elif kind == "ring":
        bpy.ops.mesh.primitive_torus_add(major_radius=0.8, minor_radius=0.17, major_segments=16, minor_segments=6)
        o = bpy.context.object; o.rotation_euler = (math.radians(70), 0, 0)
        _add(o, _mat("gold", (0.9, 0.68, 0.2)))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.32, location=(0, 0.25, 0.8))
        _add(bpy.context.object, _mat("gem" + str(col), col))
    elif kind == "herb":
        for i, a in enumerate([0, 2.1, 4.2]):
            bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.06, depth=1.6, location=(0.25 * math.cos(a), 0.25 * math.sin(a), 0.8))
            o = bpy.context.object; o.rotation_euler = (0.25 * math.sin(a), 0.25 * math.cos(a), 0)
            _add(o, _mat("stem", (0.25, 0.5, 0.18)))
            for z in (0.7, 1.2):
                bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.28, location=(0.4 * math.cos(a), 0.4 * math.sin(a), z))
                o = bpy.context.object; o.scale = (1.2, 0.5, 0.45)
                _add(o, _mat("leafh", (0.35, 0.68, 0.3)))
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.2, location=(0.3 * math.cos(a), 0.3 * math.sin(a), 1.65))
            _add(bpy.context.object, _mat("bloom" + str(col), col))
    elif kind == "page":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.1, 0.04, 1.4); o.rotation_euler = (0, math.radians(8), 0)
        _add(o, _mat("paper2", (0.86, 0.8, 0.62)))
        for i in range(5):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(-0.05, -0.05, 0.45 - i * 0.22))
            o = bpy.context.object; o.scale = (0.8 - (0.3 if i == 4 else 0), 0.02, 0.05)
            _add(o, _mat("ink", (0.25, 0.2, 0.18)))
    elif kind == "net":
        for i in range(5):
            bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.04, depth=2.0, location=(-0.8 + i * 0.4, 0, 0))
            _add(bpy.context.object, _mat("rope", (0.62, 0.5, 0.3)))
            bpy.ops.mesh.primitive_cylinder_add(vertices=4, radius=0.04, depth=1.8, location=(0, 0, -0.8 + i * 0.4))
            o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
            _add(o, _mat("rope", (0.62, 0.5, 0.3)))
        for x, z in [(-0.9, 0.9), (0.9, 0.9), (0.0, -0.95)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.22, location=(x, -0.1, z))
            _add(bpy.context.object, _mat("float", (0.85, 0.25, 0.2)))
    elif kind == "package":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.4, 1.0, 0.8)
        _add(o, _mat("wrap", (0.68, 0.56, 0.38)))
        for rot in (0, 90):
            bpy.ops.mesh.primitive_cube_add(size=1)
            o = bpy.context.object; o.scale = (1.45 if rot == 0 else 0.06, 0.06 if rot == 0 else 1.05, 0.83)
            _add(o, _mat("cord", (0.35, 0.2, 0.12)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.16, depth=0.05, location=(0, -0.52, 0.1))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("seal", (0.7, 0.1, 0.1)))
    elif kind == "salt":
        r = random.Random(4)
        for i in range(9):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=0, radius=r.uniform(0.25, 0.42),
                location=(r.uniform(-0.6, 0.6), r.uniform(-0.3, 0.3), r.uniform(0, 0.45)))
            o = bpy.context.object; o.rotation_euler = (r.uniform(0, 3), r.uniform(0, 3), 0)
            _add(o, _mat("salt", (0.12, 0.11, 0.14)))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=0, radius=0.2, location=(0.1, -0.35, 0.5))
        _add(bpy.context.object, _mat("salt_hl", (0.5, 0.45, 0.6)))
    elif kind == "map":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.6, 0.04, 1.2)
        _add(o, _mat("parch", (0.85, 0.75, 0.52)))
        for i in range(4):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.25 + i * 0.13, minor_radius=0.025, location=(0.15, -0.05, 0.05))
            o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0); o.scale = (1.3, 1, 0.8)
            _add(o, _mat("tideink", (0.15, 0.35, 0.65)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.1, depth=1.3, location=(-0.8, -0.05, 0))
        _add(bpy.context.object, _mat("roll", (0.7, 0.6, 0.4)))
    elif kind == "lockpick":
        for i, (dx, rot) in enumerate([(-0.15, 10), (0.15, -12)]):
            bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.06, depth=2.0, location=(dx, 0, 0))
            o = bpy.context.object; o.rotation_euler = (0, math.radians(rot), 0)
            _add(o, _mat("iron", (0.55, 0.56, 0.6)))
            bpy.ops.mesh.primitive_cylinder_add(vertices=5, radius=0.06, depth=0.35, location=(dx + 0.12 * (1 if i else -1), 0, 1.0))
            o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
            _add(o, _mat("iron", (0.55, 0.56, 0.6)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.3, minor_radius=0.07, location=(0, 0, -1.05))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("ring_iron", (0.4, 0.4, 0.45)))
    elif kind == "medallion":
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.7, depth=0.12)
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("medal", (0.6, 0.62, 0.68)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.08, 0))
        o = bpy.context.object; o.scale = (0.5, 0.05, 0.12)
        _add(o, _mat("medal_mark", (0.2, 0.3, 0.55)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.18, minor_radius=0.05, location=(0, 0, 0.82))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("medal", (0.6, 0.62, 0.68)))
    elif kind == "shell":
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0)
        o = bpy.context.object; o.scale = (1.0, 0.75, 0.32)
        _add(o, _mat("shell", (0.62, 0.22, 0.12)))
        for x, y in [(-0.4, -0.3), (0.3, -0.2), (0.0, -0.5)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.12, location=(x, y, 0.25))
            _add(bpy.context.object, _mat("shell_spot", (0.85, 0.5, 0.3)))
    elif kind == "singing_stone":
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0)
        o = bpy.context.object; o.scale = (1.0, 0.8, 0.7)
        _add(o, _mat("stone_blue", (0.35, 0.45, 0.55)))
        for i, (x, z) in enumerate([(-0.3, 0.2), (0.1, -0.1), (0.35, 0.3)]):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -0.75, z))
            o = bpy.context.object; o.scale = (0.08, 0.05, 0.35)
            _add(o, _mat("rune_glow", (0.6, 0.95, 1.0)))
    elif kind == "letter_royal":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.2, 0.04, 1.5)
        _add(o, _mat("paper_fine", (0.95, 0.92, 0.82)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.26, depth=0.08, location=(0, -0.06, -0.2))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("seal_blue", (0.15, 0.25, 0.7)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.05, 0.55))
        o = bpy.context.object; o.scale = (0.8, 0.02, 0.08)
        _add(o, _mat("ink", (0.25, 0.2, 0.18)))
    elif kind == "rib":
        _add(_segment((-1.2, 0, -0.9), (-0.3, 0, 0.5), 0.2, 0.17), _mat("bone", (0.9, 0.86, 0.74)))
        _add(_segment((-0.3, 0, 0.5), (0.9, 0, 1.0), 0.17, 0.1), _mat("bone", (0.9, 0.86, 0.74)))
    elif kind == "tar":
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.75, depth=1.3)
        _add(bpy.context.object, _mat("keg", (0.45, 0.28, 0.14)))
        for z in (-0.45, 0.45):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.77, minor_radius=0.06, location=(0, 0, z))
            _add(bpy.context.object, _mat("hoop", (0.25, 0.25, 0.28)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.66, depth=0.1, location=(0, 0, 0.66))
        _add(bpy.context.object, _mat("tar", (0.06, 0.05, 0.05)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.2, -0.74, 0.35))
        o = bpy.context.object; o.scale = (0.14, 0.05, 0.5)
        _add(o, _mat("tar", (0.06, 0.05, 0.05)))
    elif kind == "sail":
        for i in range(3):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0.06 * i, 0, -0.35 + i * 0.32))
            o = bpy.context.object; o.scale = (1.9 - i * 0.2, 1.1, 0.3); o.rotation_euler.z = 0.08 * i
            _add(o, _mat("canvas", (0.86, 0.82, 0.7) if i % 2 == 0 else (0.78, 0.74, 0.62)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.62, minor_radius=0.06, location=(0, 0, 0.05))
        o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0); o.scale = (1, 1.0, 0.8)
        _add(o, _mat("rope", (0.62, 0.5, 0.3)))
    elif kind == "tooth":
        bpy.ops.mesh.primitive_torus_add(major_radius=0.9, minor_radius=0.05, location=(0, 0, 0.5))
        o = bpy.context.object; o.rotation_euler = (math.radians(75), 0, 0)
        _add(o, _mat("leather", (0.4, 0.25, 0.14)))
        _add(_segment((0, -0.1, -0.15), (0.12, -0.1, -1.3), 0.32, 0.05), _mat("bone", (0.93, 0.9, 0.8)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.03, -0.42, -0.5))
        o = bpy.context.object; o.scale = (0.18, 0.02, 0.06)
        _add(o, _mat("rune_glow", (0.6, 0.95, 1.0)))
    elif kind == "bone_rose":
        bone = _mat("bone", (0.9, 0.86, 0.74))
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.45, depth=0.12)
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, bone)
        for i in range(8):
            a = math.radians(i * 45 + 90)
            ln = 1.35 if i == 4 else (1.0 if i % 2 == 0 else 0.7)
            _add(_segment((0.3 * math.cos(a), -0.02, 0.3 * math.sin(a)), (ln * math.cos(a), -0.02, ln * math.sin(a)), 0.12, 0.02), bone)
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.14, depth=0.16, location=(0, -0.05, 0))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("rune_glow", (0.6, 0.95, 1.0)))
    elif kind == "tide_key":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.55))
        o = bpy.context.object; o.scale = (0.55, 0.3, 0.9)
        _add(o, _mat("deep_stone", (0.4, 0.46, 0.48)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.55, minor_radius=0.13, location=(0, 0, 0.45))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("bone", (0.9, 0.86, 0.74)))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.3, location=(0, -0.02, 0.45))
        _add(bpy.context.object, _mat("stone_blue", (0.35, 0.45, 0.55)))
        for z in (-0.3, -0.75):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.16, z))
            o = bpy.context.object; o.scale = (0.4, 0.02, 0.05)
            _add(o, _mat("rune_glow", (0.6, 0.95, 1.0)))
    elif kind == "stone_tablet":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.3, 0.22, 1.6); o.rotation_euler = (0, math.radians(6), 0)
        _add(o, _mat("deep_stone", (0.4, 0.46, 0.48)))
        for i in range(4):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.18 + i * 0.12, minor_radius=0.03, location=(0.0, -0.13, 0.25))
            o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0); o.scale = (1.2, 1, 0.75)
            _add(o, _mat("rune", (0.45, 0.75, 0.9)))
        for z in (-0.35, -0.55):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.13, z))
            o = bpy.context.object; o.scale = (0.9, 0.02, 0.05)
            _add(o, _mat("notch", (0.14, 0.14, 0.17)))
    elif kind == "stone_eye":
        bpy.ops.mesh.primitive_torus_add(major_radius=0.9, minor_radius=0.05, location=(0, 0, 0.55))
        o = bpy.context.object; o.rotation_euler = (math.radians(75), 0, 0)
        _add(o, _mat("leather", (0.4, 0.25, 0.14)))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.6, location=(0, -0.1, -0.5))
        o = bpy.context.object; o.scale = (1, 0.6, 1)
        _add(o, _mat("deep_stone", (0.45, 0.5, 0.52)))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.26, location=(0, -0.42, -0.5))
        o = bpy.context.object; o.scale = (1, 0.4, 1)
        _add(o, _mat("heart_glow", (0.55, 0.97, 1.0)))
    elif kind == "skin_map":
        bpy.ops.mesh.primitive_circle_add(vertices=14, radius=1.0, fill_type="NGON")
        skin = bpy.context.object
        skin.rotation_euler = (math.radians(90), 0, 0)
        skin.scale = (1.35, 1.1, 1)
        for i, v in enumerate(skin.data.vertices):
            f = 1.0 + 0.16 * math.sin(i * 2.7) + (0.2 if i in (0, 7) else 0)
            v.co.x *= f
            v.co.y *= f
        _add(skin, _mat("sealskin", (0.62, 0.5, 0.36)))
        ink = _mat("burnt", (0.16, 0.1, 0.07))
        for a, b in [((-0.9, 0.5), (-0.2, 0.15)), ((-0.2, 0.15), (0.3, 0.35)), ((0.3, 0.35), (0.9, -0.2)),
                     ((-0.8, -0.4), (0.0, -0.6)), ((0.0, -0.6), (0.7, -0.45))]:
            _add(_segment((a[0], -0.05, a[1]), (b[0], -0.05, b[1]), 0.05, 0.05), ink)
        for x, z in [(-0.5, 0.25), (0.05, 0.05), (0.5, -0.1), (-0.3, -0.3)]:
            bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=4, radius=0.07, location=(x, -0.06, z))
            _add(bpy.context.object, _mat("pinhole", (0.05, 0.04, 0.04)))
    elif kind == "sealed_box":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.6, 1.1, 1.0)
        _add(o, _mat("boxwood", (0.42, 0.27, 0.14)))
        for x in (-0.55, 0.55):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, 0))
            o = bpy.context.object; o.scale = (0.14, 1.14, 1.04)
            _add(o, _mat("iron", (0.3, 0.3, 0.34)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.57, 0.1))
        o = bpy.context.object; o.scale = (0.32, 0.06, 0.36)
        _add(o, _mat("iron", (0.3, 0.3, 0.34)))
        if ic.get("broken"):
            for dx, rz in [(-0.12, -20), (0.14, 25)]:
                bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.22, depth=0.06, location=(dx, -0.64, 0.05 + dx * 0.4))
                o = bpy.context.object; o.rotation_euler = (math.radians(90), math.radians(rz), 0); o.scale = (0.55, 1, 1)
                _add(o, _mat("seal_blue", (0.15, 0.25, 0.7)))
        else:
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.24, depth=0.06, location=(0, -0.64, 0.1))
            o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
            _add(o, _mat("seal_blue", (0.15, 0.25, 0.7)))
    elif kind == "tankard":
        wood = _mat("keg", (0.45, 0.28, 0.14))
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.75, depth=1.7)
        _add(bpy.context.object, wood)
        for z in (-0.6, 0.45):
            bpy.ops.mesh.primitive_torus_add(major_radius=0.77, minor_radius=0.09, location=(0, 0, z))
            _add(bpy.context.object, _mat("hoop_lt", (0.5, 0.5, 0.55)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.14, location=(0.95, 0, -0.05))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("handle", (0.33, 0.2, 0.1)))
        for x, y, r in [(-0.4, -0.2, 0.42), (0.15, -0.35, 0.46), (0.45, 0.1, 0.4), (-0.1, 0.3, 0.42), (-0.5, -0.45, 0.28)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(x, y, 0.95))
            _add(bpy.context.object, _mat("foam", (0.96, 0.91, 0.76)))
    elif kind == "stew":
        bpy.ops.mesh.primitive_cone_add(vertices=14, radius1=0.6, radius2=1.15, depth=0.85)
        _add(bpy.context.object, _mat("bowl", (0.5, 0.32, 0.17)))
        bpy.ops.mesh.primitive_torus_add(major_radius=1.12, minor_radius=0.1, location=(0, 0, 0.42))
        _add(bpy.context.object, _mat("bowl_rim", (0.36, 0.22, 0.11)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=14, radius=1.05, depth=0.1, location=(0, 0, 0.44))
        _add(bpy.context.object, _mat("broth", (0.8, 0.45, 0.14)))
        for x, y, r, c in [(-0.4, -0.2, 0.26, (0.93, 0.87, 0.74)), (0.1, 0.35, 0.26, (0.93, 0.87, 0.74)), (0.35, -0.35, 0.2, (0.85, 0.25, 0.1)),
                           (-0.05, -0.55, 0.15, (0.35, 0.62, 0.22)), (-0.6, 0.3, 0.16, (0.35, 0.62, 0.22)), (0.65, 0.2, 0.15, (0.35, 0.62, 0.22))]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=r, location=(x, y, 0.52))
            _add(bpy.context.object, _mat("bit" + str(c), c))
        _add(_segment((0.5, 0.2, 0.5), (1.35, 0.3, 1.35), 0.1, 0.12), _mat("spoon", (0.72, 0.55, 0.32)))
    elif kind == "mapping_tools":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, -0.1))
        o = bpy.context.object; o.scale = (1.9, 0.04, 1.5)
        _add(o, _mat("parch", (0.85, 0.75, 0.52)))
        for z in (-0.85, 0.65):
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.14, depth=2.1, location=(0, -0.02, z))
            o = bpy.context.object; o.rotation_euler = (0, math.radians(90), 0)
            _add(o, _mat("roll", (0.66, 0.54, 0.33)))
        for a, b in [((-0.8, 0.2), (-0.45, 0.35)), ((-0.45, 0.35), (-0.15, 0.15)), ((-0.75, -0.45), (-0.4, -0.55))]:
            _add(_segment((a[0], -0.05, a[1]), (b[0], -0.05, b[1]), 0.06, 0.06), _mat("tideink", (0.15, 0.35, 0.65)))
        brass = _mat("steel_lt", (0.62, 0.64, 0.7))
        for x in (-0.3, 0.75):                            # a pair of dividers
            _add(_segment((0.25, -0.25, 1.15), (x, -0.25, -0.75), 0.12, 0.05), brass)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.22, location=(0.25, -0.28, 1.15))
        _add(bpy.context.object, _mat("gold", (0.9, 0.68, 0.2)))
    elif kind == "crab":
        shell = _mat("crab" + str(col), col)
        dark = _mat("crab_leg" + str(col), tuple(c * 0.72 for c in col))
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.85)
        o = bpy.context.object; o.scale = (1.15, 0.8, 0.6)
        _add(o, shell)
        for s in (-1, 1):
            for z in (-0.35, -0.6):
                _add(_segment((0.6 * s, 0, z * 0.4), (1.45 * s, 0, z), 0.13, 0.07), dark)
            _add(_segment((0.75 * s, -0.1, 0.15), (1.25 * s, -0.1, 0.65), 0.16, 0.16), dark)
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=0.38, location=(1.2 * s, -0.1, 0.95))
            _add(bpy.context.object, shell)
            _add(_segment((1.35 * s, -0.1, 1.05), (1.1 * s, -0.1, 1.6), 0.18, 0.03), shell)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=6, ring_count=4, radius=0.13, location=(0.28 * s, -0.5, 0.45))
            _add(bpy.context.object, _mat("eye", (0.05, 0.05, 0.05)))
    elif kind == "crab_meat":
        for x, y, r in [(-0.35, 0, 0.62), (0.15, 0.05, 0.5), (-0.75, 0, 0.4)]:
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(x, y, -0.1))
            o = bpy.context.object; o.scale = (1, 0.8, 0.85)
            _add(o, _mat("meat", (0.96, 0.78, 0.72)))
        shell = _mat("shell", (0.62, 0.22, 0.12))
        _add(_segment((0.35, 0, -0.1), (0.95, 0, 0.2), 0.42, 0.45), shell)
        _add(_segment((0.95, 0, 0.35), (1.35, 0, 1.1), 0.3, 0.05), shell)
        _add(_segment((1.05, 0, 0.1), (1.75, 0, 0.6), 0.28, 0.05), shell)
    elif kind == "dividers":
        brass = _mat("gold", (0.9, 0.68, 0.2))
        for x in (-0.6, 0.6):
            _add(_segment((0, 0, 1.0), (x, 0, -1.2), 0.16, 0.05), brass)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=6, radius=0.28, location=(0, -0.05, 1.05))
        _add(bpy.context.object, _mat("brass_dk", (0.62, 0.44, 0.14)))
        _add(_segment((-0.32, -0.05, -0.15), (0.32, -0.05, -0.15), 0.07, 0.07), _mat("brass_dk", (0.62, 0.44, 0.14)))
    elif kind == "harpoon":
        _add(_segment((0, 0, -1.6), (0, 0, 0.7), 0.11, 0.1), _mat("spoon", (0.6, 0.43, 0.24)))
        iron = _mat("iron", (0.55, 0.56, 0.6))
        _add(_segment((0, 0, 0.6), (0, 0, 1.7), 0.17, 0.02), iron)
        for s in (-1, 1):
            _add(_segment((0.02 * s, 0, 1.2), (0.36 * s, 0, 0.72), 0.06, 0.04), iron)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.14, minor_radius=0.07, location=(0, 0, 0.55))
        _add(bpy.context.object, _mat("rope", (0.62, 0.5, 0.3)))
    elif kind == "fang":
        bone = _mat("bone", (0.93, 0.9, 0.8))
        _add(_segment((0, 0, -0.1), (0.1, 0, 0.8), 0.3, 0.24), bone)
        _add(_segment((0.1, 0, 0.8), (0.42, 0, 1.6), 0.24, 0.03), bone)
        _add(_segment((0, 0, -1.2), (0, 0, -0.1), 0.18, 0.2), _mat("leather", (0.4, 0.25, 0.14)))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.27, minor_radius=0.09, location=(0, 0, -0.12))
        _add(bpy.context.object, _mat("cord_blue", (0.3, 0.5, 0.65)))
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0.05, -0.26, 0.4))
        o = bpy.context.object; o.scale = (0.08, 0.04, 0.4)
        _add(o, _mat("rune_glow", (0.6, 0.95, 1.0)))
    elif kind == "letter":
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.object; o.scale = (1.2, 0.04, 1.5)
        _add(o, _mat("paper", (0.92, 0.86, 0.68)))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.22, depth=0.08, location=(0, -0.06, -0.2))
        o = bpy.context.object; o.rotation_euler = (math.radians(90), 0, 0)
        _add(o, _mat("seal", (0.7, 0.1, 0.1)))


def render_icon(ic):
    global TINT
    TINT = None
    reset()
    size = ic.get("size", 24)
    if "procedural" in ic:
        build_icon_procedural(ic["procedural"], ic)
    else:
        bpy.ops.import_scene.gltf(filepath=os.path.join(TOOLS, ic["model"]))
        if "meshes" in ic:
            for o in list(bpy.data.objects):
                if o.type == "MESH" and o.name not in ic["meshes"]:
                    bpy.data.objects.remove(o)
            for o in bpy.data.objects:
                if o.type == "ARMATURE":
                    o.data.pose_position = "REST"
        if "recolor" in ic:
            recolor_images(ic["recolor"])
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    root = bpy.data.objects.new("IconRoot", None)
    bpy.context.scene.collection.objects.link(root)
    for o in bpy.data.objects:
        if o.parent is None and o is not root:
            o.parent = root
    root.rotation_euler = [math.radians(a) for a in ic.get("rot", [0, 0, 0])]
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in meshes:
        ev = o.evaluated_get(deps)
        pts += [o.matrix_world @ Vector(c) for c in ev.bound_box]
    elev = math.radians(ic.get("elev", 20))
    xs = [v.x for v in pts]
    us = [v.y * math.sin(elev) + v.z * math.cos(elev) for v in pts]
    cx, cu = (min(xs) + max(xs)) / 2, (min(us) + max(us)) / 2
    extent = max(max(xs) - min(xs), max(us) - min(us))
    ppu = (size - 4) / extent
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = True
    try:
        sc.render.filter_size = 0.0
        sc.eevee.taa_render_samples = 1
    except Exception:
        pass
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    cam_data = bpy.data.cameras.new("IconCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = size / ppu
    cam = bpy.data.objects.new("IconCam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    target = Vector((cx, 0, cu / math.cos(elev)))
    cam.location = target + Vector((0, -50 * math.cos(elev), 50 * math.sin(elev)))
    cam.rotation_euler = (math.pi / 2 - elev, 0, 0)
    cam_data.clip_end = 200
    toonify_all()
    out_dir = os.path.join(OUT, "icons")
    os.makedirs(out_dir, exist_ok=True)
    render_to(os.path.join(out_dir, ic["name"] + ".png"))
    print("DONE icon", ic["name"])


for ch in JOB.get("characters", []):
    if ONLY is None or ONLY == ch["name"] or ONLY == "characters":
        if "creature" in ch:
            render_creature(ch)
        else:
            render_character(ch)
for p in JOB.get("props", []):
    if ONLY is None or ONLY == p["name"] or ONLY == "props":
        render_prop(p)
for ic in JOB.get("icons", []):
    if ONLY is None or ONLY == ic["name"] or ONLY == "icons":
        render_icon(ic)
