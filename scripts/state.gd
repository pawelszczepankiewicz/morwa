extends Node
## Mutable game state: hero stats, inventory, equipment, quests, flags, changes in the world.
## Everything here is saved by save_game() and restored by load_game().

signal changed                                   # anything shown in the UI changed
signal hour_changed(hour: int)
signal time_skipped                              # sleeping: NPCs jump to their new places
signal notify(text: String, color: Color)
signal journal(text: String, color: Color)          # quests, factions, ranks: the corner under the clock
signal xp_gained(amount: int, at: Variant)          # at: where it was earned (a beaten enemy) or null (Wit)
signal item_changed(id: String, delta: int)         # gained (+) or handed over (−): shown as the item's picture
signal level_up(level: int)

const SAVE_PATH := "user://save_quick.json"
const ATTR_CAP := 100
const SLOTS := {"weapon": "Broń", "armor": "Zbroja", "ring": "Pierścień", "amulet": "Amulet"}
const SLOT_OF_TYPE := {"weapon": "weapon", "armor": "armor", "ring": "ring", "amulet": "amulet"}
const QUICK_SLOTS := 6
const QUICK_TYPES := ["food", "potion", "weapon", "armor", "ring", "amulet"]      # what can lie on the quick bar
const TALENT_NAMES := ["Nowicjusz", "Wprawny", "Mistrz"]
const FACTION_NAMES := {"": "brak", "wrakarze": "Wrakarze", "straznicy": "Strażnicy Grobli", "mgla": "Lud Mgieł"}
const FACTION_TO := {"wrakarze": "Wrakarzy", "straznicy": "Strażników Grobli", "mgla": "Ludu Mgieł"}     # "dołączyłem do…"
const TRIALS := {"straznicy": "proba_straznikow", "wrakarze": "proba_wrakarzy", "mgla": "proba_mgly"}
## Rank in the faction: 1 after joining, 2 after the chapter II faction task, 3 after the chapter III one.
const RANKS := {"straznicy": ["rekrut", "strażnik Grobli", "dziesiętnik Wieży"],
	"wrakarze": ["chłopak od lin", "wrakarz z prawem łupu", "sternik Jagny"],
	"mgla": ["gość Kręgu", "słuchający", "niosący pieśń"]}
const C_INFO := Color("e8e2d0")
const C_GOOD := Color("9fd36b")
const C_GOLD := Color("f2d16b")
const C_BAD := Color("e05a5a")

var hero := {}
var inventory := {}          # item id -> count
var equipped := {}           # slot -> item id ("" = empty)
var quests := {}             # id -> {"state": "running"|"done"|"failed"|"closed", "entries": [String]}
var flags := {}
var said := {}               # dialogue choices marked "once" that were already used
var world := {}              # dead / looted / picked / loot (per node name)
var traders := {}            # npc id -> {"amber": int, "stock": {id: count}}
var pending_position: Variant = null
var quick: Array = ["", "", "", "", "", ""]        # the quick bar: item ids (a place stays kept when the item runs out)
var quick_seen := {}                              # food and potions that have put themselves on the bar once already
var pending_spawn := ""      # named spot to appear at after walking through a door
var scene := "world"         # current level: "world" or an interior id
var faction := ""            # "", "wrakarze", "straznicy", "mgla"
var last_theft_faction := ""
var time := START_TIME       # game minutes since day 1, 00:00

const START_TIME := 5.5 * 60.0      # day 1, 05:30 – low tide, the prologue on the flats
const MINUTES_PER_SECOND := 1.0      # 1 real minute = 1 game hour, a day lasts 24 minutes
const DAYS_TO_EBB := 40


func _ready() -> void:
	new_game()


func new_game() -> void:
	hero = {"str": 10, "dex": 10, "hp": 40, "hp_max": 40, "mana": 5, "mana_max": 5,
		"level": 1, "xp": 0, "lp": 0, "talent_1h": 0, "talent_zamki": 0}
	inventory = {"zardzewialy_kord": 1, "lachmany_wygnanca": 1, "bursztyn": 20, "suszona_ryba": 2}
	equipped = {"weapon": "zardzewialy_kord", "armor": "lachmany_wygnanca", "ring": "", "amulet": ""}
	quests = {}
	flags = {}
	said = {}
	world = {"dead": {}, "looted": {}, "picked": {}, "loot": {}, "explored": {}, "mapped_regions": {}}
	traders = {}
	for id in Data.npcs:
		var t: Variant = Data.npcs[id].get("trade")
		if t:
			var stock := {}
			for k in t.stock:
				stock[k] = int(t.stock[k])
			traders[id] = {"amber": int(t.amber), "stock": stock}
	pending_position = null
	pending_spawn = ""
	scene = "world"
	faction = ""
	time = START_TIME
	run_id = "%d-%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000]
	_fill_quick()
	changed.emit()


# ---------------------------------------------------------------- time
func day() -> int:
	return int(time / 1440.0) + 1


func hour_f() -> float:
	return fmod(time, 1440.0) / 60.0


func days_to_ebb() -> int:
	if flag("great_ebb"):
		return 0
	return maxi(0, DAYS_TO_EBB - int(flags.get("ebb_shift", 0)) - (day() - 1))


func clock_text() -> String:
	var m := int(fmod(time, 1440.0))
	return "Dzień %d  ·  %02d:%02d" % [day(), m / 60, m % 60]


func is_night() -> bool:
	var h := hour_f()
	return h >= 21.0 or h < 5.0


## 0 = low tide (flats dry), 1 = high tide. Low water twice a day around 07:00 and 19:00: the flats can be walked
## from 3:30 to 10:30 and from 15:30 to 22:30 – so whoever sleeps until morning or evening wakes to dry sand.
const EBB_HALF := 3.5                     # hours from the lowest water to the moment the flats are under water


func tide_level() -> float:
	if flag("great_ebb"):
		return 0.0                          # the Great Ebb: the sea is gone, the Łachy dry to the reefs
	return clampf(absf(_from_ebb()) - EBB_HALF + 0.5, 0.0, 1.0)


func low_tide() -> bool:
	return tide_level() < 0.5


## Hours since (+) or until (−) the nearest lowest water, −6…6.
func _from_ebb() -> float:
	return fposmod(hour_f() - 7.0 + 6.0, 12.0) - 6.0


## Hours until the water turns: until the flats go under (at low tide) or until they are dry again (at high tide).
func tide_turns_in() -> float:
	return EBB_HALF - _from_ebb() if low_tide() else fposmod(-EBB_HALF - _from_ebb(), 12.0)


## The hour to wake at for the next low tide: the first light (the water goes while it is still dark) or the afternoon.
func next_ebb_hour() -> int:
	return 16 if hour_f() >= 5.0 and hour_f() < 16.0 else 5


func advance_time(minutes: float) -> void:
	var before := int(hour_f())
	time += minutes
	if int(hour_f()) != before:
		hour_changed.emit(int(hour_f()))


## Rest until the next given full hour. A bed heals completely, a campfire (half) gives back half of all life.
func sleep_until(hour: int, half := false) -> void:
	var dh := fposmod(hour - hour_f(), 24.0)
	if dh < 0.2:
		dh += 24.0
	var visit := flag("zamach") == false and chapter() in [2, 3] and quest_state("krolewski_wrak") == "done" and dh > 2.0
	if visit:                                   # nobody sleeps through this one
		Game.autosave()
		dh *= 0.6
	time += dh * 60.0
	if visit:
		set_flag("zamach")
		time_skipped.emit()
		hour_changed.emit(int(hour_f()))
		changed.emit()
		return
	hero.hp = mini(h("hp_max"), h("hp") + ceili(h("hp_max") / 2.0)) if half else h("hp_max")
	var rested := "Siły wróciły." if h("hp") >= h("hp_max") else "Trochę sił wróciło – w łóżku śpi się lepiej."
	notify.emit("Odpoczywasz do %02d:00. %s" % [hour, rested], C_GOOD)
	Audio.sfx("fire_rest")
	time_skipped.emit()
	hour_changed.emit(int(hour_f()))
	changed.emit()


## Creatures that come back ("returns" in enemies.json: rock crabs, after that many days). Only once the body
## was searched. True = alive again from now on.
func came_back(id: String, days: float) -> bool:
	if days <= 0.0 or not world.dead.has(id) or not world.looted.has(id):
		return false
	if time - float(world.dead[id]) < days * 1440.0:
		return false
	for k in ["dead", "looted", "loot"]:
		world[k].erase(id)
	if not world.has("back"):
		world.back = {}
	world.back[id] = true
	return true


# ---------------------------------------------------------------- stats
func h(key: String) -> int:
	return int(hero.get(key, 0))


## Attribute including bonuses from rings/amulets.
func stat(key: String) -> int:
	var v := h(key)
	for slot in ["ring", "amulet"]:
		var id: String = equipped.get(slot, "")
		if id != "":
			v += int(Data.item(id).get("bonus", {}).get(key, 0))
	return v


func weapon_damage() -> int:
	var id: String = equipped.get("weapon", "")
	return int(Data.item(id).get("damage", 0)) if id != "" else 2


## The attribute that counts in a blow: Strength – with a light weapon whichever of Strength and Dexterity is higher.
func attack_attr() -> String:
	var id: String = equipped.get("weapon", "")
	return "dex" if id != "" and Data.item(id).get("light", false) and stat("dex") > stat("str") else "str"


func melee_damage() -> int:
	return weapon_damage() + stat(attack_attr())


## Chance of a critical blow (×1.5): half a percent for each point of Dexterity over 10, and ten for each degree of the talent.
func crit_chance() -> float:
	return clampf(0.1 * talent() + 0.005 * (stat("dex") - 10), 0.0, 0.6)


## Seconds between two dodges: a nimble Wit is ready sooner.
func dodge_rest() -> float:
	return clampf(0.7 - 0.01 * (stat("dex") - 10), 0.3, 0.7)


## A number the Polish way: 0,62 – and no ",0" at the end.
static func num(v: float, digits: int) -> String:
	return String.num(v, digits).trim_suffix(".0").replace(".", ",")


## A hint about fighting, once in a game.
func tip(key: String, text: String) -> void:
	if not flag("tip_" + key):
		set_flag("tip_" + key)
		notify.emit(text, C_INFO)


## What part of a blow gets through armour (the same rule for Wit and for his enemies).
static func through(armour: int) -> float:
	return 100.0 / (100.0 + 7.0 * armour)


func protection() -> int:
	var id: String = equipped.get("armor", "")
	return int(Data.item(id).get("protection", 0)) if id != "" else 0


func look() -> String:
	var id: String = equipped.get("armor", "")
	return Data.item(id).get("look", "wit_rags") if id != "" else "wit_rags"


func talent() -> int:
	return h("talent_1h")


func next_level_xp() -> int:
	var lvl := h("level")
	return 200 * lvl * (lvl + 1)


func give_xp(amount: int, at: Variant = null) -> void:
	hero.xp = h("xp") + amount
	xp_gained.emit(amount, at)
	while h("xp") >= next_level_xp():
		hero.level = h("level") + 1
		hero.lp = h("lp") + 8
		hero.hp_max = h("hp_max") + 10
		hero.hp = h("hp") + 10
		level_up.emit(h("level"))
		Audio.sfx("level_up")
	changed.emit()


func damage_hero(amount: int) -> void:
	hero.hp = maxi(0, h("hp") - amount)
	changed.emit()


func heal(amount: int) -> void:
	hero.hp = mini(h("hp_max"), h("hp") + amount)
	changed.emit()


# ---------------------------------------------------------------- inventory
func count(id: String) -> int:
	return int(inventory.get(id, 0))


func add_item(id: String, n: int = 1, quiet: bool = false) -> void:
	if n <= 0:
		return
	inventory[id] = count(id) + n
	_auto_quick(id)
	if not quiet:
		Audio.sfx("coin" if id == "bursztyn" else "pickup")
		item_changed.emit(id, n)
	changed.emit()


func remove_item(id: String, n: int = 1) -> bool:
	if count(id) < n:
		return false
	inventory[id] = count(id) - n
	if count(id) == 0:
		inventory.erase(id)
		for slot in equipped:
			if equipped[slot] == id:
				equipped[slot] = ""
	changed.emit()
	return true


func is_equipped(id: String) -> bool:
	return id != "" and equipped.values().has(id)


## Empty string when the item can be equipped, otherwise the reason.
func can_equip(id: String) -> String:
	var it := Data.item(id)
	if not SLOT_OF_TYPE.has(it.type):
		return "Tego nie da się założyć."
	if it.has("req_str") and stat("str") < int(it.req_str):
		return "Za mało siły (wymaga %d)." % int(it.req_str)
	if it.has("req_dex") and stat("dex") < int(it.req_dex):
		return "Za mało zręczności (wymaga %d)." % int(it.req_dex)
	return ""


func equip(id: String) -> String:
	var why := can_equip(id)
	if why != "":
		return why
	equipped[SLOT_OF_TYPE[Data.item(id).type]] = id
	changed.emit()
	return ""


func unequip(slot: String) -> void:
	equipped[slot] = ""
	changed.emit()


## Use / equip / unequip an item from the inventory. Returns a message for the UI ("" = nothing to say).
func use_item(id: String) -> String:
	var it := Data.item(id)
	match it.type:
		"weapon", "armor", "ring", "amulet":
			if is_equipped(id):
				unequip(SLOT_OF_TYPE[it.type])
				return "Zdjęto: " + it.name
			var why := equip(id)
			return why if why != "" else "Założono: " + it.name
		"food", "potion":
			if h("hp") >= h("hp_max"):
				return "Jesteś w pełni sił."
			if Audio.mood == "combat" and time - _healed_at < HEAL_PAUSE and time >= _healed_at:
				return "W walce można się leczyć co %d sekund." % int(HEAL_PAUSE)
			_healed_at = time
			remove_item(id)
			heal(int(it.heal))
			return "%s: życie +%d" % [it.name, int(it.heal)]
		"document":
			return "read"
		"tool":
			if id == "przybory_kartografa":
				if flag("can_map"):
					return "Mapa rośnie z każdym krokiem. (M – pokaż mapę)"
				set_flag("can_map")
				start_quest("pierwsza_mapa", "Mam papier i atrament. Kartograf bez mapy to tylko wygnaniec – zacznę rysować wyspę. Chcę zobaczyć i zapisać co najmniej pięć krain.")
				return "Zaczynasz rysować mapę. (M – pokaż mapę)"
		"openable":
			if it.has("talk"):                   # opening needs a decision: a dialogue (the sealed box from the mainland)
				return "talk:%s:%s" % [it.talk[0], it.talk[1]]
			var o: Dictionary = it.get("open", {})
			remove_item(id)
			for k in o.get("give", {}):
				add_item(k, int(o.give[k]), true)
			run(o.get("do", []))
			notify.emit(o.get("text", "Otwarto: " + it.name), C_INFO)
			return o.get("text", "Otwarto.")
	return "Nie wiesz, co z tym zrobić."


const HEAL_PAUSE := 8.0                   # in a fight: seconds between two things that heal
var _healed_at := -100.0


# ---------------------------------------------------------------- quick bar
## A fresh bar from what Wit carries (new game, or a save from before there was a bar).
func _fill_quick() -> void:
	quick = []
	for i in QUICK_SLOTS:
		quick.append("")
	quick_seen = {}
	for id in inventory:
		_auto_quick(id)


## The first time Wit gets something that heals properly it takes a free place by itself – one of the first four,
## so that there is always room for the player's own choice. Once only: what is taken off stays off.
func _auto_quick(id: String) -> void:
	var it := Data.item(id)
	if quick_seen.has(id) or it.type not in ["food", "potion"] or int(it.get("heal", 0)) < 10:
		return
	quick_seen[id] = true
	var free := quick.find("")
	if free >= 0 and free < 4 and not quick.has(id):
		quick[free] = id


## Puts an item on a place of the bar; the same item on the same place again takes it off. Returns what to tell the player.
func set_quick(i: int, id: String) -> String:
	var it := Data.item(id)
	if it.type not in QUICK_TYPES:
		return "Tego nie da się położyć na pasku."
	quick_seen[id] = true
	var msg := "Na pasku pod %d: %s" % [i + 1, it.name]
	if quick[i] == id:
		quick[i] = ""
		msg = "Zdjęto z paska: " + it.name
	else:
		var was := quick.find(id)
		if was >= 0:
			quick[was] = quick[i]                  # it lay elsewhere: the two change places
		quick[i] = id
	changed.emit()
	return msg


## On the bar (first free place) or off it – for the pad and the right mouse button.
func toggle_quick(id: String) -> String:
	var at := quick.find(id)
	if at < 0:
		at = quick.find("")
	return set_quick(at, id) if at >= 0 else "Pasek jest pełny."


# ---------------------------------------------------------------- quests & flags
func quest_state(id: String) -> String:
	return quests[id].state if quests.has(id) else "none"


func start_quest(id: String, entry: String) -> void:
	if quests.has(id):
		return
	quests[id] = {"state": "running", "entries": [entry]}
	Audio.sfx("quest")
	journal.emit("Nowe zadanie: " + Data.quests.get(id, {}).get("title", id), C_GOLD)
	changed.emit()


func add_entry(id: String, entry: String) -> void:
	if quests.has(id):
		quests[id].entries.append(entry)
		journal.emit("Dziennik: " + Data.quests.get(id, {}).get("title", id), C_INFO)
		changed.emit()


func finish_quest(id: String, entry: String, result: String = "done") -> void:
	if not quests.has(id):
		quests[id] = {"state": "running", "entries": []}
	quests[id].entries.append(entry)
	quests[id].state = result
	Audio.sfx("quest")
	var title: String = Data.quests.get(id, {}).get("title", id)
	journal.emit(("Zadanie ukończone: " if result == "done" else "Zadanie nieudane: ") + title,
			C_GOOD if result == "done" else C_BAD)
	changed.emit()


## Wit belongs to a faction now: the trials of the other two are over. (quiet: when an older save is loaded.)
func close_trials(quiet := false) -> void:
	var closed: PackedStringArray = []
	for f in TRIALS:
		var id: String = TRIALS[f]
		if faction == "" or f == faction or quest_state(id) != "running":
			continue
		quests[id].state = "closed"
		quests[id].entries.append("Dołączyłem do %s. Ta droga jest już zamknięta." % FACTION_TO[faction])
		closed.append(Data.quests[id].title)
	if faction != "straznicy":
		flags.erase("defense_set")             # nobody waits for Wit on the walls…
	if faction != "mgla":
		flags.erase("mist_trial_active")       # …or on the Path
	if not closed.is_empty() and not quiet:
		journal.emit("Nieaktualne: " + ", ".join(closed), C_INFO)
		changed.emit()


func set_flag(name: String, value: Variant = true) -> void:
	flags[name] = value
	changed.emit()


func flag(name: String) -> bool:
	return bool(flags.get(name, false))


## Conditions used by dialogues/teaching: [["flag","x"], ["!flag","x"], ["quest","id","running"], ["has","item",n], ["said","npc:node"]]
func check(conds: Array) -> bool:
	for c in conds:
		var neg: bool = String(c[0]).begins_with("!")
		var kind: String = String(c[0]).trim_prefix("!")
		var ok := false
		match kind:
			"flag": ok = flag(c[1])
			"quest": ok = quest_state(c[1]) == c[2]
			"has": ok = count(c[1]) >= int(c[2] if c.size() > 2 else 1)
			"said": ok = said.has(c[1])
			"level": ok = h("level") >= int(c[1])
			"night": ok = is_night()
			"day": ok = not is_night()
			"daily": ok = int(flags.get(c[1], 0)) != day()      # not yet done today
			"low_tide": ok = low_tide()
			"faction": ok = faction == c[1]
			"no_faction": ok = faction == ""
			"stat": ok = stat(c[1]) >= int(c[2])
			"no_weapon": ok = equipped.get("weapon", "") == ""
			"chapter": ok = chapter() >= int(c[1])
			"high_tide": ok = tide_level() > 0.85
			"watched": ok = _watched(c[1])
			"stock": ok = traders.has(c[1]) and int(traders[c[1]].stock.get(c[2], 0)) > 0       # lies on this trader's counter
			"rank": ok = int(flags.get("rank", 1)) >= int(c[1])
		if ok == neg:
			return false
	return true


## Actions from dialogues/documents. Returns UI requests such as "trade" or "teach".
func run(actions: Array) -> Array:
	var requests := []
	for a in actions:
		match String(a[0]):
			"flag": set_flag(a[1], a[2] if a.size() > 2 else true)
			"quest_start": start_quest(a[1], a[2])
			"quest_entry": add_entry(a[1], a[2])
			"quest_done":                                   # a[3]: what to write when Wit already belongs to a faction
				finish_quest(a[1], a[3] if a.size() > 3 and faction != "" else a[2], "done")
			"quest_fail": finish_quest(a[1], a[2], "failed")
			"xp": give_xp(int(a[1]))
			"give": add_item(a[1], int(a[2]) if a.size() > 2 else 1)
			"lose": remove_item(a[1], int(a[2]) if a.size() > 2 else 1)      # quietly (the box thrown into the sea)
			"take":
				var n := int(a[2]) if a.size() > 2 else 1
				if remove_item(a[1], n):
					item_changed.emit(a[1], -n)
			"heal": heal(int(a[1]))
			"mark_today": set_flag(a[1], day())
			"ebb_shift":                                     # the ebb comes earlier than the calendar says
				flags["ebb_shift"] = int(a[1])
				journal.emit("Do Wielkiego Odpływu zostało %d dni. Nie %d." % [days_to_ebb(), days_to_ebb() + int(a[1])], C_GOLD)
				changed.emit()
			"flag_at": flags["timer:" + String(a[1])] = time + float(a[2])     # the flag turns on after N game minutes
			"join":
				faction = a[1]
				if int(flags.get("chapter", 1)) < 2 and not flags.has("chapter2_at"):
					flags["chapter2_at"] = time + 6.0 * 60.0      # the royal ship hits the reef a few hours later
				journal.emit("Dołączyłeś: " + FACTION_NAMES.get(faction, faction), C_GOLD)
				close_trials()
				Audio.sfx("level_up")
				changed.emit()
			"promote":
				flags["rank"] = mini(int(flags.get("rank", 1)) + 1, 3)
				journal.emit("Awans: " + rank_name(), C_GOLD)
				Audio.sfx("level_up")
				changed.emit()
			"thief":
				if last_theft_faction != "":
					set_flag("zlodziej_" + last_theft_faction)
					notify.emit("Opinia złodzieja idzie za tobą.", C_BAD)
			"look_away":                                    # a bribed witness: for an hour their people see no theft
				flags["look_away:" + last_theft_faction] = time + 60.0
			"sleep":                                        # until the given hour, or "ebb": until the next low tide
				sleep_until(next_ebb_hour() if a[1] is String else int(a[1]), a.size() > 2 and a[2] == "half")
			"work": requests.append("work:%s:%s:%s" % [a[1], a[2], a[3]])   # seconds of work, then a dialogue
			"unflag": flags.erase(a[1])
			"fuse": flags["fuse_at"] = time + float(a[1])                     # the powder goes up after a[1] game minutes
			"ending":
				flags["ending"] = a[1]
				requests.append("ending:" + String(a[1]))
			"travel": requests.append("travel:%s:%s" % [a[1], a[2]])        # after the dialogue: to another level (the boat)
			"trade", "teach": requests.append(a[0])
			"craft":
				var r: Dictionary = Data.recipes[a[1]]
				for k in r.needs:
					remove_item(k, int(r.needs[k]))
				requests.append("craft:" + a[1])
	return requests


func chapter() -> int:
	return int(flags.get("chapter", 1))


func rank_name() -> String:
	if faction == "":
		return ""
	return RANKS[faction][clampi(int(flags.get("rank", 1)), 1, 3) - 1]


## Someone of this camp is awake and close enough to see what the player does (stealing a map…).
func _watched(camp: String) -> bool:
	var w := get_tree().get_first_node_in_group("world")
	return w != null and w.has_method("witnesses") and not w.witnesses("", camp, 260.0).is_empty()   # an open camp: seen from afar


func finish_craft(rid: String) -> void:
	var r: Dictionary = Data.recipes[rid]
	for k in r.gives:
		add_item(k, int(r.gives[k]))


# ---------------------------------------------------------------- teaching
## {"ok": bool, "reason": String}
func teach_status(opt_id: String) -> Dictionary:
	var o: Dictionary = Data.teach[opt_id]
	if o.has("if") and not check(o["if"]):
		return {"ok": false, "reason": o.get("locked_hint", "niedostępne")}
	if o.has("talent"):
		var cur := h("talent_" + o.talent)
		if cur >= int(o.level):
			return {"ok": false, "reason": "już umiesz"}
		if cur < int(o.level) - 1:
			return {"ok": false, "reason": "najpierw niższy stopień"}
	if o.has("attr") and h(o.attr) + int(o.amount) > ATTR_CAP:
		return {"ok": false, "reason": "maksimum"}
	if h("lp") < int(o.lp):
		return {"ok": false, "reason": "za mało PN"}
	if count("bursztyn") < int(o.amber):
		return {"ok": false, "reason": "za mało bursztynu"}
	return {"ok": true, "reason": ""}


## What a lesson gives, in numbers: "Obrażenia 31 → 36".
func teach_preview(opt_id: String) -> String:
	var o: Dictionary = Data.teach[opt_id]
	if not o.has("attr"):
		var tiers := ["", "Serie do 3 ciosów zamiast 2, szybsze ciosy, cios krytyczny +10%.", "Serie do 4 ciosów, jeszcze szybsze ciosy, cios krytyczny +20%."]
		return tiers[int(o.level)] if o.talent == "1h" else String(o.get("desc", ""))
	var before := [melee_damage(), crit_chance(), dodge_rest()]
	hero[o.attr] = h(o.attr) + int(o.amount)
	var after := [melee_damage(), crit_chance(), dodge_rest()]
	hero[o.attr] = h(o.attr) - int(o.amount)
	var parts: PackedStringArray = []
	if after[0] != before[0]:
		parts.append("obrażenia %d → %d" % [before[0], after[0]])
	if after[1] != before[1]:
		parts.append("cios krytyczny %s%% → %s%%" % [num(before[1] * 100.0, 1), num(after[1] * 100.0, 1)])
	if after[2] != before[2]:
		parts.append("unik co %s s → %s s" % [num(before[2], 2), num(after[2], 2)])
	if o.attr == "str" and attack_attr() == "dex":
		parts.append("cięższa broń (z tą w ręce liczy się Zręczność)")
	return ", ".join(parts).capitalize().left(1) + ", ".join(parts).substr(1) + "." if not parts.is_empty() else ""


func learn(opt_id: String) -> String:
	var st := teach_status(opt_id)
	if not st.ok:
		return "Nie możesz: " + st.reason
	var o: Dictionary = Data.teach[opt_id]
	hero.lp = h("lp") - int(o.lp)
	remove_item("bursztyn", int(o.amber))
	if o.has("attr"):
		hero[o.attr] = h(o.attr) + int(o.amount)
	else:
		hero["talent_" + o.talent] = int(o.level)
	changed.emit()
	notify.emit("Nauczono: " + o.label, C_GOOD)
	return "Nauczono: " + o.label


# ---------------------------------------------------------------- trading
func buy_price(id: String) -> int:
	return int(Data.item(id).value)


func sell_price(id: String) -> int:
	return maxi(1, int(Data.item(id).value) / 2)


func buy(trader: String, id: String) -> String:
	var t: Dictionary = traders[trader]
	var price := buy_price(id)
	if int(t.stock.get(id, 0)) <= 0:
		return "Brak towaru."
	if count("bursztyn") < price:
		return "Za mało bursztynu."
	remove_item("bursztyn", price)
	t.amber = int(t.amber) + price
	t.stock[id] = int(t.stock[id]) - 1
	if int(t.stock[id]) == 0:
		t.stock.erase(id)
	add_item(id, 1, true)
	return "Kupiono: %s (%d b)" % [Data.item(id).name, price]


func sell(trader: String, id: String) -> String:
	if id == "bursztyn":
		return ""
	if is_equipped(id):
		return "Najpierw to zdejmij."
	if Data.item(id).type == "document":
		return "Tego nie sprzedasz."
	var t: Dictionary = traders[trader]
	var price := sell_price(id)
	if int(t.amber) < price:
		return "Handlarz nie ma tyle bursztynu."
	remove_item(id)
	t.amber = int(t.amber) - price
	t.stock[id] = int(t.stock.get(id, 0)) + 1
	add_item("bursztyn", price, true)
	return "Sprzedano: %s (+%d b)" % [Data.item(id).name, price]


# ---------------------------------------------------------------- save / load
# ---------------------------------------------------------------- saving (user://saves/<slot>.json + .png)
## Slots: "auto" (on every level change), "quick" (F5), "1"…"6" (menu). Each save has a short description
## for the slot list and a small screenshot.
## quick: F5. auto: the last door or chapter, auto2: the one before it. old: the newest save of the previous
## playthrough, put aside when a new game would overwrite it. 1-6: the player's own, never touched by the game itself.
const SAVE_SLOTS := ["quick", "auto", "auto2", "old", "1", "2", "3", "4", "5", "6"]
const SAVE_VERSION := 3                   # 3: the time of every death is kept (rock crabs come back)
var run_id := ""                          # which playthrough this is ("" = a save from before this was kept)
var save_dir := "user://saves"           # tests use their own folder, never the player's saves


func slot_path(id: String) -> String:
	return "%s/%s.json" % [save_dir, id]


func save_slot(id: String, player_pos: Vector2, place: String = "", thumb: Image = null) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir))
	# the new save is written in full first; only then is anything old moved or replaced
	var fresh := slot_path(id) + ".new"
	var meta := {"saved_at": Time.get_datetime_string_from_system(false, true), "unix": Time.get_unix_time_from_system(),
		"day": day(), "clock": clock_text(), "chapter": chapter(), "level": h("level"), "place": place, "faction": faction, "run": run_id}
	var data := {"version": SAVE_VERSION, "run": run_id, "meta": meta, "hero": hero, "inventory": inventory, "equipped": equipped,
		"quests": quests, "flags": flags, "said": said, "world": world, "traders": traders,
		"position": [player_pos.x, player_pos.y], "time": time, "scene": scene, "faction": faction,
		"quick": quick, "quick_seen": quick_seen}
	if not write_json(fresh, data):
		return false
	_make_room(id)
	if _rename(fresh, slot_path(id)) != OK:
		return false
	if thumb != null:
		thumb.save_png(_picture(id))
	elif FileAccess.file_exists(_picture(id)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_picture(id)))     # not somebody else's picture
	return true


func write_json(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	var ok := f.get_error() == OK              # a full disk must not pass for a save
	f.close()
	return ok


func _picture(id: String) -> String:
	return slot_path(id).replace(".json", ".png")


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


func _move_slot(from: String, to: String) -> void:
	if _rename(slot_path(from), slot_path(to)) == OK and FileAccess.file_exists(_picture(from)):
		_rename(_picture(from), _picture(to))


## Before "auto" or "quick" is overwritten: another playthrough's save goes to "old" (if it is worth more than what
## lies there), this playthrough's autosave becomes "auto2".
func _make_room(id: String) -> void:
	if id not in ["auto", "quick"] or not FileAccess.file_exists(slot_path(id)):
		return
	var there := slot_info(id)
	if there.is_empty():
		return                                  # unreadable: nothing to keep
	if String(there.get("run", "")) == run_id:
		if id == "auto":
			_move_slot("auto", "auto2")
		return
	var kept := slot_info("old")
	if kept.is_empty() or String(kept.get("run", "")) == run_id or float(there.unix) > float(kept.unix):
		_move_slot(id, "old")


## Everything needed to load this exact moment (for bug reports: user://bug_reports/…/save.json).
func snapshot(player_pos: Vector2) -> Dictionary:
	return {"version": SAVE_VERSION, "hero": hero, "inventory": inventory, "equipped": equipped, "quests": quests, "flags": flags,
		"said": said, "world": world, "traders": traders, "position": [player_pos.x, player_pos.y], "time": time,
		"scene": scene, "faction": faction, "quick": quick, "quick_seen": quick_seen}


## The description of a slot ({} = empty).
func slot_info(id: String) -> Dictionary:
	var path := slot_path(id)
	if id == "quick" and not FileAccess.file_exists(path) and FileAccess.file_exists(SAVE_PATH) and save_dir == "user://saves":
		path = SAVE_PATH                                    # a quick save from before the slots existed
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var meta: Dictionary = data.get("meta", {})
	if meta.is_empty():
		meta = {"saved_at": "", "unix": FileAccess.get_modified_time(path), "day": int(float(data.get("time", 0)) / 1440.0) + 1,
			"clock": "", "chapter": int(data.flags.get("chapter", 1)), "level": int(data.hero.get("level", 1)), "place": ""}
	meta["path"] = path
	return meta


## The most recent save of any slot ("" = none) – "Kontynuuj" in the menu. this_run: only of the game being played.
func latest_slot(this_run: bool = false) -> String:
	var best := ""
	var best_t := -1.0
	for id in SAVE_SLOTS:
		var m := slot_info(id)
		if this_run and String(m.get("run", "")) != run_id:
			continue
		if not m.is_empty() and float(m.unix) > best_t:
			best_t = float(m.unix)
			best = id
	return best


func load_slot(id: String) -> bool:
	var info := slot_info(id)
	if info.is_empty():
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(info.path))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	hero = data.hero
	inventory = data.inventory
	equipped = data.equipped
	quests = data.quests
	flags = data.flags
	said = data.said
	world = data.world
	traders = data.traders
	pending_position = Vector2(data.position[0], data.position[1])
	time = float(data.get("time", START_TIME))
	if int(data.get("version", 1)) < 3:        # an older save: nobody knows when they died – the crabs are back at once
		for who in world.dead:
			if String(who).begins_with("Krab_"):
				world.dead[who] = time - 100.0 * 1440.0
	scene = data.get("scene", "world")
	faction = data.get("faction", "")
	close_trials(true)                         # a save from before joining a faction closed the other trials
	run_id = String(data.get("run", ""))
	_fill_quick()
	if data.get("quick") is Array and data.quick.size() == QUICK_SLOTS:
		quick = data.quick
		quick_seen = data.get("quick_seen", {})
	pending_spawn = ""                         # a door on the way must not move Wit away from where he saved
	changed.emit()
	return true


func save_game(player_pos: Vector2) -> bool:
	return save_slot("quick", player_pos)


func has_save() -> bool:
	return latest_slot() != ""


func load_game() -> bool:
	return load_slot("quick") or load_slot(latest_slot())
