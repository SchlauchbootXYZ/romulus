extends Node
## Benutzereinstellungen und Tastenbelegung.

signal changed

const PATH := "user://settings.cfg"

var master_volume := 0.8
var music_volume := 0.6
var sfx_volume := 0.8
var ambience_volume := 0.8
var ui_scale := 1.0
var fullscreen := false
var edge_scroll := true
var autosave := true
var show_grid := false
var day_night := true
var weather := true
enum Quality { LOW, MEDIUM, HIGH, ULTRA }
var quality := Quality.ULTRA
var show_fps := false


func _ready() -> void:
	_register_inputs()
	load_settings()
	apply()


func _register_inputs() -> void:
	_add("cam_left", [KEY_A, KEY_LEFT])
	_add("cam_right", [KEY_D, KEY_RIGHT])
	_add("cam_up", [KEY_W, KEY_UP])
	_add("cam_down", [KEY_S, KEY_DOWN])
	_add("toggle_pause", [KEY_SPACE, KEY_P])
	_add("speed_up", [KEY_EQUAL, KEY_KP_ADD, KEY_PLUS])
	_add("speed_down", [KEY_MINUS, KEY_KP_SUBTRACT])
	# Plus und Minus zusätzlich nach Beschriftung: Auf deutschen Tastaturen liegen sie woanders als auf englischen
	for e: Array in [["speed_up", KEY_PLUS], ["speed_down", KEY_MINUS]]:
		var ev := InputEventKey.new()
		ev.keycode = e[1]
		InputMap.action_add_event(e[0], ev)
	_add("cancel", [KEY_ESCAPE])
	_add("toggle_grid", [KEY_G])
	_add("tool_road", [KEY_R])
	_add("tool_path", [KEY_F])
	_add("rotate_right", [KEY_E, KEY_PERIOD])
	_add("rotate_left", [KEY_Q, KEY_COMMA])
	_add("view_right", [KEY_PAGEDOWN])
	_add("view_left", [KEY_PAGEUP])
	_add("tool_demolish", [KEY_DELETE, KEY_BACKSPACE, KEY_X])
	_add("world_map", [KEY_M])
	_add("quicksave", [KEY_F5])
	_add("photo_mode", [KEY_F12])
	_add("look_form", [KEY_V])
	_add("look_roof", [KEY_B])
	_add("look_plaster", [KEY_N])
	_add("quickload", [KEY_F9])
	_add("overlay_next", [KEY_TAB])


func _add(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k: int in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	master_volume = cfg.get_value("audio", "master", master_volume)
	music_volume = cfg.get_value("audio", "music", music_volume)
	sfx_volume = cfg.get_value("audio", "sfx", sfx_volume)
	ambience_volume = cfg.get_value("audio", "ambience", sfx_volume)
	ui_scale = cfg.get_value("display", "ui_scale", ui_scale)
	fullscreen = cfg.get_value("display", "fullscreen", fullscreen)
	edge_scroll = cfg.get_value("game", "edge_scroll", edge_scroll)
	autosave = cfg.get_value("game", "autosave", autosave)
	show_grid = cfg.get_value("game", "show_grid", show_grid)
	day_night = cfg.get_value("game", "day_night", day_night)
	weather = cfg.get_value("game", "weather", weather)
	quality = clampi(int(cfg.get_value("display", "quality", quality)), Quality.LOW, Quality.ULTRA) as Quality
	# Vor Ultra war Hoch die beste Stufe und voreingestellt: Wer sie hatte, bekommt wieder die beste
	if quality == Quality.HIGH and not cfg.has_section_key("display", "ultra_known"):
		quality = Quality.ULTRA
	show_fps = cfg.get_value("display", "show_fps", show_fps)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("audio", "ambience", ambience_volume)
	cfg.set_value("display", "ui_scale", ui_scale)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("game", "edge_scroll", edge_scroll)
	cfg.set_value("game", "autosave", autosave)
	cfg.set_value("game", "show_grid", show_grid)
	cfg.set_value("game", "day_night", day_night)
	cfg.set_value("game", "weather", weather)
	cfg.set_value("display", "quality", int(quality))
	cfg.set_value("display", "ultra_known", true)
	cfg.set_value("display", "show_fps", show_fps)
	cfg.save(PATH)


func apply() -> void:
	if not DisplayServer.get_name() == "headless":
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode and (fullscreen or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(mode)
	changed.emit()


## Shader in der Fassung der Grafikstufe: Die Stufe kommt als THRIFT (0 = Hoch, 2 = Niedrig) in den Quelltext,
## Ultra als RELIT (Echtzeitlicht, siehe relight.gd).
func shader(path: String) -> Shader:
	var full: Shader = load(path)
	if quality == Quality.HIGH:
		return full
	var id := "%s|%d" % [path, quality]
	if not _shaders.has(id):
		var s := Shader.new()
		s.code = full.code.replace("shader_type canvas_item;", "shader_type canvas_item;\n" + ("#define RELIT" if quality == Quality.ULTRA else "#define THRIFT %d" % (Quality.HIGH - quality)))
		_shaders[id] = s
	return _shaders[id]


var _shaders := {}


## Effektiver Skalierungsfaktor der Oberfläche (Benutzerwahl × Bildschirm-DPI)
func effective_ui_scale() -> float:
	var s := ui_scale
	if OS.get_name() == "macOS":
		s *= DisplayServer.screen_get_scale()
	return s
