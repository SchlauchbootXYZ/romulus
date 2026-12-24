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
var snapshot: Image = null     ## Bild der Stadt für den nächsten Spielstand (siehe take_snapshot)
var _saved_tick := 0
var _writing := -1             ## laufende Speicheraufgabe im Hintergrund


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("quality"):      # nur für diesen Lauf: low, medium, high oder ultra
		Settings.quality = maxi(["low", "medium", "high", "ultra"].find(arg("quality")), 0) as Settings.Quality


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
func new_game(map_id: String, city_name := "", creative := false) -> void:
	var title: String = city_name if city_name != "" else Defs.maps[map_id].city
	main.change_screen(title, func():
		var c := City.create(map_id)
		c.name = title
		c.creative = creative
		speed_index = 1
		_saved_tick = 0
		main.start_city(c)
		c.message.emit("Willkommen in %s! Lege Straßen von der Via aus an und baue Wohnhäuser. Siedler warten schon." % title, "info", c.map.entry))


func to_menu() -> void:
	main.change_screen("", func(): main.show_menu())


## Ist seit dem letzten Speichern mehr als ein Monat vergangen?
func has_unsaved_progress() -> bool:
	return city != null and city.tick - _saved_tick > Defs.TICKS_PER_MONTH


# ---------------------------------------------------------------- Spielstände
func _path(name: String) -> String:
	return "%s/%s.sav" % [SAVE_DIR, name.validate_filename()]


func save_game(name: String) -> bool:
	if city == null:
		return false
	finish_writing()
	if not _write(_path(name), city.to_dict(), _meta(name), snapshot):
		return false
	_saved_tick = city.tick
	return true


## Speichert, ohne das laufende Spiel anzuhalten: Hier entsteht nur eine Abschrift, den Rest erledigt ein Hintergrundfaden.
func save_in_background(name: String) -> void:
	if city == null:
		return
	finish_writing()
	var copy := var_to_bytes(city.to_dict())
	_writing = WorkerThreadPool.add_task(_write_copy.bind(_path(name), copy, _meta(name), snapshot))
	_saved_tick = city.tick


## Wartet auf eine laufende Hintergrundspeicherung, bevor jemand die Spielstände anfasst.
func finish_writing() -> void:
	if _writing >= 0:
		WorkerThreadPool.wait_for_task_completion(_writing)
		_writing = -1


func _exit_tree() -> void:
	finish_writing()


func _meta(name: String) -> Dictionary:
	return {
		"name": name, "map": city.name, "map_id": city.map_id, "date": city.date_text(),
		"population": city.population, "saved": Time.get_datetime_string_from_system(false, true),
		"unix": Time.get_unix_time_from_system(),
	}


static func _write_copy(path: String, copy: PackedByteArray, meta: Dictionary, picture: Image) -> void:
	_write(path, bytes_to_var(copy), meta, picture)


static func _write(path: String, data: Dictionary, meta: Dictionary, picture: Image) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	if picture:
		picture.save_jpg(path + ".jpg", 0.85)
	var mf := FileAccess.open(path + ".meta", FileAccess.WRITE)
	if mf:
		mf.store_string(JSON.stringify(meta))
	return true


## Merkt sich ein Bild der Stadtansicht: den Ausschnitt zwischen Meldungen, Zielen und Baumenü.
func take_snapshot() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	var ui := Settings.effective_ui_scale()
	var from := Vector2(545, 215) * ui
	var room := Vector2(img.get_size()) - Vector2(Hud.SIDE_WIDTH + 10, 10) * ui - from
	var w := minf(room.x, room.y * 16.0 / 9.0)
	if w < 200.0:
		return
	img = img.get_region(Rect2i(from + Vector2((room.x - w) * 0.5, 0), Vector2(w, w * 9.0 / 16.0)))
	img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
	snapshot = img


func save_picture(save: Dictionary) -> Texture2D:
	var path := "%s/%s.sav.jpg" % [SAVE_DIR, save.file]
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			return ImageTexture.create_from_image(img)
	return load("res://assets/ui/map_%s.jpg" % save.get("map_id", "tiber"))


func list_saves() -> Array:
	finish_writing()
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
	finish_writing()
	DirAccess.remove_absolute("%s/%s.sav" % [SAVE_DIR, file])
	DirAccess.remove_absolute("%s/%s.sav.meta" % [SAVE_DIR, file])
	DirAccess.remove_absolute("%s/%s.sav.jpg" % [SAVE_DIR, file])


func load_game(file: String) -> bool:
	finish_writing()
	var path := "%s/%s.sav" % [SAVE_DIR, file]
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return false
	main.change_screen(data.get("name", Defs.maps[data.map_id].name), func():
		var c := City.from_dict(data)
		_saved_tick = c.tick
		main.start_city(c))
	return true
