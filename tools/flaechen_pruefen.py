# Sucht Flächen, die direkt übereinander liegen und darum im Spiel flimmern (Z-Fighting): gleiche Ebene, Abstand unter EPS,
# beide von derselben Seite zu sehen. Verdeckte Stellen (Brett auf Brett, Pfosten im Boden) zählen nicht.
#
#   blender -b --factory-startup --python tools/flaechen_pruefen.py -- DATEI.glb [DATEI.glb …] [Optionen]
#   blender -b blender/master/strand_master.blend --python tools/flaechen_pruefen.py -- [Optionen]     (Strand-Master, so gestellt)
#
#   eps=1.5        Abstand in mm, ab dem zwei Flächen als "übereinander" gelten
#   min=4          kleinste gemeldete Fläche in cm² (je Objekt-/Material-Paar)
#   nur=TEXT       nur Objekte, deren Name (oder Collection) TEXT enthält
#   je             jedes Objekt für sich (glb-Modellbibliotheken: die Modelle liegen dort alle am Ursprung)
#   loesen=PFAD    nur mit dem Master: Korrektursatz rechnen (speichert den Master nicht)
#   json=PFAD      alle Fundstellen mit Ort (Blender-Koordinaten, z = Höhe)
#
# Ausgabe je Paar: Fläche, Abstand, Objekt [Material] + Objekt [Material], eine Stelle.
#
# Beheben: loesen([objekte]) hebt von zwei Flächen die obere bzw. kleinere um 2 mm an (samt Körper, kein Spalt).
#   Bauskript: vor dem Export   sys.path … ; import flaechen_pruefen; flaechen_pruefen.loesen([ob], lokal=True)
#   Strand-Master: erst im Hintergrund "loesen=SATZ.pkl", dann im offenen Blender satz_anwenden("SATZ.pkl") (Ablauf: tools/strand/BLENDER.md)
import json, math, os, re, struct, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HIER = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else ""
GETEILT = ("Strand_Holz", "ShopN_Wand", "Strand_Bambus", "Strand_Riffel", "ShopN_Riffel")      # Bilder kommen erst im Spiel dazu
WINKEL = math.cos(math.radians(1.0))
STRAHLEN = 24
RASTER = 0.03            # m, Abstand der Messpunkte auf einer Fläche
GROSS, KRUEMEL = 200000, 0.3e-4      # ab so vielen Dreiecken bleiben Dreiecke unter 0,3 cm² außen vor
ABSTAND = 0.002          # m, so weit hebt loesen() die obere Fläche an
GRENZE = 0.006           # m, höchstens so weit darf eine Fläche wandern
UNSICHTBAR = ("Innen_Kollision",)                      # nur Kollision, wird nie gezeichnet
NUR_LAGE = ("pflanze", "wakeboard", "helm", "weste")   # Arten, deren Netz im Master nur eine Ansicht ist
JE_DREIECK = 600         # höchstens so viele Messpunkte je Dreieck


class Netz:
    """Dreiecke vieler Objekte in einem Topf: v (n,3,3), uv (n,3,2), vf = Farbe je Ecke (n,3,3), ob/mat = Nummern, vi = Eckpunkt-Nummern im Blender-Netz"""
    def __init__(self):
        self.v, self.uv, self.vf, self.ob, self.mat, self.vi, self.namen, self.mats = [], [], [], [], [], [], [], []

    def material(self, name, doppelt, bild, farbe):
        k = (name, doppelt, bild, farbe)
        if k not in self.mats:
            self.mats.append(k)
        return self.mats.index(k)

    def dazu(self, name, v, uv, mat, vi=None, vf=None):
        self.namen.append(name)
        self.v.append(v)
        self.uv.append(uv)
        self.vf.append(vf if vf is not None else np.ones((len(v), 3, 3)))
        self.vi.append(vi if vi is not None else np.zeros((len(v), 3), int))
        self.ob.append(np.full(len(v), len(self.namen) - 1))
        self.mat.append(mat if isinstance(mat, np.ndarray) else np.full(len(v), mat))

    def fertig(self):
        self.v, self.uv, self.vf = np.concatenate(self.v), np.concatenate(self.uv), np.concatenate(self.vf)
        self.ob, self.mat, self.vi = np.concatenate(self.ob), np.concatenate(self.mat), np.concatenate(self.vi)
        return self


# ---------------------------------------------------------------- Einlesen

ART = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TEILE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def aus_glb(path, nur=""):
    """liefert (Datei-Netz, [Netz je Objekt])"""
    d = open(path, "rb").read()
    n = struct.unpack_from("<I", d, 12)[0]
    g = json.loads(d[20:20 + n])
    roh = d[28 + n:]

    def lese(i):
        a = g["accessors"][i]
        bv = g["bufferViews"][a["bufferView"]]
        t, c = ART[a["componentType"]], TEILE[a["type"]]
        start, schritt = bv.get("byteOffset", 0) + a.get("byteOffset", 0), bv.get("byteStride", 0)
        gr = np.dtype(t).itemsize * c
        if schritt and schritt != gr:
            x = np.stack([np.frombuffer(roh, t, c, start + k * schritt) for k in range(a["count"])])
        else:
            x = np.frombuffer(roh, t, a["count"] * c, start).reshape(-1, c)
        if a.get("normalized"):
            x = x / np.iinfo(t).max
        return x

    netz = Netz()

    def lage(k):
        if "matrix" in k:
            return np.array(k["matrix"], float).reshape(4, 4).T
        m = np.eye(4)
        x, y, z, w = k.get("rotation", (0, 0, 0, 1))
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                              [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(k.get("scale", (1, 1, 1)))
        m[:3, 3] = k.get("translation", (0, 0, 0))
        return m

    def geh(i, m, pfad):
        k = g["nodes"][i]
        m = m @ lage(k)
        name = k.get("name", "?")
        pfad = (pfad + "/" + name) if pfad else name
        if "mesh" in k and nur in pfad:
            for p in g["meshes"][k["mesh"]]["primitives"]:
                if p.get("mode", 4) != 4 or "POSITION" not in p["attributes"]:
                    continue
                v = lese(p["attributes"]["POSITION"]).astype(float)
                idx = lese(p["indices"]).ravel().astype(int) if "indices" in p else np.arange(len(v))
                v = v @ m[:3, :3].T + m[:3, 3]
                v = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)                 # Spiel -> Blender
                uv = lese(p["attributes"]["TEXCOORD_0"]).astype(float) if "TEXCOORD_0" in p["attributes"] else np.zeros((len(v), 2))
                idx = idx[:len(idx) // 3 * 3].reshape(-1, 3)
                if np.linalg.det(m[:3, :3]) < 0:
                    idx = idx[:, ::-1]
                vf = lese(p["attributes"]["COLOR_0"]).astype(float)[:, :3][idx] if "COLOR_0" in p["attributes"] else None
                ma = g["materials"][p["material"]] if "material" in p else {}
                pbr = ma.get("pbrMetallicRoughness", {})
                mn = ma.get("name", "-")
                netz.dazu(pfad, v[idx], uv[idx], netz.material(mn, ma.get("doubleSided", False), "baseColorTexture" in pbr or mn in GETEILT,
                                                               tuple(round(c, 3) for c in pbr.get("baseColorFactor", (1, 1, 1, 1)))), vf=vf)
        for c in k.get("children", []):
            geh(c, m, pfad)

    for i in g["scenes"][g.get("scene", 0)]["nodes"]:
        geh(i, np.eye(4), "")
    return netz.fertig() if netz.v else None


def master_objekte(nur=""):
    """alles, was der Export aus dem Master übernimmt (Bretter, Helme, Westen zeichnet das Spiel selbst)"""
    import bpy
    out = []
    for c in [c for c in bpy.data.collections["Strand_Objekte"].children if c.name[4:].split(".")[0] not in NUR_LAGE] + \
             [bpy.data.collections[n] for n in ("Shop_Neu", "Schuppen_Neu", "Lounge_T1_Neu")]:
        out += [o for o in c.all_objects if o.type == "MESH" and not o.hide_get() and (nur in o.name or nur in c.name)
                and not re.match(r"(brett|helm)_\d+_shop", o.name)]
    return [o for o in out if not all(s.material and s.material.name in UNSICHTBAR for s in o.material_slots) or not o.material_slots]


def aus_blend(objekte=None, nur="", lokal=False):
    """Blender-Objekte in Weltlage (None = alles im Master, was der Export übernimmt); lokal = ohne Lage, für ein einzelnes Modell"""
    import bpy
    if objekte is None:
        objekte = master_objekte(nur)
    dg = bpy.context.evaluated_depsgraph_get()
    netz = Netz()
    for o in objekte:
        e = o.evaluated_get(dg) if o.modifiers else o
        me = e.to_mesh() if o.modifiers else o.data
        me.calc_loop_triangles()
        n = len(me.loop_triangles)
        if n:
            co, tv, tl, tm = np.empty(len(me.vertices) * 3), np.empty(n * 3, int), np.empty(n * 3, int), np.empty(n, int)
            me.vertices.foreach_get("co", co)
            me.loop_triangles.foreach_get("vertices", tv)
            me.loop_triangles.foreach_get("loops", tl)
            me.loop_triangles.foreach_get("material_index", tm)
            co, tv, tl = co.reshape(-1, 3), tv.reshape(-1, 3), tl.reshape(-1, 3)
            if not lokal:
                m = np.array(o.matrix_world)
                co = co @ m[:3, :3].T + m[:3, 3]
                if np.linalg.det(m[:3, :3]) < 0:
                    tv, tl = tv[:, ::-1], tl[:, ::-1]
            uv = np.zeros(len(me.loops) * 2)
            ul = me.uv_layers.get("UVMap") or (me.uv_layers[0] if len(me.uv_layers) else None)
            if ul:
                ul.data.foreach_get("uv", uv)
            vf, ca = None, me.color_attributes.active_color
            if ca:
                vf = np.empty(len(ca.data) * 4)
                ca.data.foreach_get("color", vf)
                vf = vf.reshape(-1, 4)[tv if ca.domain == "POINT" else tl][:, :, :3]
            nr = []
            for s in (o.material_slots or [None]):
                ma = s.material if s else None
                b = next((k for k in ma.node_tree.nodes if k.type == "BSDF_PRINCIPLED"), None) if ma and ma.node_tree else None
                bc = b.inputs["Base Color"] if b else None
                nr.append(netz.material(ma.name if ma else "-", not (ma and ma.use_backface_culling), bool(bc and bc.is_linked) or bool(ma and ma.name in GETEILT),
                                        tuple(round(c, 3) for c in bc.default_value) if bc else (1, 1, 1, 1)))
            netz.dazu(o.name, co[tv], uv.reshape(-1, 2)[tl], np.array(nr)[np.minimum(tm, len(nr) - 1)], tv, vf)
        if o.modifiers:
            e.to_mesh_clear()
    return netz.fertig() if netz.v else None


# ---------------------------------------------------------------- Prüfen

def _halbkugel(n=STRAHLEN):
    i = np.arange(n) + 0.5
    z = 0.12 + 0.86 * i / n
    w = i * math.pi * (3 - math.sqrt(5))
    r = np.sqrt(1 - z * z)
    return np.stack([r * np.cos(w), r * np.sin(w), z], 1)


HALB = _halbkugel()


def frei(bvh, p, n):
    """Kann man diese Seite sehen? Strahlen in den Halbraum: frei, wenn genug ins Offene gehen oder eine Vorderseite treffen (im Inneren
    eines Körpers trifft man nur Rückseiten)."""
    q = n.to_track_quat("Z", "X").to_matrix()
    gut = 0
    for h in HALB:
        d = q @ Vector(h)
        _c, tn, _i, weit = bvh.ray_cast(p, d)
        if weit is None or (tn.dot(d) < 0 and weit > 0.04):
            gut += 1
            if gut >= 4:
                return True
    return False


def punkte(v, flaeche):
    """gleichmäßig verteilte Messpunkte eines Dreiecks (Randabstand, damit Nachbardreiecke nicht mitzählen)"""
    n = int(min(max(flaeche / RASTER ** 2, 1), JE_DREIECK))
    if n == 1:
        return np.array([[1 / 3, 1 / 3, 1 / 3]])
    i = np.arange(n) + 0.5
    a, b = i / n, (i * 0.6180339887) % 1
    s = np.sqrt(a)
    w = np.stack([1 - s, s * (1 - b), s * b], 1)
    return w * 0.98 + 0.02 / 3


def pruefen(netz, eps=0.0015, nur_ob=None):
    """Liste der Fundstellen: (Fläche m², Abstand m, Dreieck a, Dreieck b, Ort, gleich, Blickseite, Höhe von b über a auf dieser Seite)
    gleich = beide sehen dort genau gleich aus, das flimmert nicht. nur_ob = nur die Flächen dieser Objekte (Nummern) gegen alle"""
    v = netz.v
    mitte = (v.reshape(-1, 3).min(0) + v.reshape(-1, 3).max(0)) / 2
    v = v - mitte
    kreuz = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    laenge = np.linalg.norm(kreuz, axis=1)
    kante = np.linalg.norm(v - np.roll(v, 1, 1), axis=2).max(1)
    hoehe = laenge / np.maximum(kante, 1e-12)
    ok = hoehe > 1e-4
    norm = kreuz / np.maximum(laenge, 1e-12)[:, None]
    bvh = BVHTree.FromPolygons(v.reshape(-1, 3).tolist(), np.arange(len(v) * 3).reshape(-1, 3).tolist(), all_triangles=True)
    doppelt, weg = np.array([m[1] for m in netz.mats]), np.array([m[0] in UNSICHTBAR for m in netz.mats])
    ok &= ~weg[netz.mat]
    wahl = ok & (hoehe > 0.003)
    if nur_ob is not None:
        wahl &= np.isin(netz.ob, list(nur_ob))
    if len(v) > GROSS:                                    # sehr feine Netze (Zäune, Räder): Krümel auslassen
        wahl &= laenge / 2 > KRUEMEL
    funde, blick = [], {}
    for a in np.nonzero(wahl)[0]:
        na, fl = norm[a], laenge[a] / 2
        ws = punkte(v[a], fl)
        for w, p in zip(ws, ws @ v[a]):
            for ort, _n, b, dist in bvh.find_nearest_range(Vector(p), eps):
                if b == a or not ok[b]:
                    continue
                c = float(na @ norm[b])
                if abs(c) < WINKEL:
                    continue
                d = np.array(ort) - p
                if np.linalg.norm(d - na * (d @ na)) > 2e-5 + 0.02 * dist:       # nur daneben, nicht darüber
                    continue
                da, db = doppelt[netz.mat[a]], doppelt[netz.mat[b]]
                for s in (1, -1):
                    if (da or s > 0) and (db or s * c > 0):
                        if c < 0 and s * na[2] < -0.9 and netz.ob[a] != netz.ob[b]:
                            continue                                                # steht auf dem anderen: nur von unten zu sehen
                        k = blick.setdefault((a, b, s), [0, False])                  # einmal gesehen gilt für das Paar, 12 Mal verdeckt auch
                        if not k[1] and k[0] < 12:
                            k[0] += 1
                            k[1] = frei(bvh, Vector(p + na * s * (max(0.0, s * float(d @ na)) + 0.0004)), Vector(na * s))
                        if k[1]:
                            funde.append((fl / len(ws), dist, int(a), int(b), p + mitte, gleich(netz, v, a, b, w, np.array(ort), c), na * s, s * float(d @ na)))
                            break
    return funde


def gleich(netz, v, a, b, w, ort, c):
    ma, mb = netz.mats[netz.mat[a]], netz.mats[netz.mat[b]]
    if ma[0] != mb[0] or ma[3] != mb[3]:                     # Vorder- und Rückseite zählen auch: das Spiel dreht die Normale um
        return False
    t = v[b]
    l = np.linalg.lstsq(np.vstack([t.T, np.ones(3)]), np.append(ort, 1), rcond=None)[0]
    if np.abs(w @ netz.vf[a] - l @ netz.vf[b]).max() > 0.02:
        return False
    return not ma[2] or bool(np.abs(w @ netz.uv[a] - l @ netz.uv[b]).max() < 2e-3)


# ---------------------------------------------------------------- Beheben

def inseln(vi, v):
    """Nummer der zusammenhängenden Teile je Dreieck (ein Objekt). Körper aus losen Vierecken zählen als ein Teil."""
    n = vi.max() + 1
    chef = np.arange(n)

    def wurzel(i):
        while chef[i] != i:
            chef[i] = chef[chef[i]]
            i = chef[i]
        return i
    for a, b, c in vi:
        ra = wurzel(a)
        for k in (b, c):
            rk = wurzel(k)
            if rk != ra:
                chef[rk] = ra
    ins = np.array([wurzel(i) for i in vi[:, 0]])
    # lose ebene Stücke, die sich eine Kante teilen und nicht in derselben Ebene liegen, gehören zum selben Körper
    kreuz = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    kreuz /= np.maximum(np.linalg.norm(kreuz, axis=1), 1e-12)[:, None]
    ordnung = np.argsort(ins, kind="stable")
    grenzen = np.nonzero(np.diff(ins[ordnung]))[0] + 1
    eben = {}
    for t in np.split(ordnung, grenzen):
        if (np.abs(kreuz[t] @ kreuz[t[0]]) > 0.9999).all():
            eben[int(ins[t[0]])] = t
    kanten = {}
    for i, t in eben.items():
        for d in t:
            ecken = [tuple(x) for x in np.round(v[d], 4)]
            for k in range(3):
                kanten.setdefault(frozenset((ecken[k], ecken[(k + 1) % 3])), {})[i] = kreuz[t[0]]
    for leute in kanten.values():
        leute = list(leute.items())
        if len(leute) == 2 and abs(float(leute[0][1] @ leute[1][1])) < 0.9:
            ra, rb = wurzel(leute[0][0]), wurzel(leute[1][0])
            if ra != rb:
                chef[rb] = ra
    return np.array([wurzel(i) for i in ins])


def verschiebung(netz, funde, abstand):
    """Aus den Fundstellen: je Objekt {Eckpunkt: Verschiebung}. Von zwei Flächen wird die obere bzw. kleinere um den Abstand angehoben,
    samt dem Körper darunter (kein Spalt); die größere bleibt liegen."""
    v = netz.v
    kreuz = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    laenge = np.linalg.norm(kreuz, axis=1)
    norm = kreuz / np.maximum(laenge, 1e-12)[:, None]
    insel, gruppe, gruppen = {}, {}, []

    def finde(t):
        if t in gruppe:
            return gruppe[t]
        o = int(netz.ob[t])
        if o not in insel:
            idx = np.nonzero(netz.ob == o)[0]
            insel[o] = (idx, inseln(netz.vi[idx], v[idx]))
        idx, ins = insel[o]
        teil = idx[ins == ins[np.searchsorted(idx, t)]]
        m = teil[(norm[teil] @ norm[t] > 0.99995) & (np.abs((v[teil] - v[t, 0]) @ norm[t]).max(1) < 0.0003) & (laenge[teil] > 1e-10)]
        # verdeckte Doppel im selben Körper: nur die Ecken dieser Fläche, dazu gleiche Orte im Körper
        for k in m:
            gruppe.setdefault(int(k), len(gruppen))
        gruppe[t] = len(gruppen)
        gruppen.append({"ob": o, "tri": m if len(m) else np.array([t]), "teil": teil, "n": norm[t], "fl": laenge[m].sum() / 2, "seite": 0.0, "hoch": 0.0})
        return gruppe[t]

    kanten = {}
    for fl, _dist, a, b, _ort, gl, seite, hoch in funde:
        if gl:
            continue
        ga, gb = finde(a), finde(b)
        if ga == gb:
            continue
        for g in (ga, gb):
            gruppen[g]["seite"] += fl * math.copysign(1, float(gruppen[g]["n"] @ seite))
        if ga > gb:
            ga, gb, hoch = gb, ga, -hoch
        e = kanten.setdefault((ga, gb), [0.0, 0.0])
        e[0] += fl
        e[1] += fl * hoch
    nachbarn = {}                                          # je Fläche: (andere, wie weit liegt diese über der anderen)
    for (ga, gb), (fl, h) in kanten.items():
        nachbarn.setdefault(gb, []).append((ga, h / fl))
        nachbarn.setdefault(ga, []).append((gb, -h / fl))
    reihe = sorted(nachbarn, key=lambda g: (-gruppen[g]["fl"], g))
    platz = {g: i for i, g in enumerate(reihe)}
    for _ in range(8):
        ruhig = True
        for g in reihe:                                    # große zuerst, die bleiben liegen; jede nimmt die tiefste freie Lage
            hoch = gruppen[g]["hoch"]
            for _ in range(8):
                alt = hoch
                for n, h in nachbarn[g]:
                    d = hoch + h - gruppen[n]["hoch"]
                    if (h > 0.0003 and d < abstand * 0.99) or (abs(h) <= 0.0003 and platz[n] < platz[g] and abs(d) < abstand * 0.99):
                        hoch += abstand - d
                if hoch == alt:
                    break
            if hoch > gruppen[g]["hoch"] + 1e-6 and hoch <= GRENZE:
                gruppen[g]["hoch"], ruhig = hoch, False
        if ruhig:
            break
    wuensche = {}
    for g in gruppen:
        if g["hoch"] <= 0:
            continue
        weg = g["n"] * g["hoch"] * (1 if g["seite"] >= 0 else -1)
        orte = {tuple(x) for x in np.round(v[g["tri"]].reshape(-1, 3), 5)}
        tv, tp = netz.vi[g["teil"]].ravel(), np.round(v[g["teil"]].reshape(-1, 3), 5)
        for i in {int(i) for i, p in zip(tv, tp) if tuple(p) in orte}:
            wuensche.setdefault(g["ob"], {}).setdefault(i, []).append(weg)
    out = {}
    for o, ecken in wuensche.items():
        out[o] = {}
        for i, w in ecken.items():                          # Ecke mehrerer angehobener Flächen: alle Abstände zugleich
            w = np.array(w)
            l = np.linalg.norm(w, axis=1)
            d = np.linalg.lstsq(w / l[:, None], l, rcond=0.2)[0]
            if np.linalg.norm(d) > 1.8 * l.max():           # fast gleiche Richtungen, verschiedene Abstände: keine Spitzen
                d = w[l.argmax()]
            out[o][i] = d
    return out


def loesen(objekte, lokal=False, abstand=ABSTAND, runden=5, klein=0.0001):
    """Flimmernde Stellen in den Netzen der Objekte beheben (Blender). Alle Objekte zusammen in Weltlage, bei lokal=True ein einzelnes
    Modell für sich (mehrere Exemplare). Liefert (Fläche vorher, nachher in m², bewegte Ecken)."""
    vorher = None
    bewegt, betroffen = {}, None
    for _ in range(runden + 1):
        netz = aus_blend(objekte, lokal=lokal)
        if netz is None:
            return 0.0, 0.0, {}
        funde = [f for f in pruefen(netz, nur_ob=betroffen) if not f[5]]
        betroffen = {int(netz.ob[t]) for f in funde for t in f[2:4]}      # ab der zweiten Runde nur noch diese
        summe = sum(f[0] for f in funde) / 2
        vorher = summe if vorher is None else vorher
        if summe < klein or _ == runden:
            break
        weg = verschiebung(netz, funde, abstand)
        if not weg:
            break
        mit = [o for o in objekte if len(o.data.polygons)]
        for nr, ecken in weg.items():
            o = mit[nr]
            schon = bewegt.get(o.data.name, {})
            if o.modifiers:
                print(f"FLIMMERT {o.name}: hat Modifier, bitte erst anwenden")
                continue
            inv = np.eye(3) if lokal else np.array(o.matrix_world.to_3x3().inverted())
            ecken = {i: d for i, d in ecken.items() if np.linalg.norm(inv @ d + schon.get(i, 0)) <= 1.8 * GRENZE}
            schieben(o.data, {i: inv @ d for i, d in ecken.items()})
            b = bewegt.setdefault(o.data.name, {})
            for i, d in ecken.items():
                b[i] = b.get(i, 0) + inv @ d
    return vorher, summe, bewegt


def schieben(me, ecken):
    """Eckpunkte verschieben, in Netzen mit Formen (Shape Keys) in allen"""
    for i, d in ecken.items():
        me.vertices[i].co += Vector(d)
    if me.shape_keys:
        for k in me.shape_keys.key_blocks:
            for i, d in ecken.items():
                k.data[i].co += Vector(d)
    me.update()


# ---------------------------------------------------------------- Korrektursatz für den Strand-Master

def _stand(me):
    src = {"__name__": "nur_funktionen"}
    pfad = os.path.join(HIER, "strand", "master.py")
    exec(compile(open(pfad, encoding="utf-8").read(), pfad, "exec"), src)
    return {m.name: src["mesh_hash"](m) for m in me}


def _gekippt(vor, nach, t):
    """größte Drehung (Grad) einer nennenswerten Fläche durch das Verschieben"""
    def n(v):
        c = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        l = np.linalg.norm(c, axis=1)
        return c / np.maximum(l, 1e-12)[:, None], l / 2
    (a, fa), (b, _) = n(vor), n(nach)
    w = np.degrees(np.arccos(np.clip((a * b).sum(1), -1, 1)))[fa > 1e-4]
    return w.max() if len(w) else 0.0


def satz_rechnen(path):
    """Im Hintergrund (Master wird nicht gespeichert): alle Korrekturen rechnen und als Satz ablegen, satz_anwenden() setzt ihn im
    offenen Master in einer Sekunde um. Netze mit mehreren Exemplaren einzeln, alles andere zusammen in Weltlage."""
    import bpy, pickle
    from collections import Counter
    obs = master_objekte()
    zahl = Counter(o.data.name for o in obs)
    allein = {o.data.name: o for o in obs if zahl[o.data.name] > 1}
    for o in bpy.data.collections["_Vorlagen"].objects:       # grobe Fern-Fassungen gibt es nur dort
        if "_fern" in o.get("modell", ""):
            allein[o.data.name] = o
    netze = {o.data.name: o.data for o in list(allein.values()) + obs}
    vor = {n: np.array([v.co[:] for v in me.vertices]) for n, me in netze.items()}
    stand = _stand(netze.values())
    ecken = {}
    for o in allein.values():
        ecken.update(loesen([o], lokal=True)[2])
    ecken.update(loesen([o for o in obs if zahl[o.data.name] == 1])[2])
    for n in list(ecken):
        me = netze[n]
        me.calc_loop_triangles()
        w = _gekippt(vor[n], np.array([v.co[:] for v in me.vertices]), np.array([t.vertices[:] for t in me.loop_triangles]))
        if w > 12:                                             # da passt etwas am Modell nicht: lieber melden als verbiegen
            schieben(me, {i: -d for i, d in ecken.pop(n).items()})
            print(f"FLIMMERT {n}: lässt sich nicht von selbst beheben, bitte im Bauskript ansehen")
    netz = aus_blend(obs)                                      # was jetzt noch an einem mehrfach benutzten Modell liegt: das Exemplar rücken
    lage = {}
    for f in pruefen(netz):
        a, b = (obs_name(netz, f[2]), obs_name(netz, f[3]))
        if f[5] or a == b:
            continue
        for n, h in ((b, f[7]), (a, -f[7])):
            if zahl[bpy.data.objects[n].data.name] > 1 and n not in lage:
                lage[n] = [float(x) for x in f[6] * (ABSTAND - h)]
                break
    with open(path, "wb") as fh:
        pickle.dump({"stand": {n: stand[n] for n in ecken}, "ecken": {n: {i: tuple(map(float, d)) for i, d in e.items()} for n, e in ecken.items()}, "lage": lage}, fh)
    print(f"SATZ {path}: {len(ecken)} Netze, {sum(map(len, ecken.values()))} Ecken, {len(lage)} Objekte gerückt: {', '.join(lage)}")


def obs_name(netz, t):
    return netz.namen[netz.ob[t]]


def satz_anwenden(path):
    """Im offenen Master. Netze, die seit dem Rechnen jemand geändert hat, bleiben unberührt (Rückgabe: geändert, ausgelassen)"""
    import bpy, pickle
    with open(path, "rb") as fh:
        satz = pickle.load(fh)
    da = [bpy.data.meshes[n] for n in satz["ecken"] if n in bpy.data.meshes]
    stand = _stand(da)
    gut = [n for n in satz["ecken"] if stand.get(n) == satz["stand"][n]]
    for n in gut:
        schieben(bpy.data.meshes[n], satz["ecken"][n])
    for n, d in satz["lage"].items():
        if n in bpy.data.objects:
            bpy.data.objects[n].matrix_world.translation += Vector(d)
    return gut, [n for n in satz["ecken"] if n not in gut]


# ---------------------------------------------------------------- Ausgabe

def bericht(netz, funde, minimum=0.0004, titel="", leise=False):
    paare = {}
    for fl, dist, a, b, ort, gl, _seite, _hoch in funde:
        ka, kb = (int(netz.ob[a]), int(netz.mat[a])), (int(netz.ob[b]), int(netz.mat[b]))
        k = (min(ka, kb), max(ka, kb))
        e = paare.setdefault(k, {"fl": 0.0, "gleich": 0.0, "dist": [], "orte": []})
        e["gleich" if gl else "fl"] += fl / 2
        e["dist"].append(dist)
        if not gl:
            e["orte"].append([round(float(x), 3) for x in ort])
    out = []
    for (ka, kb), e in sorted(paare.items(), key=lambda x: -x[1]["fl"]):
        if e["fl"] < minimum:
            continue
        name = lambda k: f"{netz.namen[k[0]]} [{netz.mats[k[1]][0]}]"
        out.append({"a": name(ka), "b": name(kb), "cm2": round(e["fl"] * 1e4, 1), "mm": round(float(np.median(e["dist"])) * 1000, 2), "orte": e["orte"]})
        if leise:
            continue
        print(f"FLIMMERT {titel}{out[-1]['cm2']:9.1f} cm²  {out[-1]['mm']:.2f} mm  {name(ka)}  +  {name(kb)}  bei {e['orte'][len(e['orte']) // 2]}")
    return out


def einzeln(netz):
    for name in dict.fromkeys(netz.namen):
        nr = [i for i, n in enumerate(netz.namen) if n == name]
        wahl = np.isin(netz.ob, nr)
        t = Netz()
        t.v, t.uv, t.vf, t.ob, t.mat, t.vi, t.namen, t.mats = netz.v[wahl], netz.uv[wahl], netz.vf[wahl], netz.ob[wahl], netz.mat[wahl], netz.vi[wahl], netz.namen, netz.mats
        yield name, t


def main(args):
    opt = dict(a.split("=", 1) for a in args if "=" in a)
    eps, kleinste = float(opt.get("eps", 1.5)) / 1000, float(opt.get("min", 4)) / 1e4
    if "loesen" in opt:
        satz_rechnen(opt["loesen"])
        return
    alles = {}
    for path in [a for a in args if a.endswith(".glb")] or [""]:
        netz = aus_glb(path, opt.get("nur", "")) if path else aus_blend(nur=opt.get("nur", ""))
        if netz is None:
            continue
        kurz = os.path.basename(path) or "Master"
        teile = list(einzeln(netz)) if "je" in args else [("", netz)]
        res = []
        for _name, t in teile:
            res += bericht(t, pruefen(t, eps), kleinste, kurz + " ")
        alles[kurz] = res
        print(f"GEPRUEFT {kurz}: {len(netz.v)} Dreiecke, {len(res)} Stellen, {sum(r['cm2'] for r in res):.0f} cm²", flush=True)
    if "json" in opt:
        with open(opt["json"], "w", encoding="utf-8") as f:
            json.dump(alles, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
