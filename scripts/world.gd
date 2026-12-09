extends Node2D
## A level – the island (scene_id "world") or an interior (karczma, wieza…):
## game clock, day/night light, NPC pathfinding grid, adaptive music mood, tide, regions,
## arriving through doors, camera limits, quest events (cleared drowned, night defence of the tower).

@export var map_size := Vector2i(40, 26)
@export var scene_id := "world"
@export var interior := false
@export var level_name := ""
@export var data_path := "res://data/map.json"

const INTERIOR_LIGHT := Color(0.62, 0.55, 0.5)
var _ambient := INTERIOR_LIGHT          # the Deep is darker and blue (data/interiors/<id>.json "ambient")

## Sky colour over the day (hour, colour). Night is blue and dark, dawn/dusk warm.
const SKY := [
	[0.0, Color(0.22, 0.26, 0.50)], [4.5, Color(0.24, 0.28, 0.52)], [6.0, Color(0.95, 0.70, 0.62)],
	[7.5, Color(1, 1, 1)], [17.5, Color(1.0, 0.97, 0.9)], [19.5, Color(0.98, 0.68, 0.55)],
	[21.0, Color(0.34, 0.35, 0.60)], [24.0, Color(0.22, 0.26, 0.50)],
]

var night_factor := 0.0          # 0 = full day, 1 = deep night (lights read this)
var _tide_cells := {}
var _regions: Array = []
var _region := ""
var _tide_warned := false
var _astar := AStarGrid2D.new()
var _spots := {}
var _beds := {}                      # spot of a schedule -> the bed (or bedroll) there
var _mood_timer := 0.0

@onready var ui = $HUD
@onready var player = $Entities/Player
@onready var sky: CanvasModulate = $DayNight
@onready var tide: TileMapLayer = get_node_or_null("Tide")
var _defense_spawned := false
var _chapter_saved := 1
var _returning: Array = []           # creatures of this level that come back some days after their death


func _enter_tree() -> void:
	add_to_group("world")
	_setup_navigation()


func _ready() -> void:
	get_tree().paused = false
	State.scene = scene_id
	if State.pending_spawn != "" and _spots.has(State.pending_spawn):
		player.global_position = _spots[State.pending_spawn]
		player.facing = "down" if interior else "down"
	State.pending_spawn = ""
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)
	RenderingServer.set_default_clear_color(Color(0.02, 0.02, 0.03) if interior else Color(0.16, 0.26, 0.15))
	player.died.connect(ui.on_player_died)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.defeated.connect(_check_cleared)
	if not State.flag("intro_shown") and not Game.show_title:
		if Game.testing:
			intro()                               # scenarios start on the island straight away
		else:
			ui.open_window.call_deferred("intro")
	_region = _region_at(player.global_position)
	if interior:
		_region = level_name
		ui.region_title.call_deferred(level_name)
	_check_cleared.call_deferred()
	_update_sky()
	_update_mood()
	if not interior:
		_make_mist()
		_relight_mist_path()
	_apply_chapter()
	State.changed.connect(_apply_flags)
	for e in $Entities.get_children():
		if e.get("enemy_type") != null and Data.enemies[e.enemy_type].has("returns"):
			_returning.append({"name": String(e.name), "type": e.enemy_type, "tag": e.tag, "pos": e.position})
	State.hour_changed.connect(_return_creatures)
	if scene_id == "glebia":
		_enter_deep()
	_chapter_saved = State.chapter()
	if Game.autosave_due:                                           # came through a door (not from a loaded save)
		Game.autosave_due = false
		_autosave_soon()
	if Game.load_note != "":
		State.notify.emit.call_deferred(Game.load_note, State.C_GOOD)
		Game.load_note = ""


## A moment later, when the level is on screen. (A method of this level: if it is gone by then, nothing is saved.)
func _autosave_soon() -> void:
	get_tree().create_timer(0.6).timeout.connect(_autosave)


func _autosave() -> void:
	Game.autosave()


## The very beginning (after "Nowa gra" in the title menu).
func intro() -> void:
	State.set_flag("intro_shown")
	_autosave_soon()
	ui.banner("Rozdział I: Wygnaniec", "Morwa  ·  40 dni do Wielkiego Odpływu", UIKit.C_GOLD, 4.0)
	State.start_quest("lad", "Łódź skazańców zostawiła mnie na Łachach. Strażnik z łodzi krzyczał, żebym szedł na północ, do Przystani, zanim woda wróci.")


func _process(delta: float) -> void:
	State.advance_time(delta * State.MINUTES_PER_SECOND)
	_update_sky()
	_update_tide()
	_drift_mist(delta)
	_mood_timer -= delta
	if _mood_timer <= 0.0:
		_mood_timer = 0.5
		if State.chapter() != _chapter_saved:                       # a new chapter: worth an autosave
			_chapter_saved = State.chapter()
			_autosave_soon()
		_update_mood()
		_update_region()
		_update_weapon_reactions(0.5)
		if interior:
			_update_trespass(0.5)
		if scene_id == "glebia":
			_update_deep()
		if scene_id == "flagowiec":
			_update_fuse()
		_update_events()


## Every hour: rock crabs killed a few days ago are back (where the player does not see them appear).
func _return_creatures(_hour: int) -> void:
	for r in _returning:
		if $Entities.has_node(r.name) or player.global_position.distance_to(r.pos) < 480.0:
			continue
		if State.came_back(r.name, float(Data.enemies[r.type].returns)):
			var sk: Node2D = load("res://scenes/skeleton.tscn").instantiate()
			sk.name = r.name
			sk.enemy_type = r.type
			sk.tag = r.tag
			sk.position = r.pos
			$Entities.add_child(sk)


# ------------------------------------------------------------ day / night
func _sky_color(h: float) -> Color:
	for i in SKY.size() - 1:
		var a: Array = SKY[i]
		var b: Array = SKY[i + 1]
		if h >= a[0] and h <= b[0]:
			return (a[1] as Color).lerp(b[1], (h - a[0]) / maxf(0.001, b[0] - a[0]))
	return SKY[0][1]


func _update_sky() -> void:
	if interior:
		sky.color = _ambient
		night_factor = 1.0          # candles and the fireplace always glow inside
		return
	var c := _sky_color(State.hour_f())
	sky.color = c
	night_factor = clampf((1.0 - (c.r + c.g + c.b) / 3.0) / 0.55, 0.0, 1.0)


func _update_mood() -> void:
	var fighting := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.state in ["chase", "attack", "hit", "windup", "charge"] and e.global_position.distance_to(player.global_position) < 170.0:
			fighting = true
			break
	Audio.set_mood("combat" if fighting else ("night" if State.is_night() else "day"))


# ------------------------------------------------------------ navigation (for NPCs)
func _setup_navigation() -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(data_path))
	var cell := int(map.get("nav_cell", 16))
	_astar.region = Rect2i(0, 0, map_size.x * 32 / cell, map_size.y * 32 / cell)
	_astar.cell_size = Vector2(cell, cell)
	_astar.offset = Vector2(cell / 2.0, cell / 2.0)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for c in map.get("nav_solid", []):
		_astar.set_point_solid(Vector2i(int(c[0]), int(c[1])), true)
	for k in map.get("spots", {}):
		_spots[k] = Vector2(map.spots[k][0], map.spots[k][1])
	for p in map.get("props", []):
		if p.has("bed"):
			_beds[p.bed] = Vector2(p.pos[0], p.pos[1])
	for c in map.get("tide_cells", []):
		_tide_cells[Vector2i(int(c[0]), int(c[1]))] = true
	_regions = map.get("regions", [])
	if map.has("ambient"):
		_ambient = Color(map.ambient)
	_private = map.get("private", [])


# ------------------------------------------------------------ tide & regions
## High water on the flats: Wit wades through it, slowly. It does not hurt.
func _update_tide() -> void:
	if tide == null:
		return
	var level := State.tide_level()
	tide.modulate.a = level
	for n in get_tree().get_nodes_in_group("tide_prop"):
		n.modulate.a = clampf(1.25 - level * 1.5, 0.0, 1.0)
	var in_tide := _tide_cells.has(Vector2i(player.global_position / 16.0))
	player.wading = in_tide and not State.low_tide()
	if level > 0.02 and level < 0.6 and not _tide_warned and _region == "Łachy":
		_tide_warned = true
		State.notify.emit("Woda wraca na Łachy!", Color("8fc4f0"))
	elif level <= 0.0:
		_tide_warned = false
	if player.wading and not State.flag("waded_once"):
		State.set_flag("waded_once")
		State.notify.emit("Przypływ. Po wodzie idzie się wolno, ale da się przejść.", Color("8fc4f0"))


func _region_at(p: Vector2) -> String:
	for r in _regions:
		if Rect2(r.rect[0], r.rect[1], r.rect[2], r.rect[3]).has_point(p):
			return r.name
	return ""


func _update_region() -> void:
	if interior:
		return
	_update_defense()
	_update_mist_trial()
	_update_mapping()
	_update_chapter()
	_update_timers()
	_update_patrol()
	_update_song()
	_update_stairs()
	_update_signs()
	_update_pigeons()
	_update_order()
	_update_deep_voice()
	_update_fuse()
	_update_seweryn()
	if _hint_at != "" and player.global_position.distance_to(_hint_pos) > 160.0:
		_hint_at = ""                      # walked away: the hint may be given again next time
	if _hint_at == "" and GROBLA_END.has_point(player.global_position) and not State.flag("great_ebb"):
		_hint("grobla", "Dalej Grobla schodzi pod wodę. Odsłoni ją dopiero Wielki Odpływ.")
	var r := _region_at(player.global_position)
	if r == _region:
		return
	_region = r
	if r != "":
		ui.region_title(r)
	if r == "Przystań" and State.quest_state("lad") == "running":
		State.finish_quest("lad", "Dotarłem do Przystani suchą nogą. Prawie.")
		State.give_xp(100)


func spot(name: String) -> Vector2:
	return _spots.get(name, Vector2.ZERO)


## Where one lies down when the schedule says to sleep at that spot; null = on the ground.
func bed(spot_name: String) -> Variant:
	return _beds.get(spot_name)


func _free_cell(p: Vector2) -> Vector2i:
	var c := Vector2i(p / _astar.cell_size)
	c = c.clamp(_astar.region.position, _astar.region.end - Vector2i.ONE)
	if not _astar.is_point_solid(c):
		return c
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if _astar.region.has_point(n) and not _astar.is_point_solid(n):
					return n
	return c


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := _astar.get_point_path(_free_cell(from), _free_cell(to), true)
	if path.size() > 0:
		path.remove_at(0)
	path.append(to)
	return path


# ------------------------------------------------------------ chapters
const FACTION_TASK := {"straznicy": "patrol", "wrakarze": "statek_z_kosci", "mgla": "piesn_przyplywu"}


func _update_chapter() -> void:
	if State.chapter() == 2:
		_update_chapter_3()
	if State.chapter() == 3:
		_update_chapter_4()
	if State.chapter() == 4:
		_update_chapter_5()
	if State.chapter() == 5:
		_update_alliance()
		_update_chapter_6()
	if State.chapter() == 6:
		if not State.flag("grobla_held"):
			_update_alliance()                       # still in time, as long as the Grobla has to be held
		elif State.quest_state("sojusz") == "running":
			State.finish_quest("sojusz", "Grobla wytrzymała, ale sojuszu nie było. Każdy obóz liczy zmarłych osobno.", "failed")
		_update_waves()
	if int(State.flags.get("chapter", 1)) >= 2 or not State.flags.has("chapter2_at"):
		return
	if State.time < float(State.flags.chapter2_at):
		return
	State.set_flag("chapter", 2)
	ui.banner("Rozdział II: Fałszywe światła", "Morwa  ·  %d dni do Wielkiego Odpływu" % State.days_to_ebb(), UIKit.C_GOLD, 5.0)
	State.start_quest("krolewski_wrak", "O rafy przy Łachach rozbił się statek pod królewską banderą – „Biała Czapla”. Wszyscy na wyspie już o tym mówią i wszyscy chcą tego, co było w ładowni. Wrak leży na wschodnich Łachach – najłatwiej tam dojść przy odpływie.")
	_apply_chapter()


## Chapter III starts a few hours after the royal wreck is reported and the faction task is done.
func _update_chapter_3() -> void:
	if not State.flags.has("chapter3_at"):
		if State.quest_state("krolewski_wrak") == "done" and State.quest_state(FACTION_TASK.get(State.faction, "-")) == "done":
			State.flags["chapter3_at"] = State.time + 3.0 * 60.0
		return
	if State.time < float(State.flags.chapter3_at):
		return
	State.set_flag("chapter", 3)
	ui.banner("Rozdział III: Mapa pływów", "Morwa  ·  %d dni do Wielkiego Odpływu" % State.days_to_ebb(), UIKit.C_GOLD, 5.0)
	var tools := "" if State.count("przybory_kartografa") > 0 else " Potrzebuję przyborów kartografa – Kostek w Przystani je ma."
	State.start_quest("cztery_znaki", "Coś się nie zgadza. Woda na Łachach odchodzi dalej, niż pokazują stare kreski na kamieniach. Mój mistrz mierzył pływy przy czterech starych Znakach: przy Wieży, w Zatoce, pod lasem i na Łachach. Jeśli zmierzę wodę przy każdym z nich przy najniższym odpływie, będę wiedział, kiedy naprawdę przyjdzie Wielki Odpływ." + tools)
	_apply_chapter()


## Chapter IV starts a few hours after the chapter III faction task (done or failed) and the four Signs.
const FACTION_TASK_3 := {"straznicy": "rozkaz_z_ladu", "wrakarze": "kradziez_map", "mgla": "glos_glebi"}


func _update_chapter_4() -> void:
	if not State.flags.has("chapter4_at"):
		if State.quest_state("cztery_znaki") == "done" \
				and State.quest_state(FACTION_TASK_3.get(State.faction, "-")) in ["done", "failed"]:
			State.flags["chapter4_at"] = State.time + 3.0 * 60.0
		return
	if State.time < float(State.flags.chapter4_at):
		return
	State.set_flag("chapter", 4)
	ui.banner("Rozdział IV: Serce Pływów", "Morwa  ·  %d dni do Wielkiego Odpływu" % State.days_to_ebb(), UIKit.C_GOLD, 5.0)
	State.notify.emit("W Przystani mówią, że Ilma cię szuka.", State.C_INFO)
	_apply_chapter()


## Chapter V: once Wit knows the truth and has dealt with his leader, the royal fleet anchors beyond the reefs.
func _update_chapter_5() -> void:
	if not State.flags.has("chapter5_at"):
		if State.quest_state("ostatni_budowniczy") == "done" and State.quest_state("prawdziwe_barwy") == "done":
			State.flags["chapter5_at"] = State.time + 3.0 * 60.0
		return
	if State.time < float(State.flags.chapter5_at):
		return
	State.set_flag("chapter", 5)
	State.set_flag("fleet_here")
	ui.banner("Rozdział V: Flota u raf", "Morwa  ·  %d dni do Wielkiego Odpływu" % State.days_to_ebb(), UIKit.C_GOLD, 5.0)
	State.start_quest("klucz_plywow", "Za rafami rzuciła kotwice królewska flota. Budowniczy mówił o trzech częściach Klucza Pływów: u tych, którzy trzymają drogę, znają rafy i pamiętają pieśni. Muszę je zebrać, zanim zrobi to ktoś z lądu – i zanieść Budowniczemu.")
	State.start_quest("sojusz", "Flota czeka na odpływ. Sama Wieża, sama Zatoka i sam Krąg nie utrzymają Grobli. Albo stanie na niej cała wyspa, albo każdy zginie osobno. Muszę pomówić z tymi, którzy rządzą Wieżą, Zatoką i Kręgiem.")
	_apply_chapter()


## "Sojusz albo samotność": done once whoever leads each camp agreed to stand on the Grobla together.
func _update_alliance() -> void:
	if State.quest_state("sojusz") != "running":
		return
	for f in ["sojusz_straznicy", "sojusz_wrakarze", "sojusz_mgla"]:
		if not State.flag(f):
			return
	State.set_flag("alliance")
	State.finish_quest("sojusz", "Wieża, Zatoka i Krąg staną razem na Grobli. Pierwszy raz, odkąd ktokolwiek pamięta.")
	State.give_xp(3000)


# ------------------------------------------------------------ things that happen to Wit
var _visit_on := false


func _quiet() -> bool:
	return not ui.is_blocking() and player.state == "move"


func _update_events() -> void:
	_update_night_visit()
	if interior:
		if scene_id == "wieza" and State.flag("wrakarze_final_task") and State.faction == "" and State.flag("opened_c_skrzynia_halbora") \
				and not State.flag("kamien_dark") and _quiet():
			ui.start_dialogue("kamien", "dark")                    # somebody was waiting in the dark
		return
	# the parcel: Wacław is curious
	if State.quest_state("paczka") == "running" and State.count("paczka_mili") > 0 and not State.flag("paczka_check") and _quiet():
		for n in get_tree().get_nodes_in_group("npcs"):
			if n.npc_id == "waclaw" and n.present and not n.hostile and n.act not in ["sleep", "knocked"] \
					and n.global_position.distance_to(player.global_position) < 110.0:
				State.set_flag("paczka_check")
				ui.start_dialogue("waclaw", "paczka_check")
				return
	# the body on the beach is not Ord's
	if State.quest_state("kusznik") == "running" and State.flag("opened_c_cialo_orda") and not State.flag("ord_trop"):
		State.set_flag("ord_trop")
		State.set_flag("ord_here")
		State.add_entry("kusznik", "Ciało na Łachach nosiło medalion Orda, ale to nie Ord: dłonie marynarza, kotwica na szyi. Ślady wojskowych butów prowadzą na północ, w las nad plażą.")
		for n in get_tree().get_nodes_in_group("npcs"):
			if n.npc_id == "ord":
				n._update_schedule(true)
		if player.global_position.distance_to(Vector2(1632, 1523)) < 200.0 and not ui.is_blocking():
			ui.start_dialogue("cialo", "start", "cialo")
	# three singing stones together
	if State.quest_state("kamienie") == "running" and State.count("spiewajacy_kamien") >= 3 and not State.flag("stone_voice") and _quiet():
		ui.start_dialogue("piesn", "master_voice")


## Chapter II: somebody has put a price on Wit's head. They come while he sleeps (State.sleep_until breaks the sleep off).
func _update_night_visit() -> void:
	if not State.flag("zamach") or State.flag("zamach_done"):
		return
	var alive := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "zamach")
	if _visit_on:
		if alive.is_empty():
			State.set_flag("zamach_done")
			State.notify.emit("Leżą. Jeden ma przy sobie jakąś kartkę.", State.C_INFO)
		return
	_visit_on = true
	ui.banner("Budzisz się", "Ktoś stoi nad tobą", UIKit.C_BAD, 2.5)
	for i in 2:
		var sk: Node2D = load("res://scenes/skeleton.tscn").instantiate()
		sk.name = "Najemnik_%d" % i
		sk.enemy_type = "najemnik"
		sk.tag = "zamach"
		sk.aggressive = true
		sk.loot_extra = {"kartka_najemnika": 1} if i == 0 else {}
		sk.position = Vector2(_free_cell(player.global_position + Vector2(52 if i == 0 else -48, 14))) * _astar.cell_size + _astar.cell_size / 2.0
		$Entities.add_child(sk)


# ------------------------------------------------------------ the blind man at the Heart
var _hern: AnimatedSprite2D
var _hern_fight := false


## True while he stands between Wit and the Heart.
func _update_hern(near_heart: bool) -> bool:
	if not State.flag("grobla_held") or State.count("klucz_plywow") == 0 or State.flag("tobiasz_done") or State.flags.has("ending"):
		if _hern:
			if State.flag("tobiasz_mercy"):
				return false                                   # he stays, and looks
			_hern.queue_free()
			_hern = null
		return false
	if _hern == null:
		_hern = AnimatedSprite2D.new()
		_hern.sprite_frames = Data.frames("tobiasz")
		_hern.offset = Data.frame_offset("tobiasz")
		_hern.position = spot("heart") + Vector2(34, 22)
		$Entities.add_child(_hern)
		_hern.play("idle_up")
	if State.flag("tobiasz_fight"):
		var alive := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "hern")
		if not _hern_fight:
			_hern_fight = true
			for i in 3:
				var sk: Node2D = load("res://scenes/skeleton.tscn").instantiate()
				sk.name = "Hern_%d" % i
				sk.enemy_type = ["zolnierz_korony", "zolnierz_korony", "kusznik_korony"][i]
				sk.tag = "hern"
				sk.aggressive = true
				sk.position = spot("heart") + [Vector2(-90, 60), Vector2(96, 64), Vector2(0, -8)][i]
				$Entities.add_child(sk)
		elif alive.is_empty() and _quiet():
			ui.start_dialogue("tobiasz_h", "after", "tobiasz_serce")
		return true
	if near_heart and _quiet():
		_hern.play("idle_down")
		ui.start_dialogue("tobiasz_h", "start", "tobiasz_serce")
	return true


## Wit's own story. "Pieczęć Seweryna": over once he knows who the S. of the letters is (the Builder, or the order itself).
## "Kto mnie wrobił?": the proof lies on the flagship – if that burnt first, the sea throws the chancellor's chest ashore.
func _update_seweryn() -> void:
	if State.quest_state("pieczec") == "running" and (State.flag("master_truth") or State.flag("proof_master")):
		State.finish_quest("pieczec", "Pieczęć z rybą w koronie to Seweryn, Kanclerz Pływów. Ten sam S., który kazał mnie utopić. To on stał między moim mistrzem a królem."
				+ ("" if State.flag("proof_master") else " Wiem już kto. Brakuje mi tylko dowodu."))
		State.give_xp(600)
	if State.quest_state("kto_mnie_wrobil") == "running" and State.flag("flagship_burned") and not State.flag("kufer_fala") \
			and not State.flag("opened_c_kajuta") and not State.flag("opened_c_kajuta_jagna"):
		State.set_flag("kufer_fala")
		State.add_entry("kto_mnie_wrobil", "Flagowiec spłonął razem z kajutą kanclerza i jego papierami. Ale morze oddaje, co zabierze. Na Łachach, na północ od szkieletu wieloryba, fale wyrzuciły skrzynię.")


func _update_signs() -> void:
	if State.quest_state("cztery_znaki") != "running" or State.flag("znaki_all"):
		return
	for k in ["znak_wieza", "znak_zatoka", "znak_las", "znak_lachy"]:
		if not State.flag(k):
			return
	State.set_flag("znaki_all")
	State.add_entry("cztery_znaki", "Mam pomiary ze wszystkich czterech Znaków. Sam ich nie policzę, potrzebuję zapisków z poprzednich odpływów. Ślepy Tobiasz w karczmie.")


## Things that exist only from a given chapter on (the royal wreck…) or once a flag is set (the bone boat).
func _apply_chapter() -> void:
	var on := int(State.flags.get("chapter", 1)) >= 2
	for n in get_tree().get_nodes_in_group("chapter_2"):
		n.visible = on
		if n is CollisionObject2D:
			n.collision_layer = 1 if on else 0
	_apply_flags()


## Props and containers that appear once a flag is set (the bone boat, the barrel with letters…).
func _apply_flags() -> void:
	for n in get_tree().get_nodes_in_group("flag_prop"):
		var on := true
		for f in String(n.get_meta("flag")).split("&"):    # "a&!b": a is set and b is not
			on = on and (not State.flag(f.substr(1)) if f.begins_with("!") else State.flag(f))
		n.visible = on
		if n is CollisionObject2D:
			n.collision_layer = 1 if n.visible else 0


## Flags that switch on after some game time ("flag_at" in dialogues: Teo builds the boat overnight).
func _update_timers() -> void:
	for k in State.flags.keys():
		if String(k).begins_with("timer:") and State.time >= float(State.flags[k]):
			State.flags.erase(k)
			State.set_flag(String(k).trim_prefix("timer:"))
			_apply_chapter()


# ------------------------------------------------------------ chapter II faction tasks
var _patrol_spawned := false
const GROBLA_END := Rect2(7.0 * 32, 49.6 * 32, 2.0 * 32, 2.0 * 32)      # the last dry stones under the Tower
var _hint_at := ""
var _hint_pos := Vector2.ZERO


## "Patrol na grobli": at night, east beach -> head of the Grobla -> west beach; then the armoured drowned come.
func _update_patrol() -> void:
	if State.quest_state("patrol") != "running" or State.flag("patrol_fought"):
		return
	if _patrol_spawned:
		var left := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "patrol")
		if left.is_empty():
			State.set_flag("patrol_fought")
			State.add_entry("patrol", "Dwa topielce w zbrojach wyszły z wody przy Grobli. Leżą. Na napierśnikach mają herb: czaplę z kotwicą. Wracam do Kamienia.")
			ui.banner("Patrol", "Grobla czysta", UIKit.C_GOLD, 3.0)
		return
	var step := int(State.flags.get("patrol_step", 0))
	if player.global_position.distance_to(spot("patrol_%d" % (step + 1))) > 56.0:
		return
	if not State.is_night():
		_hint("patrol", "Kamień mówił: po zmroku. Za dnia nic tu nie zobaczę.")
		return
	match step:
		0:
			State.set_flag("patrol_step", 1)
			State.notify.emit("Wschodnia plaża. Cisza, tylko fale.", State.C_INFO)
		1:
			State.set_flag("patrol_step", 2)
			State.notify.emit("Głowa Grobli. Pod wodą coś błyska… i gaśnie.", Color("8fc4f0"))
		_:
			_patrol_spawned = true
			State.notify.emit("Za plecami chlupot. Przy Grobli z wody wychodzą topielce w żelazie!", State.C_BAD)
			var scene := load("res://scenes/skeleton.tscn")
			for i in 2:
				var sk: Node2D = scene.instantiate()
				sk.name = "Patrol_%d" % i
				sk.enemy_type = "topielec_zbrojny"
				sk.tag = "patrol"
				sk.aggressive = true
				sk.position = spot(["defense_b", "defense_d"][i])
				$Entities.add_child(sk)


## "Pieśń przypływu": the singing stone answers in three places, each at its own moment.
const SONG := [["piesn_1", "low_tide"], ["piesn_2", "night"], ["piesn_3", "high_tide"]]


func _update_song() -> void:
	if State.quest_state("piesn_przyplywu") != "running" or State.count("spiewajacy_kamien") == 0:
		return
	for i in SONG.size():
		var key: String = SONG[i][0]
		if State.flag(key) or player.global_position.distance_to(spot(key)) > 56.0:
			continue
		if not State.check([[SONG[i][1]]]):
			_hint(key, "Kamień w dłoni milczy. To jeszcze nie ta chwila.")
			return
		State.set_flag(key)
		ui.start_dialogue("piesn", "verse_%d" % (i + 1))
		if State.flag("piesn_1") and State.flag("piesn_2") and State.flag("piesn_3"):
			State.add_entry("piesn_przyplywu", "Mam wszystkie trzy zwrotki. Wracam do Ivi.")
		return


## "Głębsza woda": the old stone stairs at the far end of the flats, seen only at low tide.
func _update_stairs() -> void:
	if not State.flag("deep_tobiasz") or State.flag("deep_found"):
		return
	if player.global_position.distance_to(spot("schody")) > 64.0:
		return
	if not State.low_tide():
		_hint("schody", "Woda zakrywa wschodni kraniec Łach. Trzeba tu wrócić przy odpływie.")
		return
	State.set_flag("deep_found")
	ui.start_dialogue("schody", "found")


## "Gołębie w Przystani": at dawn Lucek is at the dovecote behind the tavern.
func _update_pigeons() -> void:
	if State.quest_state("golebie") != "running" or State.flag("golebie_seen"):
		return
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.npc_id == "lucek" and n.present and n.act == "work" and n.global_position.distance_to(player.global_position) < 110.0:
			State.set_flag("golebie_seen")
			State.add_entry("golebie", "O świcie przy gołębniku za karczmą: Lucek. Wypuścił gołębia i rozejrzał się, czy nikt nie widzi. Widziałem.")
			Fx.text($Entities, n.global_position + Vector2(0, -52), "Ki diabeł…", Color("f2d16b"))


## A one-time nudge when the player is in the right place at the wrong time.
func _hint(key: String, text: String) -> void:
	if _hint_at == key:
		return
	_hint_at = key
	_hint_pos = player.global_position
	State.notify.emit(text, State.C_INFO)


# ------------------------------------------------------------ chapter III faction tasks
## "Rozkaz z lądu": at night, at high water, a boat without a light comes to the head of the Grobla.
func _update_order() -> void:
	if State.quest_state("rozkaz_z_ladu") != "running" or State.flag("rozkaz_boat"):
		return
	if player.global_position.distance_to(spot("patrol_2")) > 80.0:
		return
	if not State.is_night() or State.tide_level() < 0.85:
		_hint("rozkaz", "Głowa Grobli. Łódź z lądu ma przypłynąć nocą, przy wysokiej wodzie.")
		return
	State.set_flag("rozkaz_boat")
	var boat := Sprite2D.new()
	boat.texture = load("res://assets/sprites/props/rowboat.png")
	boat.centered = false
	boat.offset = -Vector2(28, 23)
	boat.position = spot("patrol_2") + Vector2(46, 96)
	boat.modulate = Color(0.75, 0.8, 0.9, 1.0)
	$Entities.add_child(boat)
	var t := boat.create_tween()                 # the dialogue pauses the game: the boat leaves afterwards
	t.tween_interval(1.0)
	t.tween_property(boat, "position", boat.position + Vector2(90, 70), 6.0)
	t.parallel().tween_property(boat, "modulate:a", 0.0, 6.0)
	t.tween_callback(boat.queue_free)
	ui.start_dialogue("lodz", "arrive")


## "Głos Głębi": at dawn, at the lowest water, the fourth verse sung on the sunken stairs.
func _update_deep_voice() -> void:
	if State.quest_state("glos_glebi") != "running" or State.flag("glos_heard"):
		return
	if player.global_position.distance_to(spot("schody")) > 64.0:
		return
	var h := State.hour_f()
	if State.tide_level() > 0.05 or h < 4.0 or h > 8.0:
		_hint("glos", "Schody pod wodą. Oskolm mówił: o świcie, w najniższej wodzie.")
		return
	if not State.flag("glos_verse"):
		_hint("glos_verse", "Nie znam jeszcze zwrotki o drzwiach. Ivi miała mnie jej nauczyć.")
		return
	if State.count("spiewajacy_kamien") == 0:
		_hint("glos_kamien", "Bez śpiewającego kamienia Głębia nie usłyszy pieśni.")
		return
	State.set_flag("glos_heard")
	ui.start_dialogue("glos", "start")


# ------------------------------------------------------------ chapter V: fire on the flagship
## The fuse burns for a while (game minutes). Whoever is still on deck when the powder goes up is thrown
## into the sea and wakes on the shore; from the shore the flagship is seen burning.
func _update_fuse() -> void:
	if not State.flags.has("fuse_at") or State.flag("flagship_burned") or State.time < float(State.flags.fuse_at):
		return
	State.set_flag("flagship_burned")
	State.flags.erase("fuse_at")
	if scene_id == "flagowiec":
		State.set_flag("boom_aboard")
		State.hero.hp = maxi(1, State.h("hp") - State.h("hp_max") / 2)
		Audio.sfx("bone_death")
		State.add_entry("ogien_na_flagowcu", "Prochownia wybuchła, zanim zdążyłem zejść do łódki. Fala ognia zrzuciła mnie za burtę. Obudziłem się na brzegu, ledwo żywy – ale flagowiec płonie.")
		Game.go_to("world", "lodka_brzeg")
		return
	State.give_xp(1000)
	State.add_entry("ogien_na_flagowcu", "Za rafami rozbłysło. Flagowiec płonie od dziobu po rufę, a ja patrzę na to z brzegu.")
	ui.banner("Flagowiec płonie", "Ogień widać z całej wyspy", UIKit.C_GOLD, 4.0)


# ------------------------------------------------------------ chapter VI: the Great Ebb
## Three waves on the head of the Grobla – drowned from the sea, crown marines up the dry causeway.
## The alliance thins the drowned and sends help (bolts, harpoons, mist); a burnt flagship means fewer marines.
const WAVES := [
	{"topielec": 4, "zolnierz_korony": 2},
	{"topielec_glebi": 4, "zolnierz_korony": 3, "kusznik_korony": 1},
	{"topielec_glebi": 3, "zolnierz_korony": 3, "kusznik_korony": 2, "dowodca_korony": 1},
]
const WAVE_SEA := [Vector2(14.5, 48.6), Vector2(16.5, 47.6), Vector2(2.0, 48.8), Vector2(12.5, 49.3), Vector2(3.6, 49.3)]
const WAVE_ROAD := [Vector2(7.0, 49.3), Vector2(8.6, 49.4), Vector2(10.0, 49.3), Vector2(5.6, 49.2)]
const ALLY_STRIKE := {"ord": ["Bełt Orda!", Color("f2d16b")], "straznicy": ["Bełt z Wieży!", Color("f2d16b")], "wrakarze": ["Harpun z Zatoki!", Color("8fd0ff")],
	"mgla": ["Mgła oślepia!", Color("bfe8c8")]}
var _wave_on := false
var _ally_t := 0.0


func _update_chapter_6() -> void:
	if not State.flags.has("chapter6_at"):
		if State.quest_state("klucz_plywow") == "done":
			State.flags["chapter6_at"] = State.time + 2.0 * 60.0
		return
	if State.time < float(State.flags.chapter6_at):
		return
	State.set_flag("chapter", 6)
	State.set_flag("great_ebb")
	ui.banner("Rozdział VI: Wielki Odpływ", "Morze odchodzi", UIKit.C_GOLD, 5.0)
	State.start_quest("trzy_dni", "Morze odeszło dalej niż kiedykolwiek. Łachy są suche aż po rafy, a flota spuszcza szalupy. Muszę stanąć na głowie Grobli, pod Wieżą, i utrzymać ją przez trzy dni odpływu.")
	_apply_chapter()


func _update_waves() -> void:
	if State.quest_state("trzy_dni") != "running":
		return
	var done := int(State.flags.get("ebb_wave", 0))
	if _wave_on:
		_ally_strike(0.5)
		var left := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "fala")
		if not left.is_empty():
			return
		_wave_on = false
		done += 1
		State.flags["ebb_wave"] = done
		if done < 3:
			State.add_entry("trzy_dni", ["Pierwszy dzień odpływu za nami. Grobla stoi.", "Drugi dzień. Coraz więcej żelaza na piasku, coraz mniej sił."][done - 1])
			State.time = float(State.day()) * 1440.0 + 6.0 * 60.0          # the next dawn
			State.heal(State.h("hp_max") / 2)                                # a night's rest on the wall
			State.time_skipped.emit()
			ui.banner("Dzień %d odpływu" % (done + 1), "Woda nie wraca. Oni też nie.", UIKit.C_GOLD, 3.5)
			return
		State.set_flag("grobla_held")
		State.finish_quest("trzy_dni", "Trzeci dzień. Na Grobli nie stoi już nikt z lądu. Serce zaraz weźmie oddech – schody na Łachach stoją suche, a Klucz Pływów ciąży mi w kieszeni.")
		State.give_xp(5000)
		State.start_quest("serce_w_rekach", "Grobla wytrzymała. Teraz Serce: zejść do Głębi z Kluczem Pływów i zdecydować – zamknąć je, oddać koronie czy odwrócić pływ.")
		ui.banner("Grobla wytrzymała", "Zejdź do Serca", UIKit.C_GOLD, 4.0)
		return
	if player.global_position.distance_to(spot("patrol_2")) > 200.0:
		return
	_spawn_wave(done)


func _spawn_wave(n: int) -> void:
	_wave_on = true
	_ally_t = 2.0
	var scene := load("res://scenes/skeleton.tscn")
	var i := 0
	for type in WAVES[n]:
		var marine: bool = type in ["zolnierz_korony", "kusznik_korony", "dowodca_korony"]
		var count := int(WAVES[n][type])
		if type == "zolnierz_korony" and State.flag("flagship_burned"):
			count -= 1
		if not marine and State.flag("alliance"):
			count -= 1
		var pool: Array = WAVE_ROAD if marine else WAVE_SEA
		for k in count:
			var sk: Node2D = scene.instantiate()
			sk.name = "Fala%d_%d" % [n, i]
			sk.enemy_type = type
			sk.tag = "fala"
			sk.aggressive = true
			sk.position = pool[(k + n) % pool.size()] * 32.0 + Vector2(randf_range(-10, 10), randf_range(-6, 6))
			$Entities.add_child(sk)
			i += 1
	State.notify.emit("Atak na Grobli!", State.C_BAD)
	if n == 0 and State.flag("ord_promise") and not State.flag("ord_betrayed"):
		State.notify.emit("Na murze stoi Ord. Żywy. Z kuszą.", State.C_GOOD)


func _ally_strike(dt: float) -> void:
	_ally_t -= dt
	if _ally_t > 0.0:
		return
	var camps: Array = ["straznicy", "wrakarze", "mgla"] if State.flag("alliance") else [State.faction]
	if State.flag("ord_promise") and not State.flag("ord_betrayed"):      # a man who owes Wit his life
		camps = camps + ["ord"]
	_ally_t = 2.5 if State.flag("alliance") else (4.0 if camps.has("ord") else 6.0)
	var foes := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "fala" and e._out)
	if foes.is_empty() or not ALLY_STRIKE.has(camps[0]):
		return
	var e: Node2D = foes.pick_random()
	var camp: String = camps.pick_random()
	Fx.text($Entities, e.global_position + Vector2(0, -64), ALLY_STRIKE[camp][0], ALLY_STRIKE[camp][1])
	e.take_hit(30, Vector2.UP)


# ------------------------------------------------------------ chapter IV: the Deep (scene "glebia")
const HEART_ROOM := Rect2(12 * 32, 2 * 32, 12 * 32, 9.5 * 32)
var _heart_asked := false


func _enter_deep() -> void:
	if State.quest_state("zejscie") == "running":
		State.finish_quest("zejscie", "Zszedłem pod ostatni stopień schodów. Pod Morwą jest miasto – zatopione, ciemne i wcale nie martwe.")
		State.give_xp(2500)
	State.set_flag("glebia_visited")
	if State.quest_state("glebsza_woda") == "running":        # Wit has been down the stairs: there is nothing left to look for
		State.set_flag("deep_found")


func _guardian() -> Node:
	for e in get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("interactables"):
		if e.get("tag") == "guardian":
			return e
	return null


## The stone guardian lets through only those who come without iron; the Heart is reached past him.
func _update_deep() -> void:
	var g := _guardian()
	var g_dead: bool = g == null or g.state == "dead"
	if State.quest_state("straznik_serca") == "none" and player.global_position.distance_to(spot("guardian")) < 260.0:
		State.start_quest("straznik_serca", "Przed Sercem Pływów stoi kamienny strażnik z mieczem wspartym o posadzkę. Nie oddycha. Ale patrzy.")
	if HEART_ROOM.has_point(player.global_position) and not g_dead \
			and not State.flag("guardian_awake") and not State.flag("guardian_passed"):
		if State.check([["no_weapon"]]):
			State.set_flag("guardian_passed")
			ui.start_dialogue("posag", "pass")
		else:
			State.set_flag("guardian_awake")
			Fx.text($Entities, g.global_position + Vector2(0, -96), "Żelazo…", Color("8fe3ff"), true)
			State.notify.emit("Kamienny strażnik otwiera oczy.", State.C_BAD)
	if g_dead and State.flag("guardian_awake") and State.quest_state("straznik_serca") == "running":
		State.finish_quest("straznik_serca", "Kamienny strażnik leży w kawałkach u stóp Serca. Żelazo jednak wystarczyło.")
		State.give_xp(2000)
	var near_heart: bool = player.global_position.distance_to(spot("heart")) < 80.0
	if (g_dead or State.flag("guardian_passed")) and not State.flag("serce_seen") and near_heart:
		State.set_flag("serce_seen")
		ui.start_dialogue("serce", "start")
	elif _update_hern(near_heart):
		pass                                 # first the man who stands there
	elif State.flag("grobla_held") and State.count("klucz_plywow") > 0 and not State.flags.has("ending") \
			and (g_dead or State.flag("guardian_passed")) and near_heart and not _heart_asked:
		_heart_asked = true                  # asked once per approach ("Jeszcze nie." – walk away and come back)
		ui.start_dialogue("serce", "choice")
	if not near_heart and player.global_position.distance_to(spot("heart")) > 150.0:
		_heart_asked = false


# ------------------------------------------------------------ Wit draws the map
const MAP_CELL := 128.0      # 4x4 tiles


func _update_mapping() -> void:
	if not State.flag("can_map"):
		return
	var ex: Dictionary = State.world.get("explored", {})
	var c := Vector2i(player.global_position / MAP_CELL)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 5:
				ex["%d,%d" % [c.x + dx, c.y + dy]] = true
	State.world["explored"] = ex
	if _region != "":
		var mr: Dictionary = State.world.get("mapped_regions", {})
		if not mr.has(_region):
			mr[_region] = true
			State.world["mapped_regions"] = mr
			State.notify.emit("Na mapie: " + _region, Color("d9c79a"))
			if mr.size() >= 5 and State.quest_state("pierwsza_mapa") == "running":
				State.finish_quest("pierwsza_mapa", "Pięć krain na papierze. Pierwsza mapa Morwy jest moja – i jest lepsza niż wszystko, co ma Halbor.")
				State.give_xp(300)


# ------------------------------------------------------------ the Misty Forest
const MIST_RECT := Rect2(40 * 32, 0, 40 * 32, 20 * 32)
var _mist: Array = []


## Soft drifting fog over the Misty Forest: heavy at dawn, thin at noon.
## Camera limits = the map's edges. A room smaller than the screen sits in the middle of it, on darkness.
func _fit_camera() -> void:
	var cam: Camera2D = player.get_node("Camera2D")
	var view := get_viewport().get_visible_rect().size
	var px := Vector2(map_size) * 32.0
	var lo := Vector2.ZERO
	var hi := px
	for i in 2:
		if px[i] < view[i]:
			lo[i] = floorf((px[i] - view[i]) / 2.0)
			hi[i] = lo[i] + view[i]
	cam.limit_left = int(lo.x)
	cam.limit_top = int(lo.y)
	cam.limit_right = int(hi.x)
	cam.limit_bottom = int(hi.y)
	cam.reset_smoothing()


func _make_mist() -> void:
	var tex: Texture2D = load("res://assets/sprites/fx/light.png")
	var layer := Node2D.new()
	layer.name = "Mist"
	layer.z_index = 40
	add_child(layer)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 34:
		var s := Sprite2D.new()
		s.texture = tex
		s.scale = Vector2(rng.randf_range(2.6, 3.6), rng.randf_range(1.1, 1.6))
		s.position = MIST_RECT.position + Vector2(rng.randf() * MIST_RECT.size.x, rng.randf() * MIST_RECT.size.y)
		s.set_meta("a", rng.randf_range(0.6, 1.0))
		s.set_meta("v", rng.randf_range(4.0, 9.0))
		layer.add_child(s)
		_mist.append(s)


func _mist_alpha() -> float:
	var h := State.hour_f()
	var a := 0.12
	if h >= 4.0 and h < 8.5:
		a = 0.32 - absf(h - 6.0) * 0.06      # thickest around dawn
	elif h >= 19.0 or h < 4.0:
		a = 0.2
	if State.flag("mist_trial_active"):
		a = 0.34
	return a


func _drift_mist(delta: float) -> void:
	if _mist.is_empty():
		return
	var a := _mist_alpha()
	for s in _mist:
		s.position.x += float(s.get_meta("v")) * delta
		if s.position.x > MIST_RECT.end.x + 120.0:
			s.position.x = MIST_RECT.position.x - 120.0
		s.modulate = Color(0.86, 0.9, 0.96, a * float(s.get_meta("a")))


## "Próba Mgły": at night, without a weapon, from stone to stone up to the Old Stone.
func _update_mist_trial() -> void:
	if not State.flag("mist_trial_active"):
		return
	var h := State.hour_f()
	if State.equipped.get("weapon", "") != "" or player.weapon_out:
		_fail_mist("Mgła gęstnieje i zasłania kamienie. Żelazo… Oskolm mówił: bez broni.")
		return
	if h >= 5.0 and h < 20.0:
		_fail_mist("Świta. Mgła opada, a z nią Ścieżka.")
		return
	var step := int(State.flags.get("mist_step", 0))
	var target := "mist_end" if step >= 4 else "mist_%d" % (step + 1)
	if player.global_position.distance_to(spot(target)) > 48.0:
		return
	if step >= 4:
		State.set_flag("mist_trial_active", false)
		State.set_flag("mist_trial_done")
		State.add_entry("proba_mgly", "Stary Kamień zaśpiewał, kiedy położyłem na nim dłoń. Przeszedłem Ścieżkę Mgły. Wracam do Oskolma.")
		ui.banner("Ścieżka Mgły", "Stary Kamień śpiewa", Color("a9d6f0"), 3.0)
		_light_stone(spot("mist_end"))
		return
	State.set_flag("mist_step", step + 1)
	_light_stone(spot(target))
	State.notify.emit("Kamień rozbłyska bladym światłem.", Color("a9d6f0"))
	Audio.sfx("quest", 0.1, -10.0)


func _fail_mist(why: String) -> void:
	State.set_flag("mist_trial_active", false)
	State.set_flag("mist_step", 0)
	State.notify.emit(why, State.C_BAD)
	State.add_entry("proba_mgly", "Ścieżka Mgły mnie nie przepuściła. Muszę zacząć od nowa – po zmroku, bez broni.")
	for n in get_tree().get_nodes_in_group("mist_light"):
		n.queue_free()


func _light_stone(pos: Vector2) -> void:
	var l := PointLight2D.new()
	l.texture = load("res://assets/sprites/fx/light.png")
	l.color = Color(0.55, 0.85, 1.0)
	l.energy = 1.1
	l.texture_scale = 1.3
	l.position = pos + Vector2(26, -24)
	l.add_to_group("mist_light")
	add_child(l)


func _relight_mist_path() -> void:
	if State.flag("mist_trial_active"):
		for k in range(1, int(State.flags.get("mist_step", 0)) + 1):
			_light_stone(spot("mist_%d" % k))


# ------------------------------------------------------------ people react
var _warned_at := -100000


## A drawn weapon in the middle of a camp: people warn, guards lose patience after a few seconds.
func _update_weapon_reactions(dt: float) -> void:
	var fighting := Audio.mood == "combat"
	for n in get_tree().get_nodes_in_group("npcs"):
		if not n.present or n.hostile or n.act in ["sleep", "knocked"] or Data.npcs[n.npc_id].get("ghost", false):
			continue
		var near: bool = player.weapon_out and not fighting and n.global_position.distance_to(player.global_position) < 72.0
		if not near:
			n.nervous = maxf(0.0, n.nervous - dt)
			continue
		n.nervous += dt
		if n.nervous >= 1.0 and Time.get_ticks_msec() - _warned_at > 6000:
			_warned_at = Time.get_ticks_msec()
			Fx.text($Entities, n.global_position + Vector2(0, -52), "Schowaj broń!", Color("f2d16b"))
			State.notify.emit("%s: „Schowaj broń!” (X)" % n.display_name(), State.C_INFO)
		if n.nervous >= 5.0 and n.is_guard():
			n.become_hostile()


var _private: Array = []
var _trespass := 0.0


## Someone else's corner (Halbor's quarters, Hela's bed…): the owner or their people warn first,
## then throw the intruder out with their fists. Sleeping people see nothing.
func _update_trespass(dt: float) -> void:
	var zone := {}
	for z in _private:
		var r: Array = z.rect
		if Rect2(r[0], r[1], r[2], r[3]).has_point(player.global_position) and (z.allow == "" or z.allow != State.faction):
			zone = z
			break
	if zone.is_empty():
		_trespass = 0.0
		return
	var seen := witnesses(zone.owner, zone.faction)
	if seen.is_empty() or _trespass < 0.0:
		return
	var w: Node = seen[0]
	if _trespass == 0.0:
		Fx.text($Entities, w.global_position + Vector2(0, -52), "Hej!", Color("f2d16b"))
		State.notify.emit("%s: „%s”" % [w.display_name(), zone.warn], State.C_INFO)
	_trespass += dt
	if _trespass >= 4.0:
		_trespass = -1.0                       # once per visit
		State.set_flag("intruz_" + String(zone.owner))
		for n in seen:
			n.become_hostile()


## The hero lost a fight with people: wakes up an hour later, poorer.
func player_knocked_out() -> void:
	var taken := int(ceil(State.count("bursztyn") * 0.3))
	if taken > 0:
		State.remove_item("bursztyn", taken)
	State.time += 60.0
	for n in get_tree().get_nodes_in_group("npcs"):
		n.calm_down()
	ui.banner("Straciłeś przytomność", "", State.C_BAD, 2.0)
	State.notify.emit("Budzisz się z guzem i lżejszą sakiewką (-%d bursztynu)." % taken, State.C_BAD)
	State.time_skipped.emit()


# ------------------------------------------------------------ quests
## "Próba Strażników": after dark the drowned come from the Grobla and attack the tower.
func _update_defense() -> void:
	if not State.flag("defense_set") or State.flag("defense_done"):
		return
	if _defense_spawned:
		var left := get_tree().get_nodes_in_group("enemies").filter(func(e) -> bool: return e.tag == "obrona")
		if left.is_empty():
			State.set_flag("defense_done")
			State.add_entry("proba_straznikow", "Odparliśmy topielce spod Wieży. Pora zameldować się u Halbora.")
			ui.banner("Mury stoją", "Topielce odparte", UIKit.C_GOLD, 3.0)
		return
	var h := State.hour_f()
	if (h >= 21.0 or h < 2.0) and _region == "Wieża Odpływu":
		_defense_spawned = true
		State.notify.emit("Od Grobli idą topielce!", State.C_BAD)
		var scene := load("res://scenes/skeleton.tscn")
		for i in 5:
			var sk: Node2D = scene.instantiate()
			sk.name = "Obrona_%d" % i
			sk.tag = "obrona"
			sk.aggressive = true
			sk.position = spot(["defense_a", "defense_b", "defense_c", "defense_d", "defense_e"][i])
			$Entities.add_child(sk)
			sk.defeated.connect(_check_cleared)


## People of a faction (or the owner) who are awake, here and close enough to see the player.
func witnesses(owner_id: String, faction: String, radius: float = 170.0) -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group("npcs"):
		if not n.present or n.act in ["sleep", "knocked"] or Data.npcs[n.npc_id].get("blind", false):
			continue
		if n.npc_id != owner_id and Data.npcs[n.npc_id].get("faction", "") != faction:
			continue
		if n.global_position.distance_to(player.global_position) <= radius:
			out.append(n)
	return out


func _check_cleared() -> void:
	if interior or State.flag("topielce_cleared"):       # only the island has the drowned of Przystań
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.tag == "przystan":
			return
	State.set_flag("topielce_cleared")
	if State.quest_state("topielce") == "running":
		State.add_entry("topielce", "Topielce spod Przystani leżą martwe. Pora wrócić do Ilmy.")
	else:
		State.notify.emit("Wokół Przystani zrobiło się cicho.", State.C_INFO)
