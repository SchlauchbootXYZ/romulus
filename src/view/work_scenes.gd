class_name WorkScenes
extends RefCounted
## Was in und um ein Gebäude zu sehen ist, solange dort gearbeitet wird: Arbeiter mit Animation,
## Träger, Tiere, Warenstapel nach echtem Bestand, Rauch und Dampf.
##
## Positionen sind Felder innerhalb der Grundfläche (Ursprung = obere Ecke). Beschrieben ist
## die Ausrichtung 0 (Ufergebäude: Wasserseite px); gedreht wird wie beim Sprite.
##
## Arbeiter: k = Sprite „worker_<k>“, at = Standort, dir = Blickrichtung (Index in Walker.DIRS),
## z = Höhe, rate = Bewegungen je Sekunde. Statt at:
##   path  = Weg von a nach b, an den Enden aus- und eingeblendet (Träger verschwinden in der Tür)
##   orbit = Kreis um einen Punkt mit Radius r
##   pen   = Rechteck, in dem Tiere umherlaufen

const WALK := 0.7          ## Tempo der Träger in Feldern je Sekunde
const FRAMES_PER_TILE := 9.0

const SCENES := {
	"pottery": [{"k": "potter", "at": Vector2(0.78, 1.72), "dir": 0, "rate": 0.35}],
	"oil_press": [{"k": "miller", "orbit": Vector2(1.45, 0.70), "r": 0.40},
			{"k": "porter_wine", "path": [Vector2(0.6, 1.3), Vector2(1.5, 1.75)]}],
	"winery": [{"k": "treader", "at": Vector2(1.60, 1.50), "dir": 1, "z": 0.17, "rate": 0.9},
			{"k": "porter_wine", "path": [Vector2(0.6, 1.3), Vector2(1.0, 1.95)]}],
	"carpenter": [{"k": "sawyer", "at": Vector2(0.90, 1.58), "dir": 0, "rate": 1.1}],
	"smithy": [{"k": "smith", "at": Vector2(1.02, 1.62), "dir": 0, "rate": 0.95, "sparks": true}],
	"lumber_camp": [{"k": "axe", "at": Vector2(1.42, 1.15), "dir": 0, "rate": 0.6},
			{"k": "axe", "at": Vector2(0.75, 1.75), "dir": 0, "rate": 0.55}],
	"clay_pit": [{"k": "hoe", "at": Vector2(1.55, 1.12), "dir": 2, "rate": 0.55},
			{"k": "hoe", "at": Vector2(1.02, 1.50), "dir": 3, "rate": 0.5}],
	"iron_mine": [{"k": "pickaxe", "at": Vector2(0.45, 1.45), "dir": 0, "rate": 0.6},
			{"k": "porter_sack", "path": [Vector2(1.06, 1.18), Vector2(0.95, 1.92)]}],
	"marble_quarry": [{"k": "mason", "at": Vector2(1.32, 1.02), "dir": 3, "rate": 0.6},
			{"k": "mason", "at": Vector2(0.55, 1.62), "dir": 0, "rate": 0.5}],
	"fishing_wharf": [{"k": "fisher", "at": Vector2(1.62, 1.15), "dir": 0, "z": 0.12, "rate": 0.45}],
	"warehouse": [{"k": "porter_sack", "path": [Vector2(1.5, 1.05), Vector2(1.5, 2.9)]},
			{"k": "porter_wine", "path": [Vector2(2.9, 2.32), Vector2(1.02, 2.32)]}],
	"granary": [{"k": "porter_sack", "path": [Vector2(1.5, 2.92), Vector2(1.5, 2.42)]}],
	"dock": [{"k": "porter_sack", "path": [Vector2(2.3, 2.65), Vector2(2.3, 0.4)], "z": 0.10},
			{"k": "porter_wine", "path": [Vector2(2.75, 0.55), Vector2(1.75, 0.55)], "z": 0.05}],
	"market": [{"k": "customer", "at": Vector2(0.45, 1.86), "dir": 3, "rate": 0.3},
			{"k": "vendor", "at": Vector2(1.90, 0.98), "dir": 2, "rate": 0.4},
			{"k": "customer", "at": Vector2(1.62, 1.88), "dir": 3, "rate": 0.25}],
	"forum": [{"k": "vendor", "at": Vector2(0.55, 1.80), "dir": 0, "rate": 0.35},
			{"k": "customer", "at": Vector2(0.92, 1.80), "dir": 2, "rate": 0.28}],
	"pig_farm": [{"k": "pig", "pen": Rect2(1.15, 0.28, 0.95, 0.80)}, {"k": "pig", "pen": Rect2(0.28, 1.18, 0.90, 0.75)},
			{"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)}, {"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)},
			{"k": "pig", "pen": Rect2(1.15, 0.28, 0.95, 0.80)}, {"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)}],
}

const HOEING := [{"k": "hoe", "at": Vector2(0.80, 1.72), "dir": 0, "rate": 0.5}, {"k": "hoe", "at": Vector2(2.10, 2.40), "dir": 2, "rate": 0.55},
		{"k": "hoe", "at": Vector2(1.90, 0.62), "dir": 0, "rate": 0.45}]
## Feldarbeit nach Wuchsstufe; fehlende Stufen: das Feld wächst allein.
const FARM_WORK := {
	"farm_wheat": {0: HOEING, 1: HOEING,
		4: [{"k": "reaper", "at": Vector2(0.7, 2.92), "dir": 3, "rate": 0.6}, {"k": "reaper", "at": Vector2(1.5, 2.92), "dir": 3, "rate": 0.65},
			{"k": "reaper", "at": Vector2(2.3, 2.92), "dir": 3, "rate": 0.55}],
		5: [{"k": "reaper", "at": Vector2(0.65, 1.95), "dir": 3, "rate": 0.6}, {"k": "reaper", "at": Vector2(1.45, 1.95), "dir": 3, "rate": 0.65},
			{"k": "reaper", "at": Vector2(2.25, 1.95), "dir": 3, "rate": 0.55}, {"k": "porter_sack", "path": [Vector2(0.3, 2.42), Vector2(2.8, 2.42)]}]},
	"farm_vegetables": {0: HOEING, 1: HOEING, 2: HOEING, 3: HOEING, 4: HOEING,
		5: [{"k": "porter_sack", "path": [Vector2(0.3, 1.45), Vector2(2.8, 1.45)]}, {"k": "hoe", "at": Vector2(1.3, 2.05), "dir": 0, "rate": 0.5},
			{"k": "porter_sack", "path": [Vector2(2.8, 2.72), Vector2(0.3, 2.72)]}]},
	"farm_vines": {0: HOEING, 1: HOEING, 2: HOEING,
		4: [{"k": "picker_grape", "at": Vector2(0.7, 1.90), "dir": 3, "rate": 0.4}, {"k": "picker_grape", "at": Vector2(2.2, 2.53), "dir": 3, "rate": 0.35}],
		5: [{"k": "picker_grape", "at": Vector2(0.7, 1.27), "dir": 3, "rate": 0.4}, {"k": "picker_grape", "at": Vector2(1.6, 1.58), "dir": 3, "rate": 0.35},
			{"k": "picker_grape", "at": Vector2(2.4, 1.27), "dir": 3, "rate": 0.45}, {"k": "porter_wine", "path": [Vector2(2.8, 2.22), Vector2(0.3, 2.22)]}]},
	"farm_olives": {0: HOEING, 1: HOEING, 2: HOEING,
		4: [{"k": "picker_olive", "at": Vector2(1.0, 1.95), "dir": 0, "rate": 0.4}, {"k": "picker_olive", "at": Vector2(2.0, 2.70), "dir": 3, "rate": 0.35}],
		5: [{"k": "picker_olive", "at": Vector2(1.0, 1.95), "dir": 0, "rate": 0.4}, {"k": "picker_olive", "at": Vector2(1.98, 1.95), "dir": 0, "rate": 0.45},
			{"k": "picker_olive", "at": Vector2(1.98, 0.92), "dir": 3, "rate": 0.35}, {"k": "porter_sack", "path": [Vector2(2.9, 1.98), Vector2(0.2, 1.98)]}]},
}

## Warenstapel: in = Rohstoff, out = fertige Ware
const PILES := {
	"pottery": {"in": Vector2(1.72, 1.18), "out": Vector2(1.45, 1.62)}, "oil_press": {"in": Vector2(0.45, 1.68), "out": Vector2(1.65, 1.50)},
	"winery": {"in": Vector2(0.42, 1.62), "out": Vector2(1.50, 1.05)}, "carpenter": {"in": Vector2(0.42, 1.62), "out": Vector2(1.62, 1.62)},
	"smithy": {"in": Vector2(0.50, 1.74), "out": Vector2(1.68, 1.62)}, "lumber_camp": {"out": Vector2(1.62, 1.72)},
	"clay_pit": {"out": Vector2(1.62, 1.68)}, "iron_mine": {"out": Vector2(0.42, 1.80)}, "marble_quarry": {"out": Vector2(1.72, 1.12)},
	"fishing_wharf": {"out": Vector2(0.50, 1.10)}, "pig_farm": {"out": Vector2(1.22, 2.72)},
	"farm_wheat": {"out": Vector2(0.72, 0.93)}, "farm_vegetables": {"out": Vector2(0.72, 0.93)},
	"farm_vines": {"out": Vector2(0.72, 0.93)}, "farm_olives": {"out": Vector2(0.72, 0.93)},
}
## Plätze für die größten Bestände eines Lagers
const STORE_SPOTS := {
	"warehouse": [Vector2(1.22, 1.35), Vector2(1.80, 1.35), Vector2(1.22, 1.80), Vector2(1.80, 1.80), Vector2(2.05, 2.68), Vector2(2.58, 2.68)],
	"granary": [Vector2(0.42, 2.68), Vector2(0.95, 2.68), Vector2(2.05, 2.68), Vector2(2.58, 2.68)],
}

## Rauch und Dampf: Ort, Höhe, Stärke, Dampf statt Rauch
const SMOKE := {
	"pottery": [Vector2(1.45, 0.55), 0.55, 1.0, false], "smithy": [Vector2(0.95, 0.40), 1.18, 1.0, false],
	"baths": [Vector2(2.25, 0.35), 1.15, 0.8, false],
}
const STEAM := {"baths": [Vector2(1.2, 2.52), 0.06]}


## Läuft in diesem Gebäude gerade die Arbeit?
static func is_working(b: Building, city: City) -> bool:
	if not b.is_active() or not city.has_access(b):
		return false
	match b.kind:
		"workshop":
			return b.progress > 0.0 or int(b.stock.get(b.def.consumes, 0)) >= int(b.def.batch)
		"farm":
			return int(b.stock.get(b.def.produces, 0)) < Defs.CART_LOAD * 2
		"storage":
			return b.stock_total() > 0
	return true


static func actors(b: Building) -> Array:
	var list: Array = SCENES.get(b.type, [])
	if FARM_WORK.has(b.type):
		list = FARM_WORK[b.type].get(b.farm_stage(), [])
	if b.type == "pig_farm":
		return list
	return list.slice(0, ceili(list.size() * clampf(b.efficiency(), 0.0, 1.0)))


## [[Ware, Ort], …]
static func piles(b: Building) -> Array:
	var out := []
	if STORE_SPOTS.has(b.type):
		var goods := b.stock.keys().filter(func(g): return int(b.stock[g]) > 0)
		goods.sort_custom(func(a, c): return int(b.stock[a]) > int(b.stock[c]))
		var spots: Array = STORE_SPOTS[b.type]
		# volle Bestände belegen mehrere Plätze
		var per_spot := maxf(1.0, b.capacity_storage() / float(spots.size()))
		for g: String in goods:
			for k in ceili(int(b.stock[g]) / per_spot):
				if out.size() < spots.size():
					out.append([g, spots[out.size()]])
		return out
	var p: Dictionary = PILES.get(b.type, {})
	if p.has("out") and int(b.stock.get(b.def.produces, 0)) > 0:
		out.append([b.def.produces, p.out])
	if p.has("in") and int(b.stock.get(b.def.consumes, 0)) > 0:
		out.append([b.def.consumes, p["in"]])
	return out


## Ändert sich dieser Wert, wird die Szene neu aufgebaut.
static func signature(b: Building, city: City) -> int:
	var work := is_working(b, city)
	return hash([work, actors(b).size() if work else 0, b.farm_stage() if FARM_WORK.has(b.type) else 0, piles(b), b.burning > 0])


static func has_scene(b: Building) -> bool:
	return SCENES.has(b.type) or FARM_WORK.has(b.type) or PILES.has(b.type) or SMOKE.has(b.type)


## Ort im Gebäude (Beschreibung für Wasserseite px) in die wirkliche Ausrichtung drehen
static func turn(p: Vector2, b: Building) -> Vector2:
	var c := Vector2(b.size, b.size) * 0.5
	return c + turn_dir(p - c, b)


static func turn_dir(v: Vector2, b: Building) -> Vector2:
	if FARM_WORK.has(b.type):
		return Vector2(v.y, v.x) if b.rot % 2 == 1 else v   # Felder werden gespiegelt
	match ["px", "ny", "nx", "py"].find(b.side) if b.side != "" else b.rot:
		1: return Vector2(v.y, -v.x)
		2: return -v
		3: return Vector2(-v.y, v.x)
	return v


## Lage eines Arbeiters zur Zeit t: Ort, Blickrichtung (Vektor), Bild (0..1 je Zyklus), Deckkraft
static func pose(a: Dictionary, t: float, phase: float) -> Dictionary:
	if a.has("path"):
		var from: Vector2 = a.path[0]
		var to: Vector2 = a.path[1]
		var length := from.distance_to(to)
		var d := fposmod(t * WALK + phase * length, length)
		return {"p": from.move_toward(to, d), "dir": from.direction_to(to), "cycle": d * FRAMES_PER_TILE / 8.0,
				"alpha": clampf(minf(d, length - d) / 0.18, 0.0, 1.0)}
	if a.has("orbit"):
		var ang := t * WALK * 0.7 / float(a.r) + phase * TAU
		return {"p": a.orbit + Vector2.from_angle(ang) * a.r, "dir": Vector2.from_angle(ang + PI * 0.5),
				"cycle": ang * float(a.r) * FRAMES_PER_TILE / 8.0, "alpha": 1.0}
	if a.has("pen"):
		# abwechselnd ein Stück laufen und stehen bleiben, immer entlang einer Achse
		var pen: Rect2 = a.pen
		var step := floori(t / 3.5 + phase * 50.0)
		var f := clampf(fposmod(t / 3.5 + phase * 50.0, 1.0) * 2.0, 0.0, 1.0)
		var from := _pen_point(pen, step, phase)
		var to := _pen_point(pen, step + 1, phase)
		return {"p": from.lerp(to, f), "dir": from.direction_to(to),
				"cycle": f * from.distance_to(to) * 2.2 if f < 1.0 else 0.0, "alpha": 1.0}
	return {"p": a.at, "dir": Vector2(Walker.DIRS[int(a.dir)]), "cycle": t * float(a.get("rate", 0.6)) + phase, "alpha": 1.0}


static func _pen_point(pen: Rect2, step: int, phase: float) -> Vector2:
	# x wechselt bei geraden, y bei ungeraden Schritten
	var ix := floori(step / 2.0)
	var iy := floori((step + 1) / 2.0)
	var seed := phase * 91.7
	return pen.position + pen.size * Vector2(fposmod(sin(ix * 12.9898 + seed) * 43758.5, 1.0), fposmod(sin(iy * 78.233 + seed) * 12543.1, 1.0))
