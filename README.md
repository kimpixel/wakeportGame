# WakeTheHack

**Wake the Hack** ist ein kleines 3D-Wakeboard-Spiel in **Godot 4.8**: Wakeboarden an einer **2-Mast-Seilbahn** auf einem See, wie man sie in Europa oft findet. Es geht also nicht ums Fahren hinter einem Boot.

![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf) [![Ko-fi](https://img.shields.io/badge/Ko--fi-Kaffee_spendieren-ff5e5b?logo=ko-fi&logoColor=white)](https://ko-fi.com/kimpixel)

## Die Anlage

Nachgebaut ist der **Wakeport am Raunheimer Waldsee** (Hessen). **Auf der Startseite wählst du, an welcher Anlage du fährst: T2 oder T1.** An der anderen fährt ein NPC (blaue Weste) mit Sprüngen und 180ern. An beiden Startstegen steht ein Steuermann mit der gelben Fernsteuerung; der Jubel kommt immer aus dem Startblock deiner Anlage.

- Der Startmast steht am Strand (echte Koordinaten), der Endmast rund 233 m weiter draußen im See (T1: 240 m). Die Endmasten stehen 35 m weiter draußen als in den Geodaten, damit zwischen Features und Wendebojen genug Platz ist (`Lake.END_EXTEND`).
- Ein Stahlseil ist als Schlaufe um zwei Rollen (Ø 30 cm) oben an den A-förmigen Gittermasten gespannt. Der Ufermast von T1 steht höher auf dem Gelände, dort hängt das Seil gut einen Meter höher.
- Ein **Carrier** sitzt fest auf einem der beiden Stränge. Der Motor kehrt an jedem Ende die Richtung um, so wird der Fahrer hin und her gezogen.
- Gelände, Ufer, Wald und Luftbild stammen aus den offenen Geodaten Hessens. Den Strandbereich mit den Hütten habe ich nach Fotos nachgebaut.
- Dichter Mischwald aus Laubbäumen und Kiefern, am Ufer ein geschlossener Waldmantel bis zum Wasser (Kronen mit Blattkarten, in der Ferne vereinfacht). Das Gras am Ufer stammt aus [SimpleGrassTextured](https://github.com/IcterusGames/SimpleGrassTextured) von IcterusGames (MIT, Textur CC0), siehe `assets/grass/`.

## Hindernisse

Die echten Feature-Setups von T1 und T2 stehen modular in [setups/](setups/README.md): ein Bauteile-Katalog mit den echten Modulen (Pipe-Hälften mit an-/absteckbaren Auffahrten, Port Plaza als ein Modul, Spine Kicker aus zwei Kicker M) und mehrere Setups, je eine Datei für beide Terminals. **Auf der Startseite wählst du, welches Setup du fährst.** Aktuell ist „2026 September“, dazu sechs ältere Setups, deren Datum noch als Platzhalter drinsteht.

**6-Stair Pool** (Setup **Pool Party** mit zwei Pools auf Terminal 2 und einem auf Terminal 1, außerdem in Utopia auf beiden Terminals; im Editor als Modul; eigener Challenge-Modus **Pool**): ein schwimmendes Becken mit echtem Wasser. Über die Rampe springst du hinein und fährst im Pool wie auf dem See (gleiches Wasser mit Wellen, Heckwelle und Platscher), am Rand (Coping) kannst du sliden; die Ausgänge stehen etwas höher und beginnen mit einer Safety. Am Ende führt eine breite Treppe mit 6 Stufen zurück in den See, links und rechts davon je ein Ausgang zum Sliden (Down Rail und Down Ledge; im Editor wählbar: Down, Donkey, Low to High, Double Kinked, Flat Down, je als Ledge oder Rail). Die Treppe fährst du nur im **Drift** (Strg) hinunter oder auch hinauf ins Becken, sonst stürzt du. Wer im Becken stürzt, schwimmt zur Treppe und steigt über sie hinaus. **Punkte am Pool** (zählen in der Kombination, die im Becken auch ohne Drift weiterläuft): **Pool Drop** (über die Rampe ins Becken, +100 zu Flugzeit und Drehung), **Pool Gap** (von der Rampe über das ganze Becken, +400 – sehr schwer), **Stair Gap** (aus dem Becken über die Treppe in den See, +200), **Stair Drift** (Treppe im Drift hinunter, 150), **Stair Climb** (Treppe im Drift hinauf ins Becken, 250) und **Pool Coping to …** (vom Rand ohne Absetzen auf den Ausgang, +150 zum Slide).

**Setup-Editor** (Taste auf der Startseite): eigene Setups für T1 und T2 bauen. Links die Bahn von oben (Raster, Seil, Masten, Wenden, Bojen; umschaltbar auf 3D), rechts die Bauteile, alle Hacks aus den echten Setups, die Eigenschaften der Auswahl mit 3D-Vorschau und das Setup selbst (Vorlage laden, Terminal leeren/kopieren, JSON kopieren/einfügen). Teil antippen = auswählen (doppelt = ganzer Hack, Umschalt/Strg = mehrere), ziehen = verschieben, freie Fläche ziehen = Karte bewegen, Rad bzw. + / − = Zoom. Tasten: Pfeile 0,1 m (Umschalt 1 m), Q/E drehen, F Richtung, M spiegeln, Strg+D duplizieren, Entf löschen, Strg+Z/Strg+Y. Zusammenstehende Teile werden als Hack orange markiert. **Speichern** legt ein eigenes Setup an (im Browser bzw. auf dem Gerät gespeichert), es erscheint dann unter FEATURE-SETUP; **Speichern & Fahren** startet gleich.

Im Reiter **Pflanzen** bepflanzt man die Ufer auf dem Luftbild: Pflanze wählen (Schilf, Ufergras, Wiesengras, Strauch, Laubbaum, Kiefer), Pinselgröße und Dichte, dann **Malen**, **Radieren** oder **Automatik** (Stelle wieder dem Spiel überlassen); rechte Maustaste bzw. Werkzeug *Schieben* bewegt die Karte. Das Spiel setzt am Ufer selbst Schilf, Ufergras und Sträucher. Wo man malt oder radiert, gilt nur noch das Gemalte (Bodenpflanzen und Gehölze getrennt). **Pflanzen speichern** baut die Bepflanzung im Spiel sofort neu auf.

Über den weißen Schwimmsteg, den Holzsteg und die Wendebojen fährt man einfach drüber: Die Boje wird unter Wasser gedrückt, der Fahrer macht ein kleines „Ups“. Der blaue Gummiball (in manchen Setups) dagegen muss übersprungen werden.

## Steuerung

Die Fahrphysik ist komplett selbst geschrieben und beruht auf dem Zugseil:
- Das Seil zieht nur, wenn es gespannt ist, und ist etwas elastisch.
- Längs zum Brett bremst das Wasser wenig. Quer dazu hält die Kante dagegen.
- Wenn du schräg zum Seil fährst, schwingst du deshalb nach außen und kannst schneller werden als der Carrier.

Gamepad-Namen wie beim PS4-Controller (Xbox: ✕ = A, ○ = B, △ = Y, Options = Start, Share = Back, PS = Guide). Das Gamepad vibriert bei Landung (je härter, desto stärker), Sturz, Rumpeln und Sprung-Start, brummt leicht auf dem Slider und warnt kurz vor dem Seilabriss; die Lichtleiste (DS4/DualSense) leuchtet in der Farbe der Seilzug-Anzeige (grün – gelb – rot, rot blinkend beim Sturz).

| Taste | Gamepad | Funktion |
|---|---|---|
| ← / → (A / D) | linker Stick ↔, Steuerkreuz ↔ | Über die Kante lenken. In der Luft und beim Raley: drehen. **Auf dem Slider:** je Tipp eine Vierteldrehung, Boardslide ↔ 50-50 (rastet ein). **Rail to Rail:** auf dem Slider Leertaste halten und dabei ←/→ = beim Loslassen seitlich zu dieser Seite abspringen (Hop); steht dort ein Slider (bis ca. 2,8 m Achsabstand), zielt der Hop genau auf ihn, sonst ein kleiner Hop. Die Fangzone des eigenen Sliders zählt dann nicht. In der Luft dreht ←/→ erst wieder, wenn du es einmal losgelassen hast |
| ↑ / ↓ (W / S) | linker Stick ↕, Steuerkreuz ↕ | In der Luft: **Frontroll / Backroll** (nach Ollie, Kicker usw.). Halten dreht, loslassen dreht zur nächsten ganzen Umdrehung aus. Schief landen = Sturz. **Beim Invert** (siehe Leertaste) gleich nach dem Absprung: ↑ = **S-Bend**, ↓ = **Backroll** (Invert-Backroll, seitlich nach außen kopfüber), keine Taste = Raley. Im Drift (Strg): **Drift-Press** (siehe unten). Auf dem Slider: **Nosepress / Tailpress** – schon im Anflug gedrückt, wenn der Sprung gleich auf einem Slider endet und die Zeit für eine Rolle nicht mehr reicht, gibt es keine Rolle, sondern man landet direkt im Press (das Brett kippt schon in der Luft). Wer vom Slider abspringt, kann ↑/↓ gleich halten und rollen; wer mit gehaltenem Press ohne Sprung übers Ende rutscht, bleibt im Press. Auf dem Startsteg: **Sprung-Start** – ↓ halten (Handy ▼), man stemmt sich gegen das anfahrende Seil, der Seilzug lädt sich bis zur maximalen Seilspannung auf (Anzeige „SPRUNG-START %“); dann reißt das Seil einen nach vorne vom Steg in einen großen Sprung (voller Sprung plus Auflade-Power, +100). Die Brettstellung beim Riss entscheidet: **längs zum Seil (50-50) = Nolli**, **quer (mit ←/→ auf dem Steg um 90° gedreht) = Raley Start** – man sitzt tief auf der Kante, Brust zum Seil, und schwingt wie beim Raley um den Griff (+150 dazu). Je genauer längs bzw. quer, desto mehr Power. Vorher loslassen = normaler Start ohne Sprung |
| Strg (zur Not Alt) | ○ oder L2 | **Driften**: Kante gelöst – man rutscht weiter, Lenken ändert die Richtung nicht (nur der Seilzug zieht einen), das Brett lässt sich dabei frei drehen; weniger Wasserwiderstand, also leicht schneller. Nach Sturz: sofort weiterfahren (−1:00) |
| Leertaste halten + loslassen | ✕, oder R2 (analog: so tief gedrückt, so viel Ladung – durchgedrückt sofort voll) | Absprung: ein **Ollie**; voll aufgeladen mit Seilzug über der Marke **RALEY** (Seilzug-Anzeige) und ohne Feature voraus automatisch ein **Invert** – Höhe aus Seilzug plus Tempo (Raley; mit ↑/↓ S-Bend bzw. Backroll). Erst wenn der Invert fast fertig ist, lässt sich drehen – beim Raley bricht ←/→ nach der Streckung den Schwung ab, man schwingt schnell zurück und dreht aufrecht: Raley 180 = **Blind Judge** (links) / **Krypt** (rechts), Raley 360 = **313** (links) / **BS 313** (rechts); Goofy genau andersherum. Von der Zehenkante abgesprungen ist es ein eigener Trick: **Toeside Raley** |
| – | – | Die Anlage startet von selbst nach dem Countdown 3 – 2 – 1 – GO (auch nach R oder einer Bergung am Steg) |
| R | – | zurück zum Startsteg (kostet 2:00 Spielzeit) |
| Z | Touchpad (drücken) | nächstes **Szenario**, alle der Reihe nach (auch auf der Startseite; Handy: ☰ → Nächstes Szenario) |
| 1 – 9, 0, Taste links neben der 1 (`^`), `ß` | – | **Szenario direkt wählen** (auch auf der Startseite und am Strand), Reihenfolge wie in der Auswahl: 1 Early Bird Session, 2 Hochsommer, 3 Kondensstreifen, 4 Gewitter, 5 Regen, 6 Wenn der Himmel aufreißt, 7 Nach dem Schauer, 8 After Hour Raley Session, 9 Sonne hinter den Bäumen, 0 Blaue Stunde, `^` Night Session, `ß` Goldener Oktober. Die weiteren mit Umschalt: **Umschalt + 1** Nikolaus-Session, **Umschalt + 2** Der Boden ist Lava, **Umschalt + 3** Schoko-See. Auf dem **Ziffernblock** (Num an) hat jedes Szenario eine eigene Taste: 1 – 9 und 0 wie oben, **Enter** Night Session, **+** Goldener Oktober, **−** Nikolaus-Session, **\*** Der Boden ist Lava, **/** Schoko-See (`,` ist noch frei). Bleibt gewählt; Z schaltet von dort weiter |
| K | Share | **Outfit würfeln**: Helm, Oberteil, Weste, Hose, Brett und Bindung (beim Fahren und am Strand; wird gespeichert). In der „Nikolaus-Session“ trägst du immer das Nikolaus-Kostüm, wechseln geht dort nicht; beim nächsten Szenario hast du wieder deine Kleidung an |
| Leertaste halten | ✕ | nach Sturz oder Seilverlust: zur Handle schwimmen (Bauchlage, Brett hinten oben). Wer nach 5 s noch nicht schwimmt und nichts gedrückt hat, bekommt ein Panel, das zeigt, was geht und was es kostet |
| + / − (nicht auf dem Ziffernblock; oder Bild ↑ / Bild ↓) | – | Tempo der Anlage (16–40 km/h) |
| – | L1 / R1 (in der Luft) | schnelle halbe Drehung nach links / rechts (mehrmals tippen = 360, 540 …; beim Invert im normalen Drehtempo) |
| C | – | Kamera: Verfolger, Orbit oder Ufer |
| Tab | – | zurück zur Startseite (mit ihr beginnt das Spiel). Im Hintergrund die echte Szene, die Kamera schwenkt langsam von der Seeseite über die gewählte Anlage. Darüber das Menü: Spielmodus, Terminal und Feature-Setup bzw. die Aufgaben, **Einstellungen** (Wetter, Datum, Uhrzeit, Jetzt), **Spiel starten** und daneben **Strand erkunden**. Passt sich an Handy (hoch und quer) und Desktop an |
| Maus / Mausrad | rechter Stick | Umsehen / Zoom. Mit dem Stick: loslassen = Kamera geht gleich wieder hinter den Fahrer; R3 halten + rechter Stick ↕ = Zoom (verstellt die Einstellung „Kamera-Abstand“, wie das Mausrad), R3 kurz tippen = Zoom zurück auf den Standard. Auf der Startseite: Stick ↔ schwenkt die Kamera, ↕ Höhe (R3: Abstand), nach 4 s läuft der Schwenk weiter |
| I | – | Autopilot (fährt auch Features) |
| Esc | PS | **Pause** (Fenster mit Weiter, Einstellungen, Hilfe, Startseite); am Handy pausiert das ☰-Menü |
| P | – | **Pause ohne Menü**: Spiel steht sofort, oben nur „PAUSE“; P läuft weiter (Esc öffnet von dort das Pause-Fenster) |
| O | Options | **Einstellungen** direkt über dem pausierten Spiel (danach geht es weiter); auf der Startseite das Einstellungs-Fenster |
| M | – | Ton aus/an |
| H / F1 | – | Hilfe ein/aus |
| G | – | Seil-Abreißen an/aus (bei „Aus“ wird einem die Handle nie aus der Hand gerissen – dann **keine Rangliste**; auch unter Einstellungen → Spiel → Seilzug-Grenze) |
| Tab / Umschalt+Tab, Pfeile | Steuerkreuz, linker Stick | **Menüs** (Startseite, Fenster, Pause, Challenge): Knopf wählen (weißer Rahmen); in einer Auswahlliste die Zeile, auf einem Schieber ←/→ den Wert |
| Leertaste | ✕ | Menüs: gewählten Knopf drücken (Auswahlbox öffnen, Zeile wählen) |
| Enter | PS | nur in Menüs: **Spiel starten** bzw. Los / Nochmal / Weiter |
| – | L1 / R1 | Menüs: Reiter der Einstellungen wechseln |
| Esc | ○ | Menüs: zurück (Liste oder Fenster schließen; in der Challenge zur Startseite) |
| F11 / Alt+Enter | – | Vollbild an/aus (nur Desktop-Version, nicht im Browser) |
| F3 | – | Debug: Fangzonen der Slider einblenden (gelb; wer im Sprung hineinkommt, gleitet aufs Rail) glattes Plastik (blau; nur rutschen, kein Slide, kein Lenken) und Safetys/Auffahrten und Kicker (orange; fährt man wie einen Kicker, kein Slide), dazu links in der Mitte ein Liveprotokoll der Tricks (Absprung, Hop, Landung, Slide mit Transfer-Kette, Challenge-Wertung) |

**Auf dem Handy/Tablet** (im Browser, wird automatisch erkannt):

| Geste | Funktion |
|---|---|
| – | Start: Countdown 3 – 2 – 1 – GO, die Anlage fährt von selbst los |
| ← / → (unten rechts) | lenken (Standard *Lenkung: Tasten*, Steuerkreuz mit Pfeil hoch/runter) |
| Handy nach links/rechts neigen | lenken statt Tasten, mit Einstellung *Lenkung: Gyro* (volle Neigung bei etwa 25°, hoch- und querformatig) |
| SPRUNG (unten links) halten + loslassen | Absprung (schnell: Raley). Tippen auf den Bildschirm springt nicht |
| SCHWIMMEN (statt SPRUNG) oder Bildschirm halten | nach Sturz: zur Handle schwimmen |
| Pfeil hoch / runter (unten rechts) | in der Luft Frontroll / Backroll (Invert: S-Bend / Backroll), auf dem Slider Nose- / Tailpress |
| DRIFT (links, über SPRUNG) | Kante lösen = Driften; nach Sturz heißt die Taste SKIP: sofort weiterfahren (−1:00) |
| ☰ (links unter der Anzeige) | Menü: Weiter, Einstellungen, Hilfe, Zurück zum Steg (−2:00), Startseite, Ton, Nächstes Szenario, Seil-Abreißen an/aus (aus: keine Rangliste; Spiel pausiert) |

Auf dem iPhone fragt Safari beim ersten Tippen nach der Erlaubnis für Bewegungs- und Ausrichtungssensoren. Ohne sie lenkt man nur mit *Lenkung: Tasten* (Einstellungen → Technik).

Das Handy vibriert kurz bei Landungen, beim Aufschlagen auf ein Feature, beim Rumpeln über Boje/Steg und stärker bei einem Sturz (je nach Wucht). Das geht im Browser nur auf Android; Safari auf dem iPhone unterstützt keine Vibration.

**Wende:** An jedem Wendepunkt liegen drei Bojen:
- **Rote Boje** mittig unter dem Seil: hier rauskanten.
- **Zwei weiße Bojen** links und rechts: um eine davon fährst du herum.

Solange der Carrier noch nicht zurückzieht, schwingst du quer zum Seil um ihn herum und drehst erst dann in die neue Richtung. Das Brett trägt nur mit **Seilzug oder viel Tempo**. Hängt das Seil durch (z. B. in der Wende, wenn der Carrier bremst) und wird man langsamer, sinkt man ein – der Seilzug-Anzeiger oben zeigt es. Ist man ganz eingesunken, ist man **abgesoffen**: Man liegt im Wasser wie beim Wasserstart und steht erst wieder auf, wenn das Seil zieht. Eine gute Wende hält das Seil gespannt: früh seitlich ausschwingen und um den Carrier herumpendeln. Nur wer die Wende schafft, ohne abzusaufen, bekommt **Punkte** (15, um die weiße Boje 30). Der Operator jubelt nur bei großen Tricks ab 300 Punkten.

**Driften (Technik):** Strg halten (am Handy DRIFT) löst die Kante. Das Brett liegt flach auf dem Wasser und greift nicht mehr: Lenken ändert die Fahrtrichtung nicht, man rutscht weiter, und nur der Seilzug zieht einen (zur Seilmitte). Den Schwung nimmst du mit wie im Kettenkarussell: wer nach außen fährt und dann driftet, schwingt im Bogen weiter nach außen um den Carrier. Dafür lässt sich das Brett frei herumdrehen – quer, rückwärts, ganze 360er –, und weil es flach aufliegt, bremst das Wasser weniger: man gleitet weiter. Wozu: mit Schwung durch die Wende gleiten, ohne einzusinken; quer vom Slider abgehen (ohne Drift hakt die Kante ein = Sturz) oder quer landen; Drehungen auf dem Wasser; die Treppe des 6-Stair Pools hinunter- oder hinauffahren (ohne Drift = Sturz). Loslassen = die Kante greift wieder (steht das Brett dabei quer, bremst es hart).

**Drift-Press (Nose-/Tailpress auf dem Wasser):** im Drift ↓ halten (Handy ▼) = Tailpress, ↑ (▲) = Nosepress. Das Brett kippt weit um das belastete Ende, der Oberkörper legt sich nach hinten, die freie Hand streift das Wasser. Man bleibt im Drift und nimmt den Schwung mit. Das Ende im Wasser bremst: längs zur Fahrtrichtung am stärksten, je querer man driftet (Drift-Winkel zwischen Brett und Fahrtrichtung), desto weniger – im goldenen Bereich kurz vor der Grenze gar nicht. So kommt man im Tailpress durch die ganze Wende: hart rauskanten, im Drift das Brett erst weit quer drehen, dann pressen und den Winkel halten. Wie quer man driften darf, hängt vom Tempo ab: erst ab einer Mindestgeschwindigkeit (Marke SWEET im Tempo-Balken) kommt man in den goldenen Bereich, darunter nur bis zu seinem Anfang – wer im Gold zu langsam wird, fällt heraus. Also vorher hart rauskanten. Der Winkel gilt nach links wie nach rechts gleich und zählt von der Fahrtrichtung mit dem gedrückten Ende hinten: Tailpress mit der Nose voraus, Nosepress um 90° versetzt (Brett vorher quer drehen). Zu quer reißt es einen um (Sturz) – mit ←/→ (Handy: neigen, im Press langsam) muss man den Winkel halten. Über dem Fahrer zeigt ein Balance-Bogen den Drift-Winkel (Nadel), den bei diesem Tempo erlaubten Bereich (grün) und die Bremse; F3 zeichnet zusätzlich Fahrtrichtung, Brettachse und Winkelbereiche direkt am Brett ein. Challenge im Modus Driften: Tailpress (Terminal 2, vorderer Wendepunkt). Der Nosepress ist vorübergehend abgeschaltet (↑ im Drift macht gerade nichts).

## Im Browser spielen

**▶ https://kimpixel.github.io/wakeportGame/**

Funktioniert am besten in Chrome, Edge oder Firefox am PC. Einmal ins Bild klicken, damit Tastatur und Maus reagieren.

**Sprachen:** Deutsch, English, Français, Español, Nederlands, Polski, Čeština, Português (Brasil). Standard ist die Sprache des Browsers bzw. Systems, umstellen unter Einstellungen → Spiel → Sprache. English: [README.en.md](README.en.md).

## Nutzungsstatistik

Die Web-Version zählt anonym mit [GoatCounter](https://www.goatcounter.com) (ohne Cookies, ohne IP-Adressen,
keine personenbezogenen Daten): Seitenaufrufe, Gerät (Touch/Desktop), gestartete Spiele (Competition mit
Terminal/Setup, Challenge), Rundenende (Punkte grob), Challenge-Medaillen, Erfolge, Setup-Editor und
Spielzeit-Marken (1, 5, 15, 30, 60, 120 min). Nur auf kimpixel.github.io, nicht lokal, in PR-Vorschauen
oder Tests (`scripts/analytics.gd`).

## Figuren

Fahrer, NPC, Steuermann und Gäste sind realistische Menschen aus **MakeHuman** (MPFB für Blender, alle Assets CC0). Erzeugt werden sie per Skript:

```
blender -b --python tools/character/build_character.py -- rider assets/characters/rider.glb
```

Presets: `rider`, `operator`, `guest_f`, `guest_m`.

Die Haltung wird im Spiel live aus der Physik berechnet, mit einer eigenen IK in `scripts/human_rig.gd`: Füße in den Bindungen, Hände am Griff, Oberkörper gegen den Seilzug. Die Arme sind nie überstreckt: Liegt der Griff zu weit weg, holen die Hände ihn heran.

**Einflugschneise:** Der Wakeport liegt direkt im Landeanflug auf Frankfurt (Betriebsrichtung 07). Alle ein, zwei Minuten kommt ein Jet aus Westsüdwest über den Strand, überfliegt den See im 3°-Gleitpfad in rund 260 m Höhe (Fahrwerk draußen, Lichter an) – Mittelstrecke, Langstrecke oder Jumbo – und ist entsprechend laut (mit Dopplereffekt).

**Wetter, Jahreszeit und Uhrzeit** stellst du auf der Startseite unter Einstellungen ein (Wetter, Datum, Uhrzeit). Die Sonne steht dabei wie in echt am Raunheimer Waldsee (50,01° N, 8,48° E, deutsche Zeit mit Sommerzeit): Mittagssonne im Süden, im Sommer lange Abende, im Winter tief stehende Sonne, nachts Mondlicht und Sterne. Wetter: Sonnig, Heiter, Bewölkt, Bedeckt, Schauer, Regen, Dunst, Schnee. **Jetzt** übernimmt das heutige Datum und die Uhrzeit (läuft dann mit) und holt das aktuelle Wetter am See von open-meteo.com. Auf der Startseite wählst du unter **Szenario** eine feste Stimmung aus Datum, Uhrzeit und Wetter; Standard ist **Zufällig** – dann gibt es nach jedem Spiel ein neues, die Weiter-Taste daneben (Tastatur Z, Gamepad Share) schaltet der Reihe nach zum nächsten, auch im Spiel und am Strand. Der Name steht oben links: *After Hour Raley Session* (Abendsonne), *Early Bird Session* (Morgendunst über dem See), *Hochsommer. Was für eine Hitze* (Mittag im Juli), *Schöne Regen-Session*, *Night Session* (Mond und Sterne), *Sonne hinter den Bäumen* (Baumschatten über der Bahn), *Nach dem Schauer* (die Regenwolke zieht ab, Regenbogen über dem See und helle, warme Abendsonne auf dem Strand; trocken und fast windstill), *Blaue Stunde*, *Goldener Oktober*, *Wenn der Himmel aufreißt* (Vormittagssonne bricht mit langen Lichtstrahlen durch die Wolken bis auf den See) und *Chemtrails, oder Kondensstreifen? ;-)*; außerdem *Gewitter – YOLO* (Blitze ringsum – und ganz selten auch auf dich; am Strand schlagen sie in den Sand ein und hinterlassen glühende Krater, der Wind wirbelt Laub und Becher herum, Schnelli rennt unters Vordach; auch die Seilbahn-Masten trifft es). In der *Nikolaus-Session* treibt Eis auf dem See: das Brett bricht eine dunkle Rinne hinein, die langsam wieder zufriert, und die Features sind aus Eis, mit Schnee und Eiszapfen (gefahren wird wie immer, auch für die Ranglisten). Ganz hinten stehen die verrückten: *Der Boden ist Lava* – der See ist glühende Lava, hinter dem Brett reißt die Kruste auf, statt Gischt fliegen Funken, der Wald und die Palmen brennen, Asche regnet, die Features sind schwarz verkohlt, ihre Rails glühende Stahlrohre, und am Horizont speit der Vogelsberg. Gefahren wird wie auf Wasser, nur wer hineinfällt, qualmt. *Schoko-See, bitte mit Sahne* – der See ist flüssige Schokolade, hinter dem Brett schäumt Sahne, Streusel fliegen, die Features sind aus Waffel mit buntem Zuckerguss, ihre Rails Zuckerstangen, die Wendebojen Kirschen und Marshmallows, der Wald ist aus Zuckerwatte, und am Horizont steht ein riesiger Eisbecher (gefahren wird wie immer, auch für die Ranglisten). „Zufällig“ zieht die beiden nur selten. Das Leben am See folgt der Jahreszeit: im Sommer SUPs und an heißen Tagen Badegäste auf Luftmatratzen und Schwimmringen und eine volle Liegewiese, Haubentaucher, eine Schwanenfamilie, Graureiher, Libellen, in Sommernächten Fledermäuse und Glühwürmchen; im Herbst bunte Bäume und Kranichzüge am Himmel, im Winter kahle Bäume und Eisschollen am Ufer, im Mai Pappelflug. Wetter, Datum und Uhrzeit von Hand (Einstellungen → Welt) gelten nur bis zum Neustart.

**Einstellungen** (Startseite, sechs Reiter; alles außer Wetter und Uhrzeit wird gespeichert):
- **Spiel:** Rundenlänge der Competition *Runde 7:30*, *Runde 10:00*, *Runde 15:00* oder *Freies Fahren* (keine Uhr – oben steht „FREI“, kein Zeitende, keine Strafzeit). Hilfen *Auf dem Slider einloggen* und *Überschlag dreht von selbst zu Ende* – jede ausgeschaltete Hilfe gibt +15 % auf alle Tricks. *Seilzug-Grenze* An / Aus (Aus: Handle wird nie aus der Hand gerissen, dann keine Rangliste – weder Competition noch Challenge; im Spiel G).
- **Fahrer:** Brett aus der Brett-Bibliothek, Stance *Regular* (links vorne) oder *Goofy* (rechts vorne), Helm (acht Designs), Bindung (passend zum Brett oder schwarz), Weste (neun Designs wie echte Wakeboard-Westen: Neopren mit gesteppten Kammern, Schulterpasse, zweifarbig, gerippt, Rauten, Sticker-Collage), Hose (Boardshorts blau oder schwarz, weite lange Hose, Neopren) und Oberteil (nur Weste, T-Shirt schwarz oder weiß oder Hoodie über der Weste, weißes Longsleeve unter der Weste, schwarzes Funktionsshirt ohne Weste; mit kleinen Logos auf der Brust bzw. großem Druck auf dem Rücken). Rechts daneben eine Vorschau des Fahrers: dreht sich von selbst, drehen mit der Maus, dem rechten Stick oder Q / E. Die Kleidung flattert im Fahrtwind und hängt bei Inverts und im Flug der Schwerkraft nach.
- **Welt:** Wetter, Datum, Uhrzeit, Jetzt; **Seillänge** (12–22 m, Standard 16) und **Anlagen-Tempo** (16–40 km/h, Standard 30) deiner Anlage (+ / − im Spiel ändert das Tempo ebenfalls); Flugzeuge *Aus / Normal / Rush Hour*; Fahrer auf der anderen Anlage an/aus; **Holz am Strand** *Verwittert* (wie in echt, Standard) */ Neu* (frisch gepflegt: Shop, Hütten, Möbel, Duschen); **Bäume** *Neu* / *Klassisch* (die früheren, runderen Kronen); **Challenge: Filmteam** *Zufall / Boot / Drohne / Aus*.
- **Technik:** Grafik *Niedrig / Mittel / Hoch / Ultra / Max*, gilt fürs Fahren und für den Strand (Auflösung, Schatten, Baumdichte, Gischt und alle Wasser-Effekte; *Ultra* dazu Filmfarben, feinste Kontaktschatten, klares Poolwasser und Dampf über dem Wasser; *Max* dazu Global Illumination, Lichtstrahlen beim Fahren und Wolken in voller Auflösung, für Videos und starke Grafikkarten; *Ultra* und *Max* nur am Desktop; Standard *Hoch*, am Handy *Mittel*; *Custom*, sobald ein Wasser-Effekt von der Stufe abweicht), Lautstärke für Effekte, Jubel und Flugzeuge, Kamera und Kamera-Abstand (Standard 5 m), am Handy Lenkung (Tasten = Steuerkreuz rechts, Standard, oder Gyro = Handy neigen), Neigungs-Empfindlichkeit und Neigung umkehren.
- **Wasser:** oben dieselbe Grafikstufe (stellt alle Effekte passend ein), Wasserfarbe *Je nach Szenario* (Standard), *Seeblau* oder *Türkis* und jeder Wasser-Effekt einzeln an/aus (dann Grafik *Custom*): Oberflächenstruktur, Spiegelung je nach Blickwinkel, Sonnenglitzern, Licht durch die Wellenkämme, Schaum mit Struktur, spitze Wellen, Durchsicht im Flachen, Spiegelbilder von Wald, Himmel und Features (nur Desktop, zusammen mit der Durchsicht).
- **Musik:** Im Hintergrund läuft **Spiel-Musik**: lizenzfreie Rock-Titel von Pixabay (Quellen in [assets/music/QUELLEN.md](assets/music/QUELLEN.md)), im Browser wird jeder Titel erst geladen, wenn er dran ist. Mit *Titel hinzufügen* wählst du zusätzlich eigene MP3-, OGG- oder WAV-Dateien; sie bleiben auf dem Gerät bzw. im Browser gespeichert. *Quelle*: Spiel-Musik, eigene Titel oder beides (gemischt). Läuft auch in der Pause, bei Jubel und Countdown kurz leiser. Dazu Musik an/aus, Lautstärke, *Nächster Titel* (auch im Pausenmenü) und *Eigene entfernen*. Alternativ öffnet *Skate-Punk bei Spotify* Playlists zum Nebenher-Hören.

**Spielmodi** (Startseite, ganz oben):
- **Competition:** die Runde auf Zeit (Regeln unten). Terminal, Feature-Setup und Rundenlänge sind frei wählbar.
- **Community Challenge** (kurz **Challenge**): Modi mit Challenges, die von Challenge zu Challenge schwieriger werden. Jede Challenge misst einen Wert und vergibt **Bronze, Silber oder Gold**. Der Pokal für die beste Medaille steht in der Auswahl. Vor dem ersten Versuch erklärt ein Fenster Ziel, Steuerung, Tipp und die Schwellen. Jeder Versuch setzt dich in voller Fahrt kurz vor die Stelle, auch die Kamera. Nach einem Sturz (oder verpasstem Feature) gibt es kein Bergungs-Fenster: du siehst den Sturz noch gut eine Sekunde, dann geht es mit dem nächsten Versuch weiter. Nach einem gewerteten Versuch fährt man noch kurz aus, dann: Leertaste = nochmal, N = nächste Challenge, Esc = Startseite; während der Fahrt R = neuer Versuch. Gefahren wird immer auf Terminal 2 mit 30 km/h und 16 m Seil, damit die Werte vergleichbar sind. Gefilmt wirst du dabei (Einstellung *Challenge: Filmteam*, Standard Zufall) entweder vom **roten Kunststoffboot** von T2 – hinten einer am Außenborder, in der Mitte steht eine mit der Kamera; das Boot fährt seeseitig etwas vor dir mit und wartet vor den Wenden – oder von einer **FPV-Drohne**, die vorne-seitlich über dir fliegt; ihr Pilot steht mit FPV-Brille und Funke auf dem Startsteg. Das Filmteam fotografiert beim Absprung, am höchsten Punkt, bei der Landung und auf dem Slider; nach einem gewerteten Versuch zeigt das Ergebnisfenster die Fotos. Ohne Challenge liegt das Boot am weißen Steg.
  - **Wenden** (3 Challenges): Wende am Endmast, Ufer-Wende, Wende außen um die weiße Boje. Gemessen wird, wie tief man einsinkt. Abgesoffen = kein Wert.
  - **Kicker** (3): Kicker M ohne Absprung, Kicker M mit Absprung, Kicker L mit Absprung. Gemessen wird die größte Höhe über dem Wasser. Kicker M und L stehen nebeneinander wie in Setup B.
  - **Slider** (9) auf einem eigenen Setup: rechts vier Slider hintereinander (Full Pipe, Rail, A-Frame, Pipe), links ein 100 m langes Rail. Challenges: auf die Full Pipe, Boardslide (am Ende gerade stellen), Boardslide mit Drift-Abgang, Umspringen, Nose-/Tailpress, Long Rail, Slider-Kette, **Ollie in Boardslide Nosepress** (Ollie direkt auf die Full Pipe, quer, Nosepress; Meter), **Slider Special** (an jedem Slider der Kette eine feste Kombination: 1. Full Pipe Ollie on – 50-50 Nosepress, 2. Rail Ollie on – Boardslide Tailpress, 3. A-Frame Ollie on – Boardslide Nosepress – 180 out, 4. Pipe Ollie 180 on – 50-50 Tailpress – 360 out; „Ollie on“ = aus dem Wasser direkt auf den Slider springen, nicht über die Auffahrt; Press mehr als die halbe Slide-Zeit; gezählt werden die geschafften Slider).
  - **Sprung-Start** (4) vom Startsteg (die Anlage fährt bei GO los, ↓ schon beim Countdown halten): Nolli (Höhe), Nolli mit Drehung (180/360/540), Raley Start (Höhe, Brett quer), Raley Start mit S-Bend, Backroll oder Drehung (Punkte).
  - **Driften** (4): 360er im Drift zwischen den roten Bojen (fünf in die eine, fünf in die andere Richtung; gezählt: volle Umdrehungen des Bretts im Drift, höchstens fünf je Richtung), die Wende am Endmast durchgleiten (Anteil der Wende im Drift, ohne einzusinken – vorher Schwung holen), nach einem Feature driften (Terminal 2, Juli & August, von der Mitte Richtung Steg; längster Drift direkt nach einem Feature, ab 10 m Bronze), Tailpress im Drift (Anteil der Wende im vollen Press, siehe Drift-Press oben).
  - **Invert Training** (8) nach der Ufer-Wende: Raley – Höhe, Raley – Weite (Absprung bis Landung), Krypt, Blind Judge, 313, S-Bend, Backroll (noch in Arbeit), Special – S-Bend to Blind (außer Raley – Weite je Höhe). Es zählt nur genau dieser Trick (ein Toeside Raley ist kein Raley) – mehr Drehung oder ein Extra ist daneben („Junge mach mal langsam!“). Spätestens an der nächsten Wende ist der Versuch vorbei.
  - **Rail to Rail** (2) auf einem eigenen Setup: auf dem Slider Leertaste halten, dabei ←/→, loslassen = seitlich auf die Nachbar-Pipe springen. **Pipe to Pipe** (rechts zwei Pipes nebeneinander, 0,8 m Lücke: von der äußeren, kurzen auf die innere, lange) und **Pipe to Pipe to Pipe** (links drei versetzte Pipes wie eine Treppe zur Seilmitte, zweimal hinüber). Gemessen werden die gerutschten Meter auf der letzten Pipe – je früher der Transfer, desto mehr. Wer zwischendurch ins Wasser kommt, hat keinen Wert.
  - **Transfer** (4) auf den echten Setups: Klein (Terminal 2, Setup C: von der Pyramid aufs A-Frame Rail), Groß (Terminal 1, Setup A: vom Wedge auf die Down Ledge), Special (Terminal 2, Setup D: Ollie auf die Transition Curb, von dort auf die Down Ledge), Special Press (dasselbe mit Nosepress auf der Ledge, Sekunden im Press). Klein, Groß und Special messen die **Sprunghöhe** (höchster Punkt im Flug vom Start-Feature aufs Ziel): so hoch wie möglich abspringen und den Slider trotzdem noch erwischen. Gezählt wird nur, wer auf dem Start-Feature fährt, von dort abspringt und aus der Luft aufs Ziel kommt – das Ziel von vorne anzufahren oder aus dem Wasser seitlich draufzuspringen zählt nicht.
  - **Pool** (12) am 6-Stair Pool auf einem eigenen Setup mit drei Pools: Pool Drop (Höhe und Weite), Treppe runter und Treppe hoch im Drift (Tempo), Coping (Meter auf dem Rand), Coping to Ledge (Rand und Ausgang in einem Zug), Stair Gap (Weite), Pool Special (Pool Drop und Treppe als Kombination, Punkte) und die Ausgangs-Serie: Donkey Rail, Low to High Ledge, Double Kinked Rail, Flat Down Ledge (Meter auf dem Ausgang).
- **Strand erkunden** (Knopf neben *Spiel starten*): zu Fuß über den ganzen Strand: Shop mit Terrasse und Gang zu den Umkleiden, Grillhütte, Starthütte und Stege von Terminal 2, Lounge mit Treppe und Steg von Terminal 1. Bei schönem Wetter ist der Strand voll: Familien mit Kindern und Kinderwagen, Freundinnen auf Handtüchern, Kumpels mit Hund, volle Picknicktische und Boarder auf dem Weg zum Steg. Ava bringt Flammkuchen, Pizza, Bier und Cocktails aus dem Shop. Pfeile / WASD laufen, Umschalt rennen, Leertaste springen, **Alt = Aktion**, Maus umsehen (Klick fängt sie), Mausrad Abstand, **Bild ↑ / Bild ↓ Startpunkt wechseln** (Blaues Tor, Terminal 1, Terminal 2, SUP-Steg, Strand; man kommt am Strandeingang zwischen Terminal 1 und Shop an), R zurück zum gewählten Startpunkt, K Outfit würfeln, Z bzw. 1 – 9 Szenario, Tab Startseite; Gamepad: linker Stick laufen, Kreuz springen, Kreis rennen, Dreieck Aktion, L2 / R2 Startpunkt wechseln, rechter Stick umsehen; Handy: Pfeiltasten, SPRUNG, RENNEN, AKTION, Finger ziehen zum Umsehen. **Aktionen** (unten im Bild steht, was gerade geht): auf freie Stühle, Bänke und Picknicktische setzen (aufstehen mit Alt oder einfach loslaufen), die Türen der Toiletten und des Pissoirs öffnen und schließen, ein Leihbrett nehmen, unter dem Arm tragen und irgendwo ablegen oder zurückstellen, **mit dem Brett auf einen der beiden Startstege gehen und losfahren** (Competition an diesem Terminal, mit genau diesem Brett), im Sitzen **bei Ava bestellen** (← / → wählen, Alt bestellt; nicht bei Gewitter, Schnee und nachts), sich an die Stegkante setzen und die Füße ins Wasser hängen, sich auf ein freies Handtuch legen, den Hund streicheln, duschen. **SUP fahren**: auf dem weißen Schwimmsteg neben ein Leih-SUP stellen und Alt drücken, dann mit ↑ / ↓ paddeln und mit ← / → drehen, Umschalt paddelt kräftig und mehr als doppelt so schnell (Handy: Pfeiltasten und RENNEN). Man kann über den ganzen See fahren und überall absteigen, wo ein Steg oder flaches Ufer neben dem Brett liegt; dort wartet es, bis man wieder aufsteigt. R bringt einen zurück an den Strand und das Brett an seinen Platz. **Boot fahren**: Schneller geht es mit dem roten Boot am weißen Steg neben dem Startsteg von Terminal 2: danebenstellen, Alt, die Figur zieht es heran, steigt ein und setzt sich an die Pinne. ↑ Gas (25 km/h), Umschalt Vollgas (41 km/h), ↓ bremsen und rückwärts, ← / → lenken (Handy: Pfeiltasten und RENNEN). Aussteigen kann man an jedem Steg und flachen Ufer, dort bleibt das Boot liegen; Über Kicker, Boxen und Rails fährt es einfach drüber und springt mit Tempo. R bringt es zurück an seinen Platz. Man kommt im T-Shirt an den Strand: Helme und Westen, die dort liegen, kann man anziehen, in der Umkleide im Shop die ganze eigene Ausrüstung an- und ausziehen. Beim Losfahren hat man immer Helm und Weste an. Keine Uhr, keine Punkte, keine Rangliste. Wer in die Nähe von Schnelli, Ava, Cliff, Flippy, einem Boarder oder einem Steuermann kommt, bekommt einen **Fistbump** (die eigene Figur erwidert von selbst, je Person höchstens einmal pro Minute – nur Schnelli kann nie genug davon bekommen). Springen: Leertaste kurz tippen = niedrig, halten = höher, im Rennen ein weiter Satz.
- **Jeder Start beginnt mit einem Countdown 3 – 2 – 1 – GO**, angesagt auf Englisch („three, two, one, go“). In der Competition fährt die Anlage bei GO los (auch nach R zurück zum Steg); in den Challenges steht das Spiel bis GO.
- **Geheime Erfolge** (Taste *Erfolge* auf der Startseite): eine Liste mit 12 ausgegrauten Einträgen. Was es gibt, steht erst da, wenn man es geschafft hat – im Spiel kommt dann die Meldung „Geheimer Erfolg freigeschaltet“. Bleibt im Browser bzw. auf dem Gerät gespeichert.
- **Rangliste** (Taste *Rangliste* auf der Startseite): die besten Fahrer der gewählten Challenge bzw. Competition (je Terminal, Setup und Rundenlänge), dein eigener Platz ist hervorgehoben. Oben in der Auswahl stehen alle Disziplinen, in denen schon jemand eingetragen ist (vorgewählt ist das gewählte Spiel). Deine Bestwerte kommen automatisch hinein, ohne Namen als **„Anonym #…“**; speicherst du dort – oder direkt im Ergebnisfenster nach einem gewerteten Versuch bzw. einer Runde – einen **Namen**, stehen alle deine Einträge unter diesem Namen. Der Platz steht im Ergebnisfenster bzw. unter dem Titel. Mit Seilzug-Grenze Aus gibt es keine Rangliste. Competition zählt nur mit 30 km/h und 16 m Seil, nicht im Freien Fahren und nicht auf eigenen Setups. Ändert sich eine Challenge oder ein Setup, beginnt deren Rangliste neu. Schalter *In der Rangliste erscheinen* auf Aus löscht Name und alle Einträge und sendet nichts mehr. Oben im Fenster wählst du Competition oder Challenge, dann Rundenlänge bzw. Modus, dann die Disziplin. Auf der Startseite steht rechts unten die kurze Rangliste zu deiner aktuellen Auswahl (wenn Platz ist). Im Spiel steht rechts in der Mitte eine **kurze Rangliste**: die ersten drei und deine Position mit den Nachbarn – in der Competition wandert „DU“ live mit deinen Punkten nach oben (darunter: wie viel noch bis zum nächsten Platz; wen du überholst, steht kurz oben), dein bisheriger Rekord steht mit Platz und einer Raute in der Liste – knackst du ihn, verschmelzen beide und „DU“ wird gold. Schmal am Rand (Punkte klein unter dem Namen), am Handy hochkant nur die Plätze. Gilt keine Rangliste (Freies Fahren, Seilzug-Grenze aus, anderes Tempo/Seil, eigenes Setup), steht dort stattdessen warum. Server: [server/README.md](server/README.md).

**Spielregeln (Competition):** Eine Runde dauert **7:30** (Uhr oben links), sie beginnt nach dem Countdown mit dem Start vom Steg. Es zählen die Punkte in dieser Zeit. Danach bringt dich der Operator nur noch zum Start; du bleibst im Spiel, ein Fenster zeigt groß deine Punkte und deinen Platz in der Rangliste – **Erneut spielen** (Leertaste) oder **Zurück** zur Startseite (Esc). Die Punkte oben bleiben bis zum Neustart stehen. **Punkte:** Slides zählen am meisten: 150 Grundpunkte, dazu 150 pro Sekunde und 100 für den Boardslide. Wer auf einen Slider kommt, rastet in die nächste Stellung ein: eher längs im **50-50**, eher quer (über 45°, z. B. in der Luft gedreht) im **Boardslide**; mit ←/→ (Handy: deutlich neigen) springt man in 90°-Schritten zwischen Boardslide und 50-50 um – jeder Wechsel bringt 80 extra und zählt im Namen mit (z. B. „Boardslide to 50-50“). Nose- oder Tailpress (mehr als die halbe Slide-Zeit gehalten) bringt 100 extra. Wer per Hop direkt von einem Slider auf einen anderen springt (Rail to Rail), bekommt für den neuen Slide 100 extra, er heißt dann z. B. „Transfer 50-50 – Pipe“. **Abgang:** Wer mit quer stehendem Brett vom Slider ins Wasser fährt oder quer landet, stürzt – vorher gerade stellen (Tipp ←/→ zurück auf 50-50, auf der Abfahrt drehen) oder beim Abgang Strg (Drift) halten, dann rutscht das Brett quer weiter. **Anprall:** Wer auf dem Wasser gegen ein Feature fährt, stürzt nicht sofort: streift man es flach oder kommt langsam (bis ca. 9 km/h in die Wand hinein), fängt man sich ab – das Brett schlägt hörbar gegen das Plastik, man wackelt kurz und gleicht mit dem Arm aus, prallt etwas ab und rutscht an der Wand entlang weiter. Frontal mit Tempo = Sturz. Auf Rail und Pipe gibt es das 1,5-fache, auf dem Transition Rail das 1,3-fache. Airs und Drehungen bringen weniger, 50 pro Sekunde Flugzeit und 50 pro 180°. Ein einfacher Sprung heißt nach dem Absprung: **Ollie** (aus dem Wasser), **Kicker Air** (vom Kicker, Wedge, Bump oder von der Transition Curb) oder **Safety Air** (von einer Safety bzw. Auffahrt). In der Luft geht der Fahrer in die Knie (am höchsten Punkt am tiefsten), streckt sich vor der Landung und federt sie in den Knien ab. Ein Raley bringt 150 extra, jeder Frontroll oder Backroll 300, S-Bend oder Invert-Backroll 300 zum Raley dazu. **Kombinationen** zählen am meisten, entstehen aber **nur auf Features**: Wer von einem Feature direkt aufs nächste kommt, z. B. Ollie vom Kicker auf das Rail, Boardslide, Transfer aufs nächste Rail (Rail to Rail), bekommt für den 2. Trick das Doppelte, für den 3. das Dreifache usw. Ein Sprung aus dem Wasser auf ein Feature (auch ein Invert) beginnt eine Kombination. **Sobald du wieder normal aufs Wasser kommst, ist sie vorbei** – Sprünge auf dem Wasser zählen also nur einzeln. Ausnahmen: Landest du vom Feature im **Drift** (Strg halten) und driftest ohne Absetzen bis zum nächsten Feature, läuft die Kombination weiter. Und das Wasser im **Becken eines Pools** zählt wie ein Feature – dort läuft sie auch ohne Drift weiter, der nächste Trick heißt dann „Pool Ride to …“ (z. B. „Pool Ride to 50-50 – Pool Coping“). Ein Sturz oder Absaufen beendet sie ebenfalls. Der Operator jubelt nur bei richtig großen Punkten (ab 1000 für einen Trick). Wer stürzt, muss zur Handle schwimmen und verliert Zeit, je weiter weg vom Seil desto mehr. Große Sprünge sind also ein Risiko. Abkürzungen kosten Strafzeit: Strg nach einem Sturz −1:00 (dafür bist du sofort direkt unter dem Seil und fährst weiter; steht dort ein Feature unter dem Seil, davor oder dahinter – dorthin bringt auch der Operator die Handle nie), R zurück zum Steg −2:00. Der Wasserstart geht immer Richtung des weiter entfernten Wendepunkts.

**Sturz und Bergung wie an der echten 2-Mast-Anlage – niemand muss zurück zum Start:** Wer zu viel Zug bekommt, verliert die Handle (kein Sturz), gleitet aus und sinkt ins Wasser. Nach einem Sturz oder Seilverlust fährt der Operator den Carrier so, dass die Handle auf deiner Höhe neben der Seillinie liegt. Dann schwimmst du in Bauchlage hin (Leertaste halten, am Handy Bildschirm halten), (immer großzügig um die Features herum – wer hinter einem Feature stürzt, schwimmt länger), greifst die Handle und es geht mit einem Deep-Water-Start weiter: liegen bleiben, bis das Seil spannt, dann langsam aufstehen. Mit Strg (am Handy DRIFT) geht es sofort weiter, Richtung des weiter entfernten Wendepunkts. NPC und Autopilot machen das selbst. Nur wer an Land oder im Steg landet, startet am Steg neu (oder mit R).

Beim Sturz wird die Figur zur **Ragdoll** (`scripts/ragdoll.gd`): Physik-Knochen mit Gelenkgrenzen, Wasserdämpfung und Auftrieb an der Oberfläche. Die Weste dreht den Fahrer auf den Rücken, das Brett bleibt an den Füßen. Am Griff bilden die Hände eine Faust um die Stange (Finger darüber, Daumen darunter).

## Brett und Bindungen

Das Twin-Tip-Board (`scripts/wakeboard.gd`) hat einen nach einem echten Cable-Board gemessenen Umriss, durchgehenden Rocker und dünnere Kanten. Die Grafik kommt aus `shaders/wakeboard.gdshader`: oben schwarz mit Zeitungscollage, unten creme mit großem S. Die Bindungen sind hohe Schuhe mit Riemen, Camo-Feld und weißer Sohle, erzeugt per Skript:

```
blender -b --factory-startup --python tools/board/build_boot.py -- assets/board/boot.glb
```

Wahlweise gibt es eine schwarze Bindung als fertiges 3D-Modell: per KI erzeugt (Bildvorlage, dann Bild → 3D mit Rodin, Quellen in `blender/ki_teile/`) und für das Spiel aufbereitet (ausrichten, Größe, Dreiecke reduzieren, Texturen verkleinern):

```
blender -b --factory-startup --python tools/character/prep_ki_teile.py -- bindung
```

**Helm:** eine Form für alle Figuren (`assets/characters/helmet.glb`, am Kopf des Fahrers gebaut), die Designs sind nur Farben und Muster im Shader `shaders/helmet.gdshader` (Liste in `scripts/helmet.gd`); das Motiv vom „Roten Hecht“ ist eine eigene Zeichnung:

```
blender -b --factory-startup --python tools/character/build_helm.py -- . assets/characters/helmet.glb
node tools/character/build_helm_motiv.js
```

**Foto-Texturen:** Ober- und Unterseite (`assets/board/top.png`, `bottom.png`) sind aus einem Produktfoto ausgeschnitten. Ansicht 0 ist oben, 1 ist unten. Fehlen die Dateien, zeichnet der Shader ein eigenes Design.

```
godot --headless --path . --script tools/board/make_texture.gd -- foto.png 1 assets/board/bottom.png
```

## Lokal starten

1. [Godot 4.8](https://godotengine.org/download/archive/) herunterladen (genau diese Version, siehe [CONTRIBUTING.md](CONTRIBUTING.md)).
2. Im Projektmanager diesen Ordner importieren (`project.godot`).
3. Mit **F5** starten.

## Geodaten

Grundlage sind die **offenen Geobasisdaten Hessen** der Hessischen Verwaltung für Bodenmanagement und Geoinformation (HVBG):
- **DGM1:** Geländemodell mit 1 m Raster
- **DOM1:** Oberflächenmodell; die Differenz zum Geländemodell ergibt die Baumhöhen
- **DOP20:** Luftbilder

Die aufbereiteten Daten liegen in `assets/geo/`. Neu laden kannst du sie mit:

```
cd tools
node fetch_geodata.mjs
```

## Projektaufbau

| Datei | Inhalt |
|---|---|
| `scripts/rider.gd` | Fahrerphysik und Steuerung. Die Werte zum Feintuning stehen oben in der Datei |
| `scripts/cable_system.gd` | Masten, Rollen, Seilschlaufe und Abläufe des Carriers (Wende, Anfahren) |
| `scripts/water.gd`, `shaders/water.gdshaderinc` (+ `water.gdshader`, `water_depth.gdshader`) | Wasser: Grundwellen, Heckwelle und Aufprallwelle beim Landen. Physik und Grafik nutzen dieselbe Höhenfunktion. Effekte einzeln schaltbar (Reiter Wasser) |
| `scripts/spray_sheet.gd`, `scripts/spray.gd` | Gischt: **Wasserwand** (zusammenhängender Vorhang beim Schneiden, Stärke aus Seilzug, Tempo, Winkel und Sprung-Ladung) und **Tropfen** (weiche Wolken-Sprites: Kante, Landung, Drift-Press, Hecht, Boot) |
| `scripts/chase_camera.gd` | 3rd-Person-Kamera |
| `scripts/lake.gd` | Maße der Anlage T2 (Masten, Rollen, Startsteg) |
| `scripts/geo.gd` | Lädt die Geodaten und rechnet zwischen echten Koordinaten und Spielkoordinaten um |
| `scripts/terrain.gd`, `shaders/terrain.gdshader` | Gelände mit Luftbild und Wald |
| `scripts/beach.gd` | Strandbereich (Hütten, Stege, Hauptgebäude, Palmen …) |
| `tools/export_strand.ps1` | übernimmt den Strand aus dem Blender-Master ins Spiel |
| `scripts/beach_props.gd` | Strand-Objekte aus Blender (Stühle, Palmen, Ufermasten, Mülltonnen, Picknicktische, Grillhütte) |
| `scripts/beach_walk.gd` | Strand-Modus: zu Fuß über den Strand (Figur, Kollision, Kamera) |
| `scripts/beach_sup_ride.gd`, `scripts/sup_stroke.gd` | SUP fahren (Strand-Modus): auf- und absteigen, paddeln, Haltung |
| `scripts/beach_boat_ride.gd` | Boot fahren (Strand-Modus): einsteigen, Gas, lenken, aussteigen, Haltung an der Pinne |
| `scripts/boat_hull.gd` | das Boot auf Features: aufgleiten, abheben, landen |
| `scripts/lake_ride.gd` | gemeinsame Grundlage für SUP und Boot: Bewegung auf dem See, Anstoßen, fester Boden zum Aussteigen |
| `scripts/beach_actions.gd`, `scripts/beach_doors.gd` | Aktionen am Strand (Alt): setzen, Türen, Brett tragen und losfahren, bei Ava bestellen, Helm/Weste, Umkleide, Dusche, Hund |
| `tools/fetch_geodata.mjs` | Lädt und bereitet die Geodaten auf |
| `scripts/main.gd` | Szenenaufbau, Eingabe, Spielablauf (Runde, Strafzeiten, Wenden), Startseite, Test-Argumente |
| `scripts/training.gd`, `scripts/challenge.gd` | Challenges: Aufgaben und Medaillen-Schwellen, Ablauf eines Versuchs |
| `scripts/features/` | Feature-Setups laden, Form = Physik = Grafik der Bauteile, Hack-Erkennung |
| `scripts/ui/` | Startseite, Setup-Editor, Pause, Challenge-Fenster, Handy-Tasten, Menü-Navigation |
| `scripts/leaderboard.gd`, `server/` | Online-Rangliste (Spiel) und Cloudflare Worker + D1 (Server) |
| `scripts/loc.gd`, `locale/*.po`, `tools/i18n.js` | Sprachen (gettext): Texte im Code mit `tr()`, Übersetzungen je Sprache in `locale/`, Abgleich mit `node tools/i18n.js extract` |

Ausführlich (alle Dateien, Regeln und Entscheidungen): [CLAUDE.md](CLAUDE.md) und je Thema [.claude/rules/](.claude/rules/).

Testlauf ohne Fenster:

```
godot --headless --path . --fixed-fps 120 -- --autotest --quit=120
```

## Unterstützen

Das Spiel ist kostenlos und Open Source, ich entwickle es in meiner Freizeit (und zahle die KI-Werkzeuge dafür selbst). Wenn es dir gefällt, freue ich mich über einen Kaffee: **[ko-fi.com/kimpixel](https://ko-fi.com/kimpixel)**. Auf der Startseite im Spiel steht derselbe Link.

## Lizenz

[MIT](LICENSE) – du darfst den Code frei verwenden, verändern und weitergeben, solange der Lizenzhinweis erhalten bleibt.

**Ausgenommen:** `assets/board/top.png` und `assets/board/bottom.png` zeigen ein Board von Slingshot. Foto, Grafik und Logo © Slingshot. Sie stehen nicht unter der MIT-Lizenz und dürfen nicht weiterverwendet werden.
