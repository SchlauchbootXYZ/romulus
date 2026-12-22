class_name Overlays
extends RefCounted
## Berechnet Overlay-Werte je Feld (0 = kein Overlay, 1 schlecht … 255 gut).

const KINDS := ["desirability", "water", "food", "religion", "health", "education", "entertainment",
		"tax", "fire", "damage", "labor"]
const NAMES := {
	"desirability": "Attraktivität", "water": "Wasser", "food": "Nahrung", "religion": "Religion",
	"health": "Gesundheit", "education": "Bildung", "entertainment": "Unterhaltung",
	"tax": "Steuern", "fire": "Brandgefahr", "damage": "Baufälligkeit", "labor": "Arbeitskräfte",
}


## Bodenwerte: nur die Attraktivität wird auf dem Boden gezeigt, sonst die Grundflächen
static func compute(city: City, kind: String) -> PackedByteArray:
	var n := city.map.size
	var out := PackedByteArray()
	out.resize(n * n)
	if kind == "desirability":
		for i in n * n:
			var d := city.map.desirability[i]
			if city.map.is_water(i % n, i / n) or city.map.roads[i] != 0 or absf(d) < 0.75:
				continue
			# weiche Sättigung: schon kleine Werte sind klar als gut/schlecht erkennbar
			out[i] = clampi(128 + int(127.0 * tanh(d / 4.0)), 1, 255)
		return out
	for b: Building in city.buildings.values():
		var v := _value(b, kind)
		if v <= 0:
			continue
		for ty in range(b.y, b.y + b.size):
			for tx in range(b.x, b.x + b.size):
				out[ty * n + tx] = v
	return out


## Einfärbung der Gebäude: id -> Farbe (rot schlecht … grün gut)
static func tints(city: City, kind: String) -> Dictionary:
	var out := {}
	if kind == "desirability":
		return out
	for b: Building in city.buildings.values():
		var v := _value(b, kind)
		if v <= 0:
			continue
		out[b.id] = ramp(v / 255.0)
	return out


static func ramp(t: float) -> Color:
	var bad := Color(1.15, 0.42, 0.36)
	var mid := Color(1.15, 1.0, 0.45)
	var good := Color(0.62, 1.15, 0.6)
	return bad.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(good, (t - 0.5) * 2.0)


static func _value(b: Building, kind: String) -> int:
	match kind:
		"fire":
			if b.kind == "ruin":
				return 0
			return 255 if b.burning == 0 and b.fire_risk < 1.0 else clampi(255 - int(b.fire_risk * 2.4), 1, 255) if b.burning == 0 else 1
		"damage":
			if b.kind == "ruin":
				return 0
			return clampi(255 - int(b.damage * 2.4), 1, 255)
		"labor":
			if b.needs_workers() == 0:
				return 0
			return clampi(int(b.efficiency() * 250.0), 1, 255)
	if not b.is_house() or b.level == 0:
		return 0
	match kind:
		"food":
			var t := b.food_types()
			return 1 if t == 0 else (150 if t == 1 else 250)
		"tax":
			return 250 if b.tax_timer > 0 else 1
		"entertainment":
			var n := 0
			for s in ["theater", "arena", "baths", "sport", "races"]:
				if b.services.has(s):
					n += 1
			return [1, 110, 160, 200, 230, 250][n]
		"education":
			var n := int(b.services.has("education")) + int(b.services.has("library"))
			return [1, 170, 250][n]
		_:
			if not b.services.has(kind):
				return 1
			# Restdauer des Besuchs als Abstufung
			return clampi(90 + int(float(b.services[kind]) / Defs.SERVICE_DURATION * 160.0), 90, 250)
