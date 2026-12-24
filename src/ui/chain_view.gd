class_name ChainView
extends RefCounted
## Zeigt Produktionsketten (Defs.CHAINS): als Bilderleiste im Infofenster und als Übersicht mit Mengen beim Berater.


## Liefert dieser Betrieb an den nächsten der Kette? Sonst ist er der Anfang eines weiteren Zuflusses.
static func feeds(chain: Array, i: int) -> bool:
	return i + 1 < chain.size() and Defs.building(chain[i + 1]).inputs.has(Defs.building(chain[i]).produces)


## Waren der Kette als kleine Bilder; die Ware von type ist hervorgehoben.
static func strip(chain: Array, type: String) -> HBoxContainer:
	var h := UITheme.hbox(4)
	for i in chain.size():
		var good: String = Defs.building(chain[i]).produces
		var cell := UITheme.hbox(3)
		cell.tooltip_text = "%s: %s" % [Defs.building(chain[i]).name, Defs.good_name(good)]
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.add_child(UITheme.thumb("icon_" + good, Vector2(28, 28)))
		var here: bool = chain[i] == type
		if here:
			cell.add_child(UITheme.label(Defs.good_name(good), "Value", 15))
		else:
			cell.modulate = Color(1, 1, 1, 0.75)
		h.add_child(cell)
		if i + 1 < chain.size():
			h.add_child(_link(feeds(chain, i)))
	return h


static func _link(onward: bool) -> Label:
	var l := UITheme.label("→" if onward else "+", "Value", 16)
	l.add_theme_color_override("font_color", UITheme.INK_DIM)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


## Zahlen zu einem Glied der Kette: {count, output, need, short}; need = Bedarf aller Abnehmer der Ware bei voller Arbeit
static func link_state(city: City, type: String) -> Dictionary:
	var good: String = Defs.building(type).produces
	var count := 0
	var output := 0.0
	var total := 0.0
	var need := 0.0
	for b: Building in city.buildings.values():
		if b.kind not in ["farm", "workshop"]:
			continue
		if b.type == type:
			count += 1
		var out := b.yearly_output() if b.is_active() else 0.0
		if b.def.produces == good:
			output += out
		if b.def.inputs.has(good):
			need += out / float(b.def.batch) * float(b.def.inputs[good])
	return {"count": count, "output": output, "need": need, "short": count == 0 or output < need * 0.9}


static func overview(city: City, chain: Array) -> HBoxContainer:
	var h := UITheme.hbox(10)
	for i in chain.size():
		var type: String = chain[i]
		var def := Defs.building(type)
		var s := link_state(city, type)
		var v := UITheme.vbox(0)
		v.custom_minimum_size.x = 128
		var pic := UITheme.thumb(Hud.thumb_key(type), Vector2(84, 62))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if s.count == 0:
			pic.modulate = Color(1, 1, 1, 0.4)
		v.add_child(pic)
		v.add_child(_line("%d × %s" % [s.count, def.name] if s.count > 0 else "%s fehlt" % def.name, UITheme.INK if s.count > 0 else UITheme.BAD))
		var row := UITheme.hbox(4)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UITheme.thumb("icon_" + def.produces, Vector2(24, 24)))
		row.add_child(_line("%s %d" % [Defs.good_name(def.produces), roundi(s.output)], UITheme.BAD if s.count > 0 and s.short else UITheme.INK_DIM))
		v.add_child(row)
		v.tooltip_text = "%s erzeugt %s: %d im Jahr." % [def.name, Defs.good_name(def.produces), roundi(s.output)]
		if s.need > 0.0:
			v.tooltip_text += "\nDie Abnehmer könnten %d verarbeiten." % roundi(s.need)
		v.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(v)
		if i + 1 < chain.size():
			h.add_child(_link(feeds(chain, i)))
	return h


static func _line(text: String, color: Color) -> Label:
	var l := UITheme.label(text, "", 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_color", color)
	return l
