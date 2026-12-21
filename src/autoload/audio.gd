extends Node
## Musik und Klangeffekte. Wird in einem späteren Schritt mit Klängen gefüllt.

var _players: Array[AudioStreamPlayer] = []
var _streams := {}


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)


func play(name: String, volume_db: float = 0.0) -> void:
	var stream: AudioStream = _streams.get(name)
	if stream == null:
		var path := "res://assets/audio/%s.ogg" % name
		if not ResourceLoader.exists(path):
			path = "res://assets/audio/%s.wav" % name
			if not ResourceLoader.exists(path):
				return
		stream = load(path)
		_streams[name] = stream
	for p in _players:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db + linear_to_db(maxf(Settings.sfx_volume * Settings.master_volume, 0.0001))
			p.play()
			return
