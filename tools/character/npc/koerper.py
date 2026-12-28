# NPC Schritt 1: MakeHuman-Koerper je Figur, Kleidung aus der Koerperflaeche (UV bleibt), Upload-Netze fuer die Retexture + Arbeitsdatei
# Aufruf ueber npc.sh: blender -b --factory-startup --python koerper.py -- <repo> <arbeitsordner> <name>
import sys, os, math, importlib.util, bpy, bmesh, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT, OUT, NAME = sys.argv[sys.argv.index("--")+1:]
spec = importlib.util.spec_from_file_location("bc", os.path.join(ROOT, "tools/character/build_character.py"))
bc = importlib.util.module_from_spec(spec); spec.loader.exec_module(bc)
sys.path.insert(0, os.path.join(ROOT, "tools/character/npc")); from figuren import figur
N = figur(NAME)
DAT = os.path.join(os.path.dirname(bpy.utils.user_resource("EXTENSIONS")), "extensions/.user/user_default/mpfb/data/hair")
if N["hair"].endswith("/"): N["hair"] += next(f for f in os.listdir(os.path.join(DAT, N["hair"])) if f.endswith(".mhclo"))
HN = N["hair"].split("/")[1][:-6]; print("HAAR", N["hair"])
bc.PRESETS[NAME] = {"phenotype": N["ph"], "skin": N["skin"], "hair": N["hair"], "eyebrows": "eyebrow001/eyebrow001.mhclo", "clothes": [], "texture": 1024, "targets": N["ziele"]}
orig = bc.bpy
P = type("P", (), {"__getattr__": lambda s, n: getattr(orig, n)}); bc.build.__globals__["bpy"] = P()
class Ops:
    def __getattr__(s, n):
        return type("E", (), {"gltf": staticmethod(lambda **k: None)})() if n == "export_scene" else getattr(orig.ops, n)
P.ops = Ops(); bc.build(NAME, "x")
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
body = bpy.data.objects[NAME+".body"]; eyes = bpy.data.objects[NAME+".low-poly"]
print("TEILE", [o.name for o in bpy.data.objects])
J = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
dg = bpy.context.evaluated_depsgraph_get()
def bake(o, name):          # Masken anwenden, Gewichte behalten
    ms = [m for m in o.modifiers if m.type == "ARMATURE"]
    for m in ms: m.show_viewport = False
    dg.update(); me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    n = bpy.data.objects.new(name, me); n.matrix_world = o.matrix_world.copy(); sc.collection.objects.link(n)
    if not n.vertex_groups:
        for g in o.vertex_groups: n.vertex_groups.new(name=g.name)
    return n
b = bake(body, "haut"); e = bake(eyes, "augen")
hair = next((o for o in bpy.data.objects if o.name.startswith(NAME+".") and o.name.split(".")[1] not in ("body", "low-poly", "eyebrow001", "eyelashes01")), None)
h = bake(hair, "haare") if hair else None
z1 = max((b.matrix_world @ v.co).z for v in b.data.vertices); z0 = min((b.matrix_world @ v.co).z for v in b.data.vertices); print("HOEHE", NAME, round(z1-z0, 3))
W = b.matrix_world
waist = J("pelvis").z+.05; knee = J("calf_l").z; crotch = J("thigh_l").z-.10
hem = knee+.05 if N["leg"] == "knee" else crotch-.07
H = z1-z0; neck = J("neck_01"); sh = J("upperarm_l"); el = J("lowerarm_l"); ua = el-sh
GI = {g.name: g.index for g in b.vertex_groups}
ARM = {i for n, i in GI.items() if n.split("_")[0] in ("upperarm","lowerarm","hand","thumb","index","middle","ring","pinky")}; HEAD = GI["head"]
top_hem = waist+N["hem_top"]; uan = ua.normalized(); SC = H/1.75
def r01(z, a, c): return min(max((z-a)/(c-a), 0), 1)
def ftop(c, a, k):          # > 0 = Oberteil, 0 = Saumlinie (glatte Funktion, danach wird das Netz geschnitten)
    s = Vector((abs(c.x), c.y, c.z)); r = math.hypot(c.x, c.y-neck.y+.02); f = min(c.z-top_hem, neck.z+.055-c.z, (.25-k)*3); al = (s-sh).dot(uan)
    if N["top"] == "tee":
        return min(f, N["sleeve"]*ua.length-al+max(0, .5-a)*2, max(r-(.080*SC), neck.z-.06*SC-c.z))
    q = math.sqrt(((s.x-sh.x-.030)/.070)**2+((c.y-sh.y)/.095)**2+((c.z-sh.z+.01)/.125)**2)
    tief = .05+.055*r01(neck.y-c.y, -.01, .05)
    return min(f, (q-1)*.08, -.012-al+max(0, .5-a)*2, max(r-.088, neck.z-tief-c.z))
def fshort(c, a, k): return min(c.z-hem, top_hem+.05-c.z, (.3-a))
bm = bmesh.new(); bm.from_mesh(b.data); TL = bm.faces.layers.int.new("teil"); RL = bm.verts.layers.float.new("rand"); IL = bm.verts.layers.int.new("innen"); DL = bm.verts.layers.deform.active; uvl = bm.loops.layers.uv.active
def wert(v, fn):
    d = v[DL]; return fn(W @ v.co, sum(d.get(i, 0) for i in ARM), d.get(HEAD, 0))
def schnitt(fn, iso=0.0):   # Netz entlang fn = iso auftrennen
    val = {v: wert(v, fn)-iso for v in bm.verts}
    for v in val:
        if abs(val[v]) < 1e-5: val[v] = 1e-5
    neu = set()
    for x in list(bm.edges):
        p, q = x.verts
        if val[p]*val[q] < 0:
            t = val[p]/(val[p]-val[q]); t = min(max(t, .03), .97); _, n = bmesh.utils.edge_split(x, p, t); neu.add(n); val[n] = 0
    for f in list(bm.faces):
        nv = [v for v in f.verts if v in neu]
        if len(nv) == 2 and not any(nv[1] in x.verts for x in nv[0].link_edges): bmesh.utils.face_split(f, nv[0], nv[1])
    return [f for f in bm.faces if sum(val[v] for v in f.verts) > 0]
UNTER = .06
def weich(vl, sig, mal=1):  # raeumlich glaetten (Gauss, nach Flaeche gewichtet, unabhaengig von der Netzdichte): Koerperdetails verschwinden, am Saum aus
    for _ in range(mal):
        bm.normal_update(); Pn = np.array([v.co for v in vl]); Nn = np.array([v.normal for v in vl]); ar = np.array([sum(f.calc_area() for f in v.link_faces) for v in vl]); w = np.array([min(max((v[RL]-.012)/.08, 0), 1)*(1-r01((Vector((abs((W @ v.co).x), (W @ v.co).y, (W @ v.co).z))-sh).dot(uan), -.01, .06)) for v in vl]); aus = Pn.copy()
        for i in np.nonzero(w > 0)[0]:
            q = ((Pn-Pn[i])**2).sum(1); k = (q < (2.6*sig)**2)&(Nn@Nn[i] > .3); g = np.exp(-q[k]/(2*sig*sig))*ar[k]; aus[i] = Pn[i]*(1-w[i])+w[i]*(g@Pn[k])/g.sum()
        for v, c in zip(vl, aus): v.co = c
schnitt(fshort); schnitt(fshort, UNTER)
def teil(fn, iso): return [f for f in bm.faces if sum(wert(v, fn)-iso for v in f.verts)/len(f.verts) > 0]
schnitt(ftop); schnitt(ftop, UNTER); S = teil(fshort, 0); T = teil(ftop, 0); KERN = set(teil(fshort, UNTER)) | set(teil(ftop, UNTER))
bm.verts.ensure_lookup_table()
def cloth(fs, smooth, off, spann=0):
    fn, nr = (fshort, 2) if fs is S else (ftop, 1)
    r = bmesh.ops.duplicate(bm, geom=fs); nf = [g for g in r["geom"] if isinstance(g, bmesh.types.BMFace)]
    if spann and FRAU and N["top"] == "tee":   # sehr dichte Netzstellen (Brust, Nabel) zusammenfassen, sonst zeichnen sie sich durch das Shirt ab
        for wo, rad in ((lambda c: c.x > .05*SC and neck.z-.30*SC < c.z < neck.z-.10*SC, .017), (lambda c: c.x < -.05*SC and neck.z-.30*SC < c.z < neck.z-.10*SC, .017), (lambda c: abs(c.x) < .012 and waist-.03 < c.z < neck.z-.30*SC, .014)):
            vv = {v for f in nf if f.is_valid for v in f.verts}; ks = [v for v in vv if not v.is_boundary and (W @ v.co).y < neck.y and wo(W @ v.co)]
            m = min(ks, key=lambda v: sum(x.calc_length() for x in v.link_edges)/len(v.link_edges)).co.copy(); zu = [v for v in vv if (v.co-m).length < rad and not v.is_boundary]
            if len(zu) > 1: bmesh.ops.pointmerge(bm, verts=zu, merge_co=sum((v.co for v in zu), Vector())/len(zu))
            nf = [f for f in nf if f.is_valid]
    for f in nf: f[TL] = nr
    for v in {v for f in nf for v in f.verts}: v[RL] = wert(v, fn)
    vs = {v for f in nf for v in f.verts}
    lang = {x: x.calc_length() for f in nf for x in f.edges}; mitten = []
    if spann:               # Stellen suchen, bevor geglaettet wird
        dicht = {v: sum(x.calc_length() for x in v.link_edges)/len(v.link_edges) for v in vs if not v.is_boundary and (W @ v.co).y < neck.y}
        chest = lambda c, s: s*c.x > .05*SC and neck.z-.30*SC < c.z < neck.z-.10*SC
        for fn, rad in ((lambda c: chest(c, 1), spann), (lambda c: chest(c, -1), spann), (lambda c: abs(c.x) < .012 and waist-.03 < c.z < neck.z-.30*SC, .035)):
            ks = [v for v in dicht if fn(W @ v.co)]; mitten.append((min(ks, key=lambda v: dicht[v]), rad)); print("SPANN", NAME, mitten[-1])
    for i in range(6):
        new = {}
        for v in vs:
            nb = [x.other_vert(v).co for x in v.link_edges if (not v.is_boundary or x.is_boundary)]
            new[v] = v.co.lerp(sum(nb, Vector())/len(nb), .5)
        for v, c in new.items(): v.co = c
    for mv, rad in mitten:  # Stoff ueber Brust und Nabel spannen (Koerperdetails nicht abzeichnen lassen)
        m = mv.co.copy()
        loc = [v for v in vs if (v.co-m).length < rad and not v.is_boundary]
        ix = {v: i for i, v in enumerate(loc)}; aus = list({x.other_vert(v) for v in loc for x in v.link_edges}-set(loc)); al = loc+aus; ix = {v: i for i, v in enumerate(al)}
        P = np.array([v.co for v in al]); A = np.zeros((len(loc), len(al)))
        for v in loc:
            gw = [(ix[x.other_vert(v)], 1/max(lang[x], 1e-5)**2) for x in v.link_edges]; sg = sum(g for _, g in gw)
            for i, g in gw: A[ix[v], i] = g/sg
        n = len(loc); X = np.linalg.solve(np.eye(n)-A[:, :n], A[:, n:] @ P[n:])
        for v, c in zip(loc, X): v.co = c
    # Schnitt: Mindestabstand zum Koerper (off), Saum und Flaeche gleich behandelt. Glaetten ohne Schrumpfen (Taubin), danach immer
    # wieder nach aussen schieben: der Stoff ist nirgends enger als der Koerper darunter
    vl = list(vs); ix = {v: i for i, v in enumerate(vl)}; weich(vl, .024*SC, 2 if nr == 1 else 1); bm.normal_update(); b0 = {v: v.co.copy() for v in vl}
    base = BVHTree.FromPolygons([v.co.copy() for v in vl], [[ix[v] for v in f.verts] for f in nf]); BASE[nr] = base
    need = {v: off(W @ v.co) for v in vl}
    nbs = {v: [x.other_vert(v) for x in v.link_edges if (not v.is_boundary or x.is_boundary)] for v in vl}
    for _ in range(8): need = {v: (need[v]+sum(need[o] for o in nbs[v])/len(nbs[v]))/2 for v in vl}
    no = {v: v.normal.copy() for v in vl}
    for _ in range(12): no = {v: (no[v]+sum((no[o] for o in nbs[v]), Vector())/len(nbs[v])).normalized() for v in vl}
    for v in vl: v.co += no[v]*need[v]
    def raus(k):
        push, ri = {}, {}
        for v in vl:            # Richtung no; zeigt sie in einer Falte (Achsel) vom Stoff weg, die Richtung der Koerperflaeche nehmen, sonst schaukelt es sich auf
            p, n, _, _ = base.find_nearest(v.co); r = no[v] if v[RL] <= .03 or no[v].dot(n) > .3 else n
            s = (v.co-p).dot(n) if v[RL] > .03 else (v.co-b0[v]).dot(no[v]); push[v] = max(0, need[v]*k-s); ri[v] = r
        for _ in range(2): push = {v: max(push[v], sum(push[o] for o in nbs[v])/len(nbs[v])) for v in vl}
        for v in vl: v.co += ri[v]*min(push[v], need[v])
    for i in range(smooth):
        for la in (.5, -.52):
            new = {v: v.co+(sum((o.co for o in nbs[v]), Vector())/len(nbs[v])-v.co)*la for v in vl}
            for v, c in new.items(): v.co = c
        if i % 4 == 3: raus(.85)
    raus(.8); START[nr] = (b0, no); g = [(lambda q: (v.co-q[0]).dot(q[1]))(base.find_nearest(v.co)) for v in vl]
    print("ABSTAND", NAME, nr, "min %.1f mm, mittel %.1f mm, Saum %.1f mm" % (min(g)*1000, sum(g)/len(g)*1000, 1000*sum(x for x, v in zip(g, vl) if v.is_boundary)/max(1, sum(v.is_boundary for v in vl))))
    return nf
BASE = {}; START = {}; FRAU = N["ph"]["gender"] < .5
def soff(c):                # Hose: am Bund 8 mm, zum Saum weit, innen etwas weniger
    weit = {"knee": .036, "short": .024}[N["leg"]]*SC; q = r01(c.z, crotch+.12, hem+.02)
    innen = min(max((abs(c.x)-J("calf_l").x)/.05, -1), 1)
    return .008+(weit-.008)*q*(.85+.15*innen)
nS = cloth(S, 24, soff)
def toff(c):
    s = Vector((abs(c.x), c.y, c.z)); al = (s-sh).dot(uan)
    if N["top"] == "tee":
        if s.x > sh.x and al > 0: return (.011+.019*min(al/.17, 1))*SC
        return (.007+.006*r01(c.z, neck.z-.03, neck.z-.12)+.027*r01(c.z, neck.z-.18, top_hem))*SC
    return .005+.005*r01(c.z, neck.z-.03, neck.z-.15)+.014*r01(c.z, neck.z-.25, top_hem)
nT = cloth(T, 30 if N["top"] == "tee" else 20, toff, .095*SC if N["top"] == "tee" and not FRAU else .055)
bmesh.ops.delete(bm, geom=[f for f in KERN if f.is_valid], context="FACES")
def fallen(nf, nr, halt, kollision, frei):    # Stoffsimulation: haengt an halt(c) = 1, sonst faellt der Stoff auf den Koerper
    vl = list({v for f in nf for v in f.verts}); ix = {v: i for i, v in enumerate(vl)}
    me = bpy.data.meshes.new("stoff"); me.from_pydata([W @ v.co for v in vl], [], [[ix[v] for v in f.verts] for f in nf]); o = bpy.data.objects.new("stoff%d" % nr, me); sc.collection.objects.link(o)
    pin = o.vertex_groups.new(name="pin")
    for i, v in enumerate(vl): pin.add([i], min(max(halt(W @ v.co), 0), 1), "REPLACE")
    ks = []
    for q in kollision:
        q.modifiers.new("k", "COLLISION"); q.collision.thickness_outer = .003; q.collision.cloth_friction = 12; ks.append(q)
    m = o.modifiers.new("c", "CLOTH"); s = m.settings; s.quality = 7; s.mass = .25; s.tension_stiffness = s.compression_stiffness = 18; s.shear_stiffness = 6; s.bending_stiffness = .25; s.air_damping = 2
    s.vertex_group_mass = "pin"; s.pin_stiffness = 1; s.shrink_min = -.035; m.collision_settings.distance_min = .004; m.collision_settings.collision_quality = 3; m.point_cache.frame_end = 40
    for f in range(1, 41): sc.frame_set(f)
    ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); neu = [q.co.copy() for q in ev.data.vertices]; WI = W.inverted(); weg = 0
    dv = {v: (WI @ c)-v.co for v, c in zip(vl, neu)}; nb = {v: [x.other_vert(v) for x in v.link_edges if not v.is_boundary or x.is_boundary] for v in vl}
    for _ in range(14): dv = {v: dv[v].lerp(sum((dv[o] for o in nb[v]), Vector())/len(nb[v]), .6) for v in vl}      # einzelne Zipfel (sehr kleine Kanten) glaetten
    for v in vl: weg = max(weg, dv[v].length); v.co += dv[v]
    weich(vl, .022*SC, 1); b0, no = START[nr]; hose = BVHTree.FromObject(kollision[1], bpy.context.evaluated_depsgraph_get()) if len(kollision) > 1 else None
    base = BASE[nr]                                    # Nachkontrolle: nirgends naeher als 5 mm, leicht glaetten
    for _ in range(2):
        gl = {v: v.co.lerp(sum((x.other_vert(v).co for x in v.link_edges if not v.is_boundary or x.is_boundary), Vector())/sum(1 for x in v.link_edges if not v.is_boundary or x.is_boundary), .25) for v in vl}
        for v, c in gl.items():
            p, n, _, _ = base.find_nearest(c); d = (c-p).dot(n)
            if v[RL] <= .03: n = no[v]; d = (c-b0[v]).dot(n)
            v.co = c+n*max(0, frei-d)
            if hose:                                   # Shirt immer ueber der Hose
                p, n, _, q = hose.find_nearest(W @ v.co); d = ((W @ v.co)-p).dot(n)
                if p is not None and q < .04 and d < .006 and (W @ v.co).z < top_hem+.045: v.co += no[v]*(.006-d)
    for q in ks: q.modifiers.remove(q.modifiers["k"])
    print("FALL", NAME, nr, "groesste Bewegung %.0f mm" % (weg*1000)); o.modifiers.clear()
    for i, v in enumerate(vl): o.data.vertices[i].co = W @ v.co
    sc.frame_set(1); return o
oS = fallen(nS, 2, lambda c: r01(c.z, top_hem-.05, top_hem), [b], .006)
def hT(c):
    s = Vector((abs(c.x), c.y, c.z)); al = (s-sh).dot(uan); return r01(c.z, neck.z-.16*SC, neck.z-.09*SC)*(1-r01(al, -.02, .03)) if N["top"] == "tee" else r01(c.z, neck.z-.20*SC, neck.z-.12*SC)
oT = fallen(nT, 1, hT, [b, oS], .006)
for nr, nf in ((2, nS), (1, nT)):   # Saum: 4 mm Stoffdicke nach innen, dann innen schraeg hoch bis auf die Haut (man schaut nie ins Leere)
    ns = set(nf); ed = list({x for f in nf for x in f.edges if x.is_boundary}); rv = {v for x in ed for v in x.verts}; bm.normal_update()
    ziel = {}
    for v in rv:
        inn = [x.other_vert(v).co-v.co for x in v.link_edges if not x.is_boundary]; t = sum(inn, Vector())
        t = t-v.normal*t.dot(v.normal); t = t.normalized() if t.length > 1e-6 else Vector((0, 0, 0)); p, n, _, _ = BASE[nr].find_nearest(v.co+t*.035)
        ziel[v] = (v.co-v.normal*.004+t*.001, p-n*.001)
    innen_uv = max(nf, key=lambda f: min(v[RL] for v in f.verts)).loops[0][uvl].uv.copy()
    alt, src = ed, {v: v for v in rv}
    for stufe in (0, 1):
        r = bmesh.ops.extrude_edge_only(bm, edges=alt); nv = [g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)]; alte = set(src); neu = {}
        for v in nv:
            o = next(x.other_vert(v) for x in v.link_edges if x.other_vert(v) in alte); neu[v] = src[o]
        both = {**src, **neu}
        for f in [g for g in r["geom"] if isinstance(g, bmesh.types.BMFace)]:
            f[TL] = nr
            for v in nv: v[IL] = stufe
            for l in f.loops: l[uvl].uv = innen_uv        # Innenseite einfarbig: Punkt mitten im Stoff
        for v, o in neu.items(): v.co = ziel[o][stufe]
        ns_e = set(nv); alt = [x for x in {x for v in nv for x in v.link_edges} if x.verts[0] in ns_e and x.verts[1] in ns_e]; src = neu
print('TEILE', NAME, sum(f[TL] == 1 for f in bm.faces), sum(f[TL] == 2 for f in bm.faces))
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
bm.to_mesh(b.data); bm.free()
for o in (b, e):
    for p in o.data.polygons: p.use_smooth = True
    o.data.uv_layers.active.name = "UVMap"
# Augen in die freie Ecke des Atlas (wie beim Fahrer)
ox, oy, s0 = map(float, open(os.path.join(ROOT, "tools/character/npc/augen_uv.txt")).read().split())
for l in e.data.uv_layers.active.data: l.uv = Vector((ox+l.uv.x*s0, oy+l.uv.y*s0))
m = bpy.data.materials.new("haut"); m.use_nodes = True
bs = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); bs.inputs["Base Color"].default_value = (.6,.6,.6,1); bs.inputs["Roughness"].default_value = .6
for o in (b, e): o.data.materials.clear(); o.data.materials.append(m)
for o in list(bpy.data.objects):
    if o not in (b, e, h, arm): bpy.data.objects.remove(o)
for o in (b, e, h):
    if o:
        o.parent = arm
        for x in list(o.modifiers): o.modifiers.remove(x)
        o.modifiers.new("arm", "ARMATURE").object = arm
bpy.ops.object.select_all(action="DESELECT")
u = [o.copy() for o in (b, e)]
for o in u:
    o.data = o.data.copy(); sc.collection.objects.link(o); o.parent = None; o.modifiers.clear(); o.select_set(True)
bpy.context.view_layer.objects.active = u[0]; bpy.ops.object.join(); u[0].vertex_groups.clear()
bpy.ops.export_scene.gltf(filepath=f"{OUT}/{NAME}_up.glb", export_format="GLB", use_selection=True, export_animations=False, export_skins=False)
k = u[0]; bm = bmesh.new(); bm.from_mesh(k.data); zc = neck.z-.02
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < zc or abs(f.calc_center_median().x) > .15], context="FACES"); bm.to_mesh(k.data); bm.free()
bpy.ops.export_scene.gltf(filepath=f"{OUT}/{NAME}_kopf_up.glb", export_format="GLB", use_selection=True, export_animations=False, export_skins=False)
bpy.data.objects.remove(u[0]); bpy.ops.file.pack_all(); bpy.ops.wm.save_as_mainfile(filepath=f"{OUT}/{NAME}.blend", compress=True)
# Kontrollbild
wo = bpy.data.worlds.new("w"); sc.world = wo; wo.use_nodes = True; next(n for n in wo.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.5,.55,.6,1)
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = 2.0; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co
l = bpy.data.lights.new("s", "SUN"); l.energy = 3; lo = bpy.data.objects.new("s", l); lo.rotation_euler = (.9, .3, .5); sc.collection.objects.link(lo)
sc.render.resolution_x = 700; sc.render.resolution_y = 980
lo2 = lo.copy(); lo2.rotation_euler = (-.9, .3, .5); sc.collection.objects.link(lo2)
for i, an in enumerate((0, .9, 3.14)):
    co.location = (math.sin(an)*5, -math.cos(an)*5, .92); co.rotation_euler = (1.5708, 0, an); sc.render.filepath = f"{OUT}/{NAME}_p{i}.png"; bpy.ops.render.render(write_still=True)
