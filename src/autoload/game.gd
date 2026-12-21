extends Node
## Spielsitzung: aktuelle Stadt, Tempo, Speichern/Laden, Bildschirmwechsel.

signal city_changed
signal speed_changed(speed: int)

const SPEEDS := [0, 1, 2, 4, 8]

var city = null        # City
var speed_index := 1
var args := {}


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"


func arg(key: String, default: String = "") -> String:
	return args.get(key, default)
