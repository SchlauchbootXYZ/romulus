# Romulus herunterladen

![Eine gewachsene Stadt im Tal des Tiberis](docs/screenshots/stadt.jpg)

## Aktueller Build

| System | Download |
|---|---|
| **Linux** (x86_64) | **[Romulus-linux-x86_64.tar.gz](https://github.com/SchlauchbootXYZ/romulus/releases/download/aktuell/Romulus-linux-x86_64.tar.gz)** |
| macOS | folgt später |

Der Link führt immer zum neuesten Stand von `main`. Das Paket wird nach jeder Änderung automatisch
getestet, gebaut und ausgetauscht. Datum, Größe, letzte Änderungen und Prüfsumme stehen beim
[aktuellen Build](https://github.com/SchlauchbootXYZ/romulus/releases/tag/aktuell).

Solange das Repository privat ist, funktioniert der Download nur im Browser und nur, wenn du bei
GitHub angemeldet bist und Zugriff auf das Repository hast.

## Starten

```sh
tar -xzf Romulus-linux-x86_64.tar.gz
./Romulus.x86_64
```

Eine Installation ist nicht nötig. Zum Aktualisieren ersetzt du die Datei `Romulus.x86_64` durch
die neue. Spielstände und Einstellungen bleiben erhalten, sie liegen unter
`~/.local/share/godot/app_userdata/Romulus`.

## Weitere Builds

- [Alle Versionen](https://github.com/SchlauchbootXYZ/romulus/releases)
- [Einzelne Build-Läufe](https://github.com/SchlauchbootXYZ/romulus/actions/workflows/build.yml),
  auch aus Pull Requests: Lauf öffnen, das Paket steht unten unter *Artifacts* (14 Tage lang)

Steuerung und erste Schritte stehen in der [README](README.md#steuerung).
