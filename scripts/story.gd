class_name Story
## "Co dalej?" – the first page of the journal: what moves the main story on right now, in Wit's words.
## Landmarks and hours only (no markers on the map). Read from the state of the game, so it is never out of date.

const LORD_AT := {"straznicy": "Halborowi w Wieży Odpływu", "wrakarze": "Jagnie w Zatoce Wraków",
	"mgla": "Oskolmowi w Kamiennych Kręgach"}
const JOINED := {"straznicy": "Jestem Strażnikiem Grobli.", "wrakarze": "Jestem Wrakarzem.", "mgla": "Jestem z Ludu Mgieł."}
const LOW := "przy odpływie (około 4–10 albo 16–22)"


static func next_step() -> String:
	var lines: Array = []
	match State.chapter():
		1: lines = _chapter_1()
		2: lines = _chapter_2()
		3: lines = _chapter_3()
		4: lines = _chapter_4()
		5: lines = _chapter_5()
		_: lines = _chapter_6()
	return "\n\n".join(PackedStringArray(lines))


static func _quest(id: String) -> String:
	return State.quest_state(id)


## Nothing to do until the given hour: the next chapter comes by itself – outside, under the sky.
static func _wait(key: String, what: String) -> String:
	var at := float(State.flags.get(key, State.time))
	if State.time >= at:
		return what + " Pora wyjść na zewnątrz i się rozejrzeć."
	var day := "Dziś" if int(at / 1440.0) == int(State.time / 1440.0) else "Jutro"
	return "%s %s około %02d:00 coś się wydarzy. Do tego czasu mogę odpocząć przy ognisku albo w łóżku w karczmie." % [
		what, day, int(fmod(at + 30.0, 1440.0) / 60.0)]


# ---------------------------------------------------------------- I: three trials
static func _chapter_1() -> Array:
	if State.faction != "":
		return [_wait("chapter2_at", JOINED[State.faction] + " Próby mam za sobą.")]
	if _quest("lad") == "running":
		return ["Muszę iść na północ, do Przystani, zanim wróci woda."]
	var trials: Array = []
	for f in State.TRIALS:
		if _quest(State.TRIALS[f]) == "running":
			trials.append(_trial(f))
	if trials.is_empty():
		return ["Sam na tej wyspie nie przetrwam. Muszę dołączyć do jednej z trzech frakcji:",
			"Strażnicy Grobli: Halbor w Wieży Odpływu, na południowym zachodzie.",
			"Wrakarze: Ruda Jagna w Zatoce Wraków, na wschodzie.",
			"Lud Mgieł: Oskolm w Kamiennych Kręgach, na północnym wschodzie."]
	return ["Wystarczy skończyć jedną próbę. Kiedy dołączę, pozostałe drogi się zamkną."] + trials


static func _trial(f: String) -> String:
	var missing: PackedStringArray = []
	var who: Array = {"straznicy": [["support_brog", "Brog"], ["support_waclaw", "Wacław"], ["support_kamien", "Kamień"]],
		"wrakarze": [["support_kostek", "Kostek"], ["support_teo", "Gruby Teo"], ["support_mila", "Mila"]],
		"mgla": [["support_ilma", "Ilma"], ["support_tarn", "Tarn"], ["support_ivi", "Ivi"]]}[f]
	for w in who:
		if not State.flag(w[0]):
			missing.append(w[1])
	var name: String = State.FACTION_NAMES[f] + ": "
	if not missing.is_empty():
		return name + ("musi mnie jeszcze poprzeć " if missing.size() == 1 else "muszą mnie jeszcze poprzeć: ") + ", ".join(missing) + "."
	match f:
		"straznicy":
			if State.flag("defense_done"):
				return name + "mury obronione, pora zameldować się u Halbora."
			if State.flag("defense_set"):
				return name + "po dziewiątej wieczorem stanąć na dziedzińcu Wieży."
			return name + "mam poparcie całej trójki, pora powiedzieć to Halborowi."
		"wrakarze":
			if State.count("mapa_plywow") > 0:
				return name + "oddać Jagnie mapę pływów."
			if State.flag("wrakarze_final_task"):
				return name + "wykraść mapę pływów z kwatery Halbora w Wieży."
			return name + "mam poparcie całej trójki, pora powiedzieć to Jagnie."
	if State.flag("mist_trial_done"):
		return name + "przeszedłem Ścieżkę, pora wrócić do Oskolma."
	if State.flag("mist_trial_active"):
		return name + "iść od kamienia do kamienia na wschód od kręgu, bez broni."
	if State.flag("mist_explained"):
		return name + "przyjść do Oskolma po zmroku, ze zdjętą bronią."
	return name + "mam poparcie całej trójki, pora powiedzieć to Oskolmowi."


# ---------------------------------------------------------------- II: the royal wreck and the first task of the faction
static func _chapter_2() -> Array:
	var out: Array = []
	if _quest("krolewski_wrak") == "running":
		if not State.flag("opened_c_krolewski_wrak"):
			out.append("Wrak „Białej Czapli” leży na wschodnich Łachach. Najłatwiej dojść tam %s. Trzeba otworzyć skrzynię z pieczęcią." % LOW)
		else:
			out.append("Opowiedzieć o królewskim wraku %s." % LORD_AT[State.faction])
	match State.faction:
		"straznicy": out.append(_patrol())
		"wrakarze": out.append(_bone_boat())
		"mgla": out.append(_song())
	out.erase("")
	return out if not out.is_empty() else [_wait("chapter3_at", "Zrobiłem, co było do zrobienia.")]


static func _patrol() -> String:
	match _quest("patrol"):
		"none": return "Zapytać sierżanta Kamienia, co się dzieje na Grobli. Stoi przy bramie Wieży od 14 do rana."
		"running":
			if State.flag("patrol_reported"):
				return "Zameldować Halborowi o topielcach w królewskich zbrojach."
			if State.flag("patrol_fought"):
				return "Wrócić z patrolu do Kamienia."
			return "Patrol po zmroku: wschodnia plaża pod Wieżą, głowa Grobli, zachodnia plaża. W tej kolejności."
	return ""


static func _bone_boat() -> String:
	match _quest("statek_z_kosci"):
		"none": return "Zapytać Jagnę w Zatoce Wraków, co planuje na odpływ."
		"running":
			if State.flag("boat_built"):
				return "Łódź z kości jest gotowa. Pora wrócić do Jagny."
			if State.flag("boat_parts_given"):
				return "Teo buduje łódź w Zatoce. Trzeba zaczekać do jutra – mogę się przespać."
			var need: PackedStringArray = []
			if State.count("zebro_wieloryba") < 3:
				need.append("trzy żebra (szkielet wieloryba na zachodnich Łachach)")
			if State.count("smola") < 1:
				need.append("smoła (Bodo w Wieży)")
			if State.count("zagiel_czapli") < 1:
				need.append("żagiel (wrak „Białej Czapli”, przy odpływie)")
			return "Zanieść Jagnie wszystko na łódź." if need.is_empty() else "Na łódź dla Jagny brakuje jeszcze: " + ", ".join(need) + "."
	return ""


static func _song() -> String:
	match _quest("piesn_przyplywu"):
		"none": return "Pomówić z Ivi w Kamiennych Kręgach. Coś ją gryzie."
		"running":
			if State.flag("piesn_told"):
				return "Zanieść pieśń Oskolmowi."
			var left: PackedStringArray = []
			if not State.flag("piesn_1"):
				left.append("na środku Łach " + LOW)
			if not State.flag("piesn_2"):
				left.append("przy głowie Grobli pod Wieżą w nocy")
			if not State.flag("piesn_3"):
				left.append("na pomoście w Zatoce Wraków przy najwyższej wodzie (w południe albo o północy)")
			if left.is_empty():
				return "Mam wszystkie trzy zwrotki pieśni. Wracam do Ivi."
			if State.count("spiewajacy_kamien") < 1:
				return "Bez śpiewającego kamienia nie usłyszę pieśni. Ivi da mi drugi."
			return "Posłuchać śpiewającego kamienia: " + ", ".join(left) + "."
	return ""


# ---------------------------------------------------------------- III: the four Signs and the second task
static func _chapter_3() -> Array:
	var out: Array = []
	if _quest("cztery_znaki") == "running":
		var left: PackedStringArray = []
		for z in [["znak_wieza", "przy Wieży"], ["znak_zatoka", "w Zatoce Wraków"], ["znak_las", "na skraju lasu"], ["znak_lachy", "pośrodku Łach"]]:
			if not State.flag(z[0]):
				left.append(z[1])
		if left.is_empty():
			out.append("Zanieść pomiary Tobiaszowi w karczmie." if _quest("notatki") == "done"
				else "Przeczytać Tobiaszowi w karczmie jego zapiski. Potem policzymy moje pomiary.")
		elif State.count("przybory_kartografa") < 1:
			out.append("Kupić przybory kartografa u Kostka w Przystani. Bez nich nie zmierzę wody przy Znakach.")
		else:
			out.append("Zmierzyć wodę przy Znakach, %s: %s." % [LOW, ", ".join(left)])
	match State.faction:
		"straznicy": out.append(_order())
		"wrakarze": out.append(_reef_map())
		"mgla": out.append(_deep_voice())
	out.erase("")
	return out if not out.is_empty() else [_wait("chapter4_at", "Znaki policzone, zadanie za mną.")]


static func _order() -> String:
	match _quest("rozkaz_z_ladu"):
		"none": return "Zapytać Halbora o rozkazy."
		"running":
			if State.flag("rozkaz_boat"):
				return "Wrócić do Halbora i rozmówić się o skrzynce z łodzi."
			return "Zaczekać na łódź z lądu przy głowie Grobli: nocą, przy wysokiej wodzie (od 23 do 3)."
	return ""


static func _reef_map() -> String:
	match _quest("kradziez_map"):
		"none": return "Zapytać Jagnę, co teraz z łodzią."
		"running":
			if State.flag("mapa_raf_hidden") or State.count("mapa_raf_skora") + State.count("kopia_mapy_raf") > 0:
				return "Wrócić do Jagny w sprawie mapy raf."
			return "Zdobyć mapę raf z ramy przy ziemiance Oskolma w Kamiennych Kręgach. Kiedy nikt nie patrzy."
	return ""


static func _deep_voice() -> String:
	match _quest("glos_glebi"):
		"none": return "Zapytać Oskolma, czy kamienie wciąż milczą."
		"running":
			if State.flag("glos_heard"):
				return "Powtórzyć Oskolmowi słowa Głębi."
			if not State.flag("glos_verse") or State.count("spiewajacy_kamien") < 1:
				return "Nauczyć się od Ivi zwrotki o drzwiach i mieć przy sobie śpiewający kamień."
			return "Zaśpiewać na kamiennych schodach, na wschodnim krańcu Łach. O świcie, między 4 a 8."
	return ""


# ---------------------------------------------------------------- IV: the Deep
static func _chapter_4() -> Array:
	match _quest("zejscie"):
		"none": return ["Ilma mnie szuka. " + _ilma()]
		"running": return ["Zejść do Głębi: drzwi pod kamiennymi schodami, na wschodnim krańcu Łach, %s." % LOW]
	if _quest("ostatni_budowniczy") != "done":
		return ["W Głębi jest ktoś, kto pamięta początek Grobli. Muszę go odnaleźć i wypytać o wszystko – także o to, jak powstrzymać ludzi z lądu."]
	if _quest("prawdziwe_barwy") == "running":
		return [_colors()]
	return [_wait("chapter5_at", "Wiem już, kto komu służy.")]


## Where Ilma is at this hour (data/npcs.json). Asleep she only mumbles: the talk has to wait until morning.
static func _ilma() -> String:
	var h := State.hour_f()
	if h >= 20.0 and h < 23.0:
		return "Siedzi teraz przy ognisku w Przystani."
	return ("Teraz śpi. Od szóstej rano stoi" if h >= 23.0 or h < 6.0 else "Stoi") \
			+ " w Przystani przy stole z flaszkami, na lewo od ogniska. Nosi ciemny kaptur."


static func _colors() -> String:
	if not State.flag("barwy_talked"):
		return "Ktoś na wyspie pomaga ludziom z lądu. Powiedzieć to w twarz %s." % LORD_AT[State.faction]
	match State.faction:
		"straznicy":
			if State.flag("kamien_knows") or State.flag("rozkaz_proof") or State.count("pieczec_seweryna") > 0:
				return "Pokazać sierżantowi Kamieniowi dowód, komu służy Halbor."
			return "Kamień nie uwierzy w samo gadanie. Bez dowodu na piśmie zostaje mi tylko układ z Halborem."
		"wrakarze":
			return "Powiedzieć Grubemu Teo, komu służy Jagna." if State.flag("mila_saw") else "Wypytać Milę, dokąd Jagna pływa nocą."
	return "Powiedzieć Ilmie, z kim układa się Oskolm. " + _ilma() if State.flag("tarn_saw") else "Wypytać Tarna, kogo widział nocą w lesie."


# ---------------------------------------------------------------- V: the Key, and what can be done before the Ebb
static func _chapter_5() -> Array:
	if _quest("klucz_plywow") == "done":
		return [_wait("chapter6_at", "Mam Klucz Pływów. Morze zaraz odejdzie.")]
	var out: Array = []
	var need: PackedStringArray = []
	if State.count("klin_grobli") < 1:
		need.append("kamienny klin z Wieży (Kamień go odda)" if State.flag("kamien_commander")
				else "kamienny klin z Wieży (Halbor go odda)" if State.flag("sided_halbor")
				else "kamienny klin z biurka Halbora w Wieży (Halbor sprzeda go za 200 bursztynów; można też zabrać go między 20 a 22, kiedy nikogo tam nie ma)")
	if State.count("roza_raf") < 1:
		need.append("kościana róża Jagny" + (" (Teo wie, gdzie jest)" if State.flag("jagna_gone")
				else " (Jagna ją odda)" if State.flag("sided_jagna") else " (Jagna sprzeda ją za 300 bursztynów)"))
	if State.count("kamien_piesni") < 1:
		need.append("Kamień pieśni Oskolma" + (" (Ivi go słyszy)" if State.flag("oskolm_gone") else ""))
	if need.is_empty():
		out.append("Mam trzy części Klucza Pływów. Zanieść je Budowniczemu w Głębi.")
	else:
		out.append("Do Klucza Pływów brakuje:\n– " + "\n– ".join(need))
	if _quest("sojusz") == "running":
		var camps: PackedStringArray = []
		for c in [["sojusz_straznicy", "Wieża"], ["sojusz_wrakarze", "Zatoka"], ["sojusz_mgla", "Krąg"]]:
			if not State.flag(c[0]):
				camps.append(c[1])
		out.append("Jeśli chcę sojuszu, to zanim oddam części. Nie zgodzili się jeszcze: %s." % ", ".join(camps))
	if not State.flag("tobiasz_known"):
		out.append("Tobiasz zniknął z karczmy." + (" Jego siennik jeszcze tam leży." if State.flag("tobiasz_ask") else " Hela może coś wiedzieć."))
	var whom: String = {"straznicy": "Kamienia", "wrakarze": "Grubego Teo", "mgla": "Ilmę"}[State.faction]
	var to: String = {"straznicy": "Kamieniowi", "wrakarze": "Grubemu Teo", "mgla": "Ilmie"}[State.faction]
	match _quest("ogien_na_flagowcu"):
		"none": out.append("Mogę też zapytać %s, co zrobić z flotą." % whom)
		"running":
			out.append("Flagowiec płonie. Opowiedzieć o tym %s." % to if State.flag("flagship_burned")
				else "Flagowiec: nocą popłynąć łódką spod głowy Grobli i podpalić lont w prochowni.")
	return out


# ---------------------------------------------------------------- VI: the Great Ebb
static func _chapter_6() -> Array:
	if _quest("trzy_dni") == "running":
		return ["Stanąć na głowie Grobli, pod Wieżą, i ją utrzymać. Dzień %d z 3." % (int(State.flags.get("ebb_wave", 0)) + 1)]
	if _quest("serce_w_rekach") == "running":
		return ["Zejść z Kluczem Pływów do Głębi, do Serca, i zdecydować, co z nim zrobić."]
	return ["Zrobiłem, co miałem zrobić."]
