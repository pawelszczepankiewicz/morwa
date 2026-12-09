extends Node
## A robot that plays the whole story the way a person does: it walks with the movement keys, presses E, picks the answers
## in the dialogues, rests at campfires, fights with the attack key. It gets nothing for free – except that it cannot die
## (the life it loses is counted and given back). Scenarios: play_straznicy, play_wrakarze, play_mgla (see game.gd).

var hurt := 0                 # life lost so far
var step_no := 0
var _last_choices := ""


func _pl() -> Node2D:
	return get_tree().get_first_node_in_group("player")


func _wo() -> Node:
	return get_tree().get_first_node_in_group("world")


func _ui() -> Node:
	return get_tree().get_first_node_in_group("ui")


func _physics_process(_d: float) -> void:
	if State.h("hp") < State.h("hp_max"):
		hurt += State.h("hp_max") - State.h("hp")
		State.hero.hp = State.h("hp_max")


func _say(text: String) -> void:
	print("PLAY      ", text)


## One line of the report; false stops the run.
func _step(name: String, ok: bool) -> bool:
	step_no += 1
	print("PLAY %s: %d. %s   [%s, %s, hp -%d, %d b, %d poz.]" % ["OK  " if ok else "FAIL", step_no, name, State.clock_text(),
			State.scene, hurt, State.count("bursztyn"), State.h("level")])
	hurt = 0
	if not ok:
		var p := _pl()
		_say("gdzie: %s, stan: %s, najbliżej: %s, opcje: %s" % [p.global_position if p else "?", p.state if p else "?",
				p.nearest_interactable().prompt() if p and p.nearest_interactable() else "-", _last_choices])
		_say("co dalej: " + Story.next_step().replace("\n", " / "))
	return ok


func _frames(n: int = 1) -> void:
	for i in n:
		await get_tree().physics_frame


## A moment after a window or a dialogue closed (the game itself waits a quarter of a second of real time there).
func _pause() -> void:
	for i in 6:
		await get_tree().process_frame
	if _ui():
		_ui()._closed_at = -10000


# ---------------------------------------------------------------- walking
func _steer(dir: Vector2) -> void:
	for a in [["move_right", dir.x], ["move_left", -dir.x], ["move_down", dir.y], ["move_up", -dir.y]]:
		if a[1] > 0.05:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])


func walk(target: Vector2, r := 14.0, secs := 120.0) -> bool:
	var left := secs
	var slow := 0.0
	var tries := 0
	var mark := _pl().global_position
	var path: PackedVector2Array = _wo().find_path(_pl().global_position, target)
	while left > 0.0:
		var p := _pl()
		if p == null:
			_steer(Vector2.ZERO)
			return false
		var at := p.global_position
		if at.distance_to(target) <= r:
			_steer(Vector2.ZERO)
			return true
		if _ui().dialogue.active:                     # something spoke up on the way (a verse, a discovery…)
			_steer(Vector2.ZERO)
			await converse([])
			path = _wo().find_path(p.global_position, target)
			continue
		if not _fighting and _near_foe(34.0) != null:      # hits back, like anybody would
			await fight(func(e) -> bool: return e == _near_foe(60.0), false, 3)
			path = _wo().find_path(_pl().global_position, target)
			left -= 2.0
			continue
		while path.size() > 1 and at.distance_to(path[0]) < 7.0:
			path.remove_at(0)
		_steer((path[0] - at).normalized() if path.size() > 0 else (target - at).normalized())
		await get_tree().physics_frame
		left -= 1.0 / 60.0
		slow += 1.0 / 60.0
		if slow > 1.2:
			if is_instance_valid(p) and p.global_position.distance_to(mark) < 10.0:
				tries += 1
				if tries > 8:
					break
				_steer(Vector2.from_angle(randf() * TAU))     # someone or something in the way: a step aside, another path
				await _frames(24)
				path = _wo().find_path(_pl().global_position, target)
			slow = 0.0
			mark = _pl().global_position
	_steer(Vector2.ZERO)
	return _pl().global_position.distance_to(target) <= r


## Walk up to a thing or a person until E would use exactly that one.
func reach(node: Node2D) -> bool:
	for attempt in 10:
		if not is_instance_valid(node):
			return false
		if not await walk(node.global_position, 20.0 + attempt, 60.0) and _pl().global_position.distance_to(node.global_position) > 60.0:
			continue
		if _pl().nearest_interactable() == node:
			return true
		for k in 8:
			if not is_instance_valid(node):
				return false
			await walk(node.global_position + Vector2.from_angle(TAU * k / 8.0) * 18.0, 5.0, 1.2)
			if _pl().nearest_interactable() == node:
				return true
	return false


func press_e() -> void:
	while _ui().is_blocking() and not _ui().dialogue.active:
		await get_tree().process_frame
	Input.action_press("interact")
	await _frames(2)
	Input.action_release("interact")
	await _frames(2)


func use(node: Node2D) -> bool:
	if node == null or not await reach(node):
		return false
	await press_e()
	return true


func thing(match_fn: Callable) -> Node2D:
	var best: Node2D = null
	for n in get_tree().get_nodes_in_group("interactables"):
		if n.can_interact() and match_fn.call(n) and (best == null
				or n.global_position.distance_to(_pl().global_position) < best.global_position.distance_to(_pl().global_position)):
			best = n
	return best


## Pickups and containers by id.
func take(id: String) -> bool:
	var n := thing(func(x) -> bool: return x.get("pickup_id") == id or x.get("container_id") == id)
	if n == null or not await use(n):
		return false
	if _ui().current == "lockpick":
		for c in n.lock_code:
			await _pause()
			_ui().windows.lockpick._try(c)
		await _pause()
	for i in 400:
		await get_tree().physics_frame
		if not is_instance_valid(n) or State.world.picked.has(id):
			await _idle()
			return true
		if _ui().dialogue.active:                     # caught
			_say("przyłapany przy: " + id)
			await converse(["excuse", "defy"])
			return false
	return false


func _idle() -> void:
	for i in 600:
		if _pl() and _pl().state == "move" and not _ui().is_blocking():
			return
		await get_tree().physics_frame


# ---------------------------------------------------------------- talking
## Goes through the dialogue choosing the given answers (their "goto") in this order, then says goodbye.
func converse(wants: Array) -> bool:
	var d: Node = _ui().dialogue
	var left := wants.duplicate()
	var guard := 0
	while is_instance_valid(d) and d.active and guard < 400:
		guard += 1
		if d._list.visible:
			var gotos: Array = d._choices.map(func(c) -> String: return c.goto)
			_last_choices = ", ".join(PackedStringArray(gotos))
			var i := -1
			if not left.is_empty():
				i = gotos.find(left[0])
				if i >= 0:
					left.pop_front()
			if i < 0:
				for bye in ["bye", "end", "start", "leave"]:
					if i < 0:
						i = gotos.find(bye)
				if i < 0:
					i = gotos.size() - 1
				if not left.is_empty():
					_say("brak opcji „%s” (są: %s)" % [left[0], _last_choices])
					d._list.select(i)
					await Game._key(KEY_E)
					await _pause()
					if d.active:
						d._finish()
					await _pause()
					return false
			d._list.select(i)
		await Game._key(KEY_E)
		await get_tree().process_frame
	await _pause()
	return left.is_empty()


func npc(id: String) -> Node2D:
	for n in get_tree().get_nodes_in_group("npcs"):
		if n.npc_id == id:
			return n
	return null


func _entry_at(id: String, hour: float) -> Dictionary:
	for e in Data.npcs[id].get("schedule", []):
		if e.has("if") and not State.check(e["if"]):
			continue
		var a := float(e.from)
		var b := float(e.to)
		if (a <= b and hour >= a and hour < b) or (a > b and (hour >= a or hour < b)):
			return e
	return {}


func _up(id: String, hour: float) -> bool:
	var e := _entry_at(id, hour)
	return not e.is_empty() and e.get("act", "idle") != "sleep"


## Find somebody (at an hour when they are awake, in the level where they are then) and talk.
func talk(id: String, wants: Array) -> bool:
	for attempt in 4:
		if not _up(id, State.hour_f()) or not _up(id, fmod(State.hour_f() + 0.7, 24.0)):
			await outside()
			if not await rest_until(func(h: float) -> bool: return _up(id, h) and _up(id, fmod(h + 2.0, 24.0))):
				return false
		var e := _entry_at(id, State.hour_f())
		var where: String = e.get("scene", Data.npcs[id].get("home", "world"))
		if not await go(where):
			_say("nie mogę wejść: %s o %s" % [where, State.clock_text()])
			await outside()
			await hours(8.0, 9.0)
			continue
		await _frames(10)
		var n := npc(id)
		if n == null or not n.present:
			_say("nie ma: %s w %s o %s" % [id, where, State.clock_text()])
			await _frames(120)
			continue
		if not await reach(n):
			_say("nie mogę dojść do: " + id)
			continue
		await press_e()
		for i in 30:
			if _ui().dialogue.active:
				break
			await get_tree().process_frame
		if _ui().dialogue.active:
			return await converse(wants)
	return false


# ---------------------------------------------------------------- places and time
func go(level: String) -> bool:
	for attempt in 3:
		if State.scene == level:
			return true
		if State.scene != "world" and level != "world" and not await go("world"):
			return false
		var d := thing(func(x) -> bool: return x.get("target") == level and State.check(x.get("enter_if") if x.get("enter_if") else []))
		if d == null or not await reach(d):
			_say("drzwi do %s: %s" % [level, "nie ma" if d == null else "nie mogę dojść, jestem %s" % _pl().global_position])
			return false
		await press_e()
		if _ui().dialogue.active:
			_say("drzwi do %s: strażnik" % level)
			await converse(["bribe"])                     # the guard at the door by night
			continue
		for i in 240:
			await get_tree().process_frame
			if State.scene == level and _pl() and _wo() and _wo().scene_id == level:
				break
		await _frames(20)
	return State.scene == level


func outside() -> bool:
	return State.scene == "world" or await go("world")


const RESTS := [["sleep_dawn", 5.0], ["sleep_morning", 7.0], ["sleep_noon", 12.0], ["sleep_evening", 19.0], ["sleep_midnight", 0.0]]


## Rest at the nearest campfire until an hour that suits, or as near before it as the fire allows; then wait.
func rest_until(suits: Callable) -> bool:
	for attempt in 5:
		if suits.call(State.hour_f()):
			return true
		var best := ""
		var best_wait := 99.0
		for r in RESTS:
			for k in 24:                                  # wake at r, then wait k/4 hours
				var h := fmod(float(r[1]) + k / 4.0, 24.0)
				if suits.call(h):
					var total := k / 4.0 + 0.02 * fposmod(float(r[1]) - State.hour_f(), 24.0)
					if total < best_wait:
						best_wait = total
						best = r[0]
					break
		var idle := 99.0
		for k in 48:
			if suits.call(fmod(State.hour_f() + k / 4.0, 24.0)):
				idle = k / 4.0
				break
		if idle > 1.0 and best != "":
			await outside()
			var fire := thing(func(x) -> bool: return x.has_method("interact") and x.get_script().resource_path.ends_with("campfire.gd"))
			if fire == null or not await use(fire):
				return false
			await converse([best])
			await _frames(10)
		for i in 60 * 60 * 5:
			if suits.call(State.hour_f()) or _ui().dialogue.active:
				break
			if _near_foe(40.0) != null:
				await fight(func(e) -> bool: return e == _near_foe(70.0), false, 3)
			await get_tree().physics_frame
	return suits.call(State.hour_f())


func hours(a: float, b: float) -> bool:
	return await rest_until(func(h: float) -> bool: return (h >= a and h < b) if a < b else (h >= a or h < b))


func ebb() -> bool:
	return await rest_until(func(h: float) -> bool:
		var x := fposmod(h - 7.0 + 6.0, 12.0) - 6.0
		return State.flag("great_ebb") or (x > -3.3 and x < 2.0))


func chapter(n: int) -> bool:
	await outside()
	for i in 12:
		if State.chapter() >= n:
			return true
		var h := State.hour_f()
		await rest_until(func(x: float) -> bool: return absf(fposmod(x - h, 24.0) - 4.0) < 1.5)
		await _frames(60)
	return State.chapter() >= n


# ---------------------------------------------------------------- fighting
var _fighting := false


func _near_foe(r: float) -> Node2D:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e._out and e.state in ["chase", "attack", "hit", "windup", "charge"] and e.global_position.distance_to(_pl().global_position) < r:
			return e
	return null


func fight(match_fn: Callable, loot := true, limit := 40) -> int:
	_fighting = true
	var won := await _fight(match_fn, loot, limit)
	_fighting = false
	return won


func _fight(match_fn: Callable, loot := true, limit := 40) -> int:
	var won := 0
	for k in limit:
		var foe: Node2D = null
		for e in get_tree().get_nodes_in_group("enemies"):
			if e._out and match_fn.call(e) and (foe == null
					or e.global_position.distance_to(_pl().global_position) < foe.global_position.distance_to(_pl().global_position)):
				foe = e
		if foe == null:
			break
		var t := 0.0
		if OS.has_environment("PLAYDEBUG"):
			_say("walka: %s hp %d przy %s, ja %s, broń %s" % [foe.name, foe.hp, foe.global_position, _pl().global_position, State.equipped.weapon])
		while is_instance_valid(foe) and foe.state != "dead" and t < 90.0:
			var to := foe.global_position - _pl().global_position
			if to.length() > 60.0:
				await walk(foe.global_position, 45.0, 20.0)
			elif to.length() > 22.0:
				_steer(to.normalized())
				await get_tree().physics_frame
			else:
				_steer(to.normalized())
				await _frames(1)
				_steer(Vector2.ZERO)
				Input.action_press("attack")
				await _frames(2)
				Input.action_release("attack")
				await _frames(14)
			t += 1.0 / 60.0
			if _ui().dialogue.active:
				await converse([])
		_steer(Vector2.ZERO)
		if is_instance_valid(foe) and foe.state != "dead":
			_say("nie mogę pokonać: %s przy %s" % [foe.display_name(), foe.global_position])
			return won
		won += 1
		await _idle()
		if loot and is_instance_valid(foe) and foe.can_interact():
			await use(foe)
			await _idle()
	return won


# ---------------------------------------------------------------- money
func shop(id: String, sell: Array, buy: Dictionary) -> bool:
	if not await talk(id, ["trade"]):
		return false
	for i in 60:
		if _ui().current == "trade":
			break
		await get_tree().process_frame
	if _ui().current != "trade":
		return false
	for k in sell:
		while State.count(k) > 0 and not State.is_equipped(k) and State.sell(id, k).begins_with("Sprzedano"):
			pass
	var ok := true
	for k in buy:
		for i in int(buy[k]):
			var msg := State.buy(id, k)
			if not msg.begins_with("Kupiono"):
				_say("%s: %s (%s)" % [id, msg, k])
				ok = false
				break
	await Game._key(KEY_ESCAPE)
	await _pause()
	return ok


func learn(id: String, opt: String) -> bool:
	if not await talk(id, ["teach"]):
		return false
	await _pause()
	var msg := State.learn(opt) if _ui().current == "teach" else "okno nauki się nie otworzyło"
	await Game._key(KEY_ESCAPE)
	await _pause()
	if not msg.begins_with("Nauczono"):
		_say("%s uczy %s: %s" % [id, opt, msg])
	return msg.begins_with("Nauczono")


const JUNK := ["kosc_topielca", "skorupa_kraba", "mieso_kraba", "napiersnik_z_herbem", "zardzewialy_kord", "lachmany_wygnanca",
	"topor_wrakarza", "kurtka_wrakarza", "pancerz_straznika", "miecz_straznika", "pierscien_mgly", "wytrych", "zebro_wieloryba", "smola", "zagiel_czapli"]


## Enough amber for something dear: sell what is not needed, then hunt crabs and the drowned for more.
func save_up(amount: int) -> bool:
	for k in 8:
		if State.count("bursztyn") >= amount:
			return true
		await shop("kostek", JUNK, {})
		if State.count("bursztyn") >= amount:
			return true
		await outside()
		await ebb()
		await fight(func(e) -> bool: return e.enemy_type in ["krab", "topielec", "topielec_noc", "topielec_zbrojny"], true, 14)
		for p in ["p_bursztyn_las", "p_bursztyn_2", "p_bursztyn_3", "p_bursztyn_4", "p_b_lachy_1", "p_b_lachy_2", "p_b_lachy_3", "p_b_lachy_4"]:
			await take(p)
	return State.count("bursztyn") >= amount


# ---------------------------------------------------------------- the story
func run(faction: String) -> void:
	process_physics_priority = 10
	await _frames(30)
	if await _start() and await call("_join_" + faction) and await _wreck() and await call("_two_" + faction) \
			and await _signs() and await call("_three_" + faction) and await _deep() and await call("_four_" + faction) \
			and await call("_key_" + faction) and await _end():
		print("PLAY OK  : cała ścieżka: %s" % faction)
	_steer(Vector2.ZERO)


func _start() -> bool:
	await walk(_wo().spot("plaza_s"), 30.0)
	await _frames(60)
	return _step("Przystań: prolog skończony", State.quest_state("lad") == "done")


func _join_straznicy() -> bool:
	if not _step("Halbor: chcę wstąpić", await talk("halbor", ["join"])): return false
	if not _step("Brog: okłady", await talk("brog", ["oklady"])): return false
	if not _step("Wacław: Ord", await talk("waclaw", ["ord"])): return false
	if not _step("Kamień: racje", await talk("kamien", ["job", "job_accept"])): return false
	await outside()
	for k in ["p_ziele_1", "p_ziele_4", "p_ziele_5", "p_ziele_2", "p_ziele_3"]:
		if not _step("ziele " + k, await take(k)): return false
	if not _step("Brog: pięć ziół", await talk("brog", ["oklady_done"])): return false
	await outside()
	await ebb()
	if not _step("ciało Orda", await take("c_cialo_orda")): return false
	await fight(func(e) -> bool: return e.tag in ["lachy", "wrak"], true, 4)
	if not _step("Wacław: medalion", await talk("waclaw", ["ord_done"])): return false
	await shop("kostek", JUNK, {"suszona_ryba": maxi(0, 10 - State.count("suszona_ryba"))})
	if not _step("dziesięć ryb (jest %d)" % State.count("suszona_ryba"), State.count("suszona_ryba") >= 10): return false
	if not _step("Kamień: ryby", await talk("kamien", ["job_done"])): return false
	if not _step("Halbor: mam poparcie", await talk("halbor", ["night"])): return false
	await outside()
	await hours(20.0, 21.0)
	await walk(_wo().spot("fort_fire_f"), 40.0)
	await hours(21.0, 24.0)
	await walk(_wo().spot("fort_fire_f"), 40.0)
	await _frames(60)
	await fight(func(e) -> bool: return e.tag == "obrona", false)
	await _frames(120)
	if not _step("noc na murach", State.flag("defense_done")): return false
	return _step("Halbor: przyjęty", await talk("halbor", ["gate", "gate_nobody"]) and State.faction == "straznicy")


func _join_wrakarze() -> bool:
	if not _step("Jagna: chcę dołączyć", await talk("jagna", ["join"])): return false
	if not _step("Teo: kufer", await talk("teo", ["job", "job_accept"])): return false
	if not _step("Mila: paczka", await talk("mila", ["job", "job_accept"])): return false
	if not _step("Kostek: paczka i kości", await talk("kostek", ["paczka", "job", "job_accept"])): return false
	await outside()
	await fight(func(e) -> bool: return e.tag == "przystan", true, 6)
	if State.count("kosc_topielca") < 5:
		await fight(func(e) -> bool: return e.enemy_type == "topielec", true, 6 - State.count("kosc_topielca"))
	if not _step("kości (%d)" % State.count("kosc_topielca"), State.count("kosc_topielca") >= 5): return false
	if not _step("Kostek: oddane", await talk("kostek", ["job_done"])): return false
	await outside()
	await ebb()
	if not _step("kufer ze Szczupaka", await take("c_szczupak")): return false
	if not _step("Teo: oddane", await talk("teo", ["job_done"])): return false
	if not _step("Mila: doszła", await talk("mila", ["job_done"])): return false
	if not _step("Jagna: trzy głosy", await talk("jagna", ["all_support"])): return false
	if not _step("Mila uczy otwierać zamki (PN %d)" % State.h("lp"), await learn("mila", "zamki")): return false
	if not _step("wytrychy", await shop("kostek", ["kosc_topielca"], {"wytrych": 2})): return false
	await outside()
	await hours(20.0, 21.5)
	if not _step("wejście do Wieży", await go("wieza")): return false
	if not _step("mapa pływów", await take("c_skrzynia_halbora") and State.count("mapa_plywow") > 0): return false
	return _step("Jagna: przyjęty", await talk("jagna", ["joined"]) and State.faction == "wrakarze")


func _join_mgla() -> bool:
	if not _step("Oskolm: chcę dołączyć", await talk("oskolm", ["join"])): return false
	if not _step("Ilma: topielce", await talk("ilma", ["quest_offer", "quest_accept"])): return false
	if not _step("Tarn: skorupy", await talk("tarn", ["job"])): return false
	if not _step("Ivi: kamienie", await talk("ivi", ["job"])): return false
	await outside()
	await fight(func(e) -> bool: return e.tag == "przystan", true, 6)
	if not _step("Ilma: topielce i poparcie", await talk("ilma", ["quest_done", "support_yes"])): return false
	await outside()
	for k in ["p_kamien_1", "p_kamien_2", "p_kamien_3"]:
		if not _step(k, await take(k)): return false
	await ebb()
	await fight(func(e) -> bool: return e.enemy_type == "krab", true, 3)
	if not _step("Tarn: oddane", await talk("tarn", ["job_done"])): return false
	if not _step("Ivi: oddane", await talk("ivi", ["job_done"])): return false
	if not _step("Oskolm: troje poręczyło", await talk("oskolm", ["path"])): return false
	State.unequip("weapon")
	await outside()
	await hours(21.0, 24.0)
	if not _step("Oskolm: gotów", await talk("oskolm", ["go"])): return false
	_pl().weapon_out = false
	for k in ["mist_1", "mist_2", "mist_3", "mist_4", "mist_end"]:
		await walk(_wo().spot(k), 24.0)
		await _frames(50)
	if not _step("Ścieżka Mgły", State.flag("mist_trial_done")): return false
	for id in State.inventory:
		if Data.item(id).type == "weapon":
			State.equip(id)
	return _step("Oskolm: przyjęty", await talk("oskolm", ["joined"]) and State.faction == "mgla")


## Chapter II: the royal ship.
func _wreck() -> bool:
	if not _step("rozdział II", await chapter(2)): return false
	await ebb()
	await fight(func(e) -> bool: return e.enemy_type == "topielec_kapitan", true, 1)
	if not _step("skrzynia z pieczęcią", await take("c_krolewski_wrak")): return false
	if State.faction == "wrakarze" and not _step("żagiel", await take("c_czapla_zagiel")): return false
	State.run(Data.item("pieczec_seweryna").read.do)                 # reads the letter
	match State.faction:
		"straznicy": return _step("Halbor: wrak", await talk("halbor", ["wrak", "wrak_lie"]))
		"wrakarze": return _step("Jagna: wrak", await talk("jagna", ["wrak"]))
	return _step("Oskolm: wrak", await talk("oskolm", ["wrak"]))


func _two_straznicy() -> bool:
	if not _step("Kamień: patrol", await talk("kamien", ["patrol_offer"])): return false
	await outside()
	await hours(21.5, 24.0)
	for k in ["patrol_1", "patrol_2", "patrol_3"]:
		await walk(_wo().spot(k), 30.0)
		await _frames(50)
	await fight(func(e) -> bool: return e.tag == "patrol", true)
	await _frames(60)
	if not _step("patrol odbyty", State.flag("patrol_fought")): return false
	if not _step("Kamień: po patrolu", await talk("kamien", ["patrol_done"])): return false
	return _step("Halbor: awans", await talk("halbor", ["patrol"]) and State.quest_state("patrol") == "done")


func _two_wrakarze() -> bool:
	if not _step("Jagna: łódź", await talk("jagna", ["boat_offer"])): return false
	await outside()
	await ebb()
	if State.count("zebro_wieloryba") < 3 and not _step("żebra", await take("c_wieloryb")): return false
	await save_up(120)
	if not _step("smoła od Bodo", await talk("bodo", ["tar", "tar_buy"]) and State.count("smola") > 0): return false
	if not _step("Jagna: części", await talk("jagna", ["boat_parts"])): return false
	await outside()
	for i in 6:
		if State.flag("boat_built"):
			break
		await rest_until(func(_h: float) -> bool: return State.flag("boat_built"))
		await hours(7.0, 8.0)
		await hours(19.0, 20.0)
	return _step("Jagna: łódź gotowa", await talk("jagna", ["boat_done"]) and State.quest_state("statek_z_kosci") == "done")


func _two_mgla() -> bool:
	if not _step("Ivi: pieśń", await talk("ivi", ["song_offer"])): return false
	await outside()
	await ebb()
	await walk(_wo().spot("piesn_1"), 30.0)
	await _frames(60)
	await hours(21.5, 24.0)
	await walk(_wo().spot("piesn_2"), 30.0)
	await _frames(60)
	await hours(11.2, 14.0)
	await walk(_wo().spot("piesn_3"), 30.0)
	await _frames(60)
	if not _step("trzy zwrotki", State.flag("piesn_1") and State.flag("piesn_2") and State.flag("piesn_3")): return false
	if not _step("Ivi: wysłuchała", await talk("ivi", ["song_done"])): return false
	return _step("Oskolm: pieśń", await talk("oskolm", ["song"]))


## Chapter III: the four Signs.
func _signs() -> bool:
	if not _step("rozdział III", await chapter(3)): return false
	await save_up(40)
	if State.count("przybory_kartografa") == 0 and not _step("przybory kartografa", await shop("kostek", [], {"przybory_kartografa": 1})): return false
	if not _step("Tobiasz: zapiski", await talk("tobiasz", ["notes_offer", "notes"])): return false
	await outside()
	for z in ["znak_wieza", "znak_zatoka", "znak_las", "znak_lachy"]:
		await ebb()
		var s := thing(func(x) -> bool: return x.get("station_npc") == z)
		var ok := await use(s)
		if ok:
			await _frames(5)
			ok = await converse([z + "_measure"])
		if not _step(z, ok and State.flag(z)): return false
	await _frames(60)
	return _step("Tobiasz: policzone", await talk("tobiasz", ["count"]) and State.quest_state("cztery_znaki") == "done")


func _three_straznicy() -> bool:
	if not _step("Halbor: rozkazy", await talk("halbor", ["order_offer"])): return false
	await outside()
	await rest_until(func(h: float) -> bool: return h >= 23.2 or h < 2.0)
	await walk(_wo().spot("patrol_2"), 40.0)
	await _frames(60)
	if _ui().dialogue.active:
		await converse(["leave"])
	if not _step("łódź z lądu", State.count("skrzynka_z_pieczecia") > 0): return false
	return _step("Halbor: skrzynka", await talk("halbor", ["order_box", "order_quiet"]) and State.quest_state("rozkaz_z_ladu") == "done")


func _three_wrakarze() -> bool:
	if not _step("Jagna: mapa raf", await talk("jagna", ["maps_offer"])): return false
	await outside()
	await hours(2.2, 4.5)
	var s := thing(func(x) -> bool: return x.get("station_npc") == "mapa_raf")
	var ok := await use(s)
	if ok:
		await _frames(5)
		ok = await converse(["take"])
	if not _step("mapa raf", ok and State.count("mapa_raf_skora") > 0): return false
	return _step("Jagna: oryginał", await talk("jagna", ["maps_orig"]) and State.quest_state("kradziez_map") == "done")


func _three_mgla() -> bool:
	if not _step("Oskolm: głos", await talk("oskolm", ["voice_offer"])): return false
	if not _step("Ivi: zwrotka", await talk("ivi", ["verse"])): return false
	await outside()
	await hours(4.2, 6.5)
	await walk(_wo().spot("schody"), 30.0)
	await _frames(60)
	if _ui().dialogue.active:
		await converse([])
	if not _step("głos Głębi", State.flag("glos_heard")): return false
	return _step("Oskolm: słowa", await talk("oskolm", ["voice_report", "voice_hide"]))


## Chapter IV: down.
func _deep() -> bool:
	if not _step("rozdział IV", await chapter(4)): return false
	if not _step("Ilma: co teraz", await talk("ilma", ["deep_go"])): return false
	await outside()
	await ebb()
	if not _step("zejście do Głębi", await go("glebia")): return false
	return _step("Budowniczy", await talk_here("budowniczy", ["who", "grobla", "heart", "land", "master", "key"]) and State.quest_state("prawdziwe_barwy") == "running")


func talk_here(id: String, wants: Array) -> bool:
	var n := npc(id)
	if n == null or not await use(n):
		return false
	await _frames(5)
	return await converse(wants)


func _up_from_deep() -> bool:
	if State.scene == "glebia":
		var d := thing(func(x) -> bool: return x.name == "glebia_passage")
		if d == null or not await reach(d):
			return false
		await press_e()
		for i in 240:
			await get_tree().process_frame
			if State.scene == "world":
				break
		await _frames(30)
	return State.scene == "world"


func _four_straznicy() -> bool:
	if not _step("wyjście z Głębi", await _up_from_deep()): return false
	if not _step("Halbor: odmowa", await talk("halbor", ["colors", "colors_refuse"])): return false
	return _step("Kamień: bunt", await talk("kamien", ["mutiny_letter"]) and State.quest_state("prawdziwe_barwy") == "done")


func _four_wrakarze() -> bool:
	if not _step("wyjście z Głębi", await _up_from_deep()): return false
	if not _step("Jagna: odmowa", await talk("jagna", ["colors", "colors_refuse"])): return false
	if not _step("Mila: widziała", await talk("mila", ["fleet"])): return false
	return _step("Teo: rada", await talk("teo", ["council"]) and State.quest_state("prawdziwe_barwy") == "done")


func _four_mgla() -> bool:
	if not _step("wyjście z Głębi", await _up_from_deep()): return false
	return _step("Oskolm: zgoda", await talk("oskolm", ["colors", "colors_side"]) and State.quest_state("prawdziwe_barwy") == "done")


## Chapter V: the three parts of the Key.
func _oskolms_stone() -> bool:
	if not _step("Oskolm: kamień", await talk("oskolm", ["stone"])): return false
	await outside()
	await hours(2.2, 4.5)
	return _step("Kamień pieśni", await take("c_ziemianka_oskolma") and State.count("kamien_piesni") > 0)


func _fire(whom: String) -> bool:
	if not _step("%s: flota" % whom, await talk(whom, ["fire_offer"])): return false
	await outside()
	await rest_until(func(h: float) -> bool: return h >= 22.0 or h < 2.0)
	var boat := thing(func(x) -> bool: return x.get("station_npc") == "lodka")
	var ok := await use(boat)
	if ok:
		await _frames(5)
		await converse(["go"])
		for i in 240:
			await get_tree().process_frame
			if State.scene == "flagowiec" and _wo().scene_id == "flagowiec":
				break
		await _frames(20)
	if not _step("na flagowcu", State.scene == "flagowiec"): return false
	if not _step("skrzynia kanclerza", await take("c_kajuta_jagna" if State.flag("jagna_gone") else "c_kajuta")): return false
	State.run(Data.item("rozkaz_mistrz").read.do)
	var kegs := thing(func(x) -> bool: return x.get("station_npc") == "prochownia")
	ok = await use(kegs)
	if ok:
		await _frames(5)
		ok = await converse(["light"])
	if not _step("lont", ok and State.flag("fuse_lit")): return false
	await go("world")
	for i in 4000:
		if State.flag("flagship_burned"):
			break
		await get_tree().physics_frame
	if not _step("flagowiec płonie%s" % (" (w porę)" if not State.flag("boom_aboard") else " (z Witem na pokładzie!)"), State.flag("flagship_burned")): return false
	await _frames(60)
	return _step("%s: po pożarze" % whom, await talk(whom, ["fire_done"]))


func _key_straznicy() -> bool:
	if not _step("rozdział V", await chapter(5)): return false
	if not _step("Kamień: klin", await talk("kamien", ["klin"]) and State.count("klin_grobli") > 0): return false
	if not await _fire("kamien"): return false
	if not _step("300 bursztynów", await save_up(300)): return false
	if not _step("Jagna: róża", await talk("jagna", ["rose", "rose_paid"]) and State.count("roza_raf") > 0): return false
	return await _oskolms_stone()


func _key_wrakarze() -> bool:
	if not _step("rozdział V", await chapter(5)): return false
	if not _step("Teo: róża", await talk("teo", ["rose"])): return false
	if not await _fire("teo"): return false
	if not _step("róża ze skrzyni", State.count("roza_raf") > 0): return false
	if not _step("Halbor: klin", await talk("halbor", ["klin"])): return false
	await outside()
	await hours(20.0, 21.5)
	if not _step("Wieża", await go("wieza")): return false
	if not _step("klin zabrany", await take("c_klin")): return false
	return await _oskolms_stone()


func _key_mgla() -> bool:
	if not _step("rozdział V", await chapter(5)): return false
	if not _step("Oskolm: kamień", await talk("oskolm", ["stone"]) and State.count("kamien_piesni") > 0): return false
	if not _step("300 bursztynów", await save_up(300)): return false
	if not _step("Jagna: róża", await talk("jagna", ["rose", "rose_paid"])): return false
	await outside()
	await hours(20.0, 21.5)
	if not _step("Wieża", await go("wieza")): return false
	return _step("klin zabrany", await take("c_klin"))


## The Key, the Great Ebb, the Heart.
func _end() -> bool:
	await outside()
	await ebb()
	if not _step("Głębia z trzema częściami", await go("glebia")): return false
	if not _step("Klucz Pływów", await talk_here("budowniczy", ["assemble"]) and State.count("klucz_plywow") > 0): return false
	if not _step("wyjście", await _up_from_deep()): return false
	if not _step("rozdział VI", await chapter(6)): return false
	for w in 3:
		await walk(_wo().spot("patrol_2"), 60.0)
		await _frames(90)
		await fight(func(e) -> bool: return e.tag == "fala", false)
		await _frames(90)
		if not _step("dzień %d na Grobli" % (w + 1), int(State.flags.get("ebb_wave", 0)) >= w + 1 or State.flag("grobla_held")): return false
	if not _step("do Serca", await go("glebia")): return false
	State.unequip("weapon")
	_pl().weapon_out = false
	await walk(_wo().spot("guardian") + Vector2(0, 60), 20.0)
	await walk(_wo().spot("heart"), 60.0)
	await _frames(60)
	for i in 6:
		if _ui().dialogue.active:
			var n: Dictionary = _ui().dialogue._dlg.nodes
			if n.has("talk_again"):                           # the man at the Heart
				await converse(["mercy"] if State.count("cyrkiel_mistrza") > 0 else ["fight"])
				await _frames(60)
				State.equip("miecz_straznika" if State.count("miecz_straznika") > 0 else "zardzewialy_kord")
				await fight(func(e) -> bool: return e.tag == "hern", false)
				await _frames(60)
				if _ui().dialogue.active:
					await converse(["spare"])
			else:
				await converse([] if not n.has("choice") or not State.flag("serce_seen") else ["reverse"])
		if State.flags.has("ending"):
			break
		await walk(_wo().spot("heart") + Vector2(0, 200), 20.0)
		await _frames(60)
		await walk(_wo().spot("heart"), 60.0)
		await _frames(60)
	return _step("zakończenie: %s" % State.flags.get("ending", "brak"), State.flags.has("ending"))


# ---------------------------------------------------------------- how hard are the fights?
## [name, hero {level, str, dex, talent}, weapon, armour, foes]
const DUELS := [
	["I, start: jeden topielec", [1, 10, 10, 0], "zardzewialy_kord", "lachmany_wygnanca", ["topielec"]],
	["I, start: dwa topielce", [1, 10, 10, 0], "zardzewialy_kord", "lachmany_wygnanca", ["topielec", "topielec"]],
	["I, start: trzy kraby", [1, 10, 10, 0], "zardzewialy_kord", "lachmany_wygnanca", ["krab", "krab", "krab"]],
	["I, próba: pięć topielców", [4, 15, 10, 1], "topor_wrakarza", "kurtka_wrakarza", ["topielec", "topielec", "topielec", "topielec", "topielec"]],
	["I, noc: dwa nocne", [3, 13, 10, 0], "topor_wrakarza", "kurtka_wrakarza", ["topielec_noc", "topielec_noc"]],
	["II: kapitan", [6, 17, 12, 1], "miecz_straznika", "kurtka_wrakarza", ["topielec_kapitan"]],
	["II: dwa w zbroi", [7, 18, 12, 1], "miecz_straznika", "pancerz_krabi", ["topielec_zbrojny", "topielec_zbrojny"]],
	["IV: trzy z Głębi", [10, 22, 15, 1], "miecz_straznika", "pancerz_krabi", ["topielec_glebi", "topielec_glebi", "topielec_glebi"]],
	["IV: Strażnik Serca", [11, 24, 16, 2], "miecz_grobli", "pancerz_straznika", ["straznik_serca"]],
	["V: flagowiec, dwóch żołnierzy", [13, 25, 18, 2], "miecz_grobli", "pancerz_straznika", ["zolnierz_korony", "zolnierz_korony"]],
	["VI: pierwsza fala", [15, 28, 20, 2], "miecz_grobli", "pancerz_straznika", ["topielec", "topielec", "topielec", "topielec", "zolnierz_korony", "zolnierz_korony"]],
	["VI: druga fala", [15, 28, 20, 2], "miecz_grobli", "pancerz_straznika", ["topielec_glebi", "topielec_glebi", "topielec_glebi", "topielec_glebi", "zolnierz_korony", "zolnierz_korony", "kusznik_korony"]],
	["VI: ostatnia fala", [15, 28, 20, 2], "miecz_grobli", "pancerz_straznika", ["topielec_glebi", "topielec_glebi", "zolnierz_korony", "zolnierz_korony", "kusznik_korony", "dowodca_korony"]],
]


## Every duel three times for each way of fighting: hammering the attack key, and a decent player (steps back or parries
## when the enemy draws back, strikes after its blow). Prints how much life it took.
func duels() -> void:
	set_physics_process(false)
	State.set_flag("great_ebb")
	State.set_flag("intro_shown")
	for g in ["npcs", "enemies"]:
		for n in get_tree().get_nodes_in_group(g):
			n.queue_free()
	await _frames(5)
	for d in DUELS:
		var line := ""
		for skill in [0, 1]:
			var lost := 0.0
			var secs := 0.0
			var deaths := 0
			for k in 3:
				var r: Array = await _duel(d, skill)
				lost += r[0] / 3.0
				secs += r[1] / 3.0
				deaths += r[2]
			line += "   %s: %3d%% życia, %2d s, zgony %d/3" % [["wali", "umie"][skill], roundi(lost * 100.0), roundi(secs), deaths]
		print("PLAY ", String(d[0]).rpad(34), line)


func _duel(d: Array, skill: int) -> Array:
	var h: Array = d[1]
	State.time = 1440.0 * 3 + 23.0 * 60.0
	State.flags["chapter"] = 2
	State.hero.xp = 0
	State.hero.level = h[0]
	State.hero.hp_max = 40 + 10 * (h[0] - 1)
	State.hero.hp = 100000
	State.hero.str = h[1]
	State.hero.dex = h[2]
	State.hero.talent_1h = h[3]
	State.inventory[d[2]] = 1
	State.inventory[d[3]] = 1
	State.equipped.weapon = d[2]
	State.equipped.armor = d[3]
	State.changed.emit()
	var p := _pl()
	p.global_position = Vector2(700, 1290)
	p.state = "move"
	await _frames(5)
	var foes: Array = []
	for i in d[4].size():
		var e: Node2D = load("res://scenes/skeleton.tscn").instantiate()
		e.name = "Duel_%d_%d" % [Engine.get_physics_frames(), i]
		e.enemy_type = d[4][i]
		e.aggressive = true
		e.position = p.global_position + Vector2.from_angle(-0.6 + i * 0.45) * 90.0
		_wo().get_node("Entities").add_child(e)
		e.angry = true
		if e.stats.get("statue", false):
			State.set_flag("guardian_awake")
		foes.append(e)
	var t := 0.0
	var before: int = State.hero.hp
	while t < 120.0:
		var foe: Node2D = null
		for e in foes:
			if is_instance_valid(e) and e.state != "dead" and (foe == null or e.global_position.distance_to(p.global_position) < foe.global_position.distance_to(p.global_position)):
				foe = e
		if foe == null or before - State.hero.hp >= State.hero.hp_max * 4:
			break
		var to := foe.global_position - p.global_position
		var n := 1
		var threat: bool = foe.state in ["windup", "attack", "charge"] and to.length() < 70.0
		if skill == 1 and threat and p.state == "move":
			if foe.state == "attack" and foe.sprite.frame >= 1 and foe.sprite.frame < 3 and not foe.stats.get("heavy", false) and randf() < 0.5:
				_steer(to.normalized())
				await _frames(1)
				_steer(Vector2.ZERO)
				Input.action_press("block")
				await _frames(12)
				Input.action_release("block")
				n = 13
			elif p._dodge_cooldown == 0.0 and randf() < (0.3 if foe.state == "windup" else 0.5):
				_steer((-to.normalized()).rotated(randf_range(-0.9, 0.9)))
				await _frames(1)
				Input.action_press("dodge")
				await _frames(2)
				Input.action_release("dodge")
				_steer(Vector2.ZERO)
				n = 3
			else:
				_steer(-to.normalized())
				await _frames(4)
				n = 4
		elif to.length() > 24.0:
			_steer(to.normalized())
			await _frames(2)
			n = 2
		else:
			_steer(to.normalized())
			await _frames(1)
			_steer(Vector2.ZERO)
			Input.action_press("attack")
			await _frames(2)
			Input.action_release("attack")
			await _frames(14)
			n = 17
		t += n / 60.0
	_steer(Vector2.ZERO)
	var alive := foes.any(func(e) -> bool: return is_instance_valid(e) and e.state != "dead")
	var lost: float = float(before - State.hero.hp) / float(State.hero.hp_max)
	for e in foes:
		if is_instance_valid(e):
			e.queue_free()
	State.flags.erase("guardian_awake")
	await _frames(20)
	return [lost, t, 1 if lost >= 1.0 or alive else 0]
