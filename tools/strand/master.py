# Blender-Master des Strands -> Spiel. Der Master (blender/master/strand_master.blend) ist die Vorlage: dort wird
# verschoben, kopiert, gelöscht und umgebaut, dieses Skript übernimmt es ins Spiel. Aufruf: tools\export_strand.ps1
#   blender -b strand_master.blend --python tools/strand/master.py -- PROJEKTORDNER [nur-pruefen] [nur=ART]
#
# Übernommen wird:
#   Collection Strand_Objekte/Neu_ART  -> assets/buildings/strand/ART.json (Standorte) und, nur wenn ein Modell geändert
#                                         oder neu ist, ART.glb
#   Shop_Neu, Schuppen_Neu, Lounge_T1_Neu -> assets/buildings/strand_gebaeude.glb (nur wenn geändert)
#   Bild Strand_Sandmaske (gemalter Boden: rot = Sand, grün = Gras, blau = Erde) -> assets/geo/sand_maske.png
#   Spuren (gemalt: Bild Strand_Spuren, gezeichnet: Collection Strand_Spuren, siehe strand_panel.py)
#                                      -> assets/geo/strand_spuren.png und strand_spuren.json
#   geformter Boden (Gelaende_Kern gegen das Attribut hoehe_geo) -> assets/geo/strand_hoehe.json
#   Strand_Startpunkte (Marker, startpunkte.py) -> assets/geo/strand_startpunkte.json (scripts/beach_walk.gd)
#   Strand_Objekte/Neu_pflanze -> setups/plants_strand.json (das Spiel zeichnet dort seine eigenen Pflanzen, scripts/plants.gd)
# Neue Untergruppe "Neu_xyz" = neue Art. Ausgeblendete Objekte kommen nicht ins Spiel. Masten, Rollen, Betonblöcke und
# der T2-Startsteg sind fest (Seil und Physik hängen daran): Verschiebungen werden gemeldet, aber nicht übernommen.
# Die Collection _Vorlagen (ausgeblendet) enthält die unveränderten Modelle samt groben Fern-Fassungen.
import bpy, hashlib, json, math, os, re, struct, sys, zlib
import numpy as np
from mathutils import Matrix, Quaternion, Vector

ROOT, LIB = "Strand_Objekte", "_Vorlagen"
FIXED = {"mast", "startsteg"}                       # Arten, die nicht aus dem Master verschoben werden
SPIEL = {"wakeboard", "helm", "weste"}                      # nur die Lage: das Spiel nimmt seine eigenen Modelle (Netz hier = Ansicht)
BUILDINGS = ("Shop_Neu", "Schuppen_Neu", "Lounge_T1_Neu")
SAND_WEICH = 0.7                       # m, Breite des Übergangs am Sandrand
SNAP = 0.25                            # so nah am Boden (m) = steht auf dem Boden, das Spiel setzt die Höhe selbst


def mesh_hash(me):
    h = hashlib.sha1()
    for coll, attr, n, t in ((me.vertices, "co", 3, np.float32), (me.loops, "vertex_index", 1, np.int32),
                             (me.polygons, "material_index", 1, np.int32)):
        a = np.empty(len(coll) * n, t)
        coll.foreach_get(attr, a)
        h.update((np.round(a, 4) + 0.0).tobytes())
    if me.uv_layers.active:
        a = np.empty(len(me.loops) * 2, np.float32)
        me.uv_layers.active.data.foreach_get("uv", a)
        h.update((np.round(a, 4) + 0.0).tobytes())
    for m in me.materials:
        if m is None:
            continue
        h.update(m.name.encode())
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
        if b:
            h.update(str([round(v, 3) for v in b.inputs["Base Color"].default_value]).encode())
    return h.hexdigest()[:16]


def building_hash():
    h = hashlib.sha1()
    for c in BUILDINGS:
        for o in sorted(bpy.data.collections[c].all_objects, key=lambda o: o.name):
            if o.type != "MESH" or o.hide_get():
                continue
            h.update(o.name.encode())
            h.update(str([round(v, 4) + 0.0 for r in o.matrix_world for v in r]).encode())
            h.update(mesh_hash(o.data).encode())
            h.update(str([(m.type, m.show_viewport) for m in o.modifiers]).encode())
    return h.hexdigest()[:16]


class Ground:
    def __init__(self):
        self.obs = [(o, o.matrix_world.inverted()) for o in bpy.data.collections["Gelaende"].objects if o.type == "MESH"]

    def __call__(self, x, y):
        best = None
        for o, inv in self.obs:
            ok, loc, _n, _i = o.ray_cast(inv @ Vector((x, y, 60)), (inv.to_3x3() @ Vector((0, 0, -1))).normalized())
            if ok:
                z = (o.matrix_world @ loc).z
                best = z if best is None else max(best, z)
        return best


def kinds():
    return [(c.name[4:].split(".")[0], c) for c in bpy.data.collections[ROOT].children if c.name.startswith("Neu_")]


def r(v, n):
    return round(v, n) + 0.0


def yaw(m):
    ax = m.to_3x3() @ Vector((1, 0, 0))
    return math.degrees(math.atan2(ax.y, ax.x))


def export(dest, dry, nur=None):
    """nur = eine Art (oder "startpunkte"): allein diese übernehmen, alles andere (Gebäude, Boden, Spuren) bleibt, wie es ist"""
    out = os.path.join(dest, "assets", "buildings", "strand")
    ground = Ground()
    if nur in (None, "startpunkte"):
        startpunkte(ground, dest, dry)
    lib = {o["modell"]: o for o in bpy.data.collections[LIB].objects}
    for kind, col in kinds():
        if nur and kind != nur:
            continue
        obs = [o for o in col.all_objects if o.type == "MESH" and not o.hide_get()]
        if kind == "pflanze":
            pflanzen(obs, dest, dry)
            continue
        if kind in SPIEL:
            for o in [o for o in obs if "modell" not in o.data]:
                print(f"MASTER WARNUNG {o.name}: kein {kind} aus den Vorlagen, nicht übernommen")
                obs.remove(o)
        path = os.path.join(out, kind + ".json")
        old = json.load(open(path, encoding="utf-8"))["items"] if os.path.exists(path) else []
        if kind in FIXED:
            for it in old:
                if not any(o.data.get("modell") == it["model"] and
                           (o.matrix_world.translation - Vector((it["x"], -it["z"], it["y"]))).length < 0.02 for o in obs):
                    print(f"MASTER WARNUNG {it['model']} wurde verschoben oder gelöscht: nicht übernommen (Seil/Physik)")
            # Die Lage bleibt gesperrt, ein umgebautes Modell (z. B. andere Bretter am Ankerblock) kommt aber ins Spiel
            neu = {o.data["modell"]: o.data for o in obs if "modell" in o.data and mesh_hash(o.data) != o.data.get("hash")}
            if neu:
                print(f"MASTER {kind}: Modell {', '.join(sorted(neu))} ist umgebaut (Lage gesperrt)")
                if not dry:
                    write_glb(os.path.join(out, kind + ".glb"), {**{o["modell"]: o.data for o in lib.values() if o["art"] == kind}, **neu})
            continue
        # Modelle: unverändert = Name der Vorlage, verändert/neu = eigener Name und neues glb
        names, models, changed = {}, {}, kind not in SPIEL and not os.path.exists(path[:-5] + ".glb")
        originals = {o.data["modell"] for o in obs if "modell" in o.data and mesh_hash(o.data) == o.data.get("hash")}
        for o in obs:
            me = o.data
            if me.name in names:
                continue
            if kind in SPIEL:
                names[me.name] = me["modell"]
                continue
            if me.get("modell") in originals and mesh_hash(me) == me.get("hash"):
                names[me.name] = me["modell"]
                continue
            n = re.sub(r"[^A-Za-z0-9_]", "_", me.name)
            if n in originals or n in models:
                n += "_neu"
            names[me.name], models[n], changed = n, me, True
            print(f"MASTER {kind}: Modell {n} ist neu oder umgebaut")
        items = []
        used = set()
        for o in obs:
            m = o.matrix_world
            p, s = m.translation, m.to_scale()
            it = {"model": names[o.data.name], "x": r(p.x, 3), "z": r(-p.y, 3), "rot": r(yaw(m), 1), "scale": r(sum(s) / 3, 3)}
            if max(s) - min(s) > 0.01:
                print(f"MASTER WARNUNG {o.name}: ungleichmäßig skaliert, bitte Strg+A > Skalierung anwenden")
            g = ground(p.x, p.y)
            if g is None or abs(p.z - g) > SNAP or not o.get("boden", True):
                it["y"] = r(p.z, 3)
            tilt = (m.to_3x3().normalized() @ Vector((0, 0, 1))).angle(Vector((0, 0, 1)))
            if tilt > 0.02 and "y" in it:
                q = m.to_quaternion()
                it["q"] = [r(q.x, 4), r(q.z, 4), r(-q.y, 4), r(q.w, 4)]      # Blender -> Godot
            # Notiz der alten Zeile am selben Platz behalten; unveränderte Zeilen bleiben Zeichen für Zeichen gleich
            for k, e in enumerate(old):
                if k in used or e["model"] != it["model"] or math.hypot(e["x"] - it["x"], e["z"] - it["z"]) > 0.01:
                    continue
                turn = abs((e.get("rot", 0) - it["rot"] + 180) % 360 - 180)
                dy = abs(e["y"] - it["y"]) if "y" in e and "y" in it else (0 if ("y" in e) == ("y" in it) else 9)
                if turn < 0.6 and dy < 0.01 and abs(e.get("scale", 1) - it["scale"]) < 0.005 and "q" not in it:
                    it = e
                elif "note" in e:
                    it["note"] = e["note"]
                used.add(k)
                break
            else:
                it["note"] = "aus dem Blender-Master"
            items.append(it)
        key = lambda e: json.dumps(e, sort_keys=True, ensure_ascii=False)
        if sorted(map(key, items)) == sorted(map(key, old)) and not changed:
            continue
        print(f"MASTER {kind}: {len(old)} -> {len(items)} Objekte, {sum(1 for i in items if i not in old)} neu oder verändert")
        if dry:
            continue
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write('{"items": [\n' + ",\n".join("  " + json.dumps(i, ensure_ascii=False) for i in items) + "\n]}\n")
        if changed:
            keep = {o["modell"]: o.data for o in lib.values() if o["art"] == kind}
            for n in models:
                if n + "_fern" in keep:
                    print(f"MASTER WARNUNG {n}: grobe Fern-Fassung ist noch die alte")
            keep.update(models)
            write_glb(os.path.join(out, kind + ".glb"), keep)
    if nur:
        print("MASTER fertig, nur " + nur + (" (nur geprüft)" if dry else ""))
        return
    # Stand der zuletzt übernommenen Gebäude, neben der exportierten Datei
    stamp = os.path.join(dest, "assets", "buildings", "strand_gebaeude.stand")
    old = open(stamp, encoding="ascii").read().strip() if os.path.exists(stamp) else ""
    now = building_hash()
    if now != old:
        print("MASTER Gebäude geändert")
        if not dry:
            glatt_fuer_export()
            os.environ["WAKEPORT_OUT"] = os.path.join(dest, "assets", "buildings", "strand_gebaeude.glb")
            src = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "export_buildings.py")
            exec(compile(open(src, encoding="utf-8").read(), src, "exec"), {"__name__": "export_buildings"})
            with open(stamp, "w", encoding="ascii") as fh:
                fh.write(now + "\n")
    sand_maske(dest, dry)
    spuren(dest, dry)
    boden_hoehe(dest, dry)
    flimmern()
    print("MASTER fertig" + (" (nur geprüft)" if dry else ""))


def flimmern():
    """Meldet Flächen, die direkt übereinander liegen (flimmern im Spiel). Beheben: BLENDER.md, Abschnitt „Flimmernde Flächen“"""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    import flaechen_pruefen as fp
    netz = fp.aus_blend()
    for e in fp.bericht(netz, fp.pruefen(netz), 0.005, leise=True):
        print(f"MASTER WARNUNG flimmert: {e['a']} + {e['b']}, {e['cm2']:.0f} cm² bei {e['orte'][0]}")


def schreibe(path, text, meldung, dry):
    if (open(path, encoding="utf-8").read() if os.path.exists(path) else "") == text:
        return
    print("MASTER " + meldung)
    if not dry:
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


def pflanzen(obs, dest, dry):
    """Pflanzen: nur Art, Ort, Höhe und Drehung (wie setups/plants.json)."""
    zeilen = []
    for o in obs:
        if "art" not in o.data:
            print(f"MASTER WARNUNG {o.name}: keine Pflanzen-Vorlage, nicht übernommen")
            continue
        m = o.matrix_world
        p = m.translation
        zeilen.append(json.dumps([o.data["art"], r(p.x, 2), r(-p.y, 2), r(o.data["hoehe"] * m.to_scale().z, 2), r(math.radians(yaw(m)) % math.tau, 2)]))
    text = '{"plants": [\n' + ",\n".join(sorted(zeilen)) + "\n]}\n"
    schreibe(os.path.join(dest, "setups", "plants_strand.json"), text, "Pflanzen: %d gesetzt" % len(zeilen), dry)


def startpunkte(ground, dest, dry):
    """Marker der Startpunkte zu Fuß (Spielkoordinaten): Stelle, Blickrichtung, Höhe nur auf Stegen"""
    col = bpy.data.collections.get("Strand_Startpunkte")
    obs = [o for o in col.objects if not o.hide_get()] if col else []
    if not obs:
        print("MASTER WARNUNG keine Startpunkte (Collection Strand_Startpunkte), die alten bleiben")
        return
    obs.sort(key=lambda o: (o.get("reihe", 99), o.name))
    wahl = [o for o in obs if o.get("standard")]
    if len(wahl) != 1:
        print(f"MASTER WARNUNG {len(wahl)} Startpunkte mit \"standard\", es zählt {(wahl or obs)[0].name}")
    zeilen = []
    for o in obs:
        m = o.matrix_world
        p, d = m.translation, m.to_3x3() @ Vector((1, 0, 0))
        z = {"name": re.sub(r"\.\d+$", "", o.name).removeprefix("Start_"), "x": r(p.x, 2), "z": r(-p.y, 2),
             "look": [r(d.x / d.xy.length, 3), r(-d.y / d.xy.length, 3)]}
        g = ground(p.x, p.y)
        if g is None or abs(p.z - g) > SNAP:
            z["y"] = r(p.z, 2)
        if o == (wahl or obs)[0]:
            z["standard"] = True
        zeilen.append("  " + json.dumps(z, ensure_ascii=False))
    schreibe(os.path.join(dest, "assets", "geo", "strand_startpunkte.json"), '{"items": [\n' + ",\n".join(zeilen) + "\n]}\n",
             "Startpunkte: %d" % len(zeilen), dry)


def boden_hoehe(dest, dry):
    """Unterschied des geformten Bodens zu den Geodaten in mm, nur der Ausschnitt mit Änderungen (0,5 m Raster)."""
    ob = bpy.data.objects["Gelaende_Kern"]
    me = ob.data
    if "hoehe_geo" not in me.attributes:
        return
    n = len(me.vertices)
    k = int(round(n ** 0.5))
    co, alt = np.empty(n * 3, np.float32), np.empty(n, np.float32)
    me.vertices.foreach_get("co", co)
    me.attributes["hoehe_geo"].data.foreach_get("value", alt)
    co = co.reshape(-1, 3)
    d = co[:, 2] - alt
    # Seegrund vor den Stegen bleibt: dort hängt die Fahrphysik (Ufer, Tiefe) an den Geodaten
    see = (np.abs(d) > 0.005) & (alt < 0) & (co[:, 1] > 8)
    if see.any():
        print("MASTER WARNUNG Seegrund vor den Stegen geformt: %d Punkte nicht übernommen" % see.sum())
        d[see] = 0
    mm = np.rint(d * 1000).astype(int).reshape(k, k)
    mm[np.abs(mm) < 5] = 0
    rr, cc = np.nonzero(mm)
    if not len(rr):
        return
    r0, r1, c0, c1 = rr.min() - 1, rr.max() + 2, cc.min() - 1, cc.max() + 2
    r0, c0 = max(r0, 0), max(c0, 0)
    a = mm[r0:r1, c0:c1]
    text = '{"raster": %s, "c0": %d, "r0": %d, "w": %d, "h": %d, "mm": [\n' % (200 / (k - 1), c0, r0, a.shape[1], a.shape[0])
    text += ",\n".join(",".join(map(str, z)) for z in a) + "\n]}\n"
    schreibe(os.path.join(dest, "assets", "geo", "strand_hoehe.json"), text, "Boden geformt: %d Punkte" % len(rr), dry)


def sand_maske(dest, dry):
    """Gemalter Boden (tools/strand/boden.py) -> assets/geo/sand_maske.png, RGB, Norden oben wie dop_core.jpg."""
    im = bpy.data.images.get("Strand_Sandmaske")
    if im is None:
        return
    w, h = im.size
    p = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(p)
    a = np.clip(p.reshape(h, w, 4)[::-1, :, :3], 0, 1)
    flaeche = [(a[..., i] > 0.5).mean() * 200 * 200 for i in range(3)]
    a = a.reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3))       # weich genug für halbe Auflösung (Speicher am Handy)
    h, w = h // 2, w // 2
    # weichgezeichnet: daraus macht der Shader den ausgefransten Übergang zum Grün
    s = SAND_WEICH / 200 * w
    n = int(3 * s)
    kern = np.exp(-(np.arange(-n, n + 1) / s) ** 2 / 2)
    for _ in range(2):
        q = np.pad(a, ((n, n), (0, 0), (0, 0)), "edge")
        a = sum(k * q[i:i + h] for i, k in enumerate(kern / kern.sum())).transpose(1, 0, 2)
    a = np.round(a * 255).astype(np.uint8)
    schreibe_png(os.path.join(dest, "assets", "geo", "sand_maske.png"), a, "Bodenbild geändert: Sand %.0f m², Gras %.0f m², Erde %.0f m²" % tuple(flaeche), dry)


def schreibe_png(path, a, meldung, dry):
    """a = Höhe x Breite x 3 (oder 4 mit Alpha), 8 Bit, oberste Zeile zuerst"""
    h, w = a.shape[:2]
    roh = b"".join(b"\0" + z.tobytes() for z in a)
    teil = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    png = b"\x89PNG\r\n\x1a\n" + teil(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2 if a.shape[2] == 3 else 6, 0, 0, 0)) + teil(b"IDAT", zlib.compress(roh, 9)) + teil(b"IEND", b"")
    if os.path.exists(path) and open(path, "rb").read() == png:
        return
    print("MASTER " + meldung)
    if not dry:
        with open(path, "wb") as f:
            f.write(png)


def spuren(dest, dry):
    """Gemalte Spuren und Linien -> eine Karte (r = zertreten, g = platt, b = Verfärbung) und die Linien für das Reifenprofil."""
    im = bpy.data.images.get("Strand_Spuren")
    if im is None:
        return
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "strand_panel.py")
    g = {"__name__": "nur_funktionen"}
    exec(compile(open(src, encoding="utf-8").read(), src, "exec"), g)
    n = im.size[0]
    p = np.empty(n * n * 4, np.float32)
    im.pixels.foreach_get(p)
    gemalt, linien = np.clip(p.reshape(n, n, 4)[..., :3], 0, 1), g["linien_karte"](n)
    # Alpha = Tiefe: Gemaltes und alle Trampelpfade zusammengezählt, umgekehrt (1 = eben, 0 = so tief wie LAGEN Pfade übereinander)
    tief = np.minimum((gemalt[..., 0] + linien[..., 3]) / g["LAGEN"], 1)
    a = np.dstack([np.maximum(gemalt, linien[..., :3]), 1 - tief])
    # Nur der Ausschnitt mit Spuren geht ins Spiel (egal wie weit hinaus gezeichnet ist), auf 32 Pixel gerundet, Rand bleibt leer
    ys, xs = np.nonzero(a[..., :3].max(2) > 0.002)
    if len(xs) == 0:
        xs = ys = np.array([0])
    lo = np.maximum(np.array([xs.min() - 2, ys.min() - 2]) // 32 * 32, 0)
    hi = np.minimum(-(-np.array([xs.max() + 3, ys.max() + 3]) // 32) * 32, n)
    a = np.round(a[lo[1]:hi[1], lo[0]:hi[0]][::-1] * 255).astype(np.uint8)
    zeilen = []
    for o in sorted(g["spur_linien"](), key=lambda o: o.name):
        for w in g["spur_punkte"](o):
            if o["spur"] != "trampel":
                zeilen.append(json.dumps({"art": o["spur"], "kraft": r(o.get("kraft", 0.8), 2), "p": [r(v, 2) for q in w for v in (q[0], -q[1])]}))
    schreibe_png(os.path.join(dest, "assets", "geo", "strand_spuren.png"), a, "Spuren geändert: %d x %d Pixel, %d Linien" % (a.shape[1], a.shape[0], len(g["spur_linien"]())), dry)
    rect = [r(v, 6) for v in (lo[0] / n, 1 - hi[1] / n, hi[0] / n, 1 - lo[1] / n)]
    schreibe(os.path.join(dest, "assets", "geo", "strand_spuren.json"), '{"rect": %s, "lines": [\n%s\n]}\n' % (json.dumps(rect), ",\n".join(zeilen)), "Reifenspuren: %d Linien" % len(zeilen), dry)


GEMEINSAM = ("Strand_Holz", "ShopN_Wand", "Strand_Bambus", "Strand_Riffel", "ShopN_Riffel")      # gleich in scripts/wood.gd


def glatt_fuer_export():
    """Materialien mit "farbbild" zeigen in Blender mehr (Relief, Umgebungsschatten, Zink), ins glb geht nur das Farbbild:
    die Karten legt das Spiel selbst darüber (BeachProps.set_relief). Der Export speichert den Master nicht."""
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "strand_panel.py")
    g = {"__name__": "nur_funktionen"}
    exec(compile(open(src, encoding="utf-8").read(), src, "exec"), g)
    g["holz_look"](g["HOLZ"][0])                      # egal, welcher Look in Blender gerade zu sehen ist
    for ma in bpy.data.materials:
        if "farbbild" not in ma:
            continue
        nt = ma.node_tree
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        for k in ("Normal", "Roughness", "Metallic"):
            for l in list(b.inputs[k].links):
                nt.links.remove(l)
        nt.links.new(nt.nodes[ma["farbbild"]].outputs["Color"], b.inputs["Base Color"])
    for name in GEMEINSAM:                            # diese Bilder hat das Spiel nur einmal (scripts/wood.gd): ins glb geht nur der Materialname
        ma = bpy.data.materials.get(name)
        if ma:
            for l in list(next(n for n in ma.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].links):
                ma.node_tree.links.remove(l)


def write_glb(path, models):
    glatt_fuer_export()
    tmp = bpy.data.collections.new("_Export")
    bpy.context.scene.collection.children.link(tmp)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for n, me in models.items():
        old = bpy.data.objects.get(n)
        if old:
            old.name = n + "_alt"
        me = me.copy()
        for i, m in enumerate(me.materials):          # Doppelte (palme.001) auf das Original, sonst mehr Zeichenaufrufe
            base = bpy.data.materials.get(re.sub(r"\.\d{3}$", "", m.name)) if m else None
            if base:
                me.materials[i] = base
        o = bpy.data.objects.new(n, me)
        tmp.objects.link(o)
        if me.shape_keys:                             # Vorführung in der Zeitleiste (Wasserpark: Luft raus) bleibt in Blender
            o.shape_key_clear()
        o.select_set(True)
    bpy.context.view_layer.objects.active = tmp.objects[0]
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True, export_apply=True,
                              export_cameras=False, export_lights=False, export_extras=False)
    print("MASTER geschrieben", os.path.basename(path), len(models), "Modelle")
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    import glb_teilen
    if os.path.basename(path)[:-4] in glb_teilen.NAH:          # feine Netze ins Strand-Paket (ART_nah.glb)
        glb_teilen.nah(path)


# Einmalig (schon geschehen): Referenz-Szene zum Master machen.
def prepare(src):
    sc = bpy.context.scene
    lib = bpy.data.collections.get(LIB) or bpy.data.collections.new(LIB)
    if lib.name not in sc.collection.children:
        sc.collection.children.link(lib)
    have = {o["modell"] for o in lib.objects}
    for f in sorted(os.listdir(src)):
        if not f.endswith(".glb"):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(src, f))
        for o in [o for o in bpy.data.objects if o not in before]:
            name = o.name.split(".")[0]
            if o.type != "MESH" or name in have:
                bpy.data.objects.remove(o, do_unlink=True)
                continue
            for c in list(o.users_collection):
                c.objects.unlink(o)
            lib.objects.link(o)
            o["modell"], o["art"] = name, f[:-4]
            o.name = "Vorlage_" + name
            o.data.name = "Vorlage_" + name
            o.data["modell"], o.data["hash"] = name, mesh_hash(o.data)
    for kind, col in kinds():
        if kind == "pflanze":
            continue
        items = json.load(open(os.path.join(src, kind + ".json"), encoding="utf-8"))["items"]
        for o in col.objects:
            name = o.data.name.split(".")[0]
            o.data["modell"], o.data["hash"] = name, mesh_hash(o.data)
            p = o.matrix_world.translation
            it = min(items, key=lambda i: math.hypot(i["x"] - p.x, i["z"] + p.y) + (0 if i["model"] == name else 9))
            o["boden"] = "y" not in it
            if kind in FIXED:
                o.lock_location = o.lock_rotation = o.lock_scale = (True,) * 3
    bpy.context.view_layer.layer_collection.children[LIB].exclude = True


if __name__ == "__main__" and "--" in sys.argv:
    a = sys.argv[sys.argv.index("--") + 1:]
    export(os.path.abspath(a[0]), "nur-pruefen" in a, next((q[4:] for q in a if q.startswith("nur=")), None))
