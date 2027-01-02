# NPC-Figuren hinzufügen (Haut, Retexture, Animation)

So sind Schnelli, Ava, Cliff, Flippy und Romy entstanden. Eine neue Figur braucht einen Eintrag in `figuren.py`, zwei bis vier fal-Aufträge
(ca. 0,75–1 USD) und einen Eintrag in `scripts/npcs/beach_people.gd`. Reine Rechenzeit: wenige Minuten.

```
Referenzbild (KI) ─┐
figuren.py ─ npc.sh koerper ─ NAME_up.glb ─ Meshy-Retexture ─ NAME_rt.glb ─ npc.sh fertig ─ assets/characters/npc/NAME.glb ─ beach_people.gd
```

## Regeln (vom Nutzer festgelegt)

- **Gesichter sind erfunden**, keine echte Person nachbilden. **Fotos von echten Personen nie hochladen**: ansehen, in Worten grob beschreiben
  (Alter, Haar, Kleidung), Bild daraus erzeugen. Keine fremden Marken oder Logos.
- **Immer angezogen** (Alltags-/Strandkleidung), Kleidung locker, keine Körperdetails durch den Stoff. Bei Kindern besonders streng.
- Zu fal darf nur das Netz (`NAME_up.glb`, `NAME_kopf_up.glb`) und das erzeugte Referenzbild. Vor kostenpflichtigen Aufträgen die Kosten
  nennen und das OK des Nutzers holen (frühere Freigaben galten für die damaligen Figuren).
- Meshy-Animationen dürfen ins Spiel (Entscheidung des Nutzers, 26.12.2026). **HY-Motion (Tencent, `fal-ai/hunyuan-motion`) nicht**: Die Lizenz
  schließt die EU aus, obwohl fal „Commercial use“ anzeigt.
- Kosten beim Fahren: keine. Die Figuren werden nur im Strand-Modus geladen (`BeachWalk._build_people`) – so lassen.

## Voraussetzungen

- Blender 5.2 mit der Erweiterung **MPFB** (MakeHuman) samt den Asset-Paketen für Haut und Haare; anderer Pfad: `BLENDER=…`.
- Der fal-MCP-Server (Werkzeuge `mcp__fal__…`).
- **Arbeitsordner** `blender/modelle/npc` im Haupt-Checkout (nur lokal, nicht im Git, damit er das Löschen eines Worktrees übersteht;
  anders: `NPC_DIR=…`). Darin liegen die Rohdaten der vier Figuren (`*_ref.png`, `*_kopf_ref.png`, `*_up.glb`, `*_rt.glb`, `*.blend`), `gang/`
  (Meshy-Clips) und `haut/` (Hauttextur des Fahrers).

## Ablauf

### 1. Referenzbilder (fal `google/nano-banana-3`, ca. 0,07 USD je Bild)

Ganze Figur, `aspect_ratio` 4:3, `resolution` 2K. Muster (Cliff), das Fettgedruckte tauschen:

> Character reference sheet for a video game, an entirely fictional invented person who resembles nobody real. **A relaxed, sporty man about 40
> years old, weathered tan. Short dense stubble beard … Short brown hair with greying temples, easy-going grin. Plain black t-shirt, dark grey
> knee-length shorts, flip-flops.** Same man shown twice side by side: full body from the front and full body from the side, standing relaxed
> upright, arms slightly away from the body, whole figure from head to toe visible. Plain light grey studio background, soft even lighting,
> photorealistic, no text, no logos.

**Dem Nutzer zeigen und auf sein OK warten**, bevor es weitergeht. Danach das Kopfbild mit `google/nano-banana-3/edit`, `image_urls` = das
freigegebene Bild, 1:1, 2K:

> Head and neck portrait of this same fictional character for a texture reference, without cap and without sunglasses: facing the camera exactly
> frontally, mouth closed with a slight smile, eyes open, even flat shadowless lighting, plain light grey background. **Very short hair / hair tied
> back**, forehead and ears free. **T-shirt collar** just visible. Photorealistic skin detail.

Kappe, Brille und Haare müssen im Kopfbild weg sein, sonst malt die KI sie auf die Haut. Beide Bilder als `NAME_ref.png` und `NAME_kopf_ref.png`
im Arbeitsordner ablegen.

### 2. Figur beschreiben und Körper bauen

Eintrag in `figuren.py` (alle Felder sind dort erklärt), Kleiderform passend zum Referenzbild. Dann:

```bash
bash tools/character/npc/npc.sh koerper NAME
```

Ergebnis: `NAME_up.glb`, `NAME_kopf_up.glb`, `NAME.blend`, Bild `NAME_kontrolle_koerper.png`. **Bild ansehen**: Hose und Shirt locker, keine Zacken, nichts
zeichnet sich ab. `ABSTAND … min` deutlich unter 0 heißt: Der Stoff ist irgendwo durchgeschlagen.

> Der Schritt rechnet eine Stoffsimulation und fällt **jedes Mal etwas anders aus** (bis ca. 16 mm). Die vier vorhandenen Figuren sind so
> abgenommen: `koerper` für sie nicht ohne Grund neu starten. Die Retexture passt auch danach noch, solange die Kleiderform gleich bleibt (UV gleich).

### 3. Retexture (fal `meshy/v7/retexture`, ca. 0,30 USD je Lauf, zwei Läufe)

Beide Netze und Bilder mit `mcp__fal__upload_file` hochladen, dann mit `submit_jobs` je Figur zwei Aufträge mit eigenem `submission_key`:

| Auftrag | `model_url` | `image_style_url` | Ergebnis speichern als |
|---|---|---|---|
| Körper | `NAME_up.glb` | `NAME_ref.png` | `NAME_rt.glb` |
| Kopf | `NAME_kopf_up.glb` | `NAME_kopf_ref.png` | `NAME_kopf_rt.glb` |

Dazu immer `"texture_resolution": "4k", "enable_original_uv": true, "enable_pbr": true`. **`enable_original_uv` ist Pflicht**, sonst passt die Textur nicht
aufs Skelett-Netz. Der eigene Kopf-Lauf ist nötig, weil das Gesicht beim ganzen Körper zu unscharf wird. Hängende Aufträge mit `wait_for_jobs`
abholen, nie neu abschicken (kostet doppelt).

### 4. Fertigstellen

```bash
bash tools/character/npc/npc.sh fertig NAME
```

Mischt Körper- und Kopftextur weich am Hals, ersetzt aufgemalte Augen auf den Lidern, säubert die Säume zwischen Stoff und Haut, baut Augen, Haarkarten,
Bart und Zubehör und schreibt `assets/characters/npc/NAME.glb`. Die UV2 darin (`stoff`) braucht die Stoffsimulation im Spiel. Bilder
`NAME_kontrolle_kopf/ganz/stoff.png` ansehen. Probelauf in einen anderen Ordner: `NPC_ZIEL=C:/…`. `fertig` ist wiederholbar: gleiche Eingabe = gleiche Datei.

Kappe: die Cord-Kappe aus `tools/strand/kappe.py` (Cliff, Flippy, Opa) nehmen, eigene Bilder `NAME_kappe_*`, im `.import` verlustbehaftet.
Häufige Nacharbeit: Farbreste am Shirt → `shirt_rein`; Bart zu flach/zu dick → `bart`; Kappe, Brille, Uhr usw. → `kappe`/`extras`.
**Kleid**: `kleid=dict(saum=…)` legt ein Latzkleid aus Jeans über Shirt und Shorts (`kleid.py`: eigenes Netz, gerechnete Textur, keine KI; der Rock hängt an der
Stoffsimulation). Zum Retexture geht die Figur ohne Kleid. Lehren: doppelte Ecken an den Nähten brauchen gleiche Gewichte (sonst Spalt), Träger folgen dem
Schlüsselbein statt dem Oberarm (sonst Zacken), schmale Randflächen nach außen drehen (sonst Löcher).
**Haarknoten**: extras `haarknoten` (`haar.py`, Grundlage `ponytail01`), dunkler Ansatz mit `ansatz`, Sonnenröte der KI abschwächen mit `roete` (1 = wie gemalt).
Neues Zubehör in `fertig.py` als eigenen Block mit neuem Namen in `extras` ergänzen (Bausteine `add`, `tube`, `ring`, Farben mit `pal`), nicht per KI:
Brille und Kappe von Meshy/KI waren unbrauchbar. Feine Striche von Haarkarten auf der Haut zeigt nur die Blender-Vorschau, im Spiel sind sie nicht da.

### 4b. Mimik

```bash
node tools/character/npc/mimik.mjs NAME
```

Schreibt die Gesichtsformen `lachen`, `zwinkern_l`, `zwinkern_r` in die fertige GLB-Datei (gerechnet, kein Modellieren; alles andere darin bleibt gleich).
**Nach jedem `npc.sh fertig` nötig**, sonst fehlt die Mimik. Stärke und Treffpunkt der Lider stehen oben im Skript. Im Spiel:
`BeachPeople.mimik("ava").lachen()` bzw. `.zwinkern("l")` (`scripts/npcs/face_mimik.gd`), im Test und Film `--mimik=8@ava:lachen;9.5@ava:zwinkern_l`.
Standbilder vom Kopf im Spiel: `tools/character/npc/nahbild.gd` (Aufruf im Kopf). Keine Zähne, der Mund bleibt beim Lächeln zu.

### 5. Ins Spiel

Eintrag in `PEOPLE` in `scripts/npcs/beach_people.gd` (Wege, Plätze, Haltung; Felder stehen darüber). Danach importieren und testen:

```bash
node tools/godot.js --headless --import
node tools/godot.js --headless --fixed-fps 60 -- --strand=1,-9 --set=music=false --quit=20
```

Von selbst dabei: Gehen/Rennen, Stehen mit kleinen Bewegungen, Blick zum Spieler, Ausweichen, Kollision, Stoffsimulation in der Nähe. Über den Köpfen steht kein Name (Nutzervorgabe).
Mitcommitten: `NAME.glb`, die von Godot herausgezogenen Texturen `NAME_NAME_*.png/.jpg` und deren `.import`-Dateien.

## Animation

- **Gehen und Rennen** gelten für jede Figur mit dem MakeHuman-Skelett: `assets/poses/gang.json`, abgespielt von `BeachWalk.gait_pose` (Phase folgt dem Weg,
  der Fuß rutscht nicht; `k` = Beinlänge). Für neue Figuren ist **nichts zu tun**.
- **Stehen, Idle, Hand in der Hüfte**: `scripts/stand_pose.gd` (gerechnet; die Schultern kommen aus dem Mittel des Geh-Clips).
- **Neue Bewegung über Meshy**: fal `meshy/rigging/multi-animation` mit `model_url` = ein `*_up.glb`, `height_meters`, `animation_action_ids` (Nummern aus der
  Meshy-Bibliothek; Gehen und Rennen kommen immer mit). Zuletzt 0,68 USD mit vier Clips. `gang.py` überträgt Schleifen aufs
  Spiel-Skelett (`npc.sh gang` liest `gang/geh_basis.glb` und `gang/renn_basis.glb`): Knochen zuordnen (`MAP`), Schleife suchen, Meshys Schräglage (ca. 10°)
  herausdrehen, Fuß im Stand festhalten. Für eine weitere Schleife dort den Dateinamen in der Schleife `for n in(…)` und in der Ausgabe ergänzen und in `gait_pose`
  bzw. `beach_people.gd` abspielen.

## Haut des Fahrers

Gleiches Verfahren, eigene Skripte unter `haut/` (Rezept „rider“, feste Körperhöhen): `a_koerper.py` Körper → `c_upload.py` Upload-Netze → Retexture wie
oben → `j_textur.py` Mischen, Augenlider, Normal Map, Rauheit → `o_spiel.py` verkleinert nach `assets/characters/haut_neu_*.jpg`. Sie sind als **Vorlage** abgelegt, mit den
Pfaden von damals; vor einer neuen Fahrerhaut die Pfade am Anfang anpassen. Eingaben und Ergebnisse liegen im Arbeitsordner unter `haut/`.

## Warum so (Lehren)

- Kleidung als eigene Lage mit Mindestabstand über dem Körper, dann simuliert. Eine geglättete Körperkopie wird zu eng.
- Stoff und Haut teilen sich die UV, deshalb mischt die KI an den Säumen; `fertig.py` säubert das.
- Augen aus der KI-Textur sind unbrauchbar: MakeHuman-Auge mit umgefärbter Iris.
- glTF dreht die V-Achse der UV2 um (sonst steht der Stoff im Spiel auf dem Kopf).
- `meshy/n1/retexture` ist unscharf und wirkt gemalt, `v7` ist besser.

Wer im Shop arbeitet, läuft keinen festen Weg: `"service": "ava"` bzw. `"romy"` in `PEOPLE`, Ablauf und Armhaltung stehen in `scripts/npcs/ava_service.gd` (Bedienung) und
`romy_service.gd` (Beratung), Gehen und Ausweichen in der gemeinsamen Grundlage `shop_service.gd`.
