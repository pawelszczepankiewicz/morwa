extends Node
## Adaptive music (crossfades between moods: day / night / combat) and pooled sound effects.
## Music files are listed in data/music.json – drop your own compositions there (WAV or OGG).

const FADE := 2.5
const SILENT := -60.0

var mood := ""
var _music := {}             # mood -> AudioStreamPlayer
var _music_db := -10.0
var _sfx_cache := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _voice: AudioStreamPlayer
var voices_on := true
var _has_voices := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Music", "SFX", "Voice"]:                  # volume sliders in the menu move these buses
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var cfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/music.json"))
	_music_db = float(cfg.get("volume_db", -10.0))
	for m in cfg:
		if m == "volume_db" or not ResourceLoader.exists(cfg[m]):
			continue
		var stream: AudioStream = load(cfg[m]).duplicate()
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = int(stream.get_length() * stream.mix_rate)
		elif "loop" in stream:
			stream.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = "Music"
		p.volume_db = SILENT
		add_child(p)
		_music[m] = p
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_voice = AudioStreamPlayer.new()
	_voice.volume_db = -1.0
	_voice.bus = "Voice"
	add_child(_voice)


## Spoken dialogue line: assets/voice/<profile>_<md5(text)[:12]>.mp3 – real recordings only.
## (The synthetic stand-ins were dropped: they sounded wrong. tools/pipeline/make_voices.py still writes
## the recording script; any line without a file is simply read, not heard.)
func voice(profile: String, text: String) -> void:
	_voice.stop()
	if not voices_on or profile == "":
		return
	var path := "res://assets/voice/%s_%s.mp3" % [profile, text.md5_text().substr(0, 12)]
	if ResourceLoader.exists(path):
		_voice.stream = load(path)
		_voice.play()


## Menu settings: 0..1 for music and for sound effects (voices follow the effects).
func set_volumes(music: float, sfx_vol: float) -> void:
	for pair in [["Music", music], ["SFX", sfx_vol], ["Voice", sfx_vol]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i != -1:
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.001, float(pair[1]))))
			AudioServer.set_bus_mute(i, float(pair[1]) <= 0.01)


## Are there any recorded voices at all? (Otherwise the settings hide the voices switch.)
func has_voices() -> bool:
	if _has_voices < 0:
		_has_voices = 0
		for f in DirAccess.get_files_at("res://assets/voice"):
			if f.get_extension() in ["mp3", "ogg", "wav"] or f.ends_with(".mp3.import") or f.ends_with(".ogg.import"):
				_has_voices = 1
				break
	return _has_voices == 1


func stop_voice() -> void:
	_voice.stop()


## Crossfade to another mood ("day", "night", "combat"). Tracks keep running in sync underneath.
func set_mood(m: String) -> void:
	if m == mood or not _music.has(m):
		return
	mood = m
	for key in _music:
		var p: AudioStreamPlayer = _music[key]
		if not p.playing:
			p.play()
		var t := create_tween()
		t.tween_property(p, "volume_db", _music_db if key == m else SILENT, FADE if key != "combat" else 1.0)


func sfx(name: String, pitch_jitter: float = 0.08, volume_db: float = -6.0) -> void:
	if not _sfx_cache.has(name):
		var path := "res://assets/sfx/%s.wav" % name
		_sfx_cache[name] = load(path) if ResourceLoader.exists(path) else null
	if _sfx_cache[name] == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _sfx_cache[name]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = volume_db
	p.play()
