class_name Weather
extends Node
## Wetter der Stadtansicht: Regenschauer, nasse Wege, Morgennebel. Reine Darstellung in Echtzeit, ohne Einfluss auf
## die Simulation und ohne Platz im Spielstand.

const FADE := 9.0                  ## Sekunden, bis ein Schauer voll einsetzt
const DRY_SECONDS := 55.0
## Wahrscheinlichkeit, dass aus einer Wolkenpause ein Schauer wird, je Monat (Januar zuerst)
const RAINY := [0.75, 0.7, 0.6, 0.5, 0.35, 0.18, 0.08, 0.12, 0.4, 0.65, 0.8, 0.8]

var rain := 0.0
var wet := 0.0
var mist := 0.0
var _goal := 0.0
var _left := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_left = _rng.randf_range(90.0, 260.0)


func update(delta: float, hour: float, month: int) -> void:
	if not Settings.weather:
		rain = 0.0
		wet = 0.0
		mist = 0.0
		return
	_left -= delta
	if _left <= 0.0:
		if _goal > 0.0 or _rng.randf() > RAINY[posmod(month, 12)]:
			_goal = 0.0
			_left = _rng.randf_range(150.0, 380.0)
		else:
			_goal = _rng.randf_range(0.55, 1.0)
			_left = _rng.randf_range(50.0, 110.0)
	rain = move_toward(rain, _goal, delta / FADE)
	wet = clampf(wet + (delta / 14.0 * rain if rain > 0.05 else -delta / DRY_SECONDS), 0.0, 1.0)
	# Nebel steht vor allem im Herbst und nach Regen
	var thick := 0.5 + 0.35 * cos((month - 10.0) / 12.0 * TAU) + 0.4 * wet
	mist = clampf(thick, 0.2, 1.0) * morning(hour)
	if Game.args.has("rain"):
		rain = float(Game.arg("rain"))
		wet = 1.0 if rain > 0.0 else 0.0
	if Game.args.has("mist"):
		mist = float(Game.arg("mist"))


## Nebel steigt in der Nacht auf und löst sich am Vormittag auf
static func morning(hour: float) -> float:
	return smoothstep(3.8, 5.8, hour) * (1.0 - smoothstep(7.2, 9.4, hour))
