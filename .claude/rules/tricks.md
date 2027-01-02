---
paths:
  - "scripts/rider.gd"
  - "scripts/*_pose.gd"
  - "scripts/{human_rig,ragdoll,chase_camera,anim_recorder}.gd"
  - "assets/poses/**"
  - "tools/animation/**"
  - "tools/{retarget_mocap,export_pose}.py"
---

# Tricks, Haltung des Fahrers, Kamera, Sturz

## Tricks/Optik

Tricks/Optik:
- **Ollie** = normaler Sprung aus dem Wasser; Name nach Absprung (`Rider._launch_surface`): Ollie / **Kicker Air** / **Safety Air**. Haltung: in der Luft am höchsten Punkt am tiefsten in den Knien (`AIR_KNEES`), vor der Landung gestreckt, Landung abfedern (`LAND_TIME`). **Raley** nur mit viel Seilzug: ≥ `RALEY_TENSION` 3358 N beim Absprung (Marke RALEY in der Seilzug-Anzeige, F4), Sprung aufgeladen ≥ `RALEY_LOAD` 0,8; Höhe = voller Sprung + `RALEY_ROPE` je 1000 N über der Schwelle + `RALEY_PER_SPEED` × Tempo (bis `RALEY_MAX_VY`); Ollie wächst kaum mit dem Tempo (`POP_ROPE` klein),
  **kein Feature voraus** (damit man schräg auf Features springen kann). Pose nach Fotoserie:
  Körper schwingt um den Griff, am höchsten Punkt kopfüber unter dem Brett, Hohlkreuz, Knie
  angewinkelt, **Griff vor dem Gesicht** mit angewinkelten Armen (nicht hinter dem Kopf).
- **Frontroll eingerollt** (Knie zur Brust), **Backroll gestreckt** – beides nur bei normalen Sprüngen (Ollie, Kicker …).
- **Inverts** (`Rider._invert`): aus dem Raley-Absprung gibt es keinen Frontroll/Backroll. ↑/↓ nur ganz am Anfang
  (`INVERT_PICK`, gehaltene Taste vom Steg zählt erst nach Loslassen) wählen den Trick, sonst Raley:
  **↑ = S-Bend** (eine ganze Drehung um die Achse **Handle → Brett**, der Körper hängt an der Handle; Haltung aus der Bewegungstabelle
  `scripts/sbend_pose.gd` `SBendPose`, abgelesen aus zwei Videos des Nutzers und von ihm freigegeben, angewendet in `Rider._apply_sbend`: Hüfte und Brett
  drehen vor, Schultern folgen, **Brett über dem Kopf** (Schwung bis 126°), **Ellbogen immer nach unten zum Körper**, nie seitlich weg; Landehaltung schon bei
  `UPRIGHT` 76 % der Flugzeit, damit danach noch Drehungen passen. Nur Optik: wann ←/→ freigegeben ist, rechnen `_gate_swing`/`_gate_roll` mit
  `SBEND_FROM/TO` unabhängig davon; F4 „Luft“: `SBEND_SWING`, `SBEND_HANDLE`), **↓ = Backroll** als Invert (ganz anders als vom Kicker: kein Raley-Schwung) aus dem **Mocap-Clip**
  `assets/poses/raley_backroll.json`: Rokoko-Aufnahme `blender/raley_backroll_mocap.fbx` aus einem Zeitlupen-Video einer echten
  Fahrt (goofy, 30 fps, Bildnummern Video = FBX), Bild 23 (Startpose ≈ ausgefahren mit geladenem Sprung) bis 130 (wieder waagrecht),
  umgerechnet mit `tools/retarget_mocap.py` (Knochen-Zuordnung, T-/A-Pose-Ausgleich über Gelenk-Richtungen, ausgerichtet an der Brust).
  **Drehung wie in der Aufnahme** (Nutzer: dort ist sie richtig): eine volle Drehung (ca. 340°) um eine **schräge Achse** zwischen Brust
  und Senkrechter – erst zur Seite, dann über Kopf. Die Füße der Aufnahme sind ungenau (hintereinander), darum dreht das **Brett mit dem
  ganzen Körper** (je Bild `board` = Drehung gegenüber Bild 23 aus Becken→Hals und Hüftlinie). Nicht in eine gerade Rolle um die
  Brust-Achse zwingen (früher per ROLL-Stützpunkten aus dem Video: sah nur noch „gerade über Kopf“ aus). **Ablauf**: ↓ beim Loslassen eines Raley-Sprungs
  (`_backroll_wanted`) = **Absprung sofort, physikalisch genau wie ein Raley** (Höhe, Richtung, Seilzug), der Clip beginnt bei der
  Startpose: Brett durchs Wasser drücken und herausreißen (bis Bild 58, `pop`) läuft schnell am Anfang des Flugs. **Keine Phase auf dem
  Wasser** (früher `_iback_pre`: ca. 0,6 s weiter auf dem Wasser – Seilzug lief bis zum Anschlag, das Seil drehte den Schwung nach innen
  und man sprang in die falsche Richtung); ↓ erst in der Luft (`INVERT_PICK`) = Clip ab dem
  Absprung-Bild. `Rider._apply_backroll_clip`: Körper aus dem Clip, Schwerpunkt bleibt im Fahrer (Höhe/Flugbahn = Raley-Physik), Brett
  nach `board`, Füße in die Bindungen, Knie und Ellbogen wie im Clip, **beide Hände immer an der Handle**. Clip läuft **immer gleich
  schnell** (`IBACK_SPEED` 2: Zeitlupe; **erste Hälfte** – rausreißen bis kopfüber – geht am schnellsten: × `IBACK_FAST` 2; zusammen ca.
  0,45 s + 0,9 s), Drehen (←/→) ab `INVERT_SPIN_BACK` 70 % des Clips (Nutzer); Landung vor `IBACK_LAND_OK` 93 %
  (Bild ca. 124) = Sturz „Backroll nicht geschafft!“. Je +300 (`INVERT_POINTS`) zum Raley.
  **Regel: erst wenn ein Invert fast fertig ist, kann ein weiterer Trick folgen** – Drehen (←/→) erst ab
  `INVERT_SPIN_RALEY` (Körper halb zur Landung zurück) bzw. `INVERT_SPIN_BACK`. **←/→ nach der Streckung** (`RALEY_STRETCH`;
  S-Bend: nach der Längsdrehung) **bricht den Raley-Schwung ab** (`_raley_cut`, schnell zurück mit `RALEY_CUT_RATE`), gedreht wird
  erst aufrecht (`RALEY_SPIN_ANG`) – damit die Drehung in aufrechter Haltung passiert. Immer normales Drehtempo – eine 313 danach soll sauschwer sein (nur mit sehr viel Höhe).
  **Toeside ist ein anderer Trick** (Nutzervorgabe): Inverts von der Zehenkante sehen anders aus oder gehen gar nicht und brauchen eigene Haltung und
  eigenen Namen. Fertig: **Toeside Raley** (`_raley_toe`, beim Absprung festgelegt; Bewegungstabelle `scripts/toe_raley_pose.gd` `ToeRaleyPose` nach
  einem Video, `Rider._apply_toe_raley`): Körper liegt oben auf der Seite, Brust in Fahrtrichtung, Brett fast senkrecht, hinterer Fuß oben,
  Handle vor dem Kinn. Nur Haltung und Name: Flugbahn, Punkte und Dreh-Freigabe wie beim Raley. Mit Drehung vorerst „Toeside Raley 180/360“
  (nicht Blind Judge/Krypt/313); im Invert Training zählt er nicht als Raley. ↑ und ↓ toeside noch wie heelside (Ersatz offen).
  Namen: **nach der offiziellen Liste, `tools/tricks/TRICKLISTE.md`** (Nutzervorgabe, vor jedem neuen Namen dort nachsehen): frontside (Brust dreht zuerst zum Seil) = links, backside = rechts. Raley 180 links = **Krypt**, rechts = **Blind Judge**; Raley 360 links = **313**, rechts = **BS 313** – **für Regular; Goofy (und Regular switch) spiegelverkehrt**
  (`Rider._spin_lead`, Drehsinn vom Körper aus; Aufgaben-Texte dazu `…_goofy`, `Training.text`);
  S-Bend + 180 rechts = **S-Bend to Blind** (Abbruch schon ab `SBEND_CUT`, wenn die Drehung um die Handle fast fertig ist;
  nur mit viel Höhe, ca. 2 m); sonst mit Drehung „S-Bend 180“ usw. Invert-Backroll heißt im Menü „Backroll (todo)“.
- **Press-Pose aus Blender** (Nutzer posiert selbst): `blender/*.blend` (Godot ignoriert den Ordner) -> `tools/export_pose.py` (Nutzer: `.\tools\export_poses.ps1` in PowerShell, exportiert alle)
  (Blender 5.2 im Hintergrund, IK ausgewertet) -> `assets/poses/nosepress.json`. Übernommen: Becken (Lage im Brettraum),
  Rücken, Kopf, Arme; Füße per IK in den Bindungen, Hände Faust, Handle in der vorderen Hand. **50-50-Tailpress**: Bewegungstabelle `scripts/tailpress_pose.gd` nach einem Video des Nutzers (`Rider._apply_tailpress`: erst flach andrücken, dann steigt die Nose bis ca. 2 s immer weiter; **Hüfte über dem Tail, vorderes Bein fast durchgestreckt, hinteres stark geknickt** (Vorgabe des Nutzers: nur so lässt sich das Brett aufstellen) – vorgegeben sind die Kniewinkel `FRONT_KNEE`/`REAR_KNEE`, die Lage des Beckens wird daraus gerechnet; Handle hoch am fast gestreckten Arm, hinterer Arm lang nach hinten), Goofy gespiegelt,
  Press relativ zur Fahrtrichtung (switch). Animierter Root läuft in Schleife. Vorlage: `blender/nosepress_vorlage.glb`.
  Weitere Vorlagen (aus nosepress.blend abgeleitet, Foto als `Referenz_Foto` eingepackt, Pfeil `Fahrtrichtung`, Nutzer posiert nach):
  `tailpress` (50-50), `bs_vorwaerts_/bs_rueckwaerts_` + `nosepress`/`tailpress` (Boardslide; vorwärts = Brust in Fahrtrichtung).
  Im Spiel verwendet wird bisher nur nosepress.json (Boardslide-Vorlagen noch nicht). **Das Brett biegt sich beim Press durch, aber nur in der Flex-Zone zwischen Bindung und gedrücktem Ende** (Nutzervorgabe; zwischen den Bindungen steif; nur Optik, `Rider.PRESS_BEND`, F4 „Slider“; `Wakeboard.FLEX_FROM/TO`, `bent_bottom` und `wakeboard.gdshader` rechnen gleich; `_press_contact` hält das gedrückte Ende auf dem Slider). Im Spiel kippt das Brett um Nose/Tail,
  beim Boardslide-Press rücken Fahrer und Brett seitlich, bis Nose bzw. Tail über dem Slider liegt (`_press_bs_vis`;
  Vorlagen: Rail quer unter Nose bzw. Tail, 22 cm vor der Spitze).
- **Kamera** (Verfolger): auf dem Slider 70 % Abstand, beim Press 50 % (Handy hochkant ×1,35) schräg von hinten auf der Brustseite, Blick in Fahrtrichtung
  (`PRESS_BEHIND`; „vorne“ heißt beim Nutzer: in Fahrtrichtung sehen), Blick zwischen Becken (`Rider.press_body`) und gedrücktem Brett-Ende (`Rider.press_tip`); danach weich zurück.
  Der Blickpunkt zieht mit der Fahrgeschwindigkeit mit (sonst hängt er von der Seite sichtbar ca. 1 m hinterher).
- Handle beim Press immer in der vorderen Hand (auch 50-50-Tailpress).
- **Auf dem Slider alles mit einer Hand** (Nutzervorgabe, nur Optik; `Rider._slide_one`): einhändig anfahren, aufspringen, sliden, pressen; wer beidhändig ankommt, lässt gleich los (`SLIDE_LOOSE`).
  **Umgegriffen wird nur, wenn die Drehung dazu zwingt** (`_slide_swap`: das Seil läge auf der fremden Seite der haltenden Hand), also nicht bei 50-50 → Boardslide, erst beim Weiterdrehen in den 50-50 switch:
  über BS vor der Brust (Nutzervorgabe: die Handle bleibt dort, bis die andere Hand fest zugegriffen hat, erst dann geht sie zur Seite; `_front_vis`, `SLIDE_FRONT`; das Handgelenk der losgelassenen Hand dreht auf kurzem Weg direkt in die lockere Haltung, nie einmal um den Unterarm), über FS hinter dem Rücken, mit derselben Automatik wie in der Luft (`_step_air_pass`). Auch beim Aufspringen quer bleibt die Hand (`slider_ahead`).
  **Der freie Arm wippt in allen Slider-Haltungen locker** zum Ausbalancieren (Nutzervorgabe: relaxt, nicht heftig, langsam; `Rider._step_balance`, letzter Schritt nach allen Haltungen, F4 „Slider“ `SLIDE_SWING`, `SLIDE_SWING_RATE`).
  **BS Boardslide = vorwärts** (Brust voran), **FS Boardslide = rückwärts** (Rücken voran; Oberkörper `SLIDE_OPEN` 65° zum Seil aufgedreht, Blick über die vordere Schulter); so heißen sie auch im Tricknamen (`_boardslide_way`, Punkte gleich).
  Nose-/Tailpress im Boardslide: `scripts/board_press_pose.gd` `BoardPressPose`, `Rider._apply_board_press` (Hüfte über dem gedrückten Ende, dieses Bein geknickt, das andere fast gestreckt); **FS nach zwei Fotos des Nutzers** („FS Tail slide“): tiefe Hocke, Hüfte außen über dem gedrückten Ende, Oberkörper weit zum hohen Ende gebeugt und dorthin gedreht, Brett steiler (`TILT`), freier Arm gestreckt über dem hohen Ende; die Handle hält **die Hand über dem gedrückten Ende, hinten am unteren Rücken** (`HIP_GRIP`), Ellbogen außen vorbei. Beim FS Tailpress wird dafür hinter dem Rücken umgegriffen (`_press_hand`, `_press_pass`), beim FS Nosepress hält die vordere Hand schon richtig; `nosepress.json` gilt nur noch für den 50-50-Nosepress. F4 „Slider“.
- **Einhändig fahren** (Nutzervorgabe, nur Optik, `Rider._step_one_hand`, Haltung in `_pose_arms`): locker gefahren hält **immer die in Fahrtrichtung vordere Hand**
  die Handle, heelside wie toeside (Regular links, Goofy rechts, switch umgekehrt), Oberkörper offen, Arm fast gestreckt (Ellbogen ca. 140°, zeigt nach unten), **Hand in einer Linie mit dem Unterarm**, Handgelenk nie hochgeknickt (`HumanRig.grip` `straight`), anderer Arm locker.
  Die zweite Hand greift von selbst zu, sobald der Seilzug `ONE_PULL` 1200 N **oder** der Winkel Fahrtrichtung–Seil `ONE_ANGLE` 60° übersteigt (Nutzer: lieber spät; gemessen: locker
  200–350 N / 12–20°, Kanten ab 800 N / 48°, hart 1400–1700 N / 57°), ebenso beim Laden auf der Kante (Raley), Driften, auf Slidern, bei Raley und Inverts, beim Wasserstart. **Springen allein holt die zweite Hand nicht** (Nutzervorgabe): wer einhändig anfährt, springt, überschlägt (Kicker-Backroll, Frontroll) und landet mit der vorderen Hand, die andere balanciert locker vor dem Körper (`_one_air`), auf Rampen auch bei quer stehendem Brett; los lässt sie erst unter 70 % beider
  Werte und nach `ONE_DELAY` 0,6 s (sonst Flattern). Toeside gekantet (`_toe`): Oberkörper weit zum Seil, Griff mit beiden Händen auf Hüfthöhe **über der Zehenkante vor dem vorderen Fuß** (`TOE_GRIP`, Nutzervorgabe: nicht tief vor den Knien, nicht über der Brettmitte); das gilt **bis zum Abreißen, auch fast stehend in der Wende** (kein Handle Pass, `_toe_on`), der Winkel wird über 180° hinweg stetig gezählt (`_toe_angle`), über `TOE_ROUND` 225° wechselt der Griff weich zur anderen Hüfte (`_toe_side`) – feste Schaltgrenzen ließen die Figur zwischen Haltungen springen. **Maximum toeside = Maximum im Katalog** (Nutzervorgabe nach Fotos, Eintrag „Hart kanten toeside“): Neigung höchstens `TOE_LEAN` 49° in beide Richtungen, Beine fast gestreckt (`TOE_LEGS`), Knie parallel und nah beieinander (`TOE_KNEES`, nie O-Beine), **Hüfte dreht bis `TOE_HIP` 45° mit zum Seil** (Nutzervorgabe, nie steif; Schultern bleiben, die Wirbelsäule dreht den Rest), Brett auf der Zehenkante (`TOE_EDGE`).
  **Heelside gekantet** (`_heel`, Nutzervorgabe): das Brett stellt sich **stufenlos mit der Neigung** fast senkrecht zum Wasser auf (`HEEL_EDGE`, voll ab `HEEL_FULL`), man geht dabei **in die Knie**;
  der Oberkörper bleibt aufrechter als die Beine (`HEEL_TORSO`). **Erst wenn man dabei den Sprung lädt (Raley), setzt man sich wie auf einen Stuhl** (nach Video des Nutzers, `_heel_push`/`_heel_hold`, `_push_front_leg`): Oberkörper fast senkrecht (`HEEL_SIT`),
  **hinteres Bein stärker gebeugt** als das vordere (`HEEL_REAR` 95°, `HEEL_FRONT` 135°), **Knie nach oben, nie zur Seite** (`_knee_up`), Handle nah vor der Brust (`HEEL_GRIP`). **Auslösen** (gilt für alle heelside Inverts außer dem Invert-Backroll, nicht vom Steg): Haltung aus der Bewegungstabelle `scripts/release_pose.gd` `ReleasePose` (`Rider._rel_pose`): das vordere Bein tritt das Brett **unter dem Körper durch nach außen**, zurückgelehnt, Handle vor der Brust. **Das geht blitzschnell und er fliegt dabei schon hoch** (Nutzervorgabe: `REL_HOLD` 0,2 s; mit 0,5 s auf dem Wasser war die Bewegung richtig, fühlte sich im Spiel aber träge an): **eine einzige Bewegung** (Nutzer: „schön gleichmäßig hoch“, kein Drehen zur Seite): Brett und Körper bleiben gerade, richten sich am Brett aus, nicht am Seil; die Hüfte gleitet von da, wo sie beim Loslassen ist, in `REL_UP` auf die Flugbahn der Physik, das Brett folgt den Beinen. Der Beinwinkel in `ReleasePose.LEGS` ist nur ein Vorsprung, der ohne Halt in den Raley-Schwung ausläuft (nie erst die Tabelle, dann der Schwung: dazwischen blieb die Figur stehen). F4 „Luft“. Die Lage des Beckens wird aus den Kniewinkeln gerechnet, auch switch) – nie umgekehrt; ohne starke Kante geht man beim Laden wie immer in die Knie (Ollie). Neigung höchstens `HEEL_LEAN` 77°, Regular und Goofy gleich. Nur Optik. F4 „Fahren“.
- **Handle Pass** (Seil geht nie durch den Körper): die Handle bleibt beim Seil, der Körper dreht sich darunter weg
  (`Rider._process` „Griff, Arme, Seil“, `_pose_arms`). Brust voran gedreht wandert sie vorne herum (beide Hände), Rücken voran
  hinter dem Rücken: dort hält nur die Hand auf ihrer Seite, in der Rückenmitte Übergabe an die andere. Welche Hand loslässt,
  folgt aus der Lage (Griffende hinter der Brust auf der fremden Körperseite), vorausschauend nach Drehtempo, zeitlich geglättet
  (`HPASS_RATE`); Griff und Hände bleiben außerhalb des Rumpfes (`_torso_out`, `TORSO_DEPTH`/`TORSO_WIDTH`). Switch/Goofy
  spiegeln sich von selbst. Nicht bei Raley, Inverts, Wasserstart.
  **Raley-Schwung, auch Raley Start vom Steg**: die Stange steht höchstens `RALEY_BAR` 45° schräg zur Schulterlinie und dreht sonst mit dem Körper mit. Streng quer zum Seil zeigte sie von der Brust weg, sobald der Körper quer zum Seil steht, und beide Hände klappten in einem Bild um.
  **Raley Start**: fast zurückgeschwungen (`DOCK_LOOSE_ANG`, ca. 1,46 s) lässt die hintere Hand schon in der Luft los, der vordere Arm gibt locker nach und folgt der Handle; gelandet wird einhändig (Nutzervorgabe).
  **Drehen in der Luft** (Ollie, Kicker, Inverts; Nutzervorgabe; `Rider._step_air_pass`, `AIR_*`): **umgegriffen wird nur, wenn die Anatomie dazu zwingt**, immer eine Hand hält.
  Frontside (Brust voran): vor der Brust übergeben; 180 landet einhändig, beim 360 dazu die Übergabe hinter dem Rücken. Backside (Rücken voran): die Hand geht hinter den Rücken; 180 landet so
  und greift **erst nach der Landung** um (auch Blind Judge und S-Bend to Blind); nur wer über `AIR_BEHIND` hinaus weiterdreht **und noch genug Flugzeit für eine 360 hat** (`AIR_FULL`), greift dort um und übergibt vor der Landung vorne zurück. Die freie Hand **balanciert im Flug locker vor dem Körper** und geht erst kurz vor der Landung (`AIR_GRAB`) an die Handle (Nutzervorgabe). Hinter dem Rücken bleibt die Handle nah am Kreuz (`BACK_ACROSS`), sonst wird der Arm gerade und geht durch den Rücken statt mit dem **Ellbogen nach hinten außen** vorbei. Gelandet und weitergefahren wird **einhändig mit der vorderen Hand**.
  Frontroll/Backroll ohne Drehung: kein Umgreifen (`_air_roll`), einhändig angefahren bleibt es bei der vorderen Hand. **Hand und Handle drehen sich in der Rolle mit dem Körper mit** (Nutzervorgabe, Stange um die Seilachse nach `_flip`), nie waagrecht stehen lassen. Backroll: Kopf beim Absprung in den Nacken, ab der halben Drehung zurück (`_head_back`, `BACK_HEAD` 50°); der vordere Arm streckt sich ab ca. 0,70 s wieder (Nutzervorgabe, `BACK_ARM_FROM`, `ROLL_ARM`). Auch die Frontroll geht einhändig angefahren ganz mit der vorderen Hand, die hintere hilft beim Absprung nicht mit (Nutzervorgabe). **Der freie Arm ist in allen Rollen nie starr** (Nutzervorgabe): er geht zur Seite und wippt genau wie auf den Slidern (`_step_balance`, gleicher Ausschlag und Takt, „auf und ab“ vom Körper aus), nach der Landung klingt es aus (`_roll_free`). **Beidhändig angefahren** (Regel Seilzug/Winkel) lässt sie bei Front- und Backroll sofort nach dem Absprung los (`_roll_two`, `roll_go`), die vordere hält bis über die Landung hinaus; dass das Seil das Brett dabei herumzieht, ist keine Drehung und löst keinen Handwechsel aus (Nutzervorgabe). Dreht man einhändig abgesprungen frontside, greift die freie Hand früher zu (`AIR_REACH`). Arme drehen auch hier höchstens mit `DRIFT_ARM_RATE`. Katalog: `ollie_180`, `ollie_180_bs`, `kicker_360`, `kicker_360_bs`, `frontroll`, `backroll`, beidhändig angefahren `frontroll_beide`, `backroll_beide`.
  **Übergabe** (Nutzervorgabe): losgelassen wird erst, wenn die andere Hand fest zugegriffen hat (`_hand_take`/`_hand_go`, `HAND_FIRM`), Finger schließen bei der Berührung und öffnen beim Loslassen (`HAND_SNAP`).
  Hinter dem Rücken lehnt sich der Oberkörper vor wie beim Drift 360 (`DRIFT_BOW`, `_step_spin_body`). Der losgelassene Arm geht **um den Rücken herum** auf seine Seite, nie durch den Körper (`_back_phi`, `BACK_RATE`):
  Ellbogen erst nach hinten, nie über Schulterhöhe, sinkt gleich ab; die Hand streicht eng an der Hüfte vorbei und hängt dann locker wie beim einhändigen Fahren. Der Drift hat eigene Regeln:
  **Drehen im Drift** (Drift 360, Nutzervorgabe; `Rider._drift_pass`, `_torso_frame`): die Handle wird **hinter dem Rücken** übergeben und läuft außen auf dem
  Rumpf-Umriss, gerechnet vom Oberkörper (nicht vom Brett); im Kreuz steht die Stange aufrecht. **Kopf bleibt waagrecht**
  (`HumanRig.level_head`), nie über oben nach hinten. Kein Armgelenk dreht schneller als `DRIFT_ARM_RATE` (`_swing_arms`), die Handle bleibt in der haltenden Hand.
  **Ablauf des Körpers** (Nutzervorgabe, `_step_spin_body`): zum Schwungholen einmal leicht in die Knie (`DRIFT_DIP`), dann senkrecht und gestreckt drehen (`DRIFT_TALL`),
  bei der Übergabe hinter dem Rücken kippt **nur der Oberkörper** nach vorne (`DRIFT_BOW`, ca. 27°), neben der Hüfte zeigt der Ellbogen der haltenden Hand **nach oben hinten** (`wing` in `_pose_arms`), am Ende aufrecht in den normalen Stand. Nur Optik, F4 „Drift“.
- Nach Sturz/Absaufen/Neustart wird Raley/Überschlag/Press sofort zurückgesetzt.
- Features haben **Kollisionskörper** aus ihrer Form (`FeaturePart._build_collider`, Ebene `LAYER_COLLIDE`):
  **massive konvexe Säulen** aus `height_local()` bis 1,5 m unter Wasser (`COLLIDE_BOTTOM`; früher hohles Dreiecksnetz –
  Ragdoll rutschte durch, fiel unter das Feature, eingeklemmte Knochen zerrissen die Figur), nasses Plastik federt (bounce 0,3).
  Die Ragdoll prallt ab bzw. bleibt darauf liegen. Fahrphysik nutzt weiter `height_local()`. Physik-Engine **Jolt** (project.godot).
- **Anprall am Feature** (`Rider._wall_save`, auf dem Wasser): Fläche steigt sprunghaft (> 0,15 m) = Wand; Richtung aus dem Gefälle der Feature-Höhe (`FeatureSet.wall_normal`, passt auch zur runden Pipe). Tempo **in die Wand** bis `BUMP_SAVE_SPEED` 2,5 m/s = abgefangen (flach streifend also auch bei voller Fahrt): zurück vor die Wand, Anteil in die Wand federt `BUMP_BOUNCE` zurück, entlang `BUMP_LOSS` Tempo weg; Wackler `BUMP_WOBBLE` (von der Wand weg pendeln, in die Knie, Hand auf der Wandseite zum Ausgleich raus), Ton aus `feature_hit/`, Vibration (Signal `wall_bumped`). Darüber, Steg, Start schon im Feature oder unklare Richtung = Sturz wie bisher. F4-Bereich „Anprall“. Test `--bump-at=S,GRAD,TEMPO` (mit `--passive`).
- **Sturz ins Wasser** (`scripts/ragdoll.gd`): Wasser ist keine Fläche (sah aus wie eine Steinplatte), sondern wirkt je Knochen
  nach Eintauchtiefe – Auftrieb (Weste `BUOY_TORSO`), Widerstand linear + quadratisch: man klatscht hinein, taucht kurz unter,
  kommt hoch, prallt nicht ab. Eintauchen = Platscher (`Rider._body_splash`: Spritzer-Kranz, Welle, Ton nach Wucht), schnell
  durchs Wasser rutschen = Gischt (`_crash_spray`), harter Treffer am Feature = dumpfer Schlag. Test `--ragdoll-at=S,side|top|water`.
- **Schwimmen nie durch Features**: Weg großzügig herum (`SWIM_MARGIN` 2 m, `FeatureSet.swim_path`,
  Sichtgraph + Dijkstra, alle 0,4 s neu), harte Grenze `push_out` (0,3 m). Hinter einem Feature zu
  stürzen kostet also mehr Schwimmzeit – gewollt. Die Panel-Schwimmzeit rechnet mit dem Umweg.
  Geschwommen wird **in runden Bögen** wie ein Mensch, nicht Ecke für Ecke: Zielpunkt 2,5 m voraus auf dem
  Weg (`SWIM_LOOKAHEAD`), Schwimmrichtung dreht höchstens `SWIM_TURN` 1,2 rad/s.
- **Rutschgeräusch** (`Sfx._slide_sound`): je Oberfläche eine Schleife (`box`, `rail`, `pipe`; Zuordnung `_slide_surface`), im Boardslide schabt `quer` dazu; Auffahrt, Kicker und glatte Flächen leiser
  (`SLIDE_FLAT`). Lautstärken `SLIDE_VOL`, `SLIDE_CROSS`. Klang ändern: `tools/sounds/build_slide.js` (berechnet, keine reinen Töne, sonst piept es).
- **Fangzone der Slider** (Rail, Pipe, schmale Ledge ≤ 1 m, Rail im Transition Rail): nur über dem Slider selbst, **nicht über Auffahrt/Safety vorne und hinten** (`catch_target`, `on_ramp`; sonst stand die Physik beim Fang schon auf der Auffahrt, während die Figur darüber schwebte, und man wurde an ihrem Ende hochgeworfen), ±0,55 m seitlich,
  0,45 m unter bis 1,3 m über der Oberkante (`FeaturePart.CATCH_*`). Wann ↑/↓ statt Rolle den Press vormerkt, entscheidet die Flugbahn, nicht die Zone (siehe Steuerung Desktop, „Press vormerken“). Wer im Sinkflug hineinkommt, gleitet
  seitlich/nach oben auf die Slide-Linie (`Rider._catch_glide`), kein Hochspringen. **Der Slide beginnt schon beim Fang** (Physik sofort auf der Slide-Linie, `_land`: Sound, Punkte, Press, Umspringen, Absprung/Hop gehen gleich); nur die **Figur gleitet sichtbar hinein** (`_catch_offset`, auch in `visual_position` für Kamera/Handle): seitlich eine Hermite-Kurve aus dem eigenen Seitwärtstempo, in der Höhe aus dem Fall bzw. von unten hoch, Dauer = Fall bis zur Oberkante, mindestens `CATCH_SMOOTH` 0,2 s (F4, größer = weicher; `CATCH_GLIDE`/`CATCH_RISE` nur Obergrenzen). Gehört zur Hilfe
  „Einloggen“. Debug: **F3** bzw. `--hitbox` blendet ein: Fangzonen **gelb**, glattes Plastik **blau**, Safety/Auffahrt und
  Kicker **orange** (fährt man wie einen Kicker).
- **Rail to Rail** (`Rider._hop`): auf dem Slider beim Laden (Leertaste gehalten) wählt ←/→ die Seite (`_hop_side`, kein Umspringen); beim Absprung kommt quer zur Fahrtrichtung Tempo dazu: steht bis `HOP_RANGE` 2,8 m (Achse zu Achse) ein Nachbar-Slider (`_hop_target`, `FeaturePart.line_point`), so viel, dass man bei der Landung auf seiner Linie ist (höchstens `HOP_MAX`), sonst `HOP_SPEED` 1,2 m/s. Die Fangzone des Absprung-Sliders zählt in diesem Flug nicht (`_hop_from`, `FeatureSet.catch_at(world, skip)`, Modul = `FeaturePart.same_module`). Gehaltenes ←/→ dreht in der Luft erst nach dem Loslassen (`_hop_steer_lock`). Der Fahrer lehnt sich zur Hop-Seite (`_hop_dir`, Körper und Brett kippen mit): beim Laden `HOP_LEAN_LOAD` 0,2 rad, im Absprung `HOP_LEAN` 0,55 rad, ab der Flugmitte zurück – sonst verschob er sich nur waagrecht (unnatürlich). Direkt auf einem anderen Slider gelandet = **Transfer**: der Slide davor endet sofort (`_finish_slide`, auch sonst beim Wechsel auf ein anderes Modul), der neue heißt „Transfer …“, +`TRANSFER_BONUS` 100. Test `--hop=±1[,N]` (Autopilot springt auf jedem Slider gleich seitlich ab). Setup **Raildorado** (`setup_raildorado.json`, beide Terminals gleich): nur Slider, viele Paare/Dreier mit 0,5–1 m Lücke.
- **Brettstellung auf dem Slider rastet ein** (`Rider._slide_orient`): beim Draufkommen in die nächste Stellung:
  bis 45° zur Achse (`SNAP_5050`) 50-50, darüber Boardslide (früher 12° – schräges Aufspringen ergab ungewollt Boardslide). Auf dem Slider dreht ←/→ (Handy:
  deutlich neigen) je Tipp 90° (Boardslide ↔ 50-50), nicht stufenlos; Wechsel geben `SWITCH_BONUS` 80 und
  stehen im Namen („Boardslide to 50-50 – Rail“). Autopilot/NPC springen nicht um.
- **Abgang quer** (Brett > 50° zur Fahrtrichtung) vom Feature ins Wasser oder quer gelandet = Sturz, außer mit **Drift**
  (Strg) – dann rutscht es quer weiter (`Rider.last_exit_drift`). Autopilot/NPC ausgenommen.
- **Luft-Hilfe** (`AIR_ASSIST`): ohne Lenken dreht das Brett in der Luft zur Flugrichtung zurück – **nicht**, wenn ein Slider
  bis 8 m voraus auf dem Flugweg liegt (`FeatureSet.slider_ahead`, nur Spieler): sonst wäre die Vierteldrehung für den
  Boardslide beim Aufspringen wieder weg. Gelandet wird per Einrasten (nächste Stellung).
- Slider **einloggen** (Auto-Rutschen): bis 35° Abweichung richtet das System die Fahrtrichtung
  entlang des Features aus und zieht zur Spur; erst darüber rutscht man ab.
- Sprung aufladen: stufenlos tiefer in die Knie.
- Sprunghöhe (`POP_SCALE` 0.93, Ollie ca. 1,1 m – „ist ja ein Spiel“, etwas mehr Power); an der Rampe kommt der Absprung nicht voll
  obendrauf (`POP_ON_RAMP`). **Schrägen (Kicker, Wedge, Safety, Bump) – vom Nutzer festgelegt:** ohne Sprung wirft die Kante **proportional** (`_kick_vy` = Tempo × Steigung × `RAMP_LAUNCH` 1,1, höchstens `KICK_MAX_VY`), egal was dahinter kommt; die Steigung wird über `LIP_SPAN` 2 m vor der Kante gemittelt (`_mean_slope`, Wasser = 0) – kurze steile Safetys/Bump werfen so nicht übermäßig. **Mit Sprung addieren sich die Höhen** (`_pop`, `_ramp_lip` sucht die Kante voraus): Wurfhöhe × Anteil, wie weit oben man abspringt (stufenlos, Höhe/Kantenhöhe) + Sprunghöhe `POP_ON_KICK` × Ollie (Ladung, Tempo; über `KICK_POP_SPEED` 30 km/h wächst sie mit dem Tempo), nie weniger als ein Ollie. Gemessen bei 30 km/h (Höhe über Wasser): Bump 0,96 m ohne / 2,15 m mit Sprung (40 km/h ca. 3,4 m), Kicker M 1,58 / ca. 2,6, Kicker L ca. 2,0 / 3,2, Cheese Wedge 1,4 / 2,6, Pipe-Safety mit Sprung 2,8 m. **Abheben** (`_step_water`): wenn man um `LIFT_TOL` 1,5 m/s schneller steigt als die Fläche unter einem.
- **Glattes Plastik** (`"slick"` in parts.json): Pyramid oben, Transition des Transition Rails,
  Ollie Box (nicht die Ledge), Bump nur die flache Spitze (`"slick": "top"`; alle
  Seiten des Bumps sind Kicker). **Safetys/Auffahrten** (`ramp_in`/`ramp_out`, z. B.
  vorne/hinten an der Ollie Box) und die ganze **Transition Curb** (`"kicker": true`) fährt man wie einen **Kicker**: nie glatt,
  kein Slide, keine Slide-Punkte, kein Einloggen (`FeaturePart.on_ramp`). Glatt heißt sonst: kein
  Slide, keine Punkte, man rutscht in der bisherigen Richtung weiter und kann nicht lenken. Das Rail
  im Transition Rail bleibt slidebar.
