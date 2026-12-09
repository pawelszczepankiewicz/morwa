extends Control
## Character sheet: level and learning points, then every attribute and talent with what it actually does,
## and who teaches what.

var ui: Node
var _header: Label
var _level: Label
var _rows: Array = []                # [name, value, what it does]
var _teachers: Label


func _init() -> void:
	size = Vector2(480, 270)


func _ready() -> void:
	var p := UIKit.panel(self, Rect2(12, 8, 456, 254))
	_header = UIKit.title(UIKit.label(p, "", Rect2(10, 2, 436, 16), UIKit.C_GOLD), 14)
	_level = UIKit.label(p, "", Rect2(10, 22, 436, 14), UIKit.C_TEXT)
	for i in 8:
		var y := 44 + i * 18
		var does := UIKit.label(p, "", Rect2(184, y + 1, 264, 16), UIKit.C_DIM)
		does.add_theme_font_size_override("font_size", 12)
		_rows.append([UIKit.label(p, "", Rect2(10, y, 110, 16), UIKit.C_TEXT), UIKit.label(p, "", Rect2(122, y, 60, 16), UIKit.C_GOLD), does])
	_teachers = UIKit.label(p, "", Rect2(10, 192, 436, 42), UIKit.C_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_teachers.add_theme_font_size_override("font_size", 12)
	UIKit.hint(p, "C / Esc: zamknij", "B: zamknij", Rect2(10, 236, 436, 14))
	State.changed.connect(func() -> void:
		if visible:
			refresh())


func open(_arg: Variant) -> void:
	refresh()


func refresh() -> void:
	_header.text = "Wit" + ("  ·  %s (%s)" % [State.FACTION_NAMES[State.faction], State.rank_name()] if State.faction != "" else ", wygnaniec")
	_level.text = "Poziom %d   ·   doświadczenie %d / %d   ·   %s" % [State.h("level"), State.h("xp"), State.next_level_xp(), UIKit.amber_text().to_lower()]
	var weapon: String = State.equipped.get("weapon", "")
	var by := "zręczność" if State.attack_attr() == "dex" else "siła"
	var combo: String = ["do 2 ciosów w serii", "do 3 ciosów w serii, szybsze ciosy", "do 4 ciosów w serii, najszybsze ciosy"][State.talent()]
	var rows := [
		["Życie", "%d / %d" % [State.h("hp"), State.h("hp_max")], "+10 za każdy poziom"],
		["Siła", _with_bonus("str"), "więcej obrażeń; pozwala nosić cięższą broń"],
		["Zręczność", _with_bonus("dex"), "krytyk %s%%, unik co %s s, obrażenia lekką bronią" % [State.num(State.crit_chance() * 100.0, 1), State.num(State.dodge_rest(), 2)]],
		["Obrażenia", str(State.melee_damage()), "%s %d + %s %d" % [Data.item(weapon).name.to_lower() if weapon != "" else "pięści", State.weapon_damage(), by, State.stat(State.attack_attr())]],
		["Ochrona", str(State.protection()), "ciosy wrogów słabsze o %d%%" % roundi((1.0 - State.through(State.protection())) * 100.0)],
		["Broń jednoręczna", State.TALENT_NAMES[State.talent()], combo],
		["Otwieranie zamków", "tak" if State.h("talent_zamki") > 0 else "nie", "skrzynie z zamkiem (potrzebne wytrychy)"],
		["Alchemia", "tak" if State.h("talent_alchemia") > 0 else "nie", "esencja pływów przy stole Ilmy"],
	]
	for i in rows.size():
		for k in 3:
			_rows[i][k].text = rows[i][k]
	var master: String = {"straznicy": "Brog (mistrzostwo broni)", "wrakarze": "Kleszcz w Zatoce (siła, broń, mistrzostwo)",
		"mgla": "Tarn w Kręgach (zręczność, broń, mistrzostwo)"}.get(State.faction, "mistrzostwa broni uczą dopiero w twojej frakcji")
	_teachers.text = "Punkty nauki: %d.  Uczą: Brog w Przystani (siła, broń), Ilma w Przystani (zręczność, alchemia), Mila w Zatoce (zamki), %s." % [State.h("lp"), master]


func _with_bonus(key: String) -> String:
	var bonus := State.stat(key) - State.h(key)
	return "%d%s" % [State.stat(key), " (+%d)" % bonus if bonus > 0 else ""]
