class_name Roles
extends RefCounted
## Wer ist das? Rolle, Name und Beschäftigung der Figuren für den Hinweis beim Anklicken.

const MEN := ["Marcus", "Gaius", "Lucius", "Titus", "Quintus", "Publius", "Aulus", "Sextus", "Decimus", "Gnaeus"]
const CLANS := ["Valeri", "Corneli", "Aemili", "Fabi", "Claudi", "Flavi", "Livi", "Sergi", "Tulli", "Horati", "Papiri", "Marci", "Iuni", "Octavi"]
const SECOND := ["Prima", "Secunda", "Tertia", "Maior", "Minor"]

## Bild -> [Rolle, Beschäftigung, Frau?]
const PEOPLE := {
	# Dienste und Fuhrwerke
	"walker_immigrant": ["Einwanderer", "Zieht mit Sack und Pack in die Stadt."],
	"walker_emigrant": ["Auswanderer", "Verlässt die Stadt, weil es hier an etwas fehlt."],
	"walker_water_carrier": ["Wasserträgerin", "Bringt Wasser vom Brunnen zu den Häusern.", true],
	"walker_market_lady": ["Marktfrau", "Versorgt die Häuser an ihrem Weg mit Nahrung und Waren.", true],
	"walker_market_buyer": ["Einkäuferin", "Holt Vorräte für den Markt.", true],
	"walker_priest": ["Priester", "Trägt den Segen der Götter von Haus zu Haus."],
	"walker_doctor": ["Medicus", "Behandelt die Kranken in der Nachbarschaft."],
	"walker_bath_attendant": ["Bademeister", "Lädt die Nachbarschaft in die Thermen ein."],
	"walker_teacher": ["Lehrer", "Unterrichtet die Kinder der Umgebung."],
	"walker_librarian": ["Bibliothekar", "Bringt Schriftrollen unter die Leute."],
	"walker_actor": ["Schauspieler", "Wirbt für das nächste Stück im Theater."],
	"walker_gladiator": ["Gladiator", "Zeigt sich dem Volk vor dem nächsten Kampf."],
	"walker_athlete": ["Athlet", "Ist auf dem Weg vom Training und macht Lust auf Sport."],
	"walker_charioteer": ["Wagenlenker", "Der Liebling der Rennbahn grüßt seine Anhänger."],
	"walker_tax_collector": ["Steuereintreiber", "Treibt die Steuern der Häuser an seinem Weg ein."],
	"walker_prefect": ["Vigil", "Hält Ausschau nach Feuer und löscht Brände."],
	"walker_engineer": ["Baumeister", "Prüft Gebäude und bessert Schäden aus."],
	"walker_caravan": ["Händler mit Esel", "Reist mit seiner Karawane durchs Land."],
	"walker_caravan_camel": ["Händler mit Kamel", "Reist mit seiner Karawane durchs Land."],
	"walker_ship": ["Handelsschiff", "Läuft Häfen an der ganzen Küste an."],
	"walker_ship_corbita": ["Kornfrachter", "Zweimaster für die lange Fahrt mit schwerer Ladung."],
	"walker_ship_liburna": ["Liburne der Flotte", "Patrouilliert vor der Stadt und hält Piraten fern."],
	"walker_boat_row": ["Ruderboot", "Ein Paar lässt sich gemächlich übers Wasser rudern."],
	"walker_boat_fisher": ["Fischerboot", "Einer rudert, der andere holt das Netz ein."],
	"walker_boat_sail": ["Lustsegler", "Nutzt den Wind für einen Ausflug."],
	"walker_boat_barge": ["Lastkahn", "Wird mit der Stange durchs flache Wasser gestakt."],
	"walker_cart": ["Fuhrmann", "Ist mit leerem Karren auf dem Heimweg."],
	# Passanten
	"walker_citizen_0": ["Patrizier", "Geht in seiner Toga gemessenen Schrittes spazieren."],
	"walker_citizen_1": ["Handwerker", "Ist zwischen Werkstatt und Zuhause unterwegs."],
	"walker_citizen_2": ["Bürgerin", "Besucht eine Freundin im Nachbarviertel.", true],
	"walker_citizen_3": ["Matrona", "Kehrt mit bedecktem Haupt vom Tempel zurück.", true],
	"walker_citizen_4": ["Landarbeiter", "Kommt mit seinem Werkzeug vom Feld."],
	"walker_citizen_5": ["Ladenbesitzer", "Schaut, was die Konkurrenz verlangt."],
	"walker_citizen_6": ["Weberin", "Bringt fertige Stoffe zu ihren Kunden.", true],
	"walker_citizen_7": ["Philosoph", "Denkt im Gehen, denn im Sitzen schläft er ein."],
	"walker_citizen_8": ["Lastträger", "Trägt einen Korb frischer Ware nach Hause."],
	"walker_soldier": ["Legionär", "Ist auf Streife und sorgt für Ordnung."],
	"walker_child_0": ["Kind", "Spielt Fangen quer durch die Straßen."],
	"walker_child_1": ["Kind", "Ist wieder einmal zu spät zum Unterricht."],
	"walker_child_2": ["Kind", "Sucht ihre entlaufene Katze.", true],
	"walker_dog": ["Straßenhund", "Weiß genau, wo der Fleischer wohnt."],
	# Arbeiter und Besucher
	"worker_potter": ["Töpfer", "Dreht Krüge auf der Scheibe."],
	"worker_stirrer": ["Gehilfe", "Rührt die Masse im Bottich."],
	"worker_miller": ["Mühlenarbeiter", "Hält den Mahlstein in Bewegung."],
	"worker_treader": ["Traubentreter", "Stampft die Trauben zu Most."],
	"worker_sawyer": ["Zimmermann", "Sägt Balken und Bretter zu."],
	"worker_broom": ["Straßenfeger", "Hält den Boden sauber."],
	"worker_smith": ["Schmied", "Schlägt glühendes Eisen in Form."],
	"worker_axe": ["Holzfäller", "Schlägt Bauholz für die Stadt."],
	"worker_hoe": ["Feldarbeiter", "Lockert mit der Hacke den Boden."],
	"worker_pickaxe": ["Bergmann", "Bricht mit der Spitzhacke das Gestein."],
	"worker_mason": ["Steinmetz", "Behaut die Blöcke mit Hammer und Meißel."],
	"worker_fisher": ["Fischer", "Holt die Netze ein."],
	"worker_reaper": ["Schnitter", "Bringt mit der Sichel die Ernte ein."],
	"worker_picker_olive": ["Olivenpflücker", "Erntet die reifen Oliven."],
	"worker_picker_grape": ["Winzer", "Liest die reifen Trauben."],
	"worker_porter_sack": ["Träger", "Schleppt Säcke in den Hof."],
	"worker_porter_wine": ["Träger", "Trägt schwere Amphoren."],
	"worker_vendor": ["Händler", "Preist an seinem Stand die Ware an."],
	"worker_customer": ["Kundin", "Feilscht um den besten Preis.", true],
	"worker_donkey_mill": ["Mühlesel", "Zieht geduldig seine Runden um den Mahlstein."],
	"worker_baker": ["Bäcker", "Schiebt frische Laibe in den Ofen."],
	"worker_weaver": ["Weberin", "Führt das Schiffchen durch die Kettfäden.", true],
	"worker_fuller": ["Walker", "Stampft das Tuch in der Lauge weich."],
	"worker_sheep": ["Schaf", "Rupft Gras und wartet auf die nächste Schur."],
	"worker_pig": ["Schwein", "Grunzt zufrieden vor sich hin."],
	"worker_talker_0": ["Senator", "Bespricht die Lage der Republik."],
	"worker_talker_1": ["Magistrat", "Hört sich die Sorgen der Bürger an."],
	"worker_talker_2": ["Bürgerin", "Tauscht die neuesten Gerüchte aus.", true],
	"worker_talker_3": ["Vorarbeiter", "Verteilt die Arbeit für den Tag."],
	"worker_sitter_0": ["Zuschauer", "Ruht sich aus und schaut dem Treiben zu."],
	"worker_sitter_1": ["Besucherin", "Genießt die Sonne.", true],
	"worker_pupil": ["Schüler", "Ritzt Buchstaben in seine Wachstafel."],
	"worker_lecturer": ["Lehrer", "Erklärt das Alphabet zum hundertsten Mal."],
	"worker_reader": ["Gelehrter", "Ist in eine Schriftrolle vertieft."],
	"worker_worshipper": ["Gläubige", "Bittet die Götter um ihren Beistand.", true],
	"worker_offering": ["Opferpriester", "Bringt den Göttern ein Trankopfer dar."],
	"worker_swimmer": ["Badegast", "Schwimmt eine Runde im warmen Becken."],
	"worker_bather": ["Badegast", "Lässt am Beckenrand die Füße baumeln."],
	"worker_water_girl": ["Wasserholerin", "Zieht den Eimer aus dem Brunnen.", true],
	"worker_guard": ["Wache", "Steht auf Posten und lässt niemanden vorbei."],
	"worker_runner_0": ["Läufer", "Trainiert für den nächsten Wettkampf."],
	"worker_runner_1": ["Läufer", "Will heute seine Bestzeit schlagen."],
	"worker_runner_2": ["Läufer", "Hält sich noch im Windschatten."],
	"worker_discus": ["Diskuswerfer", "Dreht sich und wirft."],
	"worker_javelin": ["Speerwerfer", "Nimmt Maß für den nächsten Wurf."],
	"worker_wrestlers": ["Ringer", "Keiner der beiden gibt nach."],
	"worker_weights": ["Gewichtheber", "Stemmt eiserne Hanteln."],
	"worker_ballplayer_0": ["Ballspieler", "Spielt Trigon, das Spiel zu dritt."],
	"worker_ballplayer_1": ["Ballspieler", "Spielt Trigon, das Spiel zu dritt."],
	"worker_duel_0": ["Gladiatoren", "Kämpfen um die Gunst des Publikums."],
	"worker_duel_1": ["Gladiatoren", "Üben mit Holzschwertern."],
	"worker_performer_0": ["Tragöde", "Spielt mit Maske und großer Geste."],
	"worker_performer_1": ["Komödiant", "Hat die Lacher auf seiner Seite."],
	"worker_musician": ["Musiker", "Spielt den Aulos, die Doppelflöte."],
	"worker_chariot_red": ["Wagenlenker der Roten", "Jagt sein Viergespann über die Bahn."],
	"worker_chariot_white": ["Wagenlenker der Weißen", "Jagt sein Viergespann über die Bahn."],
	"worker_chariot_green": ["Wagenlenker der Grünen", "Jagt sein Viergespann über die Bahn."],
	"worker_chariot_blue": ["Wagenlenker der Blauen", "Jagt sein Viergespann über die Bahn."],
}
const NAMELESS := ["walker_dog", "worker_pig", "worker_sheep", "worker_donkey_mill", "walker_ship", "walker_ship_corbita", "walker_ship_liburna", "walker_boat_row", "walker_boat_fisher", "walker_boat_sail", "walker_boat_barge", "worker_wrestlers", "worker_duel_0", "worker_duel_1"]


## Beschreibung zu einer Figur: {role, name, text}; leer, wenn das Bild keine Person zeigt.
## seed hält den Namen fest, solange die Figur unterwegs ist.
static func about(key: String, person_seed: int, w: Walker = null, b: Building = null, city: City = null) -> Dictionary:
	var base := "walker_cart" if key.begins_with("walker_cart") else key
	if not PEOPLE.has(base):
		return {}
	var e: Array = PEOPLE[base]
	return {"role": e[0], "name": "" if base in NAMELESS else name_of(person_seed, e.size() > 2), "text": _doing(base, w, b, city, e[1])}


static func name_of(person_seed: int, woman: bool) -> String:
	var h := absi(hash(person_seed * 7919 + 13))
	var clan: String = CLANS[(h / 97) % CLANS.size()]
	if woman:
		return "%sa %s" % [clan, SECOND[h % SECOND.size()]]
	return "%s %sus" % [MEN[h % MEN.size()], clan]


## Womit ist die Figur gerade beschäftigt? Fuhrwerke, Händler und Einsätze nennen Ladung und Ziel.
static func _doing(base: String, w: Walker, b: Building, city: City, text: String) -> String:
	var out := text
	if w and city:
		var goal: Building = city.buildings.get(w.target)
		var home: Building = city.buildings.get(w.home)
		var goods := PackedStringArray()
		for g: String in w.cargo:
			if int(w.cargo[g]) > 0:
				goods.append("%d %s" % [int(w.cargo[g]), Defs.good_name(g)])
		var load_text := ", ".join(goods)
		if w.role in ["caravan", "ship"] and w.partner != "":
			out = "Treibt Handel für %s." % city.trade.partner(w.partner).name
		elif w.role == "fire":
			out = "Eilt zu einem Brand!"
		elif w.role == "immigrant" and goal == null and home:
			out = "Zieht mit %d Leuten in ein neues Zuhause." % maxi(w.group, 1) if w.group > 1 else text
		elif load_text != "" and goal and w.state != Walker.State.RETURN:
			out = "Bringt %s zum Ziel: %s." % [load_text, goal.name()]
		elif load_text != "":
			out = "Hat %s geladen." % load_text
		elif w.role == "getter" and goal:
			out = "Holt Nachschub bei: %s." % goal.name()
		if home and home.kind != "house":
			out += "\nGehört zu: %s" % home.name()
	elif b:
		out += "\nOrt: %s" % b.name()
	return out
