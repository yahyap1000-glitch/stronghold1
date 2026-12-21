extends Node
## Pooled, rate-limited sound effects + looping music. All audio is bundled (WAV).

const SOUNDS := ["click", "sword", "arrow", "death", "horn", "victory", "defeat"]
const MUSIC := ["music_menu", "music_battle"]
const MIN_GAP_MS := {"sword": 55, "arrow": 70, "death": 90, "click": 40}

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _voice_i := 0
var _last_ms := {}
var _music: AudioStreamPlayer
var _music_name := ""
var voice_limit := 12


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in SOUNDS + MUSIC:
		var s: AudioStream = load("res://assets/audio/%s.wav" % n)
		_streams[n] = s
	for i in range(12):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_music.finished.connect(_on_music_finished)
	Perf.profile_changed.connect(func(_n, _r): apply_profile())
	apply_profile()


func apply_profile() -> void:
	voice_limit = clampi(int(Perf.profile().get("sound_voices", 8)), 3, 12)


func play(name: String, vol: float = 1.0, pitch_var: float = 0.08) -> void:
	var gap: int = MIN_GAP_MS.get(name, 0)
	var now := Time.get_ticks_msec()
	if gap > 0 and now - int(_last_ms.get(name, -10000)) < gap:
		return
	_last_ms[name] = now
	var sfx_vol: float = float(Save.d["settings"]["sfx"])
	if sfx_vol <= 0.001 or not _streams.has(name):
		return
	_voice_i = (_voice_i + 1) % voice_limit
	var p := _voices[_voice_i]
	p.stream = _streams[name]
	p.volume_db = linear_to_db(clampf(vol * sfx_vol, 0.0001, 1.0))
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


func play_music(name: String) -> void:
	if name == _music_name and _music.playing:
		return
	_music_name = name
	_music.stream = _streams[name]
	apply_music_volume()
	_music.play()


func stop_music() -> void:
	_music_name = ""
	_music.stop()


func apply_music_volume() -> void:
	var v: float = float(Save.d["settings"]["music"])
	_music.volume_db = linear_to_db(clampf(v * 0.6, 0.0001, 1.0)) if v > 0.001 else -80.0


func _on_music_finished() -> void:
	if _music_name != "":
		_music.play()
