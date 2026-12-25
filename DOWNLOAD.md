# Romulus herunterladen

![Eine gewachsene Stadt in der Bucht von Neapolis](docs/screenshots/stadt.jpg)

## Aktueller Build

| System | Download |
|---|---|
| **Linux** (x86_64) | **[Romulus-linux-x86_64.tar.gz](https://github.com/SchlauchbootXYZ/romulus/releases/download/aktuell/Romulus-linux-x86_64.tar.gz)** |
| **Windows** (x86_64) | **[Romulus-windows-x86_64.zip](https://github.com/SchlauchbootXYZ/romulus/releases/download/aktuell/Romulus-windows-x86_64.zip)** |
| **macOS** (Apple Silicon und Intel) | **[Romulus-macos-universal.zip](https://github.com/SchlauchbootXYZ/romulus/releases/download/aktuell/Romulus-macos-universal.zip)** |

Das Linux-Paket entspricht immer dem neuesten Stand von `main` und wird nach jeder Änderung automatisch
getestet, gebaut und ausgetauscht. Die Pakete für Windows und macOS entstehen nur bei einem neuen Release
und können deshalb älter sein. Datum, letzte Änderungen und Prüfsummen stehen beim
[aktuellen Build](https://github.com/SchlauchbootXYZ/romulus/releases/tag/aktuell).

Solange das Repository privat ist, funktioniert der Download nur im Browser und nur, wenn du bei
GitHub angemeldet bist und Zugriff auf das Repository hast.

## Starten

Eine Installation ist nicht nötig. Zum Aktualisieren ersetzt du die alte Programmdatei durch die neue,
Spielstände und Einstellungen bleiben erhalten.

### Linux

```sh
tar -xzf Romulus-linux-x86_64.tar.gz
./Romulus.x86_64
```

### Windows

ZIP-Datei entpacken und `Romulus.exe` starten. Das Programm ist nicht signiert. Zeigt Windows deshalb
„Der Computer wurde durch Windows geschützt“, hilft *Weitere Informationen → Trotzdem ausführen*.

### macOS

ZIP-Datei entpacken und `Romulus` in den Ordner *Programme* ziehen. Das Programm ist nicht bei Apple
beglaubigt, deshalb blockiert macOS den ersten Start. So gibst du es einmalig frei:

1. `Romulus` öffnen und die Meldung schließen.
2. *Systemeinstellungen → Datenschutz & Sicherheit* öffnen, nach unten scrollen und *Dennoch öffnen* wählen.
3. Noch einmal bestätigen. Danach startet das Spiel normal per Doppelklick.

### Spielstände

| System | Ordner |
|---|---|
| Linux | `~/.local/share/godot/app_userdata/Romulus` |
| Windows | `%APPDATA%\Godot\app_userdata\Romulus` |
| macOS | `~/Library/Application Support/Godot/app_userdata/Romulus` |

## Weitere Builds

- [Alle Versionen](https://github.com/SchlauchbootXYZ/romulus/releases)
- [Einzelne Build-Läufe](https://github.com/SchlauchbootXYZ/romulus/actions/workflows/build.yml),
  außer aus Pull Requests, die nur getestet werden: Lauf öffnen, das Paket steht unten unter *Artifacts* (3 Tage lang)

Steuerung und erste Schritte stehen in der [README](README.md#steuerung).
