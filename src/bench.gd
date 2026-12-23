class_name Bench
extends Node
## Messlauf für die Leistung: --bench=<Bilder>. Schreibt je Zoomstufe eine Zeile mit den Mittelwerten und beendet
## das Spiel. Aufruf mit tools/bench.sh, sinnvoll zusammen mit --demo=4 --rich --hour=10.

const ZOOMS := [0.35, 1.0]
const WARMUP := 3

var _frames := 60
var _at := 0
var _n := -WARMUP
var _last := 0
var _sum := {}


func _ready() -> void:
	_frames = maxi(int(Game.arg("bench")), 1)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_zoom()


func _zoom() -> void:
	var cam: CameraController = (Game.main.current as GameScreen).view.camera
	# In kleinen Fenstern derselbe Kartenausschnitt: So lässt sich die Arbeit des Prozessors von der je Bildpunkt trennen
	var z := float(ZOOMS[_at]) * get_viewport().get_visible_rect().size.x / 1600.0
	cam.zoom = Vector2.ONE * z
	cam.target_zoom = z


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_n += 1
	if _n > 0:
		var rid := get_viewport().get_viewport_rid()
		var now_values := {
			"Bild ms": (now - _last) / 1000.0,
			"Skripte ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			"Zeichnen CPU ms": RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(),
			"Zeichnen GPU ms": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"Aufrufe": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"Objekte": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			"Grafikspeicher MB": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		}
		for k: String in now_values:
			_sum[k] = float(_sum.get(k, 0.0)) + now_values[k]
	_last = now
	if _n < _frames:
		return
	var line := "Zoom %.2f" % ZOOMS[_at]
	for k: String in _sum:
		line += " · %s %.1f" % [k, _sum[k] / _frames]
	print(line)
	_sum.clear()
	_n = -WARMUP
	_at += 1
	if _at >= ZOOMS.size():
		print("Knoten in der Objektebene: ", (Game.main.current as GameScreen).view.objects.get_child_count())
		get_tree().quit()
	else:
		_zoom()
