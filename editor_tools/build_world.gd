extends Node
## Builds Godot resources from the generated assets:
##   - SpriteFrames for every character sheet (assets/sprites/characters/*/*.json)
##   - TileSet with "Match Corners" terrains (Trawa / Ziemia / Woda) + water collision
##   - scenes/world.tscn from data/map.json
## Run: godot --headless --path . res://editor_tools/build.tscn
## (runs as a normal scene so the autoloads Data/State exist when game scripts are compiled)

const T := 32
const NO_COLLISION := ["bush_1", "bush_2", "driftwood", "pier", "rowboat", "bone_boat", "royal_ship", "royal_flagship",
	"royal_flagship_burnt"]
const SPECIAL := {"campfire": "res://scenes/campfire.tscn", "lantern": "res://scenes/lantern.tscn", "fireplace": "res://scenes/campfire.tscn",
	"alchemy_table": "res://scenes/station.tscn", "tide_sign": "res://scenes/station.tscn",
	"skin_map": "res://scenes/station.tscn", "powder_kegs": "res://scenes/station.tscn", "lodka": "res://scenes/station.tscn"}
const FLAT := ["grobla", "pier", "f_rug", "f_rug_oval"]      # lie on the ground: no collision, under everyone's feet
const TREES := ["tree_round_1", "tree_round_2", "tree_round_3", "pine_1"]


func _ready() -> void:
	for c in DirAccess.get_directories_at("res://assets/sprites/characters"):
		if not c.ends_with("_u"):               # "_u" = the unarmed set, merged into its character by build_frames
			build_frames(c)
	var tileset := build_tileset()
	build_world(tileset)
	var its := build_interior_tileset()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/interiors"))
	for f in DirAccess.get_files_at("res://data/interiors"):
		if f.ends_with(".json"):
			build_interior("res://data/interiors/" + f, its)
	print("BUILD OK")
	get_tree().quit()


func read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func build_frames(name: String) -> void:
	var base := "res://assets/sprites/characters/%s/%s" % [name, name]
	var meta: Dictionary = read_json(base + ".json")
	var tex: Texture2D = load(base + ".png")
	var fw := int(meta.frame_size[0])
	var fh := int(meta.frame_size[1])
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim_name in meta.anims:
		var a: Dictionary = meta.anims[anim_name]
		for d in a.rows:
			var an := "%s_%s" % [anim_name, d]
			sf.add_animation(an)
			sf.set_animation_speed(an, a.fps)
			sf.set_animation_loop(an, a.loop)
			for i in int(a.frames):
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(i * fw, int(a.rows[d]) * fh, fw, fh)
				sf.add_frame(an, at)
	# "<look>_u" sheets (weapon sheathed) become extra animations "idle_u_*", "walk_u_*"
	var ubase := "res://assets/sprites/characters/%s_u/%s_u" % [name, name]
	if FileAccess.file_exists(ubase + ".json"):
		var um: Dictionary = read_json(ubase + ".json")
		var utex: Texture2D = load(ubase + ".png")
		for anim_name in um.anims:
			var a: Dictionary = um.anims[anim_name]
			for d in a.rows:
				var an := "%s_u_%s" % [anim_name, d]
				sf.add_animation(an)
				sf.set_animation_speed(an, a.fps)
				sf.set_animation_loop(an, a.loop)
				for i in int(a.frames):
					var at := AtlasTexture.new()
					at.atlas = utex
					at.region = Rect2(i * fw, int(a.rows[d]) * fh, fw, fh)
					sf.add_frame(an, at)
	ResourceSaver.save(sf, base + "_frames.tres")


func _corner_bits(td: TileData, tl: int, tr: int, bl: int, br: int) -> void:
	td.set_terrain_peering_bit(TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER, tl)
	td.set_terrain_peering_bit(TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER, tr)
	td.set_terrain_peering_bit(TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER, bl)
	td.set_terrain_peering_bit(TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER, br)


func build_tileset() -> TileSet:
	var meta: Dictionary = read_json("res://assets/tiles/terrain.json")
	var terrains: Array = meta.terrains
	var tid := {}
	for i in terrains.size():
		tid[terrains[i]] = i
	var names := {"grass": ["Trawa", "4a7a3d"], "dirt": ["Ziemia", "9c744e"], "water": ["Woda", "3a78aa"],
		"sand": ["Piasek", "d4bf8c"], "sea": ["Morze", "2d6696"]}
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	ts.add_terrain_set()
	ts.set_terrain_set_mode(0, TileSet.TERRAIN_MODE_MATCH_CORNERS)
	for t in terrains:
		var idx := ts.get_terrains_count(0)
		ts.add_terrain(0)
		ts.set_terrain_name(0, idx, names[t][0])
		ts.set_terrain_color(0, idx, Color(names[t][1]))

	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles/terrain.png")
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	for y in int(meta.rows):
		for x in 8:
			src.create_tile(Vector2i(x, y))
	var solid: Array = meta.solid
	var quads := [Vector2(-16, -16), Vector2(0, -16), Vector2(-16, 0), Vector2(0, 0)]
	var configured := {}
	for st in meta.sets:
		var ta: int = tid[st.a]
		var tb: int = tid[st.b]
		for i in 16:
			var coords := Vector2i(i % 8, int(st.row) + i / 8)
			var bits := [i & 1, (i >> 1) & 1, (i >> 2) & 1, (i >> 3) & 1]
			var corner := []
			for bit in bits:
				corner.append(tb if bit else ta)
			var count: int = bits[0] + bits[1] + bits[2] + bits[3]
			var td := src.get_tile_data(coords, 0)
			td.terrain_set = 0
			td.terrain = tb if count >= 2 else ta
			_corner_bits(td, corner[0], corner[1], corner[2], corner[3])
			if (i == 0 or i == 15):
				td.probability = 0.0 if configured.has(corner[0]) else 1.0     # full tiles: prefer the variant row
				configured[corner[0]] = true
			var n := 0
			for q in 4:
				if terrains[corner[q]] in solid:
					var o: Vector2 = quads[q]
					td.add_collision_polygon(0)
					td.set_collision_polygon_points(0, n, PackedVector2Array([o, o + Vector2(16, 0), o + Vector2(16, 16), o + Vector2(0, 16)]))
					n += 1
	for t in meta.variants:
		var k: int = tid[t]
		var first := true
		for v in meta.variants[t]:
			var td := src.get_tile_data(Vector2i(int(v[0]), int(v[1])), 0)
			td.terrain_set = 0
			td.terrain = k
			_corner_bits(td, k, k, k, k)
			td.probability = 1.0 if first else 0.35
			first = false
			if t in solid:
				td.add_collision_polygon(0)
				td.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)]))
	var map: Dictionary = read_json("res://data/map.json")
	for b in map.get("bridge_cells", []):                  # water under a pier: looks the same, stops nobody (alternative 1)
		var under: Array = map.tiles[int(b[1])][int(b[0])]
		var at := Vector2i(int(under[0]), int(under[1]))
		if not src.has_alternative_tile(at, 1):
			src.create_alternative_tile(at, 1)
	ResourceSaver.save(ts, "res://assets/tiles/terrain_tileset.tres")
	return load("res://assets/tiles/terrain_tileset.tres")


func _own(node: Node, owner_node: Node) -> void:
	node.owner = owner_node
	for c in node.get_children():
		_own(c, owner_node)


var _tex_cache := {}


func _prop_data(kind: String) -> Array:
	if not _tex_cache.has(kind):
		_tex_cache[kind] = [load("res://assets/sprites/props/%s.png" % kind),
				read_json("res://assets/sprites/props/%s.json" % kind)]
	return _tex_cache[kind]


func is_flat(p: Dictionary) -> bool:
	return p.type in FLAT or p.get("walk", false)


## The layer for flat things: over the ground, under the y-sorted entities.
func add_flat_layer(level: Node2D) -> Node2D:
	var flat := Node2D.new()
	flat.name = "Flat"
	level.add_child(flat)
	return flat


## One static prop (sprite + optional collision) or a special prop scene (campfire, lantern, fireplace).
func make_prop(p: Dictionary, name: String) -> Node2D:
	var kind: String = p.type
	var data := _prop_data(kind)
	var tex: Texture2D = data[0]
	var meta: Dictionary = data[1]
	if SPECIAL.has(kind) or p.has("station"):
		var sp: Node2D = load(SPECIAL.get(kind, "res://scenes/station.tscn")).instantiate()
		sp.name = name
		sp.set("base_texture", tex)
		sp.set("anchor", Vector2(meta.anchor[0], meta.anchor[1]))
		sp.position = Vector2(p.pos[0], p.pos[1])
		if p.has("station"):                    # e.g. one of the four old tide Signs
			sp.set("station_npc", p.station)
			sp.set("entry", p.get("entry", ""))
			sp.set("verb", p.get("verb", "Użyj"))
			if not SPECIAL.has(kind):               # furniture one can use: the bed in the tavern
				sp.set("footprint", Vector2(meta.footprint_px[0], meta.footprint_px[1]) * 0.85)
		return sp
	var walk: bool = kind in NO_COLLISION or is_flat(p)
	var body: Node2D = Node2D.new() if walk else StaticBody2D.new()
	body.name = name
	body.position = Vector2(p.pos[0], p.pos[1])
	if kind in TREES:
		var sh := Sprite2D.new()
		sh.name = "Shadow"
		sh.texture = load("res://assets/sprites/fx/shadow_big.png")
		body.add_child(sh)
	var spr := Sprite2D.new()
	spr.name = "Sprite"
	spr.texture = tex
	spr.centered = false
	spr.offset = -Vector2(meta.anchor[0], meta.anchor[1])
	if kind.begins_with("f_rug"):
		spr.modulate = Color(0.62, 0.45, 0.55)       # the model is bright gold: too clean for this island
	if p.has("alpha"):
		spr.modulate.a = float(p.alpha)
	body.add_child(spr)
	if body is StaticBody2D:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(12, 8) if kind in TREES else Vector2(meta.footprint_px[0], meta.footprint_px[1]) * 0.85
		var cs := CollisionShape2D.new()
		cs.name = "Collision"
		cs.shape = shape
		body.add_child(cs)
	return body


func make_container(c: Dictionary) -> Node2D:
	var box: Node2D = load("res://scenes/container.tscn").instantiate()
	box.name = c.id
	box.set("verb", c.get("verb", "Przeszukaj"))
	box.set("work_time", float(c.get("work", 0.0)))
	box.set("watch", float(c.get("watch", 170.0)))
	box.set("owner_npc", c.get("owner", ""))          # hidden spots can be someone's too (Oskolm's hut, Halbor's desk)
	box.set("faction", c.get("faction", ""))
	box.set("requires", c.get("requires", ""))
	box.set("lock_code", c.get("lock", ""))
	if c.kind == "hidden":                    # a spot on a bigger prop (whale ribs, a sail on a wreck): no sprite, no collision
		box.set("container_id", c.id)
		box.set("label", c.label)
		box.set("loot", c.loot)
		box.position = Vector2(c.pos[0], c.pos[1])
		box.get_node("Collision").disabled = true
		return box
	var tex_name: String = {"chest": "chest", "body": "cialo_poszukiwacza", "body_guard": "cialo_straznika"}[c.kind]
	var meta: Dictionary = _prop_data(tex_name)[1]
	box.set("container_id", c.id)
	box.set("label", c.label)
	box.set("loot", c.loot)
	box.set("closed_texture", _prop_data(tex_name)[0])
	if c.kind == "chest":
		box.set("open_texture", load("res://assets/sprites/props/chest_open.png"))
	box.set("anchor", Vector2(meta.anchor[0], meta.anchor[1]))
	box.position = Vector2(c.pos[0], c.pos[1])
	return box


func make_door(d: Dictionary) -> Node2D:
	var door: Node2D = load("res://scenes/door.tscn").instantiate()
	door.name = d.id
	door.set("label", d.get("label", ""))
	door.set("target", d.target)
	door.set("spawn", d.spawn)
	door.set("guard", d.get("guard", ""))
	for k in ["verb", "show_if", "enter_if", "closed_text", "set_flag"]:
		if d.has(k):
			door.set(k, d[k])
	door.position = Vector2(d.pos[0], d.pos[1])
	return door


func make_npc(n: Dictionary) -> Node2D:
	var npc: Node2D = load("res://scenes/npc.tscn").instantiate()
	npc.name = String(n.id).capitalize()
	npc.set("npc_id", n.id)
	npc.set("facing", n.get("facing", "down"))
	npc.position = Vector2(n.pos[0], n.pos[1])
	return npc


func add_common(level: Node2D, entities: Node2D, w: int, h: int, player_pos: Vector2) -> void:
	var player: Node2D = load("res://scenes/player.tscn").instantiate()
	player.name = "Player"
	player.position = player_pos
	entities.add_child(player)
	var bounds := StaticBody2D.new()
	bounds.name = "Bounds"
	level.add_child(bounds)
	var W := w * T
	var H := h * T
	for r in [Rect2(-32, -32, W + 64, 32), Rect2(-32, H, W + 64, 32), Rect2(-32, 0, 32, H), Rect2(W, 0, 32, H)]:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = r.size
		cs.shape = rs
		cs.position = r.position + r.size / 2
		bounds.add_child(cs)
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://scripts/ui/ui_root.gd"))
	level.add_child(hud)


func save_level(level: Node2D, entities: Node2D, path: String) -> void:
	for c in level.get_children():
		c.owner = level
		if c != entities:
			for cc in c.get_children():
				_own(cc, level)
	for c in entities.get_children():
		c.owner = level
		if not c.scene_file_path:
			_own(c, level)
			c.owner = level
	var packed := PackedScene.new()
	var err := packed.pack(level)
	if err != OK:
		push_error("pack failed: %s" % err)
	ResourceSaver.save(packed, path)
	print("%s: %d entities" % [path.get_file(), entities.get_child_count()])
	level.free()


func build_world(ts: TileSet) -> void:
	var map: Dictionary = read_json("res://data/map.json")
	var w := int(map.size[0])
	var h := int(map.size[1])
	var world := Node2D.new()
	world.name = "World"
	world.set_script(load("res://scripts/world.gd"))
	world.set("map_size", Vector2i(w, h))
	world.set("scene_id", "world")

	var ground := TileMapLayer.new()
	ground.name = "Ground"
	ground.tile_set = ts
	world.add_child(ground)
	for y in h:
		for x in w:
			var c: Array = map.tiles[y][x]
			ground.set_cell(Vector2i(x, y), 0, Vector2i(int(c[0]), int(c[1])))
	var walls := StaticBody2D.new()                        # …and the edges of the planks
	walls.name = "Bridges"
	world.add_child(walls)
	for b in map.get("bridge_cells", []):
		var cell := Vector2i(int(b[0]), int(b[1]))
		ground.set_cell(cell, 0, ground.get_cell_atlas_coords(cell), 1)
	for poly in map.get("bridge_walls", []):
		var cs := CollisionShape2D.new()
		cs.name = "Wall_%d" % (walls.get_child_count() + 1)
		cs.shape = ConvexPolygonShape2D.new()
		cs.shape.points = PackedVector2Array(poly.map(func(v) -> Vector2: return Vector2(v[0], v[1])))
		walls.add_child(cs)
	# high tide water over the sand flats (shown/hidden by world.gd; no collision – wading is just dangerous)
	var tide := TileMapLayer.new()
	tide.name = "Tide"
	tide.tile_set = ts
	tide.collision_enabled = false
	world.add_child(tide)
	for t in map.get("tide_tiles", []):
		tide.set_cell(Vector2i(int(t[0]), int(t[1])), 0, Vector2i(int(t[2]), int(t[3])))
	var day_night := CanvasModulate.new()
	day_night.name = "DayNight"
	world.add_child(day_night)
	var flat := add_flat_layer(world)
	var entities := Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true
	world.add_child(entities)

	var counters := {}
	for p in map.props:
		counters[p.type] = int(counters.get(p.type, 0)) + 1
		var prop := make_prop(p, "%s_%d" % [p.type, counters[p.type]])
		if p.has("chapter"):
			prop.add_to_group("chapter_%d" % int(p.chapter), true)
		if p.has("flag"):                       # shown only once the flag is set (the bone boat…)
			prop.add_to_group("flag_prop", true)
			prop.set_meta("flag", p.flag)
		if p.get("tide", false):                # goes under water at high tide
			prop.add_to_group("tide_prop", true)
		(flat if is_flat(p) else entities).add_child(prop)
	var i := 0
	for e in map.enemies:
		i += 1
		var sk: Node2D = load("res://scenes/skeleton.tscn").instantiate()
		sk.name = "%s_%d" % [String(e.type).capitalize().replace(" ", ""), i]
		sk.set("enemy_type", e.type)
		sk.set("loot_extra", e.get("loot_extra", {}))
		sk.set("tag", e.get("tag", ""))
		sk.position = Vector2(e.pos[0], e.pos[1])
		entities.add_child(sk)
	for n in map.npcs:
		entities.add_child(make_npc(n))
	for c in map.get("containers", []):
		var box := make_container(c)
		if c.has("chapter"):
			box.add_to_group("chapter_%d" % int(c.chapter), true)
		if c.has("flag"):
			box.add_to_group("flag_prop", true)
			box.set_meta("flag", c.flag)
		entities.add_child(box)
	for d in map.get("doors", []):
		entities.add_child(make_door(d))
	var b := 0
	for pos in map.get("birds", []):
		b += 1
		var gull: Node2D = load("res://scenes/seagull.tscn").instantiate()
		gull.name = "Mewa_%d" % b
		gull.position = Vector2(pos[0], pos[1])
		entities.add_child(gull)
	for pk in map.get("pickups", []):
		var item: Node2D = load("res://scenes/pickup.tscn").instantiate()
		item.name = pk.id
		item.set("item_id", pk.item)
		item.set("amount", int(pk.amount))
		item.set("pickup_id", pk.id)
		item.position = Vector2(pk.pos[0], pk.pos[1])
		entities.add_child(item)
	add_common(world, entities, w, h, Vector2(map.player[0], map.player[1]))
	save_level(world, entities, "res://scenes/world.tscn")


func build_interior_tileset() -> TileSet:
	var meta: Dictionary = read_json("res://assets/tiles/interior.json")
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	ts.add_physics_layer()
	var src := TileSetAtlasSource.new()
	src.texture = load("res://assets/tiles/interior.png")
	src.texture_region_size = Vector2i(T, T)
	ts.add_source(src, 0)
	for y in 3:
		for x in 8:
			src.create_tile(Vector2i(x, y))
	for c in meta.solid:
		var td := src.get_tile_data(Vector2i(int(c[0]), int(c[1])), 0)
		td.add_collision_polygon(0)
		td.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-16, -16), Vector2(16, -16), Vector2(16, 16), Vector2(-16, 16)]))
	ResourceSaver.save(ts, "res://assets/tiles/interior_tileset.tres")
	return load("res://assets/tiles/interior_tileset.tres")


func build_interior(path: String, its: TileSet) -> void:
	var d: Dictionary = read_json(path)
	var w := int(d.size[0])
	var h := int(d.size[1])
	var level := Node2D.new()
	level.name = "Level"
	level.set_script(load("res://scripts/world.gd"))
	level.set("map_size", Vector2i(w, h))
	level.set("scene_id", d.id)
	level.set("interior", true)
	level.set("level_name", d.name)
	level.set("data_path", path)
	var floor_layer := TileMapLayer.new()
	floor_layer.name = "Floor"
	floor_layer.tile_set = its
	level.add_child(floor_layer)
	for c in d.floor:
		floor_layer.set_cell(Vector2i(int(c[0]), int(c[1])), 0, Vector2i(int(c[2]), int(c[3])))
	var walls := TileMapLayer.new()
	walls.name = "Walls"
	walls.tile_set = its
	level.add_child(walls)
	for c in d.walls:
		walls.set_cell(Vector2i(int(c[0]), int(c[1])), 0, Vector2i(int(c[2]), int(c[3])))
	var day_night := CanvasModulate.new()
	day_night.name = "DayNight"
	level.add_child(day_night)
	for l in d.get("lights", []):
		var light := PointLight2D.new()
		light.texture = load("res://assets/sprites/fx/light.png")
		light.color = Color(l.get("color", "#ffbf73"))
		light.energy = float(l.energy)
		light.texture_scale = float(l.scale)
		light.position = Vector2(l.pos[0], l.pos[1])
		level.add_child(light)
	var flat := add_flat_layer(level)
	var entities := Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true
	level.add_child(entities)
	var counters := {}
	for p in d.props:
		counters[p.type] = int(counters.get(p.type, 0)) + 1
		var prop := make_prop(p, "%s_%s_%d" % [d.id, p.type, counters[p.type]])
		if p.has("flag"):
			prop.add_to_group("flag_prop", true)
			prop.set_meta("flag", p.flag)
		(flat if is_flat(p) else entities).add_child(prop)
	for n in d.npcs:
		var npc := make_npc(n)
		npc.position = Vector2(d.spots.entrance[0], d.spots.entrance[1])
		entities.add_child(npc)
	for c in d.get("containers", []):
		var box := make_container(c)
		if c.has("flag"):
			box.add_to_group("flag_prop", true)
			box.set_meta("flag", c.flag)
		entities.add_child(box)
	var i := 0
	for e in d.get("enemies", []):                 # the Deep: drowned and the stone guardian
		i += 1
		var sk: Node2D = load("res://scenes/skeleton.tscn").instantiate()
		sk.name = "%s_%s_%d" % [d.id, String(e.type).capitalize().replace(" ", ""), i]
		sk.set("enemy_type", e.type)
		sk.set("tag", e.get("tag", ""))
		sk.position = Vector2(e.pos[0], e.pos[1])
		entities.add_child(sk)
	if d.has("exit"):
		entities.add_child(make_door({"id": d.id + "_exit", "label": "", "target": d.exit.target,
			"spawn": d.exit.spawn, "pos": d.exit.pos}))
	for dd in d.get("doors", []):
		entities.add_child(make_door(dd))
	add_common(level, entities, w, h, Vector2(d.spots.entrance[0], d.spots.entrance[1]))
	save_level(level, entities, "res://scenes/interiors/%s.tscn" % d.id)
