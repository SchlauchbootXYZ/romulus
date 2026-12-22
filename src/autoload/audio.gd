extends Node
## Musik, Umgebungsklang und Klangeffekte.
##
## Eigene Busse für Musik, Effekte und Umgebung, damit die Lautstärken aus den
## Einstellungen unabhängig voneinander greifen. Die Musik läuft als gemischte
## Playlist mit Ein- und Ausblenden und kurzen Pausen zwischen den Stücken.

const MUSIC := ["music_via_appia", "music_forum"]
const MUSIC_DB := -4.0
const AMBIENCE_DB := -6.0
const FADE := 2.5
const SILENCE := Vector2(6.0, 14.0)  ## Pause zwischen zwei Stücken
const MIN_REPEAT := 0.09  ## gleicher Effekt höchstens so oft (Sekunden)
const PITCH_VARY := {"click": 0.04, "hover": 0.05, "build": 0.06, "road": 0.08, "demolish": 0.05, "coins": 0.05}

var _players: Array[AudioStreamPlayer] = []
var _streams := {}
var _last_played := {}
var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _music_on := false
var _queue: Array = []
var _last_track := ""
var _music_tween: Tween
var _amb_tween: Tween
var _next_timer: SceneTreeTimer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_bus("Music")
	_make_bus("Effects")
	_make_bus("Ambience")
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.finished.connect(_on_music_finished)
	add_child(_music)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	add_child(_ambience)
	_rain = AudioStreamPlayer.new()
	_rain.bus = "Ambience"
	add_child(_rain)
	Settings.changed.connect(apply_volumes)
	apply_volumes()


func _make_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")


func apply_volumes() -> void:
	_set_bus("Master", Settings.master_volume)
	_set_bus("Music", Settings.music_volume)
	_set_bus("Effects", Settings.sfx_volume)
	_set_bus("Ambience", Settings.sfx_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


func _stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var stream: AudioStream = null
	for ext in ["ogg", "wav"]:
		var path := "res://assets/audio/%s.%s" % [sound, ext]
		if ResourceLoader.exists(path):
			stream = load(path)
			break
	_streams[sound] = stream
	return stream


# ================================================================ Effekte
func play(sound: String, volume_db: float = 0.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(sound, -10.0)) < MIN_REPEAT:
		return
	var stream := _stream(sound)
	if stream == null:
		return
	_last_played[sound] = now
	var player: AudioStreamPlayer = null
	for p in _players:
		if not p.playing:
			player = p
			break
	if player == null:
		return
	player.stream = stream
	player.volume_db = volume_db
	var vary: float = PITCH_VARY.get(sound, 0.0)
	player.pitch_scale = 1.0 + randf_range(-vary, vary)
	player.play()


# ================================================================ Musik
func start_music() -> void:
	if _music_on:
		return
	_music_on = true
	if not _music.playing:
		_play_next()


func stop_music(fade := FADE) -> void:
	_music_on = false
	_next_timer = null
	_fade(_music, -60.0, fade, true)


func is_music_on() -> bool:
	return _music_on


func _play_next() -> void:
	if not _music_on:
		return
	if _queue.is_empty():
		_queue = MUSIC.duplicate()
		_queue.shuffle()
		if _queue.size() > 1 and _queue[0] == _last_track:
			_queue.push_back(_queue.pop_front())
	var track: String = _queue.pop_front()
	var stream := _stream(track)
	if stream == null:
		return
	_last_track = track
	_music.stream = stream
	_music.volume_db = -40.0
	_music.play()
	_fade(_music, MUSIC_DB, FADE, false)


func _on_music_finished() -> void:
	if not _music_on:
		return
	var timer := get_tree().create_timer(randf_range(SILENCE.x, SILENCE.y))
	_next_timer = timer
	timer.timeout.connect(func():
		if _next_timer == timer:
			_play_next())


# ================================================================ Umgebung
func set_ambience(on: bool) -> void:
	if on:
		var stream := _stream("ambience")
		if stream == null:
			return
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		if not _ambience.playing:
			_ambience.stream = stream
			_ambience.volume_db = -50.0
			_ambience.play()
		_fade(_ambience, AMBIENCE_DB, 3.0, false)
	else:
		_fade(_ambience, -60.0, 1.5, true)


## Regenrauschen, k = Stärke des Schauers 0..1
func set_rain(k: float) -> void:
	if k <= 0.01:
		if _rain.playing:
			_rain.stop()
		return
	if not _rain.playing:
		var stream := _stream("rain")
		if stream == null:
			return
		(stream as AudioStreamOggVorbis).loop = true
		_rain.stream = stream
		_rain.play()
	_rain.volume_db = linear_to_db(k) - 4.0


func _fade(p: AudioStreamPlayer, target_db: float, time: float, stop_after: bool) -> void:
	var is_music := p == _music
	var old: Tween = _music_tween if is_music else _amb_tween
	if old and old.is_valid():
		old.kill()
	if not p.playing:
		return
	var tw := create_tween()
	tw.tween_property(p, "volume_db", target_db, time).set_trans(Tween.TRANS_SINE)
	if stop_after:
		tw.tween_callback(p.stop)
	if is_music:
		_music_tween = tw
	else:
		_amb_tween = tw
