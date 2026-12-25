# Romulus

Gründe eine Kolonie am Rand des römischen Imperiums, versorge ihre Bewohner, besänftige die Götter und handle über
das Mare Nostrum. Isometrische 2D-Ansicht, freies Spiel ohne Kampagne, für Linux, Windows und macOS.

![Eine gewachsene Stadt in der Bucht von Neapolis](docs/screenshots/stadt.jpg)

## Das Spiel

- **Lebendige Stadt**: Wasserträger, Priester, Marktfrauen und Lastkarren laufen sichtbar durch die Straßen. Ein Haus
  bekommt nur, was an seiner Tür vorbeikommt, und wächst mit guter Versorgung vom Zelt bis zur großen Insula.
- **Wirtschaft und Handel**: 153 Gebäude und Anlagen, 23 Waren und mehrstufige Produktionsketten, dazu Karawanen und
  Schiffe zu 13 Handelsstädten rund ums Mittelmeer.
- **Götter und Gefahren**: Sechs Gottheiten verteilen Segen und Zorn. Brände und Einstürze bedrohen die Stadt.
- **Freies Gestalten**: Gärten, Alleen, Mauern, Mosaikpflaster und Terrassen, Prachtbauten mit Wirkung auf die ganze
  Stadt, Aquädukte und ein Hafenviertel. Dachfarbe, Putz und Bauform lassen sich je Haus wählen.
- **Licht und Wetter**: Tag und Nacht, vier Jahreszeiten, Regen und Nebel, mit Echtzeitlicht und vier Grafikstufen.
- **Hilfen**: Ziele, Berater, Overlays, Rückgängig, Viertel kopieren, Fotomodus und Kreativmodus.

Sieben Ränge vom Castrum bis zur Metropolis schalten neue Gebäude frei. Gespielt wird auf drei Karten:

| Karte | Schwierigkeit | Besonderheit |
|---|---|---|
| Tal des Tiberis | leicht | fruchtbare Flussauen, nah an Rom |
| Bucht von Neapolis | mittel | Küste, Vulkanboden, Seehandel |
| Provincia Africa | schwer | Wüste, Oase, Marmor und Erz |

Alle Regeln und Werte stehen im [Design-Dokument](docs/DESIGN.md).

| | |
|---|---|
| ![Hauptmenü](docs/screenshots/hauptmenue.jpg) | ![Weltkarte und Handel](docs/screenshots/weltkarte.jpg) |
| ![Altstadt mit rundem Platz und Kapitol](docs/screenshots/altstadt.jpg) | ![Heilige Straße am Abend](docs/screenshots/heilige_strasse_nacht.jpg) |

![Hafenviertel an der Küste](docs/screenshots/hafen.jpg)

## Installieren und spielen

**[Aktuellen Build für Linux, Windows oder macOS herunterladen](DOWNLOAD.md)**, entpacken und starten. Eine Installation
ist nicht nötig. Die Download-Seite erklärt auch den ersten Start unter Windows und macOS und wo die Spielstände liegen.

## Steuerung

| Eingabe | Wirkung |
|---|---|
| Linke Maustaste | auswählen, bauen; ziehen für Straßenzüge, Häuserreihen und Abrissflächen |
| Doppelklick auf ein Gebäude | Gebäude aufnehmen und an anderer Stelle absetzen (kostenlos) |
| Rechte Maustaste auf freies Gelände | Schnellmenü mit Wegen, den wichtigsten Gebäuden und Abriss |
| Rechte Maustaste / Esc | Werkzeug abbrechen |
| Rechte oder mittlere Maustaste ziehen | Ansicht verschieben |
| Mausrad | zoomen |
| W A S D / Pfeiltasten, Bildschirmrand | Ansicht verschieben |
| Leertaste / P | Pause |
| + / − | Tempo (×1 bis ×8) |
| R / F | Straße / Feldweg bauen |
| Bild ab / Bild auf | Ansicht der Stadt drehen (auch über die Knöpfe an der Übersichtskarte) |
| E / Q | Gebäude vor dem Bauen oder ausgewähltes Gebäude drehen, sonst die Ansicht |
| V / B / N | Bauform, Dachfarbe und Putz wechseln, vor dem Bauen oder am ausgewählten Haus |
| Strg + Z / Strg + Y | letzten Bauschritt zurücknehmen / wiederholen |
| Strg + C | Bereich kopieren: Fläche aufziehen, dann absetzen (E / Q dreht) |
| F12 | Fotomodus |
| Umschalt beim Setzen von Schmuck | am Raster ausrichten |
| Entf / X | Abriss |
| Tab | nächstes Overlay |
| M | Weltkarte (Mausrad zoomt, Ziehen verschiebt) |
| G | Raster ein/aus |
| F5 / F9 | Schnellspeichern / Schnellladen |
| Esc | Fenster schließen, sonst Spielmenü |

## Erste Schritte

1. **Straßen** oder billige **Feldwege** von der Via aus anlegen und **Wohnhäuser** daran ziehen. Alles braucht Anschluss.
2. **Brunnen**, **Farmen**, **Kornspeicher** und **Markt** versorgen die ersten Siedler.
3. **Präfektur** gegen Feuer, **Ingenieur** gegen Verfall, **Forum** für Steuern.
4. **Holzfäller**, **Steinbruch** und **Lagerhaus** bauen, bevor die Baustoffe ausgehen.
5. **Tempel**, Werkstätten, Medicus, Schule, Theater und Thermen lassen die Häuser weiter wachsen.
6. Überschüsse über die **Weltkarte** verkaufen und fehlende Waren einführen.

Die Berater zeigen, woran es fehlt. Ein Klick auf ein Haus verrät, was es für die nächste Stufe braucht.

## Entwicklung

Romulus nutzt **Godot 4.8** (GDScript, Compatibility-Renderer). Grafiken, Weltkarte, Musik und
Klänge werden von den Skripten unter `tools/` erzeugt und liegen fertig im Repository.

```sh
godot --path .                                     # Spiel starten
godot --headless --path . --import                 # Ressourcen importieren
godot --headless --path . res://tests/run_tests.tscn   # Simulationstests
godot --headless --path . --export-release Linux build/linux/Romulus.x86_64
godot --headless --path . --export-release Windows build/windows/Romulus.exe
godot --headless --path . --export-release macOS build/macos/Romulus.zip
```

Für den Export braucht Godot die Exportvorlagen. `tools/ci/fetch_templates.py` lädt gezielt nur
die Vorlagen für eine Plattform (`Linux`, `Windows` oder `macOS`) statt des gesamten Archivs (1,3 GB).

| Ordner | Inhalt |
|---|---|
| `src/sim` | Simulation: Stadt, Gebäude, Walker, Handel, Kartengenerator (ohne Darstellung, testbar) |
| `src/view` | Isometrische Darstellung: Terrain-Shader, Objektebene, Kamera, Overlays |
| `src/ui` | Menüs, HUD, Infofenster, Berater, Weltkarte |
| `src/autoload` | Spieldaten, Einstellungen, Sprites, Audio, Spielzustand |
| `data` | Spielwerte als JSON (Gebäude, Waren, Häuser, Ränge, Götter, Handel, Karten) |
| `tools/art` | Blender- und Python-Pipeline für alle Grafiken |
| `tools/audio` | Synthese der Musik und Klangeffekte |
| `tests` | Simulationstests (Wachstum, Speichern/Laden, Feuer, Handel, Götter …) |
| `docs/DESIGN.md` | Design-Dokument mit allen Regeln und Werten |

Screenshots für Dokumentation und Fehlersuche entstehen mit `tools/shot.sh`, etwa so:

```sh
tools/shot.sh bild.png --scene=game --map=tiber --demo=4 --rich --months=18 --focus=theater
```

Die Leistung misst `tools/bench.sh`, etwa mit `--quality=low`.

## Lizenzen

- Schriften: [Cinzel](https://github.com/NDISCOVER/Cinzel-Font) und
  [Alegreya Sans](https://github.com/huertatipografica/Alegreya-Sans), SIL Open Font License
  (siehe `assets/fonts`).
- Küstenlinien und Flüsse der Weltkarte: [Natural Earth](https://www.naturalearthdata.com/) (1:10 Mio.),
  gemeinfrei.
- Höhendaten der Weltkarte: [Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) (Mapzen/Tilezen) mit Daten aus
  SRTM und GMTED2010 (U.S. Geological Survey) sowie ETOPO1 (NOAA).
- Alle übrigen Grafiken, die Musik und die Klänge sind mit den Werkzeugen in diesem Repository
  eigens erzeugt.
