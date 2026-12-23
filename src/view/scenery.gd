class_name Scenery
extends Node2D
## Ein Baum, Fels oder Busch vom gemeinsamen Bild der Landschaft. Anders als bei Sprite2D steckt die Einfärbung im
## Zeichenbefehl statt in modulate: Unterschiedliche modulate-Werte würden jeden Baum zu einem eigenen Zeichenaufruf machen.

var atlas: Texture2D
var part := Rect2()                ## Ausschnitt auf dem gemeinsamen Bild, in Bildpunkten
var offset := Vector2.ZERO         ## linke obere Ecke in Bildpunkten, vor der Skalierung
var tone := Color.WHITE            ## Einfärbung; Alpha = NatureAtlas.sway_alpha
var foot := Vector2.INF            ## Fußpunkt des Stamms im Ausschnitt, nur bei Bäumen


func _draw() -> void:
	draw_texture_rect_region(atlas, Rect2(offset, part.size), part, tone)
