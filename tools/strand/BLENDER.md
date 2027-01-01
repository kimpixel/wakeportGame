# Arbeiten mit Blender: Anleitung für Sessions

Der Strand wird **in Blender gebaut und positioniert**, nicht in Godot (Entscheidung des Nutzers). Diese Datei beschreibt den Ablauf.
Was der Master im Einzelnen enthält (Boden, Spuren, Pflanzen, Ausrüstung …), steht in `.claude/rules/strand.md`, Abschnitt `strand_master.blend`.

```
strand_master.blend ── speichern ── export_strand.ps1 ── assets/, setups/ ── --import ── testen ── „passt so“ ── main
   (Vorlage, lokal)                                        (im Git)
```

## Was liegt wo

| Datei | Inhalt | Im Git |
|---|---|---|
| `C:/projecte/wakeportGame/blender/master/strand_master.blend` | **Vorlage des Strands**, gibt es nur einmal (Haupt-Checkout, auch für Worktrees) | nein, privat gesichert |
| `blender/master/*_vor_*.blend`, `*.blend1` | Sicherungen vor größeren Umbauten, Blenders eigene Vorversion | nein |
| `blender/modelle/` | Shop-Arbeitsszene, `google_oben.webp` (nur Malvorlage, **nie veröffentlichen**), `npc/` (Rohdaten der Figuren) | nein, privat gesichert |
| `blender/referenz/` | Referenz-Szene aus dem Spiel, jederzeit neu erzeugbar | nein |
| `fotos/` | Fotos des Nutzers | nein, privat gesichert |
| `blender/*.blend`, `blender/*.fbx` | Posen und Mocap des Fahrers | ja |
| `tools/strand/*.py` | Bauskripte und Werkzeuge | ja |
| `assets/buildings/strand/`, `assets/buildings/strand_gebaeude.glb`, `assets/geo/`, `setups/plants_strand.json` | Ergebnis des Exports, das lädt das Spiel | ja |

Das Repo ist **öffentlich**: keine Fotos, kein Google-Bild, keine Rohdaten hineinlegen.

## Sicherung

Master, `blender/modelle/` und Fotos liegen zusätzlich im **privaten** Repo `kimpixel/wakeport-quellen` (Git LFS, lokal `C:/projecte/wakeport-quellen`):

```powershell
.\tools\sicherung.ps1 "Was sich geändert hat"
```

- **Wann:** nach jedem „passt so“ zum Strand (Master vorher speichern) und vor großen Umbauten. `-Pruefen` zeigt nur, was neu ist.
- Der Commit nennt den Spielstand. Alten Master holen: siehe Kopf von `tools/sicherung.ps1`; nie ungefragt über den Master des Nutzers kopieren.
- LFS ist auf 10 GiB begrenzt, jeder geänderte Master zählt mit ca. 65 MB: nicht nach jeder Kleinigkeit sichern.
- **Rohdaten nie nur im Worktree lassen**, der wird irgendwann gelöscht: nach `blender/modelle/THEMA/` im Haupt-Checkout legen.
- Zwischenstände von Code: Branches `wip/…` im privaten Repo.

## Regeln

1. **Lage und Modelle nie von Hand in JSON oder glb ändern.** Der nächste Export überschreibt es. Immer im Master ändern.
2. **Erst Blender, dann Abnahme, dann Spiel** (Nutzervorgabe): jede Änderung an Objekten zuerst im offenen Master zeigen und auf die Abnahme
   des Nutzers warten. Erst danach `export_strand.ps1`, `--import` und Test im Spiel. Dinge, die nicht im Master stehen (Figuren, Kleidung,
   Carrier), kommen zum Ansehen in die Collection `Abnahme/NAME` (wird nicht exportiert) und nach der Abnahme wieder weg.
   Arbeiten mehrere Sessions am Master: Abschnitt „Mehrere Sessions gleichzeitig“.
3. **Nichts zurücksetzen, was der Nutzer verschoben oder gemalt hat.** Bauskripte ersetzen Netze, die Lage vorhandener Objekte bleibt.
4. Masten, Seilrollen, Betonblöcke und T2-Startsteg sind fest (Seil und Physik hängen daran).
5. Das Google-Bild ist nur Vorlage zum Malen und Ausrichten.
6. Beim Fahren darf der Strand kaum etwas kosten (Budget in `.claude/rules/strand.md`, Abschnitt `scripts/beach.gd`).
7. `tools/export_reference.ps1` nur auf Wunsch ausführen (überschreibt die Referenz-Szene).

## Ändern im offenen Master (Blender-MCP)

Der übliche Weg, der Nutzer sieht das Ergebnis sofort.

1. **Erst prüfen**, im selben Aufruf wie die Änderung: Datei ist `strand_master.blend`, Modus `OBJECT`, kein laufendes Werkzeug. Sonst
   abbrechen und den Nutzer bitten, es zu beenden.

   ```python
   assert bpy.data.filepath.endswith("strand_master.blend") and bpy.context.mode == "OBJECT"
   assert not any(len(w.modal_operators) for w in bpy.context.window_manager.windows)
   ```
2. **Vor dem Ersetzen eines Netzes** nachsehen, ob es noch das unveränderte ist: `mesh_hash(me) == me["hash"]` (`master.py`). Wenn nicht,
   hat jemand daran gebaut: den Nutzer fragen.
3. Ändern. Kleines direkt, wiederholbare Modelle als Bauskript `tools/strand/build_NAME.py`.
4. **Abschließen**, sonst nimmt Strg+Z des Nutzers die Änderung unbemerkt mit zurück. Das Speichern sichert auch offene Änderungen des
   Nutzers mit:

   ```python
   bpy.ops.ed.undo_push(message="Was geändert wurde")
   bpy.ops.wm.save_mainfile()
   ```

**Große Umbauten** (viele Netze, Materialien, Vorlagen) an einer Kopie im Hintergrund machen (`blender -b KOPIE --python …`). Die Datei erst
tauschen, wenn Blender zu ist und sich der Master seit dem Kopieren nicht geändert hat. Vorher `tools/sicherung.ps1`
ausführen.

**Bauskripte im offenen Blender ausführen:** Text mit `exec` laden; `__name__` nicht auf `__main__` setzen, wenn nur einzelne Funktionen
gebraucht werden. Umgebungsvariablen stehen im Kopf des Skripts (meist `WAKEPORT_ROOT` = Projektordner).

## Boden formen

Seitenleiste N → „Strand“ → „Boden formen“: **Rampe ziehen** (vom Anfang zum Ende ziehen, Breite am Regler), **Glätten**, **Tiefer**, **Höher** (malen).
Objekte mit der Eigenschaft `boden` gehen mit. Pfosten der Seil-Absperrung darf man löschen oder verschieben, danach `absperrung.py` ausführen
(`bauen()`), es spannt die Seile neu. Der Seegrund vor den Stegen bleibt gesperrt (Fahrphysik).

## Mehrere Sessions gleichzeitig

Es gibt nur ein offenes Blender mit einem Master. Damit sich Sessions nicht stören:

- **Modellieren im Hintergrund** (`blender -b --factory-startup --python tools/strand/build_NAME.py -- ZIEL.blend`), nicht im offenen Master.
- In den Master nur **kurz** einsetzen: Prüfen, Einsetzen, `undo_push` und Speichern in **einem** `execute_blender_code`-Aufruf, wenige
  Sekunden, keine Renderings und keine Simulation darin. Die Lage der Nachbarn dabei frisch auslesen, nie aus dem Gedächtnis.
- Nur die **eigenen** Objekte anfassen. Kein Strg+Z/`undo`, kein Neuladen der Datei: das nimmt den anderen ihre Arbeit weg.
- Gemeinsame Dateien (`beach_props.gd`, `build_relief.py`, `CLAUDE.md`, `.claude/rules/`) ändert nur die Haupt-Session; die anderen schreiben auf, was dort
  hinein muss. Export, `--import` und Test macht ebenfalls nur die Haupt-Session, einmal für alle.

## Neues Objekt

1. Fotos des Nutzers ansehen (`fotos/wakeport/beach/`), Maße ableiten, Fehlendes nachfragen. Nichts dazuerfinden.
2. Bauskript schreiben (Vorbild `build_flaggen.py`, `build_starthaus_t2.py`): echte Meter, Ursprung am Boden, vollständiges PBR-Material auf allen Seiten (Abschnitt „PBR“).
3. Im Master in `Strand_Objekte/Neu_ART` ablegen. Eine neue Untergruppe `Neu_xyz` ist eine neue Art, das Spiel findet sie selbst.
4. Dünne Flächen mit Schrift (Fahnen, Schilder) je Seite eine eigene Fläche geben und das Material einseitig machen
   (`use_backface_culling`), sonst ist die Rückseite spiegelverkehrt.

Baut eine **eigene Session** ein Modell, gilt zusätzlich `AUFTRAG.md`. Figuren: `tools/character/npc/ANLEITUNG.md`.

## Koordinaten

Blender X = Spiel-x, Blender Y = **−**Spiel-z, Blender Z = Höhe, alles in Metern. Ursprung = alter T2-Mastpunkt, der See liegt in Blender bei +Y.
Drehung um Blender-Z = `rot` in den JSON-Dateien. Bis 25 cm über oder unter dem Boden setzt das Spiel die Höhe selbst.

## Ins Spiel übernehmen

Im Projektordner (auch im Worktree, das Skript findet den Master im Haupt-Checkout). Übernommen wird der **gespeicherte** Stand.

```powershell
.\tools\export_strand.ps1 -Pruefen
```

```powershell
.\tools\export_strand.ps1
```

- `-Nur ART` (z. B. `-Nur wasserpark`) übernimmt nur diese eine Art; alles andere im Master bleibt unberührt.
- `-Pruefen` zeigt nur, was sich ändern würde. Tauchen Objekte auf, die niemand angefasst hat: nachfragen, nicht übernehmen.
- Jede Zeile `MASTER WARNUNG` klären. „`mast_t2` wurde verschoben“ heißt meist: alter Stand nach Strg+Z.
- „`absperrung_seile` ist neu oder umgebaut“ steht immer da und ist harmlos.
- Danach `node tools/godot.js --headless --import`.
- Bekommt ein Bild einen neuen Namen, bleibt die alte Datei in `assets/buildings/strand/` liegen: löschen, wenn nichts mehr darauf zeigt.

## Wind

Bei jedem neuen oder umgebauten Objekt prüfen: **Was daran würde sich im Wind bewegen?** Stoff, Planen, Fahnen, Seile, Blätter, Schirme und
Hängendes kommen gleich beim Import an den Wetter-Wind, Starres (Holz, Beton, Metall) bleibt fest.

- **Quelle:** nur `Weather` (`_step_wind`), nie eigene Zeit- oder Zufallswerte. In GDScript `Weather.wind` (m/s, mit Böen), im Shader
  `global uniform vec4 wind_now`: x, y = Wind entlang Welt-x und -z, z = Flatter-Phase (läuft bei mehr Wind schneller), w = mittlere Stärke.
- **Im Master** das Objekt in Ruhelage bauen (Flaute). Bewegliches bekommt ein **eigenes Material** mit klarem Namen (z. B. `Plane_…`),
  damit das Spiel es vom starren Teil trennen kann. Wellen macht der Shader, nicht das Modell.
- **Im Spiel** (`scripts/beach_props.gd`): Art in `KINDS` eintragen und das bewegliche Teil als eigenes Netz mit Wind-Shader bauen.
  Vorlagen: Fahnen `_build_flags` + `flag.gdshader`, Palmen `_build_palms` + `palm.gdshader`, Zeltplane
  `_build_tarp` + `tarp.gdshaderinc` (Lage auf der Plane = zweite UV-Ebene `Wind` in Metern), Wimpel- und Lichterketten `_build_garlands` + `garland.gdshader`,
  Sonnenschirm `_build_parasol` + `parasol.gdshader` (an den Streben fest, Felder dazwischen bauschen sich). Befestigte Kanten
  (Mast, Rahmen, Stiel) bewegen sich nicht.
- **Nur Optik:** keine Wirkung auf Kollision, Wasser oder Fahrt. Für alle Exemplare zusammen ein Netz (Zeichenaufrufe beim Fahren).
- **Prüfen** mit `--scenario=hochsommer` (fast still) und `--scenario=gewitter` (kräftig), je zwei Bilder kurz nacheinander.

## PBR: immer (Nutzervorgabe)

Jedes neue oder geänderte Objekt braucht ein vollständiges Material und muss auch aus nächster Nähe gut aussehen:

1. **Farbbild scharf**, Richtwert ab 5 Pixel je cm, UVs in echten Maßen (kein gestrecktes Foto, kein kleiner Atlas für große Flächen).
2. **Normalen und Rauheit**: neues Farbbild in `BILDER` von `build_relief.py` eintragen oder im eigenen Bauskript rechnen
   (Vorlagen: `build_ankerblock.py` Beton, `build_flaggen.py schildholz()` Holz).
3. **Alle Seiten**: Rückseite, Kanten, Beine, Unterseite. Einfarbige Flächen nur für wirklich einfarbige Dinge (lackiertes Blech, Seil).
4. **Stoff** ist Netz mit Falten plus Wind: Material `Stoff_NAME`, UV-Ebene „Wind“ (0, Beweglichkeit), Vorlage `build_torbanner.py`.
5. Neben dem Farbbild steht kein Licht: keine gemalten Schatten, das macht das Relief.

## Holz: ein Material für alles (`build_holz.py`)

Alle glatten Bretter und Balken (Shop, Schuppen, T1, T2-Starthaus, Holzsteg, Holzstühle) nutzen **ein** Material `Strand_Holz`, die Shop-Wände
`ShopN_Wand` aus denselben Brettern. Keine eigenen Holzbilder mehr je Objekt.

- **Zwei Looks, gleiche Bretter an gleichen Stellen**: `holz_verwittert` (Standard, wie am See) und `holz_neu` (gepflegt). Umschalten in der Leiste
  „Strand“ → „Holz“; es werden nur die Bilder getauscht. Der Export nimmt immer den Standard, egal was in Blender gerade zu sehen ist.
- **Shop ist anders als T1, T2 und Schuppen** (Nutzer, nach Fotos): ein einziger Holzton statt grau und braun gemischt. Wand mit Brettern abwechselnd
  vorne und hinten, gebeizt, vorne ausgegraut, hinten und an den Fugen noch warmbraun; Balken und Leisten nur graue Bretter (`shop_grau()`).
  Duschen: Bambus `Strand_Bambus` (am See längst grau), Podest aus Riffeldielen (`dusche()`; nach einem Neubau der Dusche `auf_master` erneut).
- **Im Spiel** (`scripts/wood.gd`, Einstellung „Holz am Strand“): Bilder liegen einmal in `assets/buildings/holz`, Relief und Rauheit in
  `assets/buildings/relief`. Der Export lässt die Bilder der Materialien in `GEMEINSAM` (`master.py`) weg, das Spiel setzt sie nach dem Materialnamen ein.
  Neu gerechnete Bilder dorthin kopieren (`*_relief`/`*_rau` nach `relief`), dann `--import`. Tiefe der Shop-Wand: `wand_tiefe()` in `build_relief.py`.
- **Neues Objekt**: mit `legen(ob, "altes Material", material(ORDNER))` auflegen (echte Meter, jedes Brett ein eigenes Stück Holz, Schnittflächen mit
  Hirnholz). Bilder liegen im Master und in `blender/modelle/holz` (nur lokal), neu rechnen: Aufruf im Kopf des Skripts.
- **Nach einem Neubau** von Shop, Schuppen, T1 oder T2 mit den alten Bauskripten kommt das alte Holz zurück (`ShopN_Holz`, `StartT2_Holz`, `Strandholz`,
  nur dafür noch im Master): danach `auf_master(ORDNER)` ausführen, es ersetzt alles Verbliebene.

## Dächer am Shop und Lager dahinter (`build_dach.py`)

Nach zwei Luftbildern des Nutzers, Unklares ist angenommen. Zwei Objekte in `Shop_Neu`: `Shop_Daecher` (Bahnen, Blechkanten, Rinnen, dazu das
Gangdach bis hinter das Lager) und `Shop_Lager` (Lager hinter dem Shop mit Abstand, darüber die selbstgebaute Überdachung aus Wellplatten; sein Dach
endet am First des Gangdachs). **Kein Gerümpel** auf den Dächern oder im Lager (lose Bretter, Platten, Paletten; Vorgabe des Nutzers, die Fotos sind alt),
auch keine Kamine, Lüftungsrohre und Klimageräte.
Die Umkleide reicht bis w 9,40 (`UMKLEIDE`, gleich in `WAENDE` von `build_bretter.py`). Vor dem Obergeschoss steht die Liege `Neu_liegestuhl`
(`build_liegestuhl.py`; weitere einfach kopieren, WAKEPORT statt der fremden Marke vom Foto).

- Bilder rechnen: `blender -b --factory-startup --python tools/strand/build_dach.py -- blender/modelle/dach` (drei Bilder, 4 x 4 m, mit Relief und Rauheit),
  dann im offenen Master `auf_master(ORDNER)`; wiederholbar, ersetzt beide Objekte.
- Hinein geht es durch den Durchgang hinten links im Shop (`build_shop_innen.py`, `D_U0`/`D_U1`, dort **nichts hinstellen**) und die Öffnung in der
  Rückwand (`OEFFNUNG`, gleich in `WAENDE` von `build_bretter.py`). Die Bretter im Ständer sind Spiel-Modelle (Merkmal `lager` am Objekt).
- Nach einem Umbau: die drei Bilder als `assets/buildings/relief/strand_gebaeude_dach_FARBE_relief.jpg`/`_rau.jpg` nachziehen, Shop-Innenlicht neu
  backen, Grundriss in `Terrain.SHOP_RECTS` und Raum `ShopInside.STORE` anpassen, Durchgang mit `--strand=1.23,5.4 --strand-weg=…` ablaufen.
- Liegestuhl: Tuch `Stoff_Liege` bewegt `BeachProps._build_lounger` (`shaders/liege.gdshader`). Kopien müssen in der Collection
  `Neu_liegestuhl` liegen, sonst übersieht sie der Export.

## Relief auf Holz und Beton

Maserung, Fugen und Poren (Normalen und Rauheit) leitet `tools/strand/build_relief.py` aus den Farbbildern ab, sie stecken nicht im glb.
Bekommt ein Objekt ein neues oder geändertes Farbbild: in `BILDER` die Felder und Faserrichtung eintragen und nach dem Export ausführen:

```bash
blender -b --factory-startup --python tools/strand/build_relief.py -- assets/buildings
```

Danach `--import`. Zu sehen nur im Strand-Modus am Desktop (`BeachProps.set_relief`), Vergleich mit `--ohne-relief`.

## Flimmernde Flächen (Z-Fighting)

Zwei Flächen genau übereinander (Brett bündig im Balken, Aufkleber ohne Abstand, doppelte Platte) flimmern im Spiel. Der Nutzer will das **nicht
einzeln melden**: nach jedem Bau selbst prüfen und beheben (`tools/flaechen_pruefen.py`, Optionen im Kopf).

- **Beim Modellieren**: sichtbare Flächen mindestens 2 mm auseinander. Im Bauskript vor dem Export `flaechen_pruefen.loesen([ob], lokal=True)`
  (Vorlage `tools/board/build_boot.py`): hebt von zwei Flächen die kleinere um 2 mm an.
- **Modell-Datei prüfen**: `blender -b --factory-startup --python tools/flaechen_pruefen.py -- DATEI.glb je`
- **Strand-Master** (gespeicherter Stand, ca. 1 min im Hintergrund, speichert nichts):

  ```bash
  blender -b C:/projecte/wakeportGame/blender/master/strand_master.blend --python tools/flaechen_pruefen.py -- loesen=C:/PFAD/satz.pkl
  ```

  Danach im offenen Master die Datei mit `exec` laden (`__file__` mitgeben), `satz_anwenden("C:/PFAD/satz.pkl")`, `undo_push`, speichern. Netze, die
  seither jemand geändert hat, lässt es aus.
- Der Export meldet, was übrig ist (`MASTER WARNUNG flimmert: …`, ab 50 cm²): vor der Übernahme beheben.
- Meldet das Werkzeug „lässt sich nicht von selbst beheben“, stimmt die Form nicht (Flächen über Kreuz): im Bauskript ändern.
- **Features**: `--export-glb=PFAD --export-setups=all`, dann je Setup `nur=Features_ID/`. Formen in `parts.json` sind Physik und Rangliste, nie nebenbei ändern.

## Größe im Browser

`index.pck` darf höchstens 100 MB haben (GitHub), `web.yml` warnt ab 85 MB; Stand Dezember 2026: ca. 68 MB. Godot packt neue Bilder
verlustfrei, ein JPG wird dabei mehrfach so groß. Nach dem ersten `--import` deshalb in der `.import`-Datei jedes neuen Farbbilds
`compress/mode=1` und `compress/lossy_quality=0.9` setzen (auch Hautbilder: Fahrer 2,7 statt 13,8 MB, kein Unterschied zu sehen), erneut importieren und die `.import`-Datei mit committen (Relief-Bilder sind
nicht im Browser-Paket). Bei sehr feinen Netzen, die `BeachProps` zusammenfasst, dazu `meshes/generate_lods=false` und
`meshes/create_shadow_meshes=false` (`zaun.glb`: 5,5 statt 2,5 MB). Messen: `--headless --export-pack Web PFAD/index.pck`.
`strand.pck` (nur Strand-Modus) hat dieselbe Grenze, Stand ca. 78 MB. Feine Netze, die man nur zu Fuß sieht (es gibt ein `MODELL_fern` und
`near` = `COARSE`), kommen dorthin: Art in `NAH` (`tools/glb_teilen.py`) und `NEAR_FILES` (`BeachProps`) eintragen.

## Testen

```bash
# Laufen: erreicht die Figur die Punkte? (Log WEG erreicht / HÄNGT vor)
node tools/godot.js --headless --fixed-fps 120 -- --strand --strand-weg="x,z;x,z" --set=music=false --quit=30
# Ansehen (nur zur eigenen Kontrolle), Kamera und Ziel in Spielkoordinaten
node tools/godot.js --rendering-method gl_compatibility --resolution 640x480 --fixed-fps 30 -- --autotest --set=music=false --view=x,y,z,lx,ly,lz --shot=BILD.png --shot-time=1.5
```

Dazu ein kurzer Fahr-Test (`--autotest --quit=20`). Den Nutzer selbst testen lassen und **erst nach „passt so“** committen und pushen: das
Bauskript zusammen mit den exportierten Dateien, nur die eigenen Dateien. `.import`-Dateien, die Godot nur neu geschrieben hat, weglassen.

## Wenn etwas schiefgeht

- **Blender abgestürzt:** Der letzte gespeicherte Stand ist `strand_master.blend`, der davor `.blend1`; Autosave liegt im Temp-Ordner (Datei > Recover).
- **Stärke und Größe beim Malen**: Regler in der Leiste (0–100 % = wie viel man nach einem Strich sieht, umgerechnet auf die Schwelle 0,3–0,7 der
  Bodenmaske, `staerke_setzen`); nicht mit Umschalt+F erklären, das hat der Nutzer nicht verstanden.
- **Leiste „Strand“ fehlt** (Taste N): Beim Öffnen Skripte erlauben oder den Text `strand_panel.py` im Texteditor ausführen. Nach Änderungen an
  `tools/strand/strand_panel.py` den Text im Master ebenfalls ersetzen, er liegt dort als Kopie.
- **Bild fehlt (rosa):** Fotos, Google-Bild und Luftbilder sind nur verlinkt, nicht eingepackt; sie müssen an ihrem Platz im Haupt-Checkout liegen.
