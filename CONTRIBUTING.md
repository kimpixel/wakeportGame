# Mitentwickeln an openWake

Schön, dass du mitmachst! Hier steht, wie du das Projekt einrichtest und wie Änderungen ins Spiel kommen. Git, Branches und
Pull Requests setzen wir voraus.

> **Bugfixes sind besonders beliebt!** Wer einen Fehler findet und behebt, hilft am meisten – gern auch kleine PRs.
>
> **Alles muss auch am Handy funktionieren.** Das Spiel wird viel im Handy-Browser gespielt (Neigen = lenken,
> Touch-Tasten). Jede Änderung bitte auch auf dem Handy testen – am einfachsten die PR-Vorschau direkt auf dem
> Handy öffnen, hoch und quer.

## Ablauf in Kürze

1. Du bekommst eine Einladung als **Collaborator** (Schreibrechte, kein Fork nötig).
2. Du arbeitest immer auf einem **eigenen Branch**, nie direkt auf `main`.
3. Fertige Änderung → **Pull Request** auf `main`.
4. Für jeden PR wird automatisch eine **spielbare Web-Vorschau** gebaut (ca. 1–2 Minuten). Der Link kommt als
   Kommentar in den PR: `https://kimpixel.github.io/wakeportGame/pr-preview/pr-<Nummer>/`.
   Jeder weitere Push auf den Branch aktualisiert die Vorschau, beim Schließen des PRs wird sie gelöscht.
5. Kim testet die Vorschau im Browser und gibt den PR frei (Review). Erst danach kann gemergt werden.
6. Jeder Merge auf `main` baut automatisch die Hauptversion und stellt sie live:
   https://kimpixel.github.io/wakeportGame/

`main` ist geschützt: direkte Pushes gehen nicht, jeder PR braucht die Freigabe von Kim (`.github/CODEOWNERS`).

## Wer entscheidet

Im Moment entscheidet Kim, was ins Spiel kommt, und hat das letzte Wort. Gute Chancen hat eine Änderung, wenn sie

- **die Leistung nicht verschlechtert**, auch nicht am Handy,
- **keine ungewollten Nebenwirkungen** auf andere Parks und auf das übrige Spiel hat.

**Animationen und Fahrphysik** darfst du ebenfalls ändern. Das betrifft aber alle Parks, und bei der Physik passen alte
Ranglisten-Werte nicht mehr. Schreib deshalb zuerst ein Issue, dann stimmen wir gemeinsam ab, was sich ändern soll und wie wir es testen.

Bei größeren Vorhaben vorher ein Issue schreiben, dann ist die Arbeit nicht umsonst.

## Einrichten

```bash
git clone https://github.com/kimpixel/wakeportGame.git
cd wakeportGame
```

- **Godot 4.8** (genau diese Version, Standard-Variante, nicht .NET): https://godotengine.org/download/archive/
  Für die Test-Befehle unten die Datei `Godot_v4.8-stable_win64_console.exe` ins Repo-Root legen
  (`*.exe` ist in `.gitignore`, wird also nicht eingecheckt). Auf Linux/macOS den Pfad entsprechend anpassen.
- Einmal importieren, sonst fehlen Klassen („Could not find type“):
  ```bash
  ./Godot_v4.8-stable_win64_console.exe --headless --path . --import
  ```
- Projekt im Godot-Editor öffnen (`project.godot`) und mit F5 starten.
- Optional **Blender 5.2**, nur für Posen (`blender/`, Export mit `tools/export_poses.ps1`).
- Die Plan-Fotos (`fotos/`) sind nicht im Repo. Wer Setups nachbaut, bekommt sie bei Bedarf von Kim.

## Branch und Pull Request

```bash
git switch main
git pull
git switch -c mein-thema        # kurzer, sprechender Name, z. B. neues-setup-oktober
# ... ändern, testen ...
git add -A
git commit -m "Kurze Beschreibung auf Deutsch"
git push -u origin mein-thema
```

Dann auf GitHub „Compare & pull request“ klicken (oder `gh pr create`).

- **Ein Thema pro PR**, lieber klein als riesig.
- Die Vorschau muss bauen und spielbar sein – **am PC und am Handy**. Schlägt der Build fehl, steht im PR ein rotes ✗.
- Wenn `main` inzwischen weiter ist: `git pull origin main` in deinen Branch und Konflikte lösen.
- Wenn Kim Änderungen wünscht: einfach weitere Commits auf denselben Branch pushen, der PR aktualisiert sich.
- Vorher kurz absprechen, wer woran arbeitet. Vor allem `scripts/rider.gd` und `scripts/main.gd` sind groß –
  zwei Leute gleichzeitig darin gibt schnell Merge-Konflikte.

## Deine Marke im Spiel

Jede Marke kann freiwillig mitmachen, das kostet nichts. Du baust dein Zeug selbst ein, der Weg ist derselbe wie oben: Branch,
Pull Request, Vorschau. Muster und Farben stehen als kurze Einträge im Code:

| Was | Wo |
|---|---|
| Board und Bindung | `DESIGNS` in `scripts/board_library.gd` (Name, Muster, Farben) |
| Helm | `DESIGNS` in `scripts/helmet.gd`, Name in `HELMET_NAMES` (`scripts/ui/start_screen.gd`) |
| Weste | `VEST_DESIGNS` in `scripts/rider_look.gd`, Name in `VEST_NAMES` (`scripts/ui/start_screen.gd`) |

- **Neue Designs immer hinten anhängen**, die Nummern stecken in gespeicherten Einstellungen.
- **Logos und eigene Grafiken** gehen noch nicht über so einen Eintrag. Schreib dafür vorher ein Issue, dann klären wir den Weg.
- **Nur mit Berechtigung:** Schreib in den Pull Request, dass du die Marke vertrittst oder ihre schriftliche Zustimmung hast. Das
  gilt auch für Fotos und Grafiken.

## Dein Park im Spiel

Du baust deinen Park selbst ein und bekommst Starthilfe: ein Grundgerüst und Antworten, wenn du nicht weiterkommst. Schreib dafür
ein Issue mit Name und Ort. Wer ihn lieber bauen lassen will, kann nach einem bezahlten Auftrag fragen.

Dieses Material hilft beim Einbauen:

- **Aktuelle Satellitenbilder** des ganzen Geländes (Ufer, Masten, Gebäude, Wege)
- **Drohnenaufnahmen von allen Seiten**, am besten einmal rundherum und einmal senkrecht von oben
- **Detailfotos aller Objekte** aus der Nähe und von jeder Seite: Hütten, Stege, Obstacles, Möbel, Schilder, Bodenbeläge
- wenn vorhanden: Lageplan, Maße, Masthöhen und die Pläne der Feature-Setups

Nur Material verwenden, das du nutzen darfst. Luftbilder von Google & Co. taugen als Vorlage zum Ausmessen, dürfen aber nicht
ins Spiel.

## Spenden

Wer mitbaut, darf sich in `website/entwickler.json` mit eigenem Spendenlink eintragen. Die Webseite zeigt ihn an, das Geld geht
direkt an dich.

## Testen vor dem PR

```bash
# Headless-Smoke-Test (Autopilot fährt 30 s; Log mit TRICK:/CRASH:-Zeilen, darf keine Script-Fehler zeigen)
./Godot_v4.8-stable_win64_console.exe --headless --path . --fixed-fps 120 -- --autotest --quit=30
# Screenshot mit Fenster
./Godot_v4.8-stable_win64_console.exe --path . --fixed-fps 120 -- --autotest --jump-at=12 --shot=test.png --shot-time=12.4
# Handy nachstellen
./Godot_v4.8-stable_win64_console.exe --path . --resolution 540x1170 -- --mobile --tilt=0
```

Alle Test-Argumente stehen im Kopf von `scripts/main.gd` und in `CLAUDE.md`.
„ERROR: BUG: Unreferenced static string“ beim Beenden ist Engine-Rauschen und kann ignoriert werden.

## Regeln

- **Sprache:** Deutsch – Code-Kommentare, Doku, Commit-Nachrichten, Texte im Spiel.
- **Code-Stil:** so wie der umgebende Code (GDScript, Tabs, deutsche Kommentare).
- **Doku mitpflegen:** bei Änderungen an Steuerung oder Regeln `README.md` und die Hilfe im HUD
  (`scripts/hud.gd`, `HELP`/`HELP_MOBILE`) anpassen.
- **Handy:** jede neue Funktion braucht auch eine Bedienung per Touch/Neigung (`scripts/ui/touch_pad.gd`,
  `scripts/mobile_input.gd`), Menüs und HUD müssen hoch und quer auf kleinen Bildschirmen passen.
  Ton, Tempo und Grafik im Handy-Browser prüfen – Web-Probleme zeigen die Headless-Tests nicht.
- **Handy-Code strikt getrennt:** Touch/Neigung/Web-Audio-Tricks dürfen die Desktop-Eingabe nie beeinflussen.
- **Audio-Busse** nur in `default_bus_layout.tres` anlegen (zur Laufzeit angelegte Busse sind im Browser stumm).
- Temporäre Test-Werte (z. B. `RALEY_TENSION := 0.0 #TMP`) vor dem Commit zurücksetzen.

## Wo was steht

- `README.md` – Spielerdoku (Steuerung, Punkte, Anlage)
- `CLAUDE.md` – Projektdoku: Fachbegriffe, allgemeine Regeln, Testen; Einzelheiten je Thema (Architektur, Regeln, Entscheidungen) in `.claude/rules/`.
  Lohnt sich zu lesen, auch ohne Claude Code. Wer mit Claude Code arbeitet, bekommt sie automatisch.
- `setups/README.md` – Feature-Setups und Bauteil-Katalog
