# Romulus – Design-Dokument

Romulus ist ein isometrischer 2D-Städtebau in der römischen Antike, angelehnt an das klassische
„Walker“-Genre (Versorgung über Figuren, die durch die Straßen laufen). Reines Sandbox-Spiel ohne
Kampagne. Plattformen: Linux, Windows und macOS. Engine: Godot 4.8 (GDScript, Compatibility-Renderer).

## Säulen

1. **Lebendige Stadt** – jede Versorgung ist sichtbar: Wasserträger, Priester, Marktfrauen, Karren.
2. **Klare Kreisläufe** – Rohstoff → Werkstatt → Lager → Markt → Haus; jede Lücke ist im Spiel ablesbar.
3. **Wachstum als Belohnung** – Häuser wachsen sichtbar vom Zelt zur Insula, die Stadt steigt im Rang.
4. **Zwei Ebenen** – Detailansicht für den Aufbau, Weltkarte des Mittelmeers für den Handel.

## Zeit

| Größe | Wert |
|---|---|
| Simulations-Tick | 1/10 s bei Tempo 1 |
| Monat | 240 Ticks (24 s bei Tempo 1) |
| Jahr | 12 Monate, republikanische Monatsnamen (Ianuarius … Quintilis, Sextilis … December) |
| Startjahr | 120 v. Chr. |
| Tempo | Pause, ×1, ×2, ×4, ×8 |

## Karten (Sandbox)

Drei feste, deterministisch generierte Karten (128 × 128 Felder):

| Karte | Charakter | Start-Denare |
|---|---|---|
| **Tal des Tiberis** (Latium) | Fluss durch fruchtbare Ebene, Wälder, wenig Fels. Leicht. | 5500 |
| **Bucht von Neapolis** (Kampanien) | Küste, vulkanisch-fruchtbare Hänge, Seehandel. Mittel. | 4500 |
| **Provincia Africa** | Trockenes Land, Oase und Wadi, Marmor und Erz, Karawanen. Schwer. | 3600 |

Jede Karte hat einen Landeingang (Via), über den Einwanderer und Karawanen kommen, und – sofern
Wasser vorhanden – einen Seeeingang für Schiffe.

## Gelände

Gras (bebaubar), fruchtbarer Boden (Wert 0–255 je Feld, für Farmen), Wald (Bäume, Holzfäller),
Fels / Erzfels / Marmorfels (unpassierbar, Abbau angrenzend), Sand, trockene Erde, flaches und tiefes
Wasser. Bäume können gegen Gebühr gerodet werden.

Die Fruchtbarkeit ist dem Boden anzusehen: Unter 37 % (Mittel über die Grundfläche, dort lässt sich kein Hof bauen) wächst
nur fahles, schütteres Gras mit blanker Erde, ab etwa 60 % sattes, dunkles Grün mit dichten Schöpfen und mehr Blumen.

## Wege und Plätze

| Belag | Kosten je Feld | Wirkung |
|---|---|---|
| Feldweg | 1 Dn | 80 % Lauftempo, gilt als Straßenanschluss, lässt sich zur Straße ausbauen |
| Straße | 4 Dn | volles Tempo |
| Platz | 12 Dn | volles Tempo, Attraktivität +4 (Reichweite 2), als Fläche aufziehbar |

Alle drei sind von Beginn an verfügbar. Plätze entstehen auf freiem Land oder ersetzen Straßen und
Feldwege. Brücken kosten immer 40 Dn. Die Wegsuche rechnet mit dem langsameren Tempo der Feldwege;
Walker auf Rundgang bleiben am Rand großer Plätze.

### Torbogen als Straßensperre

Der Torbogen (40 Dn, 4 Stein) steht quer auf einer geraden Straße und legt für 16 Gruppen einzeln fest, wer durch darf
(`Defs.PASS_GROUPS`, gespeichert als Bits in `CityMap.gates`). Neu gebaut sperrt er alle Dienstleister auf Rundgang, lässt aber
Karren, Einkäuferinnen, Karawanen und Einwanderer passieren. Ein Klick auf den Bogen öffnet die Einstellung (`src/ui/gate_panel.gd`).

* Wegsuche (`City.road_path`) und Erreichbarkeit (`City.connected`) rechnen je Walker-Art; auch die blaue Reichweite endet am Bogen.
* Niemand strandet: Nach Hause, aus der Stadt hinaus und zum Feuer geht es notfalls durch gesperrte Bögen.
* Bürger, die nur zur Belebung unterwegs sind, beachten Torbögen nicht.

## Gärten und Parks

Bäume (Eiche, Pinie, Zypresse, Olive, Mandel, Palme), Hecke, Blumenbeet und Garten (1×1) sind von Beginn an
baubar, ebenso Blumenwiese (1×1), Baumgruppe (2×2) und Obstwiese (3×3); Peristylgarten und Quellgrotte (2×2), Teichgarten und
Park (3×3) ab Vicus, Heiliger Hain (4×4) und Lustgärten (5×5, Stimmung +1) ab Municipium. Sie heben die
Attraktivität und brauchen weder Arbeiter noch Straßenanschluss.

**Alleen** (`kind: "avenue"`) sind Strecken: `Decor.make_avenue` legt fehlende Straßen an und stellt die Folge aus `row` an beide Ränder.
Die Folge hängt am Feld, nicht am Anfang der Strecke, darum lassen sich Alleen lückenlos verlängern. Die Stücke sind gewöhnliche
Schmuckstücke; am Straßenrand (`Decor.KERB_FROM`) dürfen sie stehen, auf der Fahrbahn nicht. Mündet eine neue Straße ein, räumt
`Decor.open_kerbs` den Rand. Umschalt zieht Straßen, Feldwege und Alleen in einem flachen S-Bogen (`CityView.winding`).

## Schönbau

* **Mauern & Co.** (`Decor.BARRIERS`: Mauer, Hecke, Zaun, Balustrade, Säulengang) liegen auf einer eigenen Kartenebene
  (`CityMap.barriers`) und werden als Linie gezogen. Das Bild folgt den Nachbarn (16 Verbindungen), über Wegen entsteht von selbst ein Tor.
* **Pflaster**: Marmor, Basalt, Ziegel, Mosaik, Kies, Gartenplatten, Schuppenpflaster und Treppen sind Plätze mit Muster
  (`CityMap.paving`), frei mischbar. Die Nummer 8 ist für Stützmauern vergeben und bleibt in `Decor.PAVINGS` leer.
  Mosaikfelder setzen sich im Shader zu einem gerahmten Bild zusammen.
* **Terrassen**: Ziehen ebnet die Fläche auf die Höhe des ersten Feldes. Ringsum steigt der Hang höchstens einen Schritt je Feld
  (`Decor.grading` gleicht ihn bis ins gewachsene Gelände an), die Ränder werden als Stützmauer gezeichnet. Bebautes, Fels und Wasser
  bewegen sich nie. Treppen brauchen einen Hang; ihre Stufen folgen den Höhenlinien.
* **Becken und Kanäle** (`CityMap.pools`) sind Zierwasser; Wege führen als Steg darüber.
* **Schmuckstücke** (`Decor.props`) stehen neben dem Raster, vier Richtungen, auch auf Plätzen. Umschalt richtet sie am Raster aus.
* **Gestaltung**: `Building.look()` = Bauform, Dachfarbe, Putz. Umgefärbt wird im Shader über Farbflächen (`<Bild>_m`,
  `render_all.py --masks`), Licht und Zeichnung bleiben erhalten.

## Prachtbauten

Wirkungen stehen als `perks` in `buildings.json` und gelten stadtweit (`City.perk`), solange das Gebäude Personal und Straßenanschluss hat.
Denkmäler wirken immer. Jeden dieser Bauten gibt es nur einmal, Obelisken beliebig oft. Die Summe der Stimmungspunkte ist auf 12 begrenzt.

| Gebäude | Größe | Rang | Wirkung |
|---|---|---|---|
| Friedensaltar | 2×2 | Oppidum | Stimmung +1 |
| Obelisk | 2×2 | Oppidum | Attraktivität |
| Vestatempel | 2×2 | Oppidum | Brandgefahr −20 %, Gunst aller Götter +3 |
| Dianatempel | 3×3 | Municipium | Gunst aller Götter +5, Stimmung +1 |
| Statthaltersitz | 4×4 | Municipium | Steuern +5 %, Stimmung +1 |
| Siegessäule | 2×2 | Municipium | Stimmung +1 |
| Senat | 4×4 | Colonia | Steuern +20 %, Stimmung +1 |
| Basilika | 4×4 | Colonia | Verkaufspreise +10 %, Stimmung +1 |
| Rundtempel | 4×4 | Colonia | Gunst aller Götter +10, Stimmung +1 |
| Marstempel | 4×4 | Colonia | Gunst aller Götter +8, Stimmung +2 |
| Mausoleum | 4×4 | Colonia | Stimmung +2 |
| Triumphbogen | 3×3 | Urbs | Stimmung +2 |
| Koloss | 3×3 | Urbs | Stimmung +3 |
| Tempelbezirk | 6×6 | Urbs | Gunst aller Götter +20, Stimmung +2 |
| Kaiserpalast | 6×6 | Urbs | Steuern +10 %, Stimmung +5 |
| Kaiserthermen | 6×6 | Urbs | Thermen, Stimmung +3 |
| Terrassenheiligtum | 6×6 | Urbs | Gunst aller Götter +12, Stimmung +3 |
| Kapitol | 5×5 | Urbs | Gunst aller Götter +15, Stimmung +4 |

## Hafen & Ufer

| Gebäude | Wirkung |
|---|---|
| Hafen | Anlegeplatz für Handelsschiffe |
| Zollhaus | Verkaufspreise +10 % |
| Werft | Schiffe handeln 60 statt 40 Einheiten je Ware |
| Speicherhof | Lager mit 640 Einheiten |
| Leuchtturm | Schiffe kommen 25 % früher wieder, Stimmung +1 |
| Kriegshafen | Seerouten kosten 25 % weniger, Stimmung +1 |
| Bootssteg, Uferpromenade | Schmuck am Wasser |

Kornstädte schicken Zweimaster (`ship_corbita`). Alle übrigen Boote (`src/view/boats.gd`) sind reine Darstellung: Sie gehören zu
Ufergebäuden, meiden Land, Bauten und Brücken und liegen nachts größtenteils still.

## Werkzeuge

* **Rückgängig/Wiederholen** (`src/sim/history.gd`): Jeder Bauschritt merkt sich veränderte Kartenebenen, Gebäude, Schmuck, Geld und Baustoffe.
* **Kopieren** (`src/sim/blueprint.gd`): Eine Fläche samt Wegen, Pflaster, Mauern, Schmuck und Gestaltung wird zum drehbaren Bauplan.
* **Fotomodus** (`src/ui/photo_mode.gd`): blendet die Oberfläche aus, Tageszeit und Wetter sind frei wählbar, ohne die Simulation zu ändern.
* **Kreativmodus** (`City.creative`): keine Kosten, keine Baustoffe, keine Rangsperren. Wählbar beim Gründen oder im Spielmenü.
* **Rollenhinweis** (`src/view/roles.gd`, `src/ui/person_tip.gd`): Ein Klick auf eine Figur zeigt Rolle, Namen und Tätigkeit.

## Wohnen

**Wohnhaus (2×2)** – Plebejer, stellen 40 % ihrer Bewohner als Arbeitskräfte.

| Stufe | Name | Bewohner | Neu benötigt | Attraktivität ≥ |
|---|---|---|---|---|
| 0 | Bauplatz | 0 | – | – |
| 1 | Zelt | 6 | Straßenanschluss | – |
| 2 | Hütte | 12 | Wasser | – |
| 3 | Lehmhaus | 18 | 1 Nahrungssorte | – |
| 4 | Casa | 26 | Religion | 0 |
| 5 | Steinhaus | 34 | Keramik, Medicus | 6 |
| 6 | Insula | 46 | 2 Nahrungssorten, Brot, Olivenöl, Theater, Schule | 14 |
| 7 | Große Insula | 60 | Möbel, Gewänder, Thermen | 24 |

**Villa (3×3)** – Patrizier, arbeiten nicht, zahlen hohe Steuern. Bauplätze ziehen nur Bewohner an,
wenn die Attraktivität ≥ 18 ist.

| Stufe | Name | Bewohner | Benötigt | Attraktivität ≥ |
|---|---|---|---|---|
| 1 | Domus | 10 | Wasser, 2 Nahrungssorten, Brot, Religion, Medicus, Keramik, Öl, Möbel | 18 |
| 2 | Atriumhaus | 16 | + Gewänder, Wein, Theater, Thermen, Schule | 32 |
| 3 | Villa urbana | 24 | + 3 Nahrungssorten, Amphitheater, Bibliothek | 46 |

Fehlt eine Voraussetzung länger als einen halben Monat, fällt das Haus eine Stufe zurück; überzählige
Bewohner ziehen aus.

## Versorgung durch Walker

Dienstgebäude schicken Walker auf Rundgänge (max. 32 Felder, dann Rückkehr). Jedes Haus im Umkreis
von 2 Feldern um den Walker erhält Zugang zum Dienst für 1,5 Monate.

Der Rundgang wird beim Aufbruch geplant (`WalkerAI._plan_tour`): Strecke für Strecke geht es dorthin, wo der Dienst je Feld
Weg am dringendsten fehlt. Dringend sind ablaufende oder fehlende Dienste, hohe Brandgefahr, Baufälligkeit und leere Vorräte. Wer lange
wartet, zählt immer mehr, auch wenn er abseits wohnt. Häuser, zu denen schon jemand unterwegs ist, zählen kaum.

| Dienst | Gebäude | Walker |
|---|---|---|
| Wasser | Brunnen (1×1) | Wasserträgerin |
| Nahrung & Waren | Markt (2×2) | Marktfrau (verteilt), Einkäuferin (holt aus Lagern) |
| Religion | Tempel (2×2), je Gott | Priester |
| Gesundheit | Medicus (1×1) | Arzt |
| Thermen | Thermen (3×3) | Bademeister |
| Bildung | Schule (2×2), Bibliothek (2×2) | Lehrer, Bibliothekar |
| Unterhaltung | Theater (3×3), Amphitheater (4×4) | Schauspieler, Gladiator |
| Sport | Ballspielplatz (2×2), Palaestra (3×3), Stadion (4×4) | Athlet |
| Wagenrennen | Circus (5×5) | Wagenlenker |
| Brandschutz | Vigiles-Wache (1×1) | Vigil (setzt Brandrisiko zurück, löscht Feuer) |
| Bauschutz | Baumeisterei (1×1) | Baumeister (setzt Verfall zurück) |
| Steuern | Forum (2×2) | Steuereintreiber |

## Aquädukt

- Ein **Schöpfwerk** (2×2, am Wasser) oder eine **Quellfassung** (2×2, am Berg) speist die Bogenleitung, ein **Nymphäum** (2×2) am anderen Ende verteilt das Wasser.
- Die Leitung verbindet sich mit benachbarten Bögen und Bauwerken. Eine Straße darf sie nur gerade überqueren,
  Fels und Gebäude nicht. Fehlt ein Bogen, fällt alles dahinter trocken; die Karte zeigt trockene Rinnen ohne Wasser.
- Wasser läuft von Feld zu Feld nur eben oder bergab (`Aqueducts.runs_down`, Höhe = Summe der vier Feldecken). Hinter einer
  Steigung bleibt die Leitung trocken, auch wenn sie danach wieder fällt. Bauen lässt sie sich dort trotzdem: Ob sie bergauf
  führt, hängt davon ab, wo die Quelle steht. Die Bauvorschau zeigt, wie weit das Wasser kommt, und warnt an der Steigung.
- Ufer liegen immer ganz unten, ein Schöpfwerk versorgt deshalb nur das Tal. Quellfassungen brauchen ebenen Grund über dem
  Talboden mit Fels oder höherem Gelände im Umkreis von 3 Feldern. Ihr Wasser versorgt Terrassen und fällt bis ins Tal.
- Eine Quelle versorgt bis zu 3 Nymphäen, die ihr Wasser erreicht.
- Ein Nymphäum versorgt alle Häuser im Umkreis von 10 Feldern ohne Walker und halbiert dort die Brandgefahr.
- Die Bögen gehen ohne Naht ineinander über: Jedes Bild ragt um 0,1 Feld nach hinten über sein Feld und blendet dort ein
  (`SEAM` in `tools/art/waterworks.py`). Am Hang neigt `ObjectLayer.aqueduct_slopes` die Bilder, bis beide Enden auf Höhe der
  Feldkante liegen. Schöpfwerk und Nymphäum wenden ihr Hochbecken der Leitung zu, solange der Spieler sie nicht selbst dreht.
- Das Wasser in der Rinne fließt sichtbar (`stream` in `solid.gdshader`), immer von der Quelle weg: `Aqueducts.steps` misst den Weg
  des Wassers, damit das Muster über Feldgrenzen hinweg weiterläuft.
- Das Schöpfrad dreht sich in 8 Bildern je Schöpfkasten (`waterwheel_f1` bis `_f7`). Becken kräuseln sich und Wasserstrahlen fallen
  (`basin` in `solid.gdshader`), solange das Bauwerk Wasser führt; ein trockenes Nymphäum steht still.
- Abriss nimmt über einer Straße zuerst den Bogen, die Straße bleibt.

## Ziele

Eine feste Folge von 18 Aufgaben (`src/sim/goals.gd`) führt durch den Aufbau. Immer ist nur eine offen; ist sie erfüllt,
schickt Rom die Belohnung (80 bis 1.300 Dn, Einnahmeart „Geschenke“) und die nächste erscheint. Spielstände von vor
dieser Funktion überspringen Erreichtes ohne Belohnung.

## Wirtschaft

Waren in Einheiten, Karren tragen 10 Einheiten.

* **Nahrung**: Weizen, Gemüse (Farmen 3×3 auf fruchtbarem Boden), Fisch (Fischerei am Ufer),
  Fleisch (Schweinezucht). Ein Einwohner isst 0,6 Einheiten pro Jahr; eine Weizenfarm ernährt so gut 250 Menschen.
* **Rohstoffe**: Holz (Holzfäller am Wald), Ton (Tongrube nahe Wasser), Oliven, Trauben (Farmen),
  Stein (Steinbruch am Fels), Eisenerz (Mine an Erzfels), Marmor (Marmorbruch an Marmorfels).
* **Werkstätten (2×2)**: Töpferei (Ton → Keramik), Ölpresse (Oliven → Öl), Kelterei (Trauben → Wein),
  Schreinerei (Holz → Möbel), dazu die Betriebe der mehrstufigen Ketten.
* **Logistik**: Erzeuger liefern per Karren an Werkstätten, sonst an Kornspeicher (Nahrung) bzw.
  Lagerhaus. Werkstätten holen fehlende Rohstoffe aus Lagerhäusern. Märkte kaufen in Speichern ein, und zwar dort, wo sie
  das meiste von dem bekommen, was ihnen fehlt; kurze Wege zählen mit.
* Rohstoffe und Nahrung füllen ein Lagerhaus nur zu drei Vierteln (`Defs.RAW_SHARE`). Der Rest bleibt fertigen Waren
  vorbehalten, damit ein Berg Ton nicht die Töpfereien lahmlegt. Eine einzelne Vorware (alle Rohstoffe außer Baustoffen, also etwa Wolle, Tuch oder Mehl)
  belegt höchstens 30 % eines Lagerhauses (`Defs.PARTS_SHARE`).

### Produktionsketten

| Kette | Betriebe | Rang |
|---|---|---|
| Brot | Weizenfarm → Weizen → Mühle → Mehl → Bäckerei → Brot | Vicus |
| Kleidung | Schafweide → Wolle → Weberei → Tuch → Walkerei → Gewänder | Oppidum |
| Eisen | Holzfäller → Holz → Köhlerei → Holzkohle; Erzmine → Eisenerz; beides → Schmelzhütte → Eisenbarren → Schmiede → Waffen | Municipium |

* `consumes` in `data/buildings.json` ist eine Ware (Menge = `batch`) oder ein Verzeichnis Ware → Menge. `Defs` macht daraus `inputs`.
  Ein Betrieb beginnt erst, wenn alle Rohstoffe da sind, und holt zuerst den knappsten. Karren liefern je Rohstoff höchstens drei
  Fertigungen im Voraus, damit der eine den anderen nicht blockiert.
* Die Bäckerei macht aus 10 Mehl 15 Brote. Der Umweg über Mühle und Bäckerei ernährt so die Hälfte mehr Menschen als der rohe Weizen, der
  weiter als Brei gegessen wird. Beides zählt als eigene Nahrungssorte. Eine Weizenfarm lastet etwa eine Mühle aus, eine Mühle etwa eine Bäckerei.
* Brot verlangen Insula, Große Insula und alle bewohnten Villen, Gewänder die Große Insula, das Atriumhaus und die Villa urbana.
* Spielstände aus der Zeit davor bekommen eine Schonfrist von 36 Monaten (`Defs.ADAPT_MONTHS`, `City.adapting`): Bewohnte Häuser behalten ihre
  Stufe, der Aufstieg verlangt das Neue schon. Erz in alten Schmieden wird beim Laden zu Barren.
* Infofenster und Berater „Produktion“ zeigen die Ketten aus `Defs.CHAINS` (`src/ui/chain_view.gd`).

## Baustoffe

* Fast jedes Gebäude kostet neben Geld auch Holz, Stein, Ton oder Marmor (`materials` in `data/buildings.json`).
* Bezahlt wird zuerst vom Bauhof (`City.reserve`), dann aus den vollsten Lagerhäusern. Reicht es nicht, nennt der Bauplatz,
  was fehlt.
* Jede Karte gibt einen Startvorrat mit (`start_materials`), der für die ersten Gebäude reicht. Damit niemand feststeckt,
  kosten Straßen, Wohnhäuser, Lagerhaus, Holzfäller, Tongrube und Steinbruch nie Material.
* Abriss bringt die Hälfte zurück in den Bauhof, brennende Gebäude und Ruinen nichts. Der Wiederaufbau braucht die Hälfte.
* Was die Karte nicht hergibt, liefert der Handel. Alte Spielstände bekommen beim Laden den Startvorrat ihrer Karte.

## Arbeit

Arbeitskräfte = 40 % der Plebejer. Gebäude brauchen Anschluss an ein Straßennetz mit Wohnhäusern.
Verteilung nach Prioritäten der Kategorien Nahrung, Industrie, Infrastruktur, Dienste, Verwaltung,
Handel. Die Effizienz eines Gebäudes ist Beschäftigte / Bedarf.

## Finanzen

* Lohn: 6 Denare pro Arbeiter und Jahr (monatlich gezahlt, einstellbar 2–12).
* Steuer: Steuersatz (Standard 9 %) × Wohlstand der Hausstufe pro Bewohner und Jahr, nur für Häuser,
  die ein Steuereintreiber besucht hat.
* Wohlstand Plebejer: 0, 20, 30, 45, 56, 68, 80, 96; Patrizier: 0, 280, 420, 620.
* Abgabe an Rom (`tribute` in `data/ranks.json`, `City.tribute_rate`): Anteil der Steuern, den die Stadt abgibt. Bis Oppidum nichts,
  Municipium 12 %, Colonia 30 %, Urbs 40 %, Metropolis 45 %. So bleibt Geld auch in großen Städten von Wert.
* Instandhaltung: 1,3 % des Baupreises aller Gebäude außer Häusern und Zierde je Monat (`City.monthly_upkeep`).
* Unmut über Steuern: 3 Stimmungspunkte je Prozentpunkt über 8 %, ab 10 % sind es 5.
* Große Bauten (Circus, Stadion, Amphitheater, Prachtbauten) kosten 700 bis 10.000 Dn und sind das Ziel, auf das eine reiche Stadt spart.

### Balance prüfen

`tests/balance_run.tscn` spielt eine lange Partie ohne Darstellung. Ein automatischer Statthalter (`tests/auto_mayor.gd`) baut nach
den normalen Regeln und bezahlt alles; je Spieljahr erscheint eine Zeile mit Einwohnern, Kasse, Einnahmen, Ausgaben und Wartezeiten.

```sh
godot --headless --path . res://tests/balance_run.tscn -- --map=africa --years=20
```

`--no-trade` spielt ohne Handel, `--no-luxury` ohne Villen und Prachtbauten, `--greedy` mit möglichst hohen Steuern. Richtwerte: Die Kasse
rutscht nie ins Minus, Geld ist bis etwa Jahr 8 knapp, Municipium nach drei bis sechs Jahren, Colonia nach acht bis dreizehn.
Ab etwa Jahr 13 spart der Statthalter wieder an, weil er Urbs mit seinem Blockraster nicht erreicht; die Werte ab diesem Rang sind geschätzt.

## Stimmung & Einwanderung

Stimmung 0–100 aus Arbeitslosigkeit, Steuersatz, Löhnen, Nahrungsversorgung und Unterhaltung.
Bei guter Stimmung kommen Einwanderergruppen über die Via zu freien Häusern; bei schlechter Stimmung
oder hoher Arbeitslosigkeit wandern Bewohner ab. Zugang zu Sport hebt die Stimmung um bis zu 4 Punkte, Wagenrennen um bis zu 6.
Kein Haus braucht sie für den Aufstieg.

## Versetzen und Baumenü

* Ein Doppelklick (oder der Knopf im Gebäudefenster) nimmt ein Gebäude auf (`City.can_move`, `move_building`). Bewohner,
  Waren, Stufe und Personal ziehen mit, es kostet nichts. Der eigene alte Platz zählt als frei, Karren suchen den Weg zur neuen Tür.
  Ruinen und brennende Gebäude bleiben stehen.
* Ein Rechtsklick auf freies Gelände öffnet das Baumenü (`src/ui/quick_menu.gd`). Mit gewähltem Werkzeug bricht er dieses ab.

## Risiken

Jedes Gebäude sammelt Brandrisiko und Verfall pro Monat. Bei 100 brennt es bzw. stürzt ein und wird
zur Ruine. Vigiles und Baumeister setzen die Werte beim Vorbeigehen zurück. Feuer greift auf
Nachbarn über, Vigiles in der Nähe eilen zum Löschen.

Jedes Trümmerfeld merkt sich, was dort stand. „Wieder aufbauen“ im Infofenster räumt alle Trümmer des Gebäudes und
stellt es an alter Stelle mit gleicher Richtung und Bauform wieder her. Es kostet den normalen Baupreis und folgt den
normalen Bauregeln. Häuser beginnen wieder als Bauplatz.

## Attraktivität

Jedes Gebäude wirkt mit Wert und Reichweite auf die Umgebung (linear abfallend). Gärten, Statuen,
Plätze, Tempel und Thermen heben sie, Industrie, Lager und Minen senken sie.

## Götter

Jupiter, Ceres, Neptun, Venus, Mercur, Vulcanus. Die Gunst jedes Gottes (0–100) folgt der Zahl seiner
Tempel im Verhältnis zur Bevölkerung und Festen. Hohe Gunst bringt Segen (z. B. Ceres: reichere Ernte,
Mercur: bessere Preise), niedrige Gunst Zorn (z. B. Vulcanus: Brände, Neptun: verlorene Schiffe).

## Stadtrang

| Rang | Bevölkerung | Neu verfügbar |
|---|---|---|
| Castrum | 0 | Grundversorgung, Weizen/Gemüse, Holz, Ton, Töpferei, Tempel des Ceres und Jupiter |
| Vicus | 150 | Mühle, Bäckerei, Aquädukt, Schöpfwerk, Quellfassung, Nymphäum, Oliven, Ölpresse, Schule, Statue, weitere Tempel |
| Oppidum | 500 | Schafweide, Weberei, Walkerei, Wein, Kelterei, Schreinerei, Theater, Thermen, Schweinezucht, Hafen, Villa |
| Municipium | 1200 | Bibliothek, Erz, Köhlerei, Schmelzhütte, Schmiede, Marmor, große Statue |
| Colonia | 2500 | Amphitheater, Senat |
| Urbs | 5000 | Triumphbogen |
| Metropolis | 10000 | Ehre und Ruhm |

## Handel (Weltkarte)

Weltkarte des Mittelmeers mit Handelsstädten (Roma, Ostia, Massilia, Carthago, Gades, Athenae,
Alexandria, Antiochia, Lugdunum, Syracusae, Byzantium, Tarraco). Jede Stadt kauft und verkauft
bestimmte Waren mit Jahreskontingent; Routen (Land oder See) kosten einmalig Gebühr.
Karawanen kommen über die Via zum Lagerhaus, Schiffe zum Hafen. Je Ware legt der Spieler fest:
kein Handel, Import oder Export (mit Mindestvorrat).

## Darstellung

* Isometrie 2:1, Feld 64 × 32 px bei Zoom 1; Sprites vorgerendert (Blender/Cycles), Gebäude und
  Natur in drei- bis vierfacher, Figuren in vierfacher Auflösung („res“ im Manifest). Gebäude als WebP.
* Gebäude gibt es in vier Richtungen (einige Kleinbauten in zwei). Ohne Zutun wenden sie sich
  zur Straße; E und Q drehen vor dem Bauen oder das ausgewählte Gebäude. Die Richtung ist rein optisch.
* Die ganze Ansicht dreht sich in Viertelschritten (`Defs.view_turn`). Die Simulation kennt nur Kartenkoordinaten;
  `Defs.to_view` und `from_view` rechnen um, Gebäude zeigen dann das Bild der passenden Seite (`Building.shown_turn`).
* Reichweite: Beim ausgewählten Gebäude färbt der Boden-Shader das Einzugsgebiet (`City.reach_of`). Blau zeigt die
  Felder, die Walker auf dem Rundgang höchstens erreichen, Grün und Rot die Wirkung auf die Attraktivität.
* Menschen sind mit 78 % ihrer Bildgröße gezeichnet (`PEOPLE_SCALE`), damit sie zu Türen und Stockwerken passen.
* Wohnhäuser: neun Bauformen je Stufe (Zelte sechs), vier je Villa; die Formen 7 bis 9 sind gewachsen, mit Anbauten, Fachwerk, Höfen und Rissen, jeweils in allen Richtungen (`tools/art/houses.py`).
* Straßen, Wege und Plätze folgen nicht dem Raster: `terrain.gdshader` mittelt die Belegung über 3 × 3 Felder (quadratischer B-Spline) und
  zeichnet den Rand als Höhenlinie dieser Deckung. Treppenstufen aus Feldern werden so zu glatten Kurven, auch zwischen zwei Pflastermustern.
* Häuser stehen um bis zu 11° verdreht auf ihrem Feld (`houses.SLANT`), jede Bauform anders. In den freien Winkeln daneben liegen
  Beete, Wäsche, Hühner und Bänke (`ObjectLayer.NOOKS`).
* Der gemalte Grund unter Gebäuden endet nicht an der Raute: `tools/art/soften.py` blendet ihn zum Rand hin unregelmäßig aus und lässt
  Schatten und alles Aufragende stehen. Das Skript läuft nach `relief.py`, merkt sich fertige Bilder im Manifest (`soft`) und
  rührt sie kein zweites Mal an.
* Am Wasser folgt der Hof eines Gebäudes der Uferlinie statt der Raute (`shore_limit` in `terrain.gdshader`): Pflaster und Erde enden kurz
  vor der Böschung, Sand und Schilf laufen davor weiter. Kaianlagen und andere Ufergebäude behalten ihre gerade Kante.
* Gebäude sind in alle vier Richtungen gebaut, denn der Spieler dreht die Karte: Hallen haben Stirnmauern (`ends` in
  `landmarks.portico`), Ränge sind bis zum Boden geschlossen, Rückseiten tragen Fenster, Pfeiler oder Blendbögen (`monuments.hall_front`).
* Um Häuser ist die Erde festgetreten, am Wegrand stehen Büsche, Blumen, Krüge und Kisten.
* Arbeit ist sichtbar (`src/view/work_scenes.gd`): Farmen reifen in Stufen und werden abgeerntet, Handwerker
  arbeiten vor der Werkstatt, Vorräte liegen als Stapel, Karren zeigen ihre Ware. Rein optisch, ohne Einfluss auf die Simulation.
* Passanten (`src/view/passersby.gd`) sind reine Darstellung: etwa einer je 5,5 Einwohner, höchstens 300, nachts weniger.
* Zuschauer sind Bildstreifen mit vier Phasen je Richtung (`tools/art/games.py`), das Gebäude spart sie aus. Im Amphitheater
  bleiben die vorderen Ränge leer, damit die Arena zu sehen ist. Spina und vordere Bauten des Circus sind eigene Ebenen,
  hinter denen die Gespanne vorbeifahren.
* Materialien (`tools/art/materials.py`) sind prozedural: abgeplatzter Putz über Ziegeln, Quader mit Fugen,
  geäderter Marmor, Bretter, Stroh, Schmutz in Ecken und am Boden. Dachziegel sind einzelne Geometrie.
* Boden: neun kachelbare Schichten von 2048 × 1024 px (Gras, Wiese, Waldboden, trockenes Gras, Sand, Fels, Erde, Flussbett,
  Pflaster), in Blender aus echten Halmen, Steinen und Blättern gerendert (`tools/art/ground.py`). Der Shader mischt sie nach
  Höhe, sodass Halme zwischen den Steinen stehen, und bricht die Wiederholung auf. Dazu kommen animiertes Wasser,
  Feldwege mit Karrenspuren und Plätze mit Randband.
* Licht: warme Sonne von links, blaues Himmelslicht, AgX-Farbumsetzung für alle Bilder (`lib.init`). `grade.gdshader` stimmt
  die Stadtansicht zuletzt ab (kräftigere Farben, Kontrast, Leuchten um helle Stellen); die Oberfläche bleibt davon unberührt.
* Echtzeitlicht (Grafikstufe Ultra, `src/view/relight.gd`): Zu jedem stehenden Bild gibt es ein Formbild (`<Bild>_g.webp`,
  `tools/art/relief.py`) mit Richtung und Höhe jeder Fläche. Boden und Objekte zeichnen sich damit ein zweites Mal auf eine
  Formleinwand. Sie steht auf dem Kopf, daran erkennen die Shader den Durchgang. Daraus entstehen in halber Auflösung
  Sonnenschatten und dunkle Ecken (`shade.gdshader`), dann das Licht je Bildpunkt (`light.gdshader`) samt Laternen und Bränden
  (`lamp_light.gdshader`). Die Lichtleinwand hält die tatsächliche Lichtmenge, in Alpha den Anteil des Himmels. `lit()` in
  `relight.gdshaderinc` multipliziert sie mit der Stofffarbe und schickt das Ergebnis durch eine Filmkurve. Farbe und Stärke
  von Sonne und Himmel stehen je Uhrzeit in `Relight.SKY`.
* Feine Bilder für Ultra (`assets/hd`, `tools/art/hd.py`): sechs Bildpunkte je Spielpixel, damit auch beim nächsten Zoom in
  4K nichts vergrößert wird. `<Bild>.webp` ist die reine Stofffarbe ohne Licht, `<Bild>_f.webp` hält Richtung, Höhe und
  Umgebungsverdeckung. Fehlt ein feines Bild, nimmt das Spiel das ältere aus `assets/sprites`. In dem steckt schon der
  Vormittag, darum rechnet `unlit()` das Licht dort heraus. Das Alpha des Formbilds unterscheidet beide Sorten (1 = älter).
  Die Böden dafür rendert `ground.py --hd`. `--quarter --map=campania` zeigt das Musterviertel.
* Luft: `grade.gdshader` legt in Ultra Frühnebel über Wasser und Senken und bei tief stehender Sonne Lichtbahnen darüber.
* Was keine Form hat (Rauch, Funken, Vögel, Bauvorschau, Publikum), liegt auf der Sichtbarkeitsebene `Relight.HIDDEN_LAYER`.
  Figuren haben kein Formbild und stehen wie ein Schild auf ihrem Fußpunkt. `--stage=shape|shade|light` zeigt die Leinwände.
* Wer ein Gebäudebild neu rendert, rendert mit `relief.py` auch sein Formbild; `test_relight_images` prüft, ob alle da sind.
* Spiegelungen: In Ultra verfolgt `grade.gdshader` für jeden Wasserpunkt den gespiegelten Blick über die Formleinwand.
* Brände zeichnet `flame.gdshader` in allen Stufen als züngelnde Flammen, dazu kommen Funken und Rauch als Teilchen.
* Höhen (`src/sim/relief.gd`): je Feldecke eine Höhe in `CityMap.heights`, gezählt in Einheiten; `Relief.UNIT` = 4 Einheiten
  sind ein Schritt. Ebene Terrassen liegen drei Schritte übereinander. Dazwischen liegen geschwungene Hänge, die unten und
  oben weich auslaufen; ihre Breite folgt dem Rauschen des Geländes. Kein Hang steigt mehr als einen Schritt je Feld.
  Gebäude brauchen vier gleich hohe Ecken; Straßen, Aquädukte und einzelne Bäume gehen auch am Hang. Ufer liegen unten, in
  der Kartenmitte bleibt ein ebener Talboden.
  Ein Schritt sind 4 × `Defs.RISE` = 11 Pixel und damit weniger als eine halbe Feldhöhe: So verdeckt kein Hang etwas und die
  Sortierung nach Bildhöhe stimmt weiter. `Defs.iso` hebt jeden Punkt an, `Defs.screen_to_tile` rechnet zurück.
  Das Licht rechnet mit einer geglätteten Fassung der Höhen (`soft_map` im Boden-Shader): Sonnenhänge hell, Rückseiten und
  Hangfüße dunkler. Spielstände mit den früheren geraden Rampen rundet `Relief.refine` beim Laden ab; Bebautes bleibt liegen.
  Ältere Spielstände ohne Höhen bleiben flach.
* Wasser: Tiefe folgt dem Abstand zum Ufer (`TerrainLayer._water_depth`). Flaches Wasser zeigt den Grund mit Lichtnetzen, Rot
  verschwindet mit der Tiefe. An Meer und Seen läuft Brandung auf, Bäche haben Kiesufer, Schilf und Steine.
* Strömung: `TerrainLayer.flow_image` misst den Weg durchs Wasser bis zur Mündung; sein Gefälle ist die Fließrichtung.
  Der Shader trägt Wellen und Schaumfäden in zwei versetzten Lagen damit fort (`carried`, `streak`), Textur aus `water.py`.
* Betriebe (`tools/art/industry.py`) zeigen ihr Handwerk: Kran und Stufen im Bruch, Stollen, Schlämmgrube, Ölmühle, Esse.
* Bäume: 24 Bilder je Landschaft, die letzten sechs mit verzweigtem Geäst (`nature.grown`), dazu Unterholz; Größe und Grünton wechseln je Feld, benachbarte Felder bilden Haine.
  `nature.gdshader` wiegt Bäume und Schilf und färbt das Laub der Laubbäume (`NatureAtlas.LEAFY`) im Herbst.
* Bodenbewuchs (`ground_cover.gd`): Grasschöpfe an den Rändern von Wegen und Gebäuden, Blumenstreifen aus einem Rauschfeld.
* Fruchtbarkeit färbt den Boden (`terrain.gdshader`: `fert`, `poor`), lenkt Schöpfe und Blumen (`GroundCover._lush`) und
  tönt die Übersichtskarte. Wasser, Sand und Fels haben den Wert 0; für die Darstellung ergänzt `TerrainLayer.soil_field`
  sie von den Nachbarn, damit Ufer nicht karg aussehen. Wer die Grenze in `City.can_place` ändert, passt die Schwellen an.
* Trampelpfade (`TerrainLayer.trail_field`): Abkürzungen über Wegecken und Pfade zwischen Häusern, Wegen und Wasser. Sie
  werden im Hintergrund aus der Karte berechnet, sind immer gleich und stehen nicht im Spielstand.
* Schatten (`cast_shadows.gd`) wandern mit der Sonne: Bäume klappen als Umriss auf den Boden, Gebäude werfen den Schatten
  eines Quaders. Verschoben wird im Shader, neu gezeichnet nur bei Änderungen. Der mitgerenderte weiche Schatten tritt tagsüber zurück.
* Wetter (`weather.gd`): Regenschauer je nach Monat, nasse Wege mit Pfützen, Morgennebel über Wasser und Wiesen. Reine
  Darstellung ohne Einfluss auf die Simulation, abschaltbar. Laternen stehen an den Straßen und leuchten nachts;
  Fackeln (`deco_torch`) brennen auch tagsüber, ihre Flamme zeichnet `flame.gdshader`.
* Gebirgszüge entstehen aus Linien (`MapGenerator._ridge`) und wachsen zur Mitte hin, Fuß und Umland bleiben eben für Steinbrüche.
* Felsgebiete: Bergstöcke über 3 × 3 und 2 × 2 Felder (`crag_<Art>_<Größe>_<Nr.>`, verteilt von `ObjectLayer.crag_plan`),
  dazwischen Klippen, am Rand Blöcke und Geröll. Auf Fels wird nie gebaut, die Verteilung steht also fest.
* Tag und Nacht (`day_cycle.gd`): ein Tag dauert rund sechs Minuten Echtzeit und beeinflusst die Simulation nicht. Abgedunkelt
  wird mit CanvasModulate. Das Nachtlicht der Gebäude (`<Bild>_n`, `render_all.py --lights`) wird addiert. Abschaltbar in
  den Einstellungen; mit Overlay bleibt es immer hell.
* Jahreszeiten folgen dem Kalender der Stadt: Farbton und Sättigung des Bewuchses, Laubfarbe, Blumen nur von März bis Oktober.
* Brücken (`bridge_<Achse>_<Teil>` aus `waterworks.py`): Einzelbogen, Auffahrt, Mitte, Abfahrt. Figuren folgen der Wölbung.
  Im offenen Meer (Ufer in beiden Richtungen mehr als `ObjectLayer.NARROWS` Felder entfernt) wird aus der Straße eine
  Kaimauer (`quay_<Seiten>_<Fassung>`). Zusammenhängende Wasserstraßen sind immer ganz Brücke oder ganz Kaimauer. Regeln
  und Kosten sind dieselben, unterschieden wird nur beim Zeichnen.
  Übergänge auf Straßen, Ufer und Hafengebäude sind eigene Bilder (`quay_<land|bank|step|join>_<Richtung>_<Fassung>`).
* Weltkarte: 6000 × 2856 px aus Natural Earth und echten Höhendaten (`tools/art/world_map.py`). Namen zeichnet das Spiel
  selbst, damit sie in jeder Zoomstufe scharf bleiben.
* Oberfläche: Tafeln aus Marmor mit Bronzeleiste, Kopfleiste in pompejanischem Rot, Mäanderbänder; Texturen und
  SVG-Symbole erzeugt `tools/art/ui.py`, das Aussehen bündelt `src/ui/ui_theme.gd`.
* Baumenü: Was der Stadtrang noch nicht erlaubt, erscheint ausgegraut mit dem nötigen Rang.
* Große Gebäude werden zur korrekten Tiefensortierung in Streifen von einem halben Feld zerlegt.
* Overlays färben Gebäude (rot schlecht … grün gut) und dunkeln die übrigen ab; nur die Attraktivität
  wird als Bodenfärbung mit weicher Sättigung (tanh) gezeigt.

## Leistung und Grafikstufen

* **Zeichenaufrufe**: Godot fasst nur zusammen, was Bild, Werkstoff und `modulate` teilt. Bäume, Felsen und Kleinkram liegen
  deshalb auf einem gemeinsamen Bild (`nature_atlas.gd`, beim Laden der Stadt gepackt) und tragen ihre Einfärbung im
  Zeichenbefehl (`scenery.gd`). Schatten und Bodenbewuchs sind je Block ein einziges Netz (`quads.gd`).
* **Boden**: Er braucht den größten Teil der Grafikleistung. Der Shader überspringt Schichten, die unsichtbar blieben, und
  auf Feldern ohne Wege und Häuser ringsum (`near_map`) den ganzen Teil dafür.
* **Gegen Ruckler**: Die nächste Ausbau- und Reifestufe lädt im Hintergrund (`Sprites.prefetch`), ebenso entstehen Lichtschein,
  Übersichtskarte und der jährliche Spielstand. Schattenhöhen stehen fertig im Manifest (`tools/art/heights.py`).
* **Grafikstufen** (`Settings.quality`, sofort umschaltbar). Halbierte Bilder gelten für alles, was danach geladen wird:

  | | Niedrig | Mittel | Hoch | Ultra |
  |---|---|---|---|---|
  | Auflösung des Bodens | 50 % | 75 % | 100 % | 100 %, Bilder mit 3072 statt 2048 px |
  | Wandernde Schatten | aus, mitgemalte kräftiger | einfacher weicher Rand | weicher Rand | auf allen Flächen, auch auf Nachbarhäusern |
  | Wolkenschatten, Farbstimmung, Bodenbewuchs | aus | an | an | an |
  | Passanten | 35 % | 70 % | 100 % | 100 % |
  | Gebäude- und Figurenbilder | halbe Kantenlänge | voll | voll | fein (`assets/hd`), dazu Formbilder |
  | Wandernde Sonne auf Wänden und Dächern, Laternenlicht, Spiegelungen, Frühnebel | aus | aus | aus | an |

* **Dateigröße**: Sprites werden mit `compress/mode=1` (WebP, Qualität 0,92) eingelesen, der Alphakanal bleibt verlustfrei.
* **Messen**: `tools/bench.sh` nennt je Zoomstufe Bildzeit, Zeichenaufrufe und Grafikspeicher einer großen Stadt.

## Startbildschirm und Übergänge

- Titelbild (`tools/art/keyart.py`): eigene Landschaft in echten Maßen, ohne Spielgrafik. Gräser, Ähren, Stroh und Steine sind
  Geometrie, Menschen und Tiere verschmolzene Abstandsfelder, der Himmel rechnet die Luftstreuung. Dunst und Farbe folgen in 2D.
- Das Menü steht auf der roten Wand einer Tempelfront (`tools/art/temple.py`) mit „ROMULUS“ in Bronze am Gebälk. Einen Untertitel
  gibt es nicht. Der Tempel füllt die Bildhöhe und steht links, damit Hof und Hirten rechts frei bleiben.
- Aussehen (`src/ui/start_theme.gd`): Der wichtigste Knopf ist eine Marmortafel mit Griffen (tabula ansata), die übrigen Einträge
  sind Schrift auf der Wand. Unterseiten nutzen die Marmortafeln des Spiels über einer roten Leiste mit Goldkante.
- „Weiterspielen“ zeigt den jüngsten Spielstand mit Bild, Name, Einwohnern und Datum.
- Die Stadt erhält beim Gründen einen eigenen Namen; vorgeschlagen wird `city` aus `data/maps.json`.
- Zu jedem Spielstand gehört ein Vorschaubild (`<name>.sav.jpg`), aufgenommen vor dem Öffnen des Menüs.
- Jeder Wechsel läuft über den Ladebildschirm (`Main.change_screen`). Er zeigt einen zufälligen Ratschlag.
- Beim Verlassen fragt das Spiel nach, wenn mehr als ein Monat nicht gespeichert ist.
- Ein Rangaufstieg hält das Spiel an und zeigt die neu freigeschalteten Gebäude.

## Klang

* Zwei Musikstücke in dorischen Modi (Harfe/Lyra per Karplus-Strong, Flöte, Bordun, Rahmentrommel),
  als gemischte Playlist mit Ein- und Ausblenden und Pausen von 6–14 s zwischen den Stücken.
* Effekte für Bauen, Straße, Abriss, Münzen (Handel), Alarm (Feuer, Einsturz, Zorn) und Fanfare (Rang, Segen), mit
  leichter Tonhöhenvariation.
* Umgebung (`src/view/soundscape.gd`): Viermal je Sekunde wird geprüft, was im Bild ist. Daraus ergeben sich Pegel und
  Richtung von zwölf Schleifen: Wind, Vögel, Grillen, Brandung, Fluss, Brunnen, Feuer, Straße, Markt, Hafen, Arena und
  Wagenrennen. Nahe der Bildmitte ist alles lauter, aus der Höhe überwiegt der Wind.
* Dazu einzelne Laute: Möwen, Käuzchen, Hunde, Schweine, Tempel- und Hafenglocke, Lyra im Theater. Hammer, Meißel, Axt und
  Säge klingen, wenn die Figur im Bild zuschlägt.
* Nachts wird es in der Stadt still, im Regen schweigen Vögel und Grillen, im Winter gibt es keine Grillen. In der Pause
  verstummt die Stadt bis auf ein leises Raunen, die Natur bleibt. Große Fenster dämpfen alles.
* Eigene Busse und Regler für Musik, Effekte und Umgebungsgeräusche; die Regler wirken sofort.
* Alles wird von `gen_audio.py` und `gen_ambience.py` in `tools/audio` synthetisiert, es gibt keine fremden Aufnahmen.
