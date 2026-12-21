class_name CityView
extends Node2D
## Detailansicht der Stadt: Boden, Objekte, Kamera.

var city_map: CityMap
var terrain: TerrainLayer
var camera: CameraController


func setup_map(m: CityMap) -> void:
	city_map = m
	terrain = TerrainLayer.new()
	add_child(terrain)
	terrain.setup(m)
	camera = CameraController.new()
	camera.map_size = m.size
	add_child(camera)
	camera.make_current()
	camera.center_on_tile(Vector2(m.size / 2, m.size / 2))


func _unhandled_input(event: InputEvent) -> void:
	if camera and camera.handle_input(event):
		get_viewport().set_input_as_handled()
