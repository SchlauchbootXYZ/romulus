extends Node
## Spielsitzung: aktuelle Stadt, Tempo, Speichern/Laden, Bildschirmwechsel.

signal speed_changed(index: int)

const SPEEDS := [0, 1, 2, 4, 8]
const SAVE_DIR := "user://saves"

var city: City = null
var speed_index := 1
var last_speed := 1
var args := {}
var main: Node = null          ## Wurzelknoten (src/main.gd)


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"


func arg(key: String, default: String = "") -> String:
	return args.get(key, default)


func set_speed(i: int) -> void:
	i = clampi(i, 0, SPEEDS.size() - 1)
	if i == speed_index:
		return
	if speed_index > 0:
		last_speed = speed_index
	speed_index = i
	speed_changed.emit(i)


# ---------------------------------------------------------------- Bildschirme
func new_game(map_id: String) -> void:
	var c := City.create(map_id)
	c.message.emit("Willkommen in %s! Lege Straßen von der Via aus an und baue Wohnhäuser – Siedler warten schon." % Defs.maps[map_id].name, "info", c.map.entry)
	speed_index = 1
	main.start_city(c)


func to_menu() -> void:
	city = null
	main.show_menu()


# ---------------------------------------------------------------- Spielstände
func _path(name: String) -> String:
	return "%s/%s.sav" % [SAVE_DIR, name.validate_filename()]


func save_game(name: String) -> bool:
	if city == null:
		return false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open_compressed(_path(name), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_string(JSON.stringify(city.to_dict()))
	f.close()
	var meta := {
		"name": name, "map": Defs.maps[city.map_id].name, "date": city.date_text(),
		"population": city.population, "saved": Time.get_datetime_string_from_system(false, true),
		"unix": Time.get_unix_time_from_system(),
	}
	var mf := FileAccess.open(_path(name) + ".meta", FileAccess.WRITE)
	if mf:
		mf.store_string(JSON.stringify(meta))
	return true


func list_saves() -> Array:
	var out := []
	var d := DirAccess.open(SAVE_DIR)
	if d == null:
		return out
	for f in d.get_files():
		if not f.ends_with(".sav.meta"):
			continue
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_DIR + "/" + f))
		if meta is Dictionary:
			meta["file"] = f.trim_suffix(".sav.meta")
			out.append(meta)
	out.sort_custom(func(a, b): return float(a.get("unix", 0)) > float(b.get("unix", 0)))
	return out


func delete_save(file: String) -> void:
	DirAccess.remove_absolute("%s/%s.sav" % [SAVE_DIR, file])
	DirAccess.remove_absolute("%s/%s.sav.meta" % [SAVE_DIR, file])


func load_game(file: String) -> bool:
	var path := "%s/%s.sav" % [SAVE_DIR, file]
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return false
	var c := City.from_dict(data)
	main.start_city(c)
	return true
