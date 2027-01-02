# Drehplan der Webseite

Alle Videos werden neu aufgenommen, sobald die überarbeiteten Animationen in `main` sind. Was jetzt auf der Webseite läuft,
ist ein Zwischenstand vom Autopiloten.
Die Aufnahme läuft in voller Desktop-Qualität: Grafik Hoch, Wolken in voller Auflösung, 2560 × 1440 gerendert und auf
1920 × 1080 verkleinert.

## Zwei Wege

1. **Selbst fahren (Tricks, Spielmodi).** Mit dem Replay-Werkzeug (`scripts/replay.gd`):
   in Zeitlupe fahren, die Eingaben werden aufgenommen und danach in normalem Tempo gerendert, am einfachsten im
   Playback Editor (Knopf im Band), Anleitung in `video/README.md`. Die Aufnahme bringt Setup, Szenario und Einstellungen mit.
   In `film.json` steht dann nur noch `{"id": "…", "clip": "video/clips/NAME.json", "von": 9, "dauer": 5}`.
   Mehrere Clips in einem Video (Kategorie wie `inverts`): `"teile": [{clip, von, dauer, zeitlupe}, …]`, harte Schnitte, die
   Ausgabe nennt die Startsekunde je Teil für `park.json`. Nur einen Teil neu: `film.mjs inverts:3`.
   **Selbst gefahrene Clips immer mit der Kamera des Spiels** (3rd Person, wie gefahren), nie mit eigener `--kamera`, außer der Nutzer wünscht es.
   Dazu 60 Bilder und halbes Tempo im Flug (vom Nutzer gewählt), Anfahrt und Landung in Echtzeit:
   `"bilder": 60, "zeitlupe": [ABSPRUNG − 0.15, LANDUNG, 0.5]`; die Zeiten stehen im Log (`FILM TRICK`) bzw. mit `--film-log`.
   Clips gelten nur für die Physik, mit der sie gefahren wurden. Darum erst nach den Änderungen aufnehmen.
2. **Vom Skript fahren lassen (Landschaft, Wetter, Strand).** Kamerapunkte in `film.json`, der Autopilot fährt oder die
   Kamera läuft allein.

Die alten Clips aus dem früheren Video-Branch passen nicht mehr zur heutigen Fahrphysik (2 bis 3 m daneben) und sind darum nicht dabei.

## Szenen

„Zwischenstand“ heißt: Es läuft schon ein Video auf der Webseite, vom Autopiloten gefahren. „Vorbereitet“ heißt: Die Szene steht in `film.json` unter `drehplan` und lässt sich mit `--probe` ansehen.

| id | Was man sieht | Weg | Stand |
|---|---|---|---|
| `modus-competition` | Ausschnitt einer Runde mit Anzeigen (Zeit, Punkte, Seilzug), Kombination über mehrere Features | selbst | Zwischenstand |
| `modus-challenge` | Countdown, Versuch, Medaille im Ergebnisfenster | selbst | Zwischenstand (Full Pipe, Silber) |
| `modus-invert` | Raley, S-Bend und Blind Judge hintereinander geschnitten | selbst | Zwischenstand (nur Raley) |
| `modus-rail-to-rail` | Pipe to Pipe to Pipe, am besten in Raildorado | selbst | Zwischenstand |
| `setup-original` | Fahrt durch ein echtes Setup (September 2026) | selbst | Zwischenstand (Kameraflug) |
| `setup-utopia` | Utopia an Terminal 2 | selbst | Zwischenstand (Kameraflug) |
| `setup-raildorado` | Raildorado, viele Transfers | selbst | Zwischenstand (Kameraflug) |
| `setup-pool-party` | Pool Drop, Treppe im Drift | selbst | Zwischenstand (Kameraflug) |
| `editor` | Hack zusammensetzen, in 3D drehen, danach losfahren | Skript (`--editor=…` in `film.gd`) | Zwischenstand ohne Losfahren |
| `ausruestung` | Fahrer von vorn, leichter Orbit, alle 1,2 s neue Ausrüstung (Taste K) | Skript | vorbereitet |
| `wetter-fahrt` | Gewitter → Regen → Himmel reißt auf → Nach dem Schauer → Hochsommer, Kamera schwenkt zum Himmel | Skript | vorbereitet |
| `wetter-steg` | Dieselbe Folge vom T2-Startdock aus | Skript | vorbereitet |
| `zufahrt` | Vom blauen Tor bis auf das Gelände | Skript | vorbereitet |
| `shop-innen` | Durch die Tür, Bretterreihe, Tresen mit Romy, Gastro-Raum | Skript | offen |
| `strand-*` | Überblick, Terrasse, Steg, Abend (gibt es schon) | Skript | neu aufnehmen |
| `bar-feier` | Abends an der Bar mit Festgesellschaft | Skript | fertig (aus dem Stand von `main` mit der Feier, `SPIEL=Ordner` vor `film.mjs`) |
| Szenarien, Tricks | die 16 Szenen, die es schon gibt | gemischt | neu aufnehmen, Tricks selbst fahren |

## Regeln

- Geheime Erfolge nie zeigen: kein Zusammenstoß mit Hecht oder Boot, keine Steg-Landung, kein Blitztreffer, keine Erfolgsmeldung.
- Gedreht wird mit `--alles`: der ganze Strand wie zu Fuß (Gäste, Feier, Relief, feine Seile), keine Sichtweiten, volle Bäume.
- Fahnen fremder Marken bekommen in `film.gd` den Wakeport-Aufdruck, wie im 3D-Modell der Seite. An der Zufahrt stehen zusätzlich Werbetafeln, beim Schnitt darauf achten.
- Tricknamen in den Texten erst eintragen, wenn das Log (`TRICK: …`) sie bestätigt.
- Der Raley auf der Startseite (three.js) wird danach auch neu exportiert, Aufruf im Kopf von `export_web.gd`. Regular fahren,
  dann ist es an dieser Stelle Heelside.
- **In den Szenario-Videos kurvt der Fahrer** (Nutzerwunsch): voll links und rechts lenken, kurz wedeln und lange kreuzen im Wechsel,
  in jeder Szene ein anderer Rhythmus. Argument `--kurven` (Kopf von `film.gd`), nur in Aufnahmen. Vorerst `nikolaus` (T1, Blick zum Waldufer mit Eisschollen) und `earlybird` (flach von hinten, in die Sonne), `strahlen` und `regenbogen` (gleiche Kamera: mitfahrend, viel Himmel); die
  übrigen Szenen liegen gemessen unter `kurven` in `film.json` und kommen erst nach Freigabe dran. `afterhour`
  (Raley) wartet auf den neuen Raley-Absprung in `main`.

- **Vor jedem Video wird der Style gewürfelt** wie mit Taste K (Nutzerwunsch), macht `film.mjs` von selbst; außer `nikolaus`. Gefällt
  einer aus der Probe: seine Zahl steht in der Ausgabe, mit `--style=ZAHL` genauso in voller Qualität.

- **Wetterfilm** (`wetter-1` bis `wetter-3`, Nutzeridee): eine Fahrt am Stück, Kamera flach von hinten. **Der Fahrer lässt sich nur ruhig in der Mitte ziehen** (`--lane=0`, keine Kurven, Nutzervorgabe: Action lenkt vom Wetter ab), unterwegs schaltet das Szenario um
  (`--wetter`, `--wechsel`). 1 = Hinfahrt T2 (Hochsommer, Regen, Gewitter,
  Himmel reißt auf, Schauer), 2 = Rückfahrt T2 (Chemtrails, After Hour, Blaue Stunde, Nacht), 3 = T1 (Early Bird, Oktober, Nikolaus).
  Der 3D-Hintergrund der Seite folgt der Kamera dieser Szenen (`"fahrt": true`, `ID.fahrt.json`): nach jeder Änderung neu drehen.
  „Sonne hinter den Bäumen“ ist auf Wunsch des Nutzers nicht dabei. Auf der Seite läuft er durch und die Texte folgen: ändert man die
  Zeiten in `--wetter`, auch `ab` in `park.json` nachziehen (Mitte des Wechsels minus `von`). Features stehen auf T2 22,5 m weiter als im Setup.

## Ablauf

```powershell
node tools/website/film.mjs ausruestung zufahrt --probe
```

Schnelle Probe in 1280 × 720, das Ergebnis landet im Temp-Ordner und ändert die Webseite nicht. Passt die Szene, in `film.json` nach
`szenen` verschieben und ohne `--probe` rendern. Danach die id in `parks/wakeport/park.json` eintragen: unter `filme` für die Plätze bei
Spielmodi und Editor, als `video` am Setup, sonst unter `tricks` oder `strand_videos`.
