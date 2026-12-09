extends Node
## Read-only game data loaded from res://data/*.json (items, quests, NPCs, dialogues, training, enemies).

var items: Dictionary = {}
var quests: Dictionary = {}
var npcs: Dictionary = {}
var teach: Dictionary = {}
var enemies: Dictionary = {}
var recipes: Dictionary = {}
var _dialogues: Dictionary = {}
var _icons: Dictionary = {}
var _frames: Dictionary = {}
var _offsets := {}

## Inventory tabs: name, item types, the item whose picture stands for the tab.
const CATEGORIES := [
	["Wszystko", [], "kufer_kapitana"],
	["Broń", ["weapon"], "miecz_grobli"],
	["Zbroje", ["armor"], "pancerz_straznika"],
	["Biżuteria", ["ring", "amulet"], "pierscien_mgly"],
	["Mikstury i jedzenie", ["potion", "food"], "napar_z_mchu"],
	["Inne", ["misc", "document", "openable", "tool", "currency"], "kartka_z_dziennika"],
]


func _init() -> void:
	items = _load("res://data/items.json")
	quests = _load("res://data/quests.json")
	npcs = _load("res://data/npcs.json")
	teach = _load("res://data/teach.json")
	enemies = _load("res://data/enemies.json")
	recipes = _load("res://data/recipes.json")


func _load(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		push_error("Bad JSON: " + path)
		return {}
	return parsed


func item(id: String) -> Dictionary:
	return items.get(id, {"name": id, "type": "misc", "value": 0, "desc": ""})


func dialogue(id: String) -> Dictionary:
	if not _dialogues.has(id):
		var d := _load("res://data/dialogues/%s.json" % id)
		if d.has("station"):
			_add_recipes(d)
		_dialogues[id] = d
	return _dialogues[id]


func needs_text(r: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in r.needs:
		parts.append("%s ×%d" % [item(k).name, int(r.needs[k])])
	return ", ".join(parts)


## Work stations (campfire, alchemy table): every recipe of the station becomes a choice,
## shown only when you have the ingredients (and the talent).
func _add_recipes(d: Dictionary) -> void:
	var start: Dictionary = d.nodes.start
	var crafted := []
	var info := []
	for rid in recipes:
		var r: Dictionary = recipes[rid]
		if r.station != d.station:
			continue
		var conds := []
		for k in r.needs:
			conds.append(["has", k, int(r.needs[k])])
		if r.has("talent"):
			conds.append(["stat", "talent_" + r.talent, 1])
		crafted.append({"text": r.label, "goto": "craft_" + rid, "if": conds})
		d.nodes["craft_" + rid] = {"do": [["craft", rid]], "goto": "end"}
		info.append(["narr", "%s: %s%s" % [r.label, needs_text(r), "  (trzeba umieć)" if r.has("talent") else ""]])
	crafted.append({"text": "Co da się tu zrobić?", "goto": "recipes_info"})
	d.nodes["recipes_info"] = {"say": info, "goto": "start"}
	start.choices = crafted + start.get("choices", [])


func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path := "res://assets/sprites/icons/%s.png" % id
		_icons[id] = load(path) if ResourceLoader.exists(path) else null
	return _icons[id]


## Sprite offset that puts the feet of a character sheet on the node's origin.
func frame_offset(look: String) -> Vector2:
	if not _offsets.has(look):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/characters/%s/%s.json" % [look, look]))
		_offsets[look] = Vector2(0, float(meta.frame_size[1]) / 2.0 - float(meta.anchor[1]))
	return _offsets[look]


func frames(look: String) -> SpriteFrames:
	if not _frames.has(look):
		_frames[look] = load("res://assets/sprites/characters/%s/%s_frames.tres" % [look, look])
	return _frames[look]


## Human-readable stats line for an item ("Obrażenia 11 · wymaga Siły 13").
func item_stats(id: String) -> String:
	var it := item(id)
	var parts: PackedStringArray = []
	if it.has("damage"): parts.append("Obrażenia %d" % it.damage)
	if it.has("protection"): parts.append("Ochrona %d" % it.protection)
	if it.has("heal"): parts.append("Życie +%d" % it.heal)
	if it.has("bonus"):
		for k in it.bonus:
			parts.append("%s +%d" % [{"str": "Siła", "dex": "Zręczność"}.get(k, k), it.bonus[k]])
	if it.get("light", false): parts.append("lekka")
	if it.has("req_str"): parts.append("wymaga Siły %d" % it.req_str)
	if it.has("req_dex"): parts.append("wymaga Zręczności %d" % it.req_dex)
	return " · ".join(parts)
