extends Node
## Wurzelknoten: wechselt zwischen Hauptmenü und Spiel und erledigt automatisierte Screenshots.

var _frames := 0
var _shot_path := ""
var _shot_frames := 60


func _ready() -> void:
	_shot_path = Game.arg("screenshot")
	_shot_frames = int(Game.arg("frames", "60"))
	var view := CityView.new()
	add_child(view)
	view.setup_map(MapGenerator.generate(Game.arg("map", "tiber")))
	if Game.args.has("camera"):
		var c := Game.arg("camera").split(",")
		view.camera.center_on_tile(Vector2(float(c[0]), float(c[1])))
	if Game.args.has("zoom"):
		var z := float(Game.arg("zoom"))
		view.camera.zoom = Vector2(z, z)
		view.camera.target_zoom = z


func _process(_delta: float) -> void:
	if _shot_path.is_empty():
		return
	_frames += 1
	if _frames == _shot_frames:
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		print("Screenshot gespeichert: ", _shot_path)
		get_tree().quit()
