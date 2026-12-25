class_name DayCycle
extends Node
## Tageslicht und Jahreszeiten der Stadtansicht. Beides ist reine Darstellung und beeinflusst die Simulation nicht.
## Der Tag läuft in Echtzeit, unabhängig vom Spieltempo; die Jahreszeit folgt dem Kalender der Stadt.

const DAY_SECONDS := 420.0
## Nachts vergeht die Zeit schneller, damit die Stadt nicht zu lange im Dunkeln liegt
const NIGHT_SPEED := 1.7
## Uhrzeit -> Farbe des Tageslichts
const LIGHT := [
	[0.0, Color(0.34, 0.42, 0.68)], [4.6, Color(0.36, 0.43, 0.68)], [5.8, Color(0.72, 0.66, 0.76)], [7.0, Color(1.0, 0.90, 0.80)],
	[8.6, Color(1.0, 1.0, 1.0)], [16.8, Color(1.0, 1.0, 1.0)], [18.6, Color(1.0, 0.84, 0.66)], [19.8, Color(0.78, 0.60, 0.62)],
	[21.2, Color(0.36, 0.43, 0.68)], [24.0, Color(0.34, 0.42, 0.68)],
]
## Monat (Mitte) -> Farbton des Graslands, Sättigung, Laubfarbe, Anteil des verfärbten Laubs
const SEASONS := [
	[0.5, Vector3(0.98, 0.96, 0.98), 0.62, Vector3(1.22, 1.02, 0.74), 0.80],
	[2.2, Vector3(0.98, 1.02, 0.94), 0.86, Vector3(1.05, 1.18, 0.62), 0.45],
	[4.0, Vector3(0.99, 1.02, 0.94), 0.97, Vector3(1.0, 1.0, 1.0), 0.0],
	[6.5, Vector3(1.06, 1.01, 0.88), 0.96, Vector3(1.0, 1.0, 1.0), 0.0],
	[8.4, Vector3(1.09, 0.99, 0.84), 0.92, Vector3(1.50, 1.12, 0.40), 0.25],
	[9.8, Vector3(1.06, 0.97, 0.86), 0.88, Vector3(1.82, 1.10, 0.38), 0.76],
	[11.0, Vector3(1.01, 0.96, 0.94), 0.72, Vector3(1.40, 0.98, 0.56), 0.80],
]

var hour := 9.5
var held := false                      ## Fotomodus: Uhrzeit und Wetter bleiben, wie sie eingestellt sind
var held_weather := Vector3.ZERO       ## Regen, Nässe, Nebel
var view: CityView
var weather := Weather.new()
var _tint: CanvasModulate
var _season_at := -1.0


func setup(v: CityView) -> void:
	view = v
	_tint = CanvasModulate.new()
	view.add_child(_tint)
	hour = float(Game.arg("hour", "9.5"))
	add_child(weather)
	_apply()


func _exit_tree() -> void:
	Audio.set_rain(0.0)


func _process(delta: float) -> void:
	if held:
		weather.rain = held_weather.x
		weather.wet = held_weather.y
		weather.mist = held_weather.z
		_apply()
		return
	if Game.SPEEDS[Game.speed_index] > 0 and not Game.args.has("hour"):
		hour = fmod(hour + delta * 24.0 / DAY_SECONDS * (NIGHT_SPEED if darkness(hour) > 0.5 else 1.0), 24.0)
	weather.update(delta * float(Game.SPEEDS[Game.speed_index] > 0), hour, int(view.city.tick / Defs.TICKS_PER_MONTH) % 12)
	_apply()


func _apply() -> void:
	# Mit Overlay oder abgeschaltet bleibt es heller Tag
	var day := not Settings.day_night and not held or view.overlay != ""
	var clear := 0.0 if view.overlay != "" else 1.0      # Karten mit Overlay zeigen kein Wetter
	var rain := weather.rain * clear
	_tint.color = (Color.WHITE if day else light_at(hour)) * Color.WHITE.lerp(Color(0.74, 0.79, 0.86), rain)
	if view.relight:
		view.relight.set_sky(sun_hour(), rain)
	view.set_mood(0.0 if day else darkness(hour))
	view.rain.visible = rain > 0.01
	view.rain.material.set_shader_parameter("rain", rain)
	view.terrain.set_wet(weather.wet * clear, rain)
	# In Ultra liegt der Frühnebel schon in der Luft (grade.gdshader), die Schwaden darüber bleiben dünn
	view.sky.set_weather(weather.mist * clear * (0.35 if view.relight != null else 1.0), rain)
	Audio.set_rain(rain)
	# ohne Tageslauf steht die Sonne am frühen Nachmittag still
	var sun := sun_hour()
	view.objects.casts.set_sun(sun, 1.0 - 0.85 * rain)
	# ohne wandernde Schatten (Grafikstufe Niedrig) bleiben die mitgemalten kräftig
	var cast := CastShadows.visibility(sun) if Settings.quality > Settings.Quality.LOW else 0.0
	view.objects.set_surface(0.30 if view.relight else lerpf(1.0, 0.45, cast * (1.0 - 0.85 * rain)), weather.wet * clear)
	view.objects.set_glow(0.0 if day else glow_at(hour))
	view.sky.set_night(0.0 if day else darkness(hour))
	var at := fposmod(float(view.city.tick) / Defs.TICKS_PER_MONTH, 12.0)
	if absf(at - _season_at) > 0.02:
		_season_at = at
		var s := season_at(at)
		view.terrain.set_season(s[0], s[1])
		view.objects.set_season(s[2], s[3])
		view.objects.cover.set_season(s[0], at > 1.8 and at < 10.2)


## Nach einem Wechsel der Grafikstufe: alles neu setzen, auch die Jahreszeit
func refresh() -> void:
	_season_at = -1.0
	_apply()


## Stand der Sonne; ohne Tageslauf der frühe Nachmittag
func sun_hour() -> float:
	return 13.5 if not Settings.day_night and not held or view.overlay != "" else hour


func tint() -> Color:
	return _tint.color


static func light_at(h: float) -> Color:
	for i in range(1, LIGHT.size()):
		if h <= LIGHT[i][0]:
			return LIGHT[i - 1][1].lerp(LIGHT[i][1], smoothstep(LIGHT[i - 1][0], LIGHT[i][0], h))
	return LIGHT[0][1]


## 0 = Tag, 1 = tiefe Nacht
static func darkness(h: float) -> float:
	return maxf(smoothstep(18.8, 21.0, h), 1.0 - smoothstep(4.8, 6.6, h))


## Helligkeit der Lampen: sie werden schon in der Dämmerung angezündet
static func glow_at(h: float) -> float:
	return maxf(smoothstep(18.0, 20.4, h), 1.0 - smoothstep(5.0, 7.0, h))


## month: 0..12, Jahresanfang = 0
static func season_at(month: float) -> Array:
	var n := SEASONS.size()
	for i in n:
		var a: Array = SEASONS[i]
		var b: Array = SEASONS[(i + 1) % n]
		var span := fposmod(b[0] - a[0], 12.0)
		var t := fposmod(month - a[0], 12.0)
		if t <= span:
			var k := t / span
			return [a[1].lerp(b[1], k), lerpf(a[2], b[2], k), a[3].lerp(b[3], k), lerpf(a[4], b[4], k)]
	return SEASONS[0].slice(1)
