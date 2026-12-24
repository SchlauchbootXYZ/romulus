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
##   loop  = Rennbahn [linker, rechter Wendepunkt (x), Mitte (y), Radius]
##   toss  = Ball, der reihum zwischen den Orten fliegt; Spieler mit catch = Platz in der Runde
## speed = Tempo auf Weg und Bahn, view = Ort in Blickfeldern (dreht sich nicht mit).
## Schlüssel mit „walker_“ am Anfang nehmen eine laufende Figur.

const WALK := 0.7          ## Tempo der Träger in Feldern je Sekunde
const FRAMES_PER_TILE := 9.0

const SCENES := {
	"pottery": [{"k": "potter", "at": Vector2(0.78, 1.72), "dir": 0, "rate": 0.35},
			{"k": "stirrer", "at": Vector2(1.18, 1.32), "dir": 0, "rate": 0.4},
			{"k": "porter_sack", "path": [Vector2(1.92, 1.95), Vector2(0.45, 1.95)]}],
	"oil_press": [{"k": "miller", "orbit": Vector2(1.45, 0.70), "r": 0.40},
			{"k": "porter_wine", "path": [Vector2(0.6, 1.3), Vector2(1.5, 1.75)]},
			{"k": "stirrer", "at": Vector2(0.92, 1.80), "dir": 0, "rate": 0.4}],
	"mill": [{"k": "donkey_mill", "orbit": Vector2(1.42, 0.62), "r": 0.40},
			{"k": "porter_sack", "path": [Vector2(1.95, 1.92), Vector2(0.52, 1.30)]},
			{"k": "donkey_mill", "orbit": Vector2(1.38, 1.46), "r": 0.40}],
	"bakery": [{"k": "baker", "at": Vector2(1.50, 1.06), "dir": 3, "rate": 0.35},
			{"k": "customer", "at": Vector2(0.60, 1.86), "dir": 3, "rate": 0.28},
			{"k": "porter_sack", "path": [Vector2(1.95, 1.92), Vector2(1.10, 1.30)]}],
	"weaver": [{"k": "weaver", "at": Vector2(1.52, 0.72), "dir": 3, "rate": 0.45},
			{"k": "talker_2", "at": Vector2(0.95, 1.62), "dir": 0, "rate": 0.4},
			{"k": "weaver", "at": Vector2(1.52, 1.52), "dir": 3, "rate": 0.4}],
	"fullery": [{"k": "fuller", "at": Vector2(1.36, 0.42), "dir": 0, "z": 0.10, "rate": 0.9},
			{"k": "stirrer", "at": Vector2(1.10, 1.45), "dir": 0, "rate": 0.4},
			{"k": "fuller", "at": Vector2(1.36, 0.88), "dir": 0, "z": 0.10, "rate": 0.8}],
	"charcoal_kiln": [{"k": "hoe", "at": Vector2(1.30, 1.10), "dir": 3, "rate": 0.4},
			{"k": "axe", "at": Vector2(0.36, 1.60), "dir": 0, "rate": 0.55},
			{"k": "porter_sack", "path": [Vector2(1.10, 1.30), Vector2(1.10, 1.95)]}],
	"smelter": [{"k": "stirrer", "at": Vector2(1.30, 1.06), "dir": 3, "rate": 0.5},
			{"k": "smith", "at": Vector2(0.62, 1.62), "dir": 0, "rate": 0.8, "sparks": true},
			{"k": "porter_sack", "path": [Vector2(1.95, 1.90), Vector2(1.10, 1.45)]}],
	"sheep_farm": [{"k": "sheep", "pen": Rect2(1.25, 0.30, 1.40, 0.90)}, {"k": "sheep", "pen": Rect2(1.25, 1.35, 1.40, 1.20)},
			{"k": "sheep", "pen": Rect2(0.35, 1.45, 0.80, 1.10)}, {"k": "sheep", "pen": Rect2(1.25, 1.35, 1.40, 1.20)},
			{"k": "sheep", "pen": Rect2(1.25, 0.30, 1.40, 0.90)}, {"k": "sheep", "pen": Rect2(1.25, 1.35, 1.40, 1.20)}],
	"winery": [{"k": "treader", "at": Vector2(1.52, 1.44), "dir": 1, "z": 0.17, "rate": 0.9},
			{"k": "porter_wine", "path": [Vector2(0.6, 1.3), Vector2(1.0, 1.95)]},
			{"k": "treader", "at": Vector2(1.68, 1.56), "dir": 2, "z": 0.17, "rate": 0.8}],
	"carpenter": [{"k": "sawyer", "at": Vector2(0.90, 1.58), "dir": 0, "rate": 1.1},
			{"k": "broom", "at": Vector2(1.40, 1.72), "dir": 1, "rate": 0.5},
			{"k": "porter_sack", "path": [Vector2(0.55, 1.90), Vector2(1.90, 1.90)]}],
	"smithy": [{"k": "smith", "at": Vector2(1.02, 1.62), "dir": 0, "rate": 0.95, "sparks": true},
			{"k": "porter_sack", "path": [Vector2(1.95, 1.90), Vector2(0.75, 1.90)]},
			{"k": "talker_3", "at": Vector2(1.52, 1.40), "dir": 2, "rate": 0.4}],
	"lumber_camp": [{"k": "axe", "at": Vector2(1.14, 0.98), "dir": 0, "rate": 0.6},
			{"k": "axe", "at": Vector2(0.42, 1.74), "dir": 0, "rate": 0.55},
			{"k": "sawyer", "at": Vector2(1.18, 1.78), "dir": 3, "rate": 0.9}],
	"clay_pit": [{"k": "hoe", "at": Vector2(1.55, 1.12), "dir": 2, "rate": 0.55},
			{"k": "hoe", "at": Vector2(1.02, 1.50), "dir": 3, "rate": 0.5},
			{"k": "porter_sack", "path": [Vector2(1.10, 1.85), Vector2(1.60, 1.85)]},
			{"k": "stirrer", "at": Vector2(0.45, 1.75), "dir": 0, "rate": 0.4}],
	"iron_mine": [{"k": "pickaxe", "at": Vector2(0.45, 1.45), "dir": 0, "rate": 0.6},
			{"k": "porter_sack", "path": [Vector2(1.06, 1.18), Vector2(0.95, 1.92)]},
			{"k": "pickaxe", "at": Vector2(1.55, 1.60), "dir": 3, "rate": 0.55}],
	"stone_quarry": [{"k": "mason", "at": Vector2(1.36, 1.00), "dir": 3, "rate": 0.62},
			{"k": "pickaxe", "at": Vector2(0.98, 1.62), "dir": 3, "rate": 0.55},
			{"k": "porter_sack", "path": [Vector2(1.30, 1.28), Vector2(1.94, 1.28)]}],
	"marble_quarry": [{"k": "mason", "at": Vector2(1.32, 1.02), "dir": 3, "rate": 0.6},
			{"k": "mason", "at": Vector2(0.55, 1.62), "dir": 0, "rate": 0.5},
			{"k": "talker_3", "at": Vector2(1.30, 1.75), "dir": 2, "rate": 0.4}],
	"fishing_wharf": [{"k": "fisher", "at": Vector2(1.62, 1.15), "dir": 0, "z": 0.12, "rate": 0.45},
			{"k": "porter_sack", "path": [Vector2(0.95, 1.85), Vector2(0.10, 1.85)]}],
	"warehouse": [{"k": "porter_sack", "path": [Vector2(1.5, 1.05), Vector2(1.5, 2.9)]},
			{"k": "porter_wine", "path": [Vector2(2.9, 2.32), Vector2(1.02, 2.32)]},
			{"k": "talker_0", "at": Vector2(2.42, 1.25), "dir": 1, "rate": 0.35},
			{"k": "porter_sack", "path": [Vector2(2.75, 2.92), Vector2(2.75, 1.10)]}],
	"granary": [{"k": "porter_sack", "path": [Vector2(1.5, 2.92), Vector2(1.5, 2.42)]},
			{"k": "broom", "at": Vector2(1.15, 2.72), "dir": 1, "rate": 0.5},
			{"k": "porter_sack", "path": [Vector2(2.92, 2.88), Vector2(1.72, 2.55)]}],
	"dock": [{"k": "porter_sack", "path": [Vector2(2.3, 2.65), Vector2(2.3, 0.4)], "z": 0.10},
			{"k": "porter_wine", "path": [Vector2(2.75, 0.55), Vector2(1.75, 0.55)], "z": 0.05},
			{"k": "talker_0", "at": Vector2(1.92, 1.30), "dir": 0, "z": 0.05, "rate": 0.35}],
	"market": [{"k": "customer", "at": Vector2(0.45, 1.86), "dir": 3, "rate": 0.3},
			{"k": "vendor", "at": Vector2(1.90, 0.98), "dir": 2, "rate": 0.4},
			{"k": "customer", "at": Vector2(1.62, 1.88), "dir": 3, "rate": 0.25},
			{"k": "talker_2", "at": Vector2(1.22, 1.90), "dir": 2, "rate": 0.35},
			{"k": "walker_citizen_8", "path": [Vector2(0.97, 1.98), Vector2(0.97, 1.18)], "speed": 0.45},
			{"k": "walker_citizen_1", "path": [Vector2(1.98, 1.08), Vector2(1.20, 1.08)], "speed": 0.4},
			{"k": "talker_3", "at": Vector2(0.80, 1.90), "dir": 0, "rate": 0.3}],
	"forum": [{"k": "vendor", "at": Vector2(0.55, 1.80), "dir": 0, "rate": 0.35},
			{"k": "customer", "at": Vector2(0.92, 1.80), "dir": 2, "rate": 0.28},
			{"k": "talker_0", "at": Vector2(1.28, 1.74), "dir": 0, "rate": 0.4},
			{"k": "talker_1", "at": Vector2(1.60, 1.74), "dir": 2, "rate": 0.33},
			{"k": "walker_citizen_0", "path": [Vector2(1.98, 1.93), Vector2(0.05, 1.93)], "speed": 0.4},
			{"k": "sitter_0", "at": Vector2(1.80, 1.20), "dir": 1, "rate": 0.3}],
	"pig_farm": [{"k": "pig", "pen": Rect2(1.15, 0.28, 0.95, 0.80)}, {"k": "pig", "pen": Rect2(0.28, 1.18, 0.90, 0.75)},
			{"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)}, {"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)},
			{"k": "pig", "pen": Rect2(1.15, 0.28, 0.95, 0.80)}, {"k": "pig", "pen": Rect2(1.75, 1.75, 0.90, 0.75)}],
	# --- öffentliche Gebäude
	"well": [{"k": "water_girl", "at": Vector2(0.50, 0.86), "dir": 3, "rate": 0.35}, {"k": "talker_2", "at": Vector2(0.86, 0.55), "dir": 2, "rate": 0.3}],
	"nymphaeum": [{"k": "talker_2", "at": Vector2(0.55, 1.84), "dir": 3, "rate": 0.3}, {"k": "talker_3", "at": Vector2(1.30, 1.84), "dir": 0, "rate": 0.35},
			{"k": "talker_0", "at": Vector2(1.60, 1.84), "dir": 2, "rate": 0.3}],
	"doctor": [{"k": "talker_0", "at": Vector2(0.62, 0.90), "dir": 0, "rate": 0.3}],
	"prefecture": [{"k": "guard", "at": Vector2(0.72, 0.90), "dir": 1, "rate": 0.2}],
	"engineer": [{"k": "talker_3", "at": Vector2(0.66, 0.90), "dir": 1, "rate": 0.35}],
	"school": [{"k": "lecturer", "at": Vector2(1.02, 1.48), "dir": 1, "rate": 0.3},
			{"k": "pupil", "at": Vector2(0.44, 1.71), "dir": 3, "z": 0.015, "rate": 0.4}, {"k": "pupil", "at": Vector2(0.95, 1.71), "dir": 3, "z": 0.015, "rate": 0.5},
			{"k": "pupil", "at": Vector2(1.45, 1.71), "dir": 3, "z": 0.015, "rate": 0.35}, {"k": "pupil", "at": Vector2(0.62, 1.71), "dir": 3, "z": 0.015, "rate": 0.45},
			{"k": "pupil", "at": Vector2(1.11, 1.71), "dir": 3, "z": 0.015, "rate": 0.3}, {"k": "pupil", "at": Vector2(1.62, 1.71), "dir": 3, "z": 0.015, "rate": 0.42}],
	"library": [{"k": "reader", "at": Vector2(0.62, 1.76), "dir": 0, "rate": 0.2}, {"k": "talker_1", "at": Vector2(1.02, 1.80), "dir": 0, "rate": 0.3},
			{"k": "reader", "at": Vector2(1.38, 1.80), "dir": 2, "rate": 0.25}],
	"baths": [{"k": "swimmer", "at": Vector2(0.78, 2.44), "dir": 0, "z": 0.055, "rate": 0.5}, {"k": "bather", "at": Vector2(1.18, 2.24), "dir": 1, "z": 0.02, "rate": 0.4},
			{"k": "swimmer", "path": [Vector2(1.05, 2.62), Vector2(1.80, 2.62)], "z": 0.055, "speed": 0.16}, {"k": "talker_0", "at": Vector2(2.24, 2.42), "dir": 1, "rate": 0.3},
			{"k": "swimmer", "at": Vector2(1.62, 2.42), "dir": 2, "z": 0.055, "rate": 0.4}, {"k": "talker_3", "at": Vector2(2.24, 2.74), "dir": 3, "rate": 0.35},
			{"k": "bather", "at": Vector2(0.44, 2.58), "dir": 0, "z": 0.02, "rate": 0.35}],
	"senate": [{"k": "guard", "at": Vector2(0.62, 3.86), "dir": 1, "rate": 0.20}, {"k": "guard", "at": Vector2(3.40, 3.86), "dir": 1, "rate": 0.22},
			{"k": "talker_0", "at": Vector2(1.30, 3.86), "dir": 0, "rate": 0.40}, {"k": "talker_1", "at": Vector2(1.62, 3.86), "dir": 2, "rate": 0.33},
			{"k": "walker_citizen_0", "path": [Vector2(3.95, 3.92), Vector2(0.05, 3.92)], "speed": 0.40}, {"k": "reader", "at": Vector2(2.55, 3.86), "dir": 0, "rate": 0.20},
			{"k": "talker_3", "at": Vector2(2.86, 3.88), "dir": 2, "rate": 0.35}],
	# --- Spiele und Sport
	"theater": [{"k": "performer_0", "at": Vector2(2.22, 2.46), "dir": 2, "z": 0.04, "rate": 0.45}, {"k": "performer_1", "at": Vector2(2.50, 2.14), "dir": 3, "z": 0.04, "rate": 0.38},
			{"k": "musician", "at": Vector2(2.62, 2.58), "dir": 3, "z": 0.04, "rate": 0.5}],
	"amphitheater": [{"k": "duel_0", "at": Vector2(1.52, 1.86), "dir": 0, "z": 0.10, "rate": 0.65, "view": true}, {"k": "duel_1", "at": Vector2(1.86, 1.52), "dir": 1, "z": 0.10, "rate": 0.55, "view": true}],
	"ball_court": [{"k": "ballplayer_0", "at": Vector2(0.52, 0.82), "dir": 0, "catch": 0}, {"k": "ballplayer_1", "at": Vector2(1.58, 0.98), "dir": 2, "catch": 1},
			{"k": "ballplayer_0", "at": Vector2(0.98, 1.62), "dir": 3, "catch": 2}, {"k": "ball", "toss": [Vector2(0.62, 0.84), Vector2(1.48, 0.98), Vector2(0.98, 1.52)]},
			{"k": "sitter_1", "at": Vector2(0.55, 0.26), "dir": 1, "rate": 0.4}, {"k": "talker_3", "at": Vector2(1.72, 1.94), "dir": 3, "rate": 0.4}],
	"palaestra": [{"k": "wrestlers", "at": Vector2(1.36, 1.36), "dir": 0, "rate": 0.4}, {"k": "weights", "at": Vector2(1.20, 2.42), "dir": 0, "rate": 0.35},
			{"k": "talker_0", "at": Vector2(1.98, 1.52), "dir": 2, "rate": 0.4}, {"k": "runner_2", "path": [Vector2(1.05, 0.94), Vector2(2.66, 0.94)], "speed": 1.2},
			{"k": "javelin", "at": Vector2(2.10, 2.35), "dir": 0, "rate": 0.3}, {"k": "sitter_0", "at": Vector2(2.40, 0.44), "dir": 1, "rate": 0.3},
			{"k": "weights", "at": Vector2(1.55, 2.68), "dir": 3, "rate": 0.4}],
	"stadium": [{"k": "runner_0", "loop": [1.22, 2.02, 2.0, 0.80], "speed": 1.15}, {"k": "runner_1", "loop": [1.22, 2.02, 2.0, 0.95], "speed": 1.15},
			{"k": "discus", "at": Vector2(1.30, 2.0), "dir": 0, "rate": 0.4}, {"k": "runner_2", "loop": [1.22, 2.02, 2.0, 1.08], "speed": 1.15},
			{"k": "javelin", "at": Vector2(1.92, 1.72), "dir": 0, "rate": 0.35}, {"k": "talker_0", "at": Vector2(1.85, 2.35), "dir": 2, "rate": 0.4}],
	"circus": [{"k": "chariot_red", "loop": [1.72, 3.02, 1.95, 0.52], "speed": 1.7}, {"k": "chariot_white", "loop": [1.72, 3.02, 1.95, 0.67], "speed": 1.7},
			{"k": "chariot_green", "loop": [1.72, 3.02, 1.95, 0.81], "speed": 1.7}, {"k": "chariot_blue", "loop": [1.72, 3.02, 1.95, 0.95], "speed": 1.7},
			{"k": "customer", "at": Vector2(0.92, 4.78), "dir": 3, "rate": 0.3}, {"k": "talker_0", "at": Vector2(1.86, 4.72), "dir": 0, "rate": 0.4},
			{"k": "talker_3", "at": Vector2(2.18, 4.78), "dir": 2, "rate": 0.35}, {"k": "customer", "at": Vector2(3.62, 4.80), "dir": 3, "rate": 0.27},
			{"k": "walker_citizen_5", "path": [Vector2(4.95, 4.92), Vector2(0.05, 4.92)], "speed": 0.5}, {"k": "walker_child_0", "path": [Vector2(0.10, 4.05), Vector2(4.20, 4.05)], "speed": 0.9},
			{"k": "vendor", "at": Vector2(1.45, 4.30), "dir": 1, "rate": 0.4}, {"k": "talker_2", "at": Vector2(4.05, 4.74), "dir": 0, "rate": 0.3}],
	# --- Gärten und Denkmäler
	"park": [{"k": "sitter_0", "at": Vector2(1.25, 2.24), "dir": 1, "rate": 0.3}, {"k": "walker_citizen_2", "path": [Vector2(0.60, 2.44), Vector2(2.05, 2.34)], "speed": 0.35},
			{"k": "walker_child_1", "path": [Vector2(0.86, 2.20), Vector2(0.94, 1.25)], "speed": 0.8}, {"k": "talker_2", "at": Vector2(2.56, 2.14), "dir": 2, "rate": 0.3}],
	"rose_garden": [{"k": "sitter_1", "at": Vector2(0.50, 1.31), "dir": 1, "rate": 0.3}, {"k": "talker_1", "at": Vector2(1.02, 1.72), "dir": 3, "rate": 0.25}],
	"sacred_grove": [{"k": "worshipper", "at": Vector2(1.98, 3.02), "dir": 3, "rate": 0.25}, {"k": "worshipper", "at": Vector2(2.14, 3.36), "dir": 3, "rate": 0.22}],
	"statue_large": [{"k": "talker_0", "at": Vector2(0.62, 1.66), "dir": 0, "rate": 0.35}, {"k": "talker_2", "at": Vector2(0.94, 1.66), "dir": 2, "rate": 0.3}],
	# --- Prachtbauten und Hafen
	"palace": [{"k": "guard", "at": Vector2(2.42, 3.08), "dir": 1, "rate": 0.20}, {"k": "guard", "at": Vector2(3.58, 3.08), "dir": 1, "rate": 0.22},
			{"k": "talker_0", "at": Vector2(2.40, 4.95), "dir": 0, "rate": 0.40}, {"k": "talker_1", "at": Vector2(2.72, 4.95), "dir": 2, "rate": 0.33},
			{"k": "walker_citizen_0", "path": [Vector2(3.00, 5.95), Vector2(3.00, 4.90)], "speed": 0.40}, {"k": "walker_citizen_3", "path": [Vector2(2.45, 3.30), Vector2(2.45, 4.80)], "speed": 0.35},
			{"k": "guard", "at": Vector2(2.35, 5.72), "dir": 1, "rate": 0.20}, {"k": "guard", "at": Vector2(3.65, 5.72), "dir": 1, "rate": 0.20},
			{"k": "reader", "at": Vector2(3.55, 4.92), "dir": 2, "rate": 0.20}],
	"basilica": [{"k": "talker_0", "at": Vector2(1.10, 3.80), "dir": 0, "rate": 0.40}, {"k": "talker_1", "at": Vector2(1.42, 3.80), "dir": 2, "rate": 0.33},
			{"k": "vendor", "at": Vector2(2.62, 3.82), "dir": 1, "rate": 0.35}, {"k": "customer", "at": Vector2(2.95, 3.86), "dir": 2, "rate": 0.30},
			{"k": "walker_citizen_5", "path": [Vector2(3.95, 3.95), Vector2(0.05, 3.95)], "speed": 0.50}, {"k": "reader", "at": Vector2(3.80, 3.40), "dir": 1, "rate": 0.20}],
	"rotunda": [{"k": "worshipper", "at": Vector2(1.62, 3.66), "dir": 3, "rate": 0.25}, {"k": "worshipper", "at": Vector2(2.36, 3.70), "dir": 3, "rate": 0.21},
			{"k": "talker_2", "at": Vector2(0.40, 3.66), "dir": 0, "rate": 0.30}, {"k": "talker_1", "at": Vector2(0.72, 3.66), "dir": 2, "rate": 0.30},
			{"k": "walker_citizen_3", "path": [Vector2(3.95, 3.88), Vector2(0.05, 3.88)], "speed": 0.40}],
	"residence": [{"k": "guard", "at": Vector2(1.55, 3.62), "dir": 1, "rate": 0.20}, {"k": "guard", "at": Vector2(2.45, 3.62), "dir": 1, "rate": 0.22},
			{"k": "talker_0", "at": Vector2(1.82, 3.76), "dir": 0, "rate": 0.40}, {"k": "talker_3", "at": Vector2(2.14, 3.76), "dir": 2, "rate": 0.35}],
	"temple_precinct": [{"k": "offering", "at": Vector2(3.00, 5.08), "dir": 3, "rate": 0.25}, {"k": "worshipper", "at": Vector2(2.45, 5.02), "dir": 3, "rate": 0.25},
			{"k": "worshipper", "at": Vector2(3.52, 5.04), "dir": 3, "rate": 0.21}, {"k": "talker_2", "at": Vector2(1.45, 5.15), "dir": 0, "rate": 0.30},
			{"k": "talker_0", "at": Vector2(1.78, 5.15), "dir": 2, "rate": 0.30}, {"k": "walker_citizen_2", "path": [Vector2(4.95, 1.00), Vector2(4.95, 5.20)], "speed": 0.35},
			{"k": "walker_citizen_3", "path": [Vector2(3.00, 5.98), Vector2(3.00, 5.25)], "speed": 0.35}, {"k": "sitter_1", "at": Vector2(4.55, 5.20), "dir": 2, "rate": 0.30}],
	"triumphal_arch": [{"k": "talker_0", "at": Vector2(0.55, 2.72), "dir": 0, "rate": 0.35}, {"k": "talker_3", "at": Vector2(0.87, 2.72), "dir": 2, "rate": 0.30},
			{"k": "guard", "at": Vector2(2.35, 2.62), "dir": 1, "rate": 0.20}],
	"victory_column": [{"k": "talker_1", "at": Vector2(0.62, 1.82), "dir": 0, "rate": 0.35}, {"k": "talker_2", "at": Vector2(0.94, 1.82), "dir": 2, "rate": 0.30}],
	"colossus": [{"k": "talker_0", "at": Vector2(0.70, 2.78), "dir": 0, "rate": 0.35}, {"k": "talker_2", "at": Vector2(1.02, 2.78), "dir": 2, "rate": 0.30},
			{"k": "customer", "at": Vector2(2.30, 2.80), "dir": 3, "rate": 0.25}],
	"customs": [{"k": "talker_1", "at": Vector2(1.62, 1.78), "dir": 0, "rate": 0.33}, {"k": "talker_3", "at": Vector2(1.40, 1.42), "dir": 0, "rate": 0.35},
			{"k": "porter_sack", "path": [Vector2(1.98, 1.92), Vector2(0.90, 1.62)], "speed": 0.60}, {"k": "guard", "at": Vector2(0.24, 1.42), "dir": 1, "rate": 0.20}],
	"emporium": [{"k": "porter_sack", "path": [Vector2(2.92, 2.40), Vector2(2.06, 1.15)], "speed": 0.60}, {"k": "porter_wine", "path": [Vector2(2.40, 2.92), Vector2(1.85, 2.40)], "speed": 0.60},
			{"k": "talker_3", "at": Vector2(2.42, 0.55), "dir": 0, "rate": 0.35}, {"k": "porter_sack", "path": [Vector2(2.90, 1.45), Vector2(2.90, 0.10)], "speed": 0.60}],
	"shipyard": [{"k": "sawyer", "at": Vector2(1.90, 2.72), "dir": 2, "rate": 1.10}, {"k": "smith", "at": Vector2(0.48, 2.32), "dir": 0, "rate": 0.90},
			{"k": "axe", "at": Vector2(0.52, 0.94), "dir": 1, "rate": 0.60}, {"k": "talker_3", "at": Vector2(2.06, 0.60), "dir": 2, "rate": 0.35},
			{"k": "porter_sack", "path": [Vector2(0.12, 2.48), Vector2(1.95, 2.40)], "speed": 0.60}, {"k": "sawyer", "at": Vector2(1.02, 2.20), "dir": 3, "z": 0.38, "rate": 1.00},
			{"k": "smith", "at": Vector2(1.65, 2.20), "dir": 3, "z": 0.38, "rate": 0.80}],
	"jetty": [{"k": "fisher", "at": Vector2(1.72, 1.02), "dir": 0, "z": 0.13, "rate": 0.45}, {"k": "sitter_0", "at": Vector2(0.36, 1.20), "dir": 0, "rate": 0.30},
			{"k": "porter_sack", "path": [Vector2(0.10, 1.02), Vector2(1.30, 1.02)], "z": 0.10, "speed": 0.50}],
	"promenade": [{"k": "walker_citizen_2", "path": [Vector2(0.62, 1.98), Vector2(0.62, 0.02)], "z": 0.10, "speed": 0.35}, {"k": "talker_0", "at": Vector2(1.02, 0.96), "dir": 0, "z": 0.10, "rate": 0.30},
			{"k": "talker_2", "at": Vector2(1.30, 0.96), "dir": 2, "z": 0.10, "rate": 0.30}, {"k": "walker_child_0", "path": [Vector2(0.95, 0.02), Vector2(0.95, 1.98)], "z": 0.10, "speed": 0.90}],
	"naval_harbour": [{"k": "guard", "at": Vector2(2.88, 2.90), "dir": 0, "rate": 0.20}, {"k": "guard", "at": Vector2(3.08, 0.28), "dir": 0, "z": 0.08, "rate": 0.20},
			{"k": "porter_sack", "path": [Vector2(3.05, 3.80), Vector2(3.05, 0.40)], "z": 0.08, "speed": 0.60}, {"k": "talker_3", "at": Vector2(1.95, 3.90), "dir": 0, "rate": 0.35},
			{"k": "talker_0", "at": Vector2(2.25, 3.90), "dir": 2, "rate": 0.30}, {"k": "walker_soldier", "path": [Vector2(0.10, 3.92), Vector2(2.90, 3.92)], "speed": 0.50}],
	"lighthouse": [{"k": "guard", "at": Vector2(0.30, 2.72), "dir": 1, "rate": 0.20}, {"k": "porter_sack", "path": [Vector2(2.40, 2.72), Vector2(2.40, 0.30)], "z": 0.16, "speed": 0.60},
			{"k": "talker_3", "at": Vector2(2.60, 1.50), "dir": 2, "z": 0.16, "rate": 0.35}],
}
## Vor allen Tempeln: ein Opfer am Altar und Betende auf den Stufen
const TEMPLE := [{"k": "offering", "at": Vector2(1.0, 1.70), "dir": 1, "z": 0.17, "rate": 0.25}, {"k": "worshipper", "at": Vector2(0.52, 1.92), "dir": 3, "rate": 0.25},
		{"k": "worshipper", "at": Vector2(1.44, 1.92), "dir": 3, "rate": 0.21}, {"k": "talker_2", "at": Vector2(1.82, 1.30), "dir": 1, "rate": 0.3}]

## Bauteile, hinter denen Menschen verschwinden: x0, y0, x1, y1, Höhe
const SOLIDS := {
	"school": [[0.1, 0.1, 1.9, 1.42, 0.8]], "library": [[0.15, 0.15, 1.85, 1.4, 1.1]], "baths": [[0.1, 0.1, 2.3, 2.0, 1.1], [2.45, 0.2, 3.0, 2.9, 0.6]], "temple": [[0.3, 0.1, 1.7, 1.75, 1.25]],
	"forum": [[0.1, 0.1, 1.6, 1.55, 0.9]], "senate": [[0.7, 0.3, 3.3, 3.2, 2.0], [0.16, 0.3, 0.7, 3.55, 0.9], [3.3, 0.3, 3.84, 3.55, 0.9]], "prefecture": [[0.1, 0.1, 0.8, 0.8, 0.7]], "engineer": [[0.1, 0.1, 0.8, 0.8, 0.7]],
	"doctor": [[0.1, 0.1, 0.8, 0.75, 0.7]], "nymphaeum": [[0.1, 0.1, 1.9, 0.75, 1.3], [0.14, 0.92, 1.86, 1.62, 0.22]], "well": [[0.2, 0.32, 0.8, 0.68, 0.75]],
	"theater": [[0.08, 1.0, 0.4, 2.6, 0.95], [1.0, 0.08, 2.6, 0.4, 0.95], [0.35, 0.35, 1.0, 1.0, 0.95]],
	"palaestra": [[0.06, 0.06, 2.94, 0.56, 0.62], [0.06, 0.06, 0.56, 2.94, 0.62]], "statue_large": [[0.55, 0.65, 1.45, 1.35, 1.1]],
	"circus": [[0.45, 3.6, 3.1, 3.8, 0.57], [3.1, 3.2, 3.9, 3.7, 0.57], [0.1, 0.7, 0.45, 3.2, 0.47], [3.9, 0.9, 4.86, 3.0, 0.57]],
	"palace": [[0.3, 0.3, 5.7, 2.45, 1.8], [0.25, 2.25, 1.95, 5.5, 1.1], [4.05, 2.25, 5.75, 5.5, 1.1]], "basilica": [[0.3, 0.3, 3.7, 3.4, 1.8]], "rotunda": [[0.45, 0.25, 3.55, 3.0, 1.9]],
	"residence": [[0.2, 0.2, 3.8, 1.1, 1.0], [0.2, 1.1, 1.05, 3.2, 0.9], [2.95, 1.1, 3.8, 3.2, 0.9], [0.32, 0.18, 1.12, 0.98, 1.9]], "temple_precinct": [[1.8, 0.8, 4.2, 4.1, 1.9], [0.15, 0.15, 5.85, 0.72, 0.9], [0.15, 0.72, 0.7, 5.55, 0.9], [5.3, 0.72, 5.85, 5.55, 0.9]],
	"customs": [[0.18, 0.18, 1.62, 1.12, 1.2]], "emporium": [[0.14, 0.14, 1.98, 2.18, 1.15]], "shipyard": [[0.1, 0.12, 1.95, 0.82, 0.8]], "lighthouse": [[0.55, 0.55, 1.75, 1.75, 2.9]],
	"naval_harbour": [[0.18, 0.14, 2.68, 2.72, 1.0], [0.2, 2.95, 1.75, 3.8, 1.0], [2.1, 3.06, 2.8, 3.76, 1.7]], "colossus": [[0.8, 0.8, 2.2, 2.2, 2.5]], "triumphal_arch": [[0.4, 0.9, 2.6, 2.1, 1.9]], "victory_column": [[0.6, 0.6, 1.4, 1.4, 1.8]],
	"park": [[0.25, 0.25, 0.8, 0.85, 1.0]], "sacred_grove": [[1.2, 1.1, 2.7, 2.6, 1.3]],
}
## Hier laufen Figuren quer durchs ganze Grundstück; sie sortieren sich untereinander statt nach Bildstreifen.
const OPEN := ["circus"]
const CROWD_RATE := 1.8     ## Bilder je Sekunde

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
	"clay_pit": {"out": Vector2(1.62, 1.68)}, "iron_mine": {"out": Vector2(0.42, 1.80)}, "stone_quarry": {"out": Vector2(1.72, 1.02)}, "marble_quarry": {"out": Vector2(1.34, 1.66)},
	"fishing_wharf": {"out": Vector2(0.50, 1.10)}, "pig_farm": {"out": Vector2(1.22, 2.72)},
	"mill": {"in": Vector2(0.40, 1.42), "out": Vector2(0.80, 1.75)}, "bakery": {"in": Vector2(1.72, 1.70), "out": Vector2(1.10, 1.70)},
	"weaver": {"in": Vector2(0.36, 1.45), "out": Vector2(0.60, 1.80)}, "fullery": {"in": Vector2(0.36, 1.45), "out": Vector2(0.62, 1.80)},
	"charcoal_kiln": {"in": Vector2(1.70, 1.42), "out": Vector2(1.66, 1.80)}, "smelter": {"in": [Vector2(0.30, 1.36), Vector2(0.36, 1.82)], "out": Vector2(1.66, 1.62)},
	"sheep_farm": {"out": Vector2(0.72, 0.98)},
	"farm_wheat": {"out": Vector2(0.72, 0.93)}, "farm_vegetables": {"out": Vector2(0.72, 0.93)},
	"farm_vines": {"out": Vector2(0.72, 0.93)}, "farm_olives": {"out": Vector2(0.72, 0.93)},
}
## Plätze für die größten Bestände eines Lagers
const STORE_SPOTS := {
	"emporium": [Vector2(2.42, 1.92), Vector2(2.72, 1.42), Vector2(2.35, 2.35), Vector2(2.68, 2.18)],
	"warehouse": [Vector2(1.22, 1.35), Vector2(1.80, 1.35), Vector2(1.22, 1.80), Vector2(1.80, 1.80), Vector2(2.05, 2.68), Vector2(2.58, 2.68)],
	"granary": [Vector2(0.42, 2.68), Vector2(0.95, 2.68), Vector2(2.05, 2.68), Vector2(2.58, 2.68)],
}

## Rauch und Dampf: Ort, Höhe, Stärke, Dampf statt Rauch
const SMOKE := {
	"pottery": [Vector2(1.45, 0.55), 0.55, 1.0, false], "smithy": [Vector2(0.95, 0.40), 1.18, 1.0, false],
	"bakery": [Vector2(1.45, 0.50), 0.62, 0.7, false], "smelter": [Vector2(1.42, 0.55), 0.92, 1.2, false], "charcoal_kiln": [Vector2(0.62, 0.62), 0.52, 1.0, false],
	"baths": [Vector2(2.25, 0.35), 1.15, 0.8, false],
}
const STEAM := {"baths": [Vector2(1.2, 2.52), 0.06]}


## Läuft in diesem Gebäude gerade die Arbeit?
static func is_working(b: Building, city: City) -> bool:
	if b.kind in ["decoration", "waterworks"]:
		return b.burning == 0 and city.population >= 40
	if not b.is_active() or not city.has_access(b):
		return false
	if b.type == "circus" and b.efficiency() < 0.25:
		return false   # ohne Mannschaft kein Rennen
	match b.kind:
		"workshop":
			return b.progress > 0.0 or b.lacking_input() == ""
		"farm":
			return int(b.stock.get(b.def.produces, 0)) < Defs.CART_LOAD * 2
		"storage":
			return b.stock_total() > 0
	return true


static func actors(b: Building) -> Array:
	var list: Array = SCENES.get(b.type, TEMPLE if b.type.begins_with("temple_") else [])
	if FARM_WORK.has(b.type):
		list = FARM_WORK[b.type].get(b.farm_stage(), [])
	if b.type in ["pig_farm", "sheep_farm", "ball_court"]:
		return list
	return list.slice(0, ceili(list.size() * clampf(b.efficiency(), 0.0, 1.0)))


## Versatz im Bewegungszyklus, damit nicht alle im Gleichtakt arbeiten; n = Platz in actors()
static func phase(b: Building, n: int) -> float:
	return fmod(b.id * 0.37 + n * 0.29, 1.0)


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
	if p.has("in"):
		var spots: Array = p["in"] if p["in"] is Array else [p["in"]]
		var inputs: Array = b.def.inputs.keys()
		for i in inputs.size():
			if int(b.stock.get(inputs[i], 0)) > 0:
				out.append([inputs[i], spots[i]])
	return out


## Ändert sich dieser Wert, wird die Szene neu aufgebaut.
static func signature(b: Building, city: City) -> int:
	var work := is_working(b, city)
	return hash([work, actors(b).size() if work else 0, b.farm_stage() if FARM_WORK.has(b.type) else 0, piles(b), b.burning > 0])


static func has_scene(b: Building) -> bool:
	return SCENES.has(b.type) or b.type.begins_with("temple_") or FARM_WORK.has(b.type) or PILES.has(b.type) or SMOKE.has(b.type)


## Ort im Gebäude (Beschreibung für Ausrichtung 0 oder Wasserseite px) in Blickfelder drehen
static func turn(p: Vector2, b: Building) -> Vector2:
	var c := Vector2(b.size, b.size) * 0.5
	return c + turn_dir(p - c, b)


static func turn_dir(v: Vector2, b: Building) -> Vector2:
	match b.shown_turn(Defs.view_turn) if Building.turns(b.type) > 1 or b.side != "" else 0:
		1: return Vector2(v.y, -v.x)
		2: return -v
		3: return Vector2(-v.y, v.x)
	return v


## Sprite-Schlüssel einer Figur
static func sprite_of(a: Dictionary) -> String:
	return a.k if a.k.begins_with("walker_") else "worker_" + a.k


## Publikum auf den Rängen in der aktuellen Blickrichtung, sonst ""
static func crowd_key(b: Building) -> String:
	var key := b.type + "_crowd" + Building.turn_suffix(b.shown_turn(Defs.view_turn))
	return key if Sprites.has(key) else ""


## SOLIDS eines Gebäudes, gedreht in Blickfelder: [[Rect2, Höhe], …]
static func solids(b: Building) -> Array:
	var out := []
	for s: Array in SOLIDS.get("temple" if b.type.begins_with("temple_") else b.type, []):
		var p := turn(Vector2(s[0], s[1]), b)
		out.append([Rect2(p, turn(Vector2(s[2], s[3]), b) - p).abs(), s[4]])
	return out


## Verdeckt eines der Bauteile einen Menschen, der bei p auf Höhe z steht? Geprüft wird der Oberkörper
## entlang des Blickstrahls zur Kamera: je Feld nach vorn (x und y) steigt er um 0,816 Felder.
static func hidden(p: Vector2, z: float, boxes: Array) -> bool:
	for s: Array in boxes:
		var r: Rect2 = s[0]
		var t0 := maxf(0.0, maxf(r.position.x - p.x, r.position.y - p.y))
		var t1 := minf(r.end.x - p.x, r.end.y - p.y)
		if t0 < t1 and z + 0.25 + t0 * 0.816 < float(s[1]):
			return true
	return false


## Lage eines Arbeiters zur Zeit t: Ort, Blickrichtung (Vektor), Bild (0..1 je Zyklus), Deckkraft
static func pose(a: Dictionary, t: float, phase: float) -> Dictionary:
	if a.has("path"):
		var from: Vector2 = a.path[0]
		var to: Vector2 = a.path[1]
		var length := from.distance_to(to)
		var d := fposmod(t * float(a.get("speed", WALK)) + phase * length, length)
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
	if a.has("loop"):
		return _loop_pose(a, t, phase)
	if a.has("toss"):
		# ein Drittel jedes Taktes hält der Fänger den Ball, dann fliegt er im Bogen zum nächsten
		var beat := t / TOSS_BEAT
		var from: Vector2 = a.toss[int(beat) % a.toss.size()]
		var to: Vector2 = a.toss[(int(beat) + 1) % a.toss.size()]
		var f := clampf((fposmod(beat, 1.0) - 0.4) / 0.6, 0.0, 1.0)
		return {"p": from.lerp(to, f), "dir": Vector2.RIGHT, "cycle": f * 0.99, "alpha": 1.0, "z": 0.30 + 0.12 * sin(minf(fposmod(beat, 1.0) / 0.4, 1.0) * PI * 0.5) * (1.0 - f) + 1.9 * f * (1.0 - f)}
	if a.has("catch"):
		var c := fposmod(t / TOSS_BEAT - float(a.catch), 3.0)
		return {"p": a.at, "dir": Vector2(Walker.DIRS[int(a.dir)]), "cycle": minf(c, 0.98), "alpha": 1.0}
	return {"p": a.at, "dir": Vector2(Walker.DIRS[int(a.dir)]), "cycle": t * float(a.get("rate", 0.6)) + phase, "alpha": 1.0}


const TOSS_BEAT := 1.3     ## Sekunden je Wurf


## Runde um die Bahn gegen den Uhrzeigersinn. Alle Läufer teilen dieselbe Bahnlänge, damit sie beisammenbleiben;
## langsame Schwankungen lassen sie einander überholen.
static func _loop_pose(a: Dictionary, t: float, phase: float) -> Dictionary:
	var x0: float = a.loop[0]
	var x1: float = a.loop[1]
	var cy: float = a.loop[2]
	var r: float = a.loop[3]
	var straight := x1 - x0
	var arc := PI * 0.75
	var total := 2.0 * (straight + arc)
	var run := t * float(a.speed) + phase * 0.9 + 0.42 * sin(t * 0.31 + phase * 40.0) + 0.25 * sin(t * 0.83 + phase * 90.0)
	var d := fposmod(run, total)
	var p: Vector2
	var dir: Vector2
	var out: Vector2             # Versatz von der Mittellinie, bestimmt die Reihenfolge beim Zeichnen
	if d < straight:
		p = Vector2(x0 + d, cy + r)
		dir = Vector2.RIGHT
		out = Vector2(0, r)
	elif d < straight + arc:
		var w := PI * 0.5 - (d - straight) / arc * PI
		out = Vector2.from_angle(w) * r
		p = Vector2(x1, cy) + out
		dir = Vector2(out.y, -out.x).normalized()
	elif d < 2.0 * straight + arc:
		p = Vector2(x1 - (d - straight - arc), cy - r)
		dir = Vector2.LEFT
		out = Vector2(0, -r)
	else:
		var w := -PI * 0.5 - (d - 2.0 * straight - arc) / arc * PI
		out = Vector2.from_angle(w) * r
		p = Vector2(x0, cy) + out
		dir = Vector2(out.y, -out.x).normalized()
	return {"p": p, "dir": dir, "cycle": run * 1.5, "alpha": 1.0, "out": out}


static func _pen_point(pen: Rect2, step: int, phase: float) -> Vector2:
	# x wechselt bei geraden, y bei ungeraden Schritten
	var ix := floori(step / 2.0)
	var iy := floori((step + 1) / 2.0)
	var seed := phase * 91.7
	return pen.position + pen.size * Vector2(fposmod(sin(ix * 12.9898 + seed) * 43758.5, 1.0), fposmod(sin(iy * 78.233 + seed) * 12543.1, 1.0))
