# NPC Schritt 3 (nach der Retexture): Koerper- + Kopftextur mischen, Saeume saeubern, Augen, Haare, Bart, Zubehoer -> GLB fuers Spiel
# Aufruf ueber npc.sh: blender -b --factory-startup --python fertig.py -- <repo> <arbeitsordner> <name>
import bpy, bmesh, sys, os, math, numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
ROOT, D, NAME = sys.argv[sys.argv.index("--")+1:]; V = Vector
sys.path.insert(0, os.path.join(ROOT, "tools/character/npc")); from figuren import figur
import haar as haar_, kleid as kleid_
CFG = figur(NAME); KAPPE = CFG["kappe"]; EXTRAS = CFG["extras"]
def px(i, n=None):
    i.colorspace_settings.name = "Non-Color"
    if n and i.size[0] != n: i.scale(n, n)
    w, h = i.size; v = np.empty(w*h*4, np.float32); i.pixels.foreach_get(v); return v.reshape(h, w, 4)
def img(a, name, fmt="PNG", q=88):
    h, w = a.shape[:2]; b = np.ones((h, w, 4), np.float32); b[..., :a.shape[2]] = a; p = f"{D}/{NAME}_{name}."+("jpg" if fmt == "JPEG" else "png")
    o = bpy.data.images.new(name, w, h, alpha=a.shape[2] == 4); o.colorspace_settings.name = "Non-Color"; o.pixels.foreach_set(np.clip(b, 0, 1).ravel())
    o.filepath_raw = p; o.file_format = fmt; o.save(quality=q) if fmt == "JPEG" else o.save(); bpy.data.images.remove(o); return bpy.data.images.load(p)
def farbe(glb):            # Farbtextur aus dem Ergebnis der Retexture
    b0 = set(bpy.data.objects); i0 = set(bpy.data.images); bpy.ops.import_scene.gltf(filepath=glb)
    o = next(o for o in bpy.data.objects if o not in b0 and o.type == "MESH"); nt = o.data.materials[0].node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); s = bs.inputs["Base Color"].links[0].from_node
    while s.type != "TEX_IMAGE": s = next(k for k in s.inputs if k.links).links[0].from_node
    a = px(s.image, 2048)[..., :3].copy()
    for o in [o for o in bpy.data.objects if o not in b0]: bpy.data.objects.remove(o)
    return a
def blur(a, r):
    for ax in (0, 1):
        for _ in range(3):
            c = np.cumsum(np.pad(a, [(r+1, r) if k == ax else (0, 0) for k in range(a.ndim)], mode="edge"), axis=ax, dtype=np.float64)
            a = ((np.take(c, range(2*r+1, c.shape[ax]), axis=ax)-np.take(c, range(0, c.shape[ax]-2*r-1), axis=ax))/(2*r+1)).astype(np.float32)
    return a
bpy.ops.wm.open_mainfile(filepath=f"{D}/{NAME}.blend"); sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE"); b = bpy.data.objects["haut"]; e = bpy.data.objects["augen"]; h = bpy.data.objects.get("haare")
for o in [o for o in bpy.data.objects if o.type in ("CAMERA", "LIGHT")]: bpy.data.objects.remove(o)
J = lambda n: arm.matrix_world @ arm.data.bones[n].head_local
K, H = farbe(f"{D}/{NAME}_rt.glb"), farbe(f"{D}/{NAME}_kopf_rt.glb"); N = 2048; M = 1024
me = b.data; me.calc_loop_triangles(); uv = me.uv_layers.active.data; Zm = np.full((M, M), -1., np.float32)
for t in me.loop_triangles:
    p = np.array([uv[l].uv for l in t.loops])*M; z = [(b.matrix_world @ me.vertices[v].co).z for v in t.vertices]
    x0, y0 = np.maximum(np.floor(p.min(0)-1).astype(int), 0); x1, y1 = np.minimum(np.ceil(p.max(0)+1).astype(int), M-1)
    d = (p[1,0]-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(p[1,1]-p[0,1])
    if abs(d) < 1e-9: continue
    X, Y = np.meshgrid(np.arange(x0, x1+1)+.5, np.arange(y0, y1+1)+.5)
    u = ((X-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(Y-p[0,1]))/d; w = ((p[1,0]-p[0,0])*(Y-p[0,1])-(X-p[0,0])*(p[1,1]-p[0,1]))/d
    m = (u > -.02)&(w > -.02)&(u+w < 1.02); s = Zm[y0:y1+1, x0:x1+1]; s[m] = (z[0]+u*(z[1]-z[0])+w*(z[2]-z[0]))[m]
for _ in range(10):
    for ax, s in ((0,1),(0,-1),(1,1),(1,-1)):
        r = np.roll(Zm, s, ax); m = (Zm < -.5)&(r > -.5); Zm[m] = r[m]
nk = J("neck_01").z; hd = J("head").z
w = np.clip((Zm-(nk+.035))/.045, 0, 1); w = w*w*(3-2*w); up = lambda a: np.repeat(np.repeat(a, 2, 0), 2, 1); w = blur(up(w), 2)[..., None]
band = up((Zm > nk+.03)&(Zm < nk+.09))&(K.sum(2) > 1.0)&(H.sum(2) > 1.0); g = np.sqrt(np.median(K[band], 0)/np.median(H[band], 0)); print("HALS", NAME, band.sum(), g)
g = np.clip(g, .85, 1.18); wk = up(np.clip((Zm-(nk-.05))/.08, 0, 1))[..., None]      # Koerper nur nahe am Hals anpassen
C = (K/(1+(g-1)*wk))*(1-w)+(H*g)*w
for cy in (1053.5, 924.5):         # Augenweiss auf den Lidkanten durch Lidhaut ersetzen (wie beim Fahrer)
    cy = int(cy); cx, r = 1720, 30; c = C[cy-r:cy+r, cx-r:cx+r].astype(np.float64); Y, X = np.mgrid[-r:r, -r:r]
    m = (X/np.where(X > 0, 11.5, 12.))**2+(Y/21.5)**2 < 1; f = c.copy(); f[m] = c[~m&((X/15.)**2+(Y/25.)**2 < 1)].mean(0)
    for _ in range(1200): f[m] = ((np.roll(f,1,0)+np.roll(f,-1,0)+np.roll(f,1,1)+np.roll(f,-1,1))/4)[m]
    C[cy-r:cy+r, cx-r:cx+r] = f
# ---- Saeume saeubern: dort teilen sich Stoff und Haut (bzw. Shirt und Shorts) die Textur, die KI hat beides gemischt
teil = np.zeros(len(me.polygons), np.int32); me.attributes["teil"].data.foreach_get("value", teil); rand = np.zeros(len(me.vertices), np.float32); me.attributes["rand"].data.foreach_get("value", rand)
def raster(nr):
    Q = np.full((N, N), -9., np.float32)
    for t in me.loop_triangles:
        if (teil[t.polygon_index] == nr) if nr else (teil[t.polygon_index] == 0 and True):
            p = np.array([uv[l].uv for l in t.loops])*N; z = rand[list(t.vertices)]
            x0, y0 = np.maximum(np.floor(p.min(0)-1).astype(int), 0); x1, y1 = np.minimum(np.ceil(p.max(0)+1).astype(int), N-1)
            d = (p[1,0]-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(p[1,1]-p[0,1])
            if abs(d) < 1e-9: continue
            X, Y = np.meshgrid(np.arange(x0, x1+1)+.5, np.arange(y0, y1+1)+.5)
            u = ((X-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(Y-p[0,1]))/d; w = ((p[1,0]-p[0,0])*(Y-p[0,1])-(X-p[0,0])*(p[1,1]-p[0,1]))/d
            m = (u > -.03)&(w > -.03)&(u+w < 1.03); s = Q[y0:y1+1, x0:x1+1]; s[m] = (z[0]+u*(z[1]-z[0])+w*(z[2]-z[0]))[m]
    return Q
QS = {k: raster(k) for k in (0, 1, 2)}; rng = np.random.default_rng(1); zonen = {1: min(.085, .6*QS[1].max()), 2: min(.10, .6*QS[2].max())}; print("ZONEN", zonen)
rein = {k: (QS[k] > zonen[k]) for k in (1, 2)}; rein[0] = (QS[0] > -5)&(QS[1] < -5)&(QS[2] < -5)
prob = {k: C[rein[k]][rng.integers(0, rein[k].sum(), 90)] for k in rein}; LG = np.stack(np.meshgrid(*[(np.arange(64)+.5)/64]*3, indexing="ij"), -1)
def dist(P):               # Abstand zur naechsten Beispielfarbe, ueber eine Farbtabelle 64^3
    T = np.min([np.abs(LG-c).sum(3) for c in P], 0).astype(np.float32); q = np.clip((C*64).astype(int), 0, 63); return T[q[..., 0], q[..., 1], q[..., 2]]
DI = {k: dist(prob[k]) for k in rein}; frei = (QS[0] < -5)&(QS[1] < -5)&(QS[2] < -5)
for k in (2, 1):
    DI = {j: dist(prob[j]) for j in rein}
    zone = (QS[k] > -5)&((QS[k] <= zonen[k])|(CFG["shirt_rein"] and k == 1)); fremd = np.min([DI[j] for j in rein if j != k], 0); bad = zone&((DI[k] > fremd*.8)|(DI[k] > .16))
    bad = (blur(bad.astype(np.float32), 3) > .06); gut = (QS[k] > -5)&~bad; ziel = bad&((zone)|(blur(zone.astype(np.float32), 3) > .02)&frei)
    F, off = C.copy(), ziel.copy()
    for r in (4, 10, 26, 70, 180):
        W0 = blur(gut.astype(np.float32), r); G = blur((C*gut[..., None]).astype(np.float32), r); m = off&(W0 > .02); F[m] = G[m]/W0[m][:, None]; off &= ~m
    print("SAUM", NAME, k, int(zone.sum()), int(ziel.sum())); C = F
if CFG["shirt_rein"]:       # Stofffarbe, die die KI am Kragen auf die Haut gemalt hat
    zh = up((Zm > nk-.14)&(Zm < nk+.035)); hell = C.min(2)/np.maximum(C.max(2), .05); s_ = np.median(hell[rein[0]&zh]); bad = blur(((QS[0] > -5)&zh&(hell > s_+.13)).astype(np.float32), 4) > .05; gut = (QS[0] > -5)&~bad; F, off = C.copy(), bad&(QS[0] > -5)&(QS[1] < -5)
    for r in (6, 16, 40, 100):
        W0 = blur(gut.astype(np.float32), r); G = blur((C*gut[..., None]).astype(np.float32), r); m = off&(W0 > .02); F[m] = G[m]/W0[m][:, None]; off &= ~m
    C = F; print("HALS Stoff auf der Haut", int(bad.sum()))
if CFG["roete"] < 1:         # Sonnenbrand abschwaechen (KI malt ihn zu kraeftig), dazu rote Kratzer zwischen Augen und Mund weg
    ez_ = sum((e.matrix_world @ q.co).z for q in e.data.vertices)/len(e.data.vertices); ge = blur(up(np.clip((Zm-nk-.05)/.03, 0, 1)), 2); q_ = (C[..., 0]-C[..., 1])/np.maximum(C[..., 0], .05); q0 = np.median(q_[(ge > .9)&(QS[0] > -5)])
    na = blur((up((Zm > ez_-.034)&(Zm < ez_+.004))).astype(np.float32), 3); ziel = np.minimum(q_, q_*(1-na)+(blur(q_.astype(np.float32), 14)+.012)*na); ziel = np.where(ziel > q0, q0+(ziel-q0)*CFG["roete"], ziel); d_ = np.clip(q_-ziel, 0, 1)*ge*C[..., 0]; C = C+np.stack([0*d_, d_, d_*.8], -1)
CI = img(C, "farbe", "JPEG")
for p in me.polygons:      # Saumkante 6 Bildpunkte in den Stoff hinein abgreifen (sonst faerbt die Nachbarflaeche ab)
    if teil[p.index]:
        li = list(p.loop_indices); am = [l for l in li if rand[me.loops[l].vertex_index] < .002]; im = [l for l in li if l not in am]
        if am and im:
            z = sum((uv[l].uv for l in im), Vector((0, 0)))/len(im)
            for l in am:
                q = z-uv[l].uv
                if q.length > 1e-5: uv[l].uv = uv[l].uv+q*min(6/N/q.length, .8)
# ---- UV2 fuer die Stoffsimulation im Spiel: x = Schlauch (0 Rumpf, 1/2 Aermel l/r, 3/4 Hosenbein l/r) + Winkel 0..1, y = 0 fest .. 1 Saum
innen = np.zeros(len(me.vertices), np.int32); me.attributes["innen"].data.foreach_get("value", innen); vt = np.zeros(len(me.vertices), int)
for p in me.polygons:
    if teil[p.index]: vt[list(p.vertices)] = teil[p.index]
Wb = b.matrix_world; oben, saum = J("neck_01").z-.20, min((Wb @ me.vertices[i].co).z for i in np.nonzero(vt == 1)[0]); hs = min((Wb @ me.vertices[i].co).z for i in np.nonzero(vt == 2)[0]); hz = J("thigh_l").z-.09
sl, el = J("upperarm_l"), J("lowerarm_l"); ax = (el-sl).normalized(); arme = {g.index for g in b.vertex_groups if g.name.split("_")[0] in ("upperarm", "lowerarm")}; U2 = np.zeros((len(me.vertices), 2))
al = {i: (Vector((abs((Wb @ me.vertices[i].co).x), *(Wb @ me.vertices[i].co)[1:]))-sl).dot(ax) for i in np.nonzero(vt == 1)[0]}; istarm = {i for i in al if CFG["top"] == "tee" and al[i] > .03 and sum(g.weight for g in me.vertices[i].groups if g.group in arme) > .5}; lang = max([al[i] for i in istarm] or [1])
for i in np.nonzero(vt)[0]:
    c = Wb @ me.vertices[i].co; li = c.x > 0
    if vt[i] == 2: t0, y = (3 if li else 4), (hz-c.z)/(hz-hs); m = Vector((J("thigh_l").x*(1 if li else -1), J("thigh_l").y, c.z)).lerp(Vector((J("calf_l").x*(1 if li else -1), J("calf_l").y, c.z)), min(max((J("thigh_l").z-c.z)/(J("thigh_l").z-J("calf_l").z), 0), 1)); w = math.atan2(c.x-m.x, -(c.y-m.y))
    elif i in istarm: t0, y = (1 if li else 2), (al[i]-.03)/(lang-.03); s = Vector((abs(c.x), c.y, c.z))-sl; s -= ax*s.dot(ax); w = math.atan2(s.y, s.dot(ax.cross(Vector((0, 1, 0)))))
    else: t0, y = 0, (oben-c.z)/(oben-saum); w = math.atan2(c.x, -(c.y-J("spine_01").y))
    U2[i] = (t0+.01+.98*((w/math.tau) % 1), 0 if innen[i] else min(max(y, 0), 1))
u2 = me.uv_layers.new(name="stoff").data
for l in me.loops: u2[l.index].uv = (U2[l.vertex_index][0], 1-U2[l.vertex_index][1])       # glTF dreht V um
uv = me.uv_layers["UVMap"].data; me.uv_layers.active = me.uv_layers["UVMap"]; print("STOFF", NAME, [int(((U2[:, 1] > 0)&(U2[:, 0].astype(int) == k)).sum()) for k in range(5)])
if CFG["kleid"]: me.uv_layers.remove(me.uv_layers["stoff"]); uv = me.uv_layers["UVMap"].data       # unterm Kleid ruht der Stoff, simuliert wird nur das Kleid
def mat(n, im=None, rough=.7, alpha=False):
    m = bpy.data.materials.new(n); m.use_nodes = True; nt = m.node_tree; bs = next(k for k in nt.nodes if k.type == "BSDF_PRINCIPLED"); bs.inputs["Roughness"].default_value = rough
    im.colorspace_settings.name = "sRGB"; t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; nt.links.new(t.outputs[0], bs.inputs["Base Color"])
    if alpha:
        k = nt.nodes.new("ShaderNodeMath"); k.operation = "GREATER_THAN"; k.inputs[1].default_value = .45; nt.links.new(t.outputs[1], k.inputs[0]); nt.links.new(k.outputs[0], bs.inputs["Alpha"])
    m.use_backface_culling = not alpha; return m
b.data.materials.clear(); b.data.materials.append(mat(NAME+"_koerper", CI, .72))
# ---- Augen: MakeHuman-Auge, Iris umgefaerbt, eigene kleine Textur
ox, oy, s0 = map(float, open(ROOT+"/tools/character/npc/augen_uv.txt").read().split())
for l in e.data.uv_layers.active.data: l.uv = ((l.uv.x-ox)/s0, (l.uv.y-oy)/s0)
E = px(bpy.data.images.load(ROOT+"/assets/characters/rider_brown_eye.png"))[..., :3]
red = blur((np.clip((E[..., 0]-E[..., 1]-.08)*8, 0, 1)*(E.mean(2) < .45)).astype(np.float32), 1)[..., None]
v = np.clip(E[..., 0:1]*1.8+E[..., 1:2]*1.6, 0, 1.3); E = E*(1-red)+v*np.array(CFG["iris"])*red; E = np.where(E.mean(2, keepdims=True) > .5, E*np.array([.97,.93,.90]), E)
st = max(1, E.shape[0]//256); e.data.materials.clear(); e.data.materials.append(mat(NAME+"_auge", img(E[::st, ::st].astype(np.float32), "auge"), .2))
# ---- Haare umfaerben
if h and CFG["haar"]:
    t = next(n for n in h.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "nor" not in n.image.name.lower()); A = px(t.image).copy()
    st = max(1, A.shape[0]//1024); A = A[::st, ::st]; A[..., 3] *= blur((A[..., 3] > .45).astype(np.float32), 8) > .55; L = A[..., :3].mean(2); sol = A[..., 3] > .4; L = L/max(L[sol].mean(), .02); L = np.clip(.45+.55*L, .35, 1.7)[..., None]
    FA = np.array(CFG["haar"])[None, None]
    if CFG["ansatz"]:         # am Haaransatz und Scheitel (Rand der grossen Haarflaechen) dunkler
        g_ = blur(sol.astype(np.float32), 34)[..., None]; r_ = np.clip((g_-.55)/.38, 0, 1); gross = blur((blur(sol.astype(np.float32), 30) > .93).astype(np.float32), 40)[..., None] > .02; FA = np.where(gross, np.array(CFG["ansatz"])*(1-r_*r_*(3-2*r_))+FA*r_*r_*(3-2*r_), FA*np.array([.80, .81, .88]))       # lose Straehnen sind in der Vorlage heller
    A[..., :3] = L*FA; m = mat(NAME+"_haar", img(A, "haar"), .55, True); h.data.materials.clear(); h.data.materials.append(m)
    for p in h.data.polygons: p.material_index = 0; p.use_smooth = True
elif h: bpy.data.objects.remove(h); h = None
# ---- Bart: dunkle Stellen am Kinn auftragen
if h and "haarknoten" in EXTRAS:
    e_ = [e.matrix_world @ q.co for q in e.data.vertices]; ey_ = sum(e_, V())/len(e_); bk = BVHTree.FromPolygons([b.matrix_world @ q.co for q in me.vertices], [tuple(p.vertices) for p in me.polygons])
    kz = [b.matrix_world @ q.co for q in me.vertices]; kinn = min(p.z for p in kz if abs(p.x) < .02 and p.y < ey_.y+.012 and p.z > hd-.10); haar_.knoten(h, bk, ey_, kinn)
W = b.matrix_world; ey = sum(((e.matrix_world @ q.co) for q in e.data.vertices), V())/len(e.data.vertices)
if CFG["bart"]:
    amt = CFG["bart"]; uvv = {}
    for l in me.loops: uvv[l.vertex_index] = uv[l.index].uv.copy()
    Cb = blur(C.astype(np.float32), 5).mean(2); lo = np.zeros(len(me.vertices)); sel = []
    skin = np.median([Cb[int(uvv[q.index].y*N)%N, int(uvv[q.index].x*N)%N] for q in me.vertices if abs((W@q.co).x) < .06 and (W@q.co).y < ey.y+.01 and ey.z-.045 < (W@q.co).z < ey.z-.02])
    for q in me.vertices:
        c = W @ q.co
        if hd-.07 < c.z < ey.z-.04 and c.y < J("head").y+.02 and c.z > nk+.045:
            dk = Cb[int(uvv[q.index].y*N) % N, int(uvv[q.index].x*N) % N]/skin; lo[q.index] = np.clip((.86-dk)/.3, 0, 1); sel.append(q.index)
            mund = (c.x/.030)**2+((c.z-(ey.z-.075))/.013)**2
            if mund < 1 and c.y < ey.y+.01: lo[q.index] = 0
    nb = {i: set() for i in sel}
    for x in me.edges:
        a, c = x.vertices
        if a in nb: nb[a].add(c)
        if c in nb: nb[c].add(a)
    for _ in range(3): lo2 = lo.copy(); [lo2.__setitem__(i, .5*lo[i]+.5*np.mean([lo[k] for k in nb[i]])) for i in sel]; lo = lo2
    print("BART", NAME, len(sel), lo.max()); ns = [q.normal.copy() for q in me.vertices]
    for i in sel: me.vertices[i].co += (ns[i]+V((0, 0, -.35)))*lo[i]*amt
# ---- Zubehoer: ein Netz, eine kleine Textur (Palette + Logo)
PAL = {}; TX = np.zeros((256, 256, 3), np.float32)
def pal(n, c): k = len(PAL); PAL[n] = ((k+.5)/8, .06); TX[0:32, k*32:(k+1)*32] = c
pal("stoff", KAPPE["stoff"] if KAPPE else (.5,.5,.5)); pal("rand", KAPPE["rand"] if KAPPE else (.15,.16,.18)); pal("schwarz", (.03,.03,.035)); pal("glas", (.045,.05,.06)); pal("gummi", (.09,.09,.10)); pal("band", (.62,.47,.32)); pal("metall", (.55,.56,.58)); pal("gold", (.86,.66,.30))
Y, X = np.mgrid[0:200, 0:256]; X = X/256; Y = Y/200; L = np.full((200, 256, 3), .035, np.float32)     # Logo: Sonne ueber Wellen (erfunden)
rand = np.maximum(abs(X-.5)*2, abs(Y-.5)*2); L[(rand > .90)&(rand < .95)] = .85
L[((X-.5)*1.28)**2+(Y-.56)**2 < .20**2] = (.93,.62,.20)
for k in range(3):
    q = .50-.13*k+.045*np.sin(X*15+k*1.6); L[(abs(Y-q) < .075)&(rand < .86)] = .035; L[(abs(Y-q) < .034)&(rand < .84)] = .9
TX[56:256] = L
bm = bmesh.new(); UL = bm.loops.layers.uv.new("UVMap"); GR = bm.verts.layers.int.new("gruppe"); GN = [""]
GLAS = bm.faces.layers.int.new("glas")
def add(verts, faces, col, g, uvs=None, glatt=True):
    if g not in GN: GN.append(g)
    vs = [bm.verts.new(p) for p in verts]
    for q in vs: q[GR] = GN.index(g)
    for f in faces:
        try: F = bm.faces.new([vs[i] for i in f])
        except ValueError: continue
        F.smooth = glatt; F[GLAS] = col == "glas"
        for l, i in zip(F.loops, f): l[UL].uv = uvs[i] if uvs else PAL[col]
    return vs
def tube(pts, r, col, g, closed=False, seg=8):
    n = len(pts); vs, fs = [], []; pts = [V(p) for p in pts]
    for i, p in enumerate(pts):
        t = ((pts[(i+1) % n] if closed or i < n-1 else p)-(pts[i-1] if closed or i else p)).normalized(); a = t.cross(V((0, 0, 1)) if abs(t.z) < .9 else V((1, 0, 0))).normalized(); c = t.cross(a)
        vs += [p+(a*math.cos(k*math.tau/seg)+c*math.sin(k*math.tau/seg))*r for k in range(seg)]
    for i in range(n if closed else n-1):
        j = (i+1) % n; fs += [(i*seg+k, i*seg+(k+1) % seg, j*seg+(k+1) % seg, j*seg+k) for k in range(seg)]
    if not closed: fs += [tuple(range(seg))[::-1], tuple((n-1)*seg+k for k in range(seg))]
    add(vs, fs, col, g)
dg = bpy.context.evaluated_depsgraph_get(); bv = BVHTree.FromPolygons([W @ q.co for q in me.vertices], [tuple(p.vertices) for p in me.polygons])
allv = [W @ q.co for q in me.vertices]; z1 = max(p.z for p in allv); kopf = [p for p in allv if p.z > ey.z+.03]
if KAPPE:
    fw = -1 if KAPPE["schirm"] == "vorn" else 1            # Schirm vorne (-Y) bzw. hinten
    cen = V((0, (min(p.y for p in kopf)+max(p.y for p in kopf))/2, ey.z+.03)); NA, NL = 64, 12
    rim = lambda a: ey.z+.056-.030*(1-math.cos(a))/2-.004*math.sin(a)**2       # a = 0 vorne am Gesicht
    R = np.zeros((NL+1, NA)); DIR = {}
    for i in range(NL+1):
        for j in range(NA):
            a = j*math.tau/NA; hz = V((math.sin(a), -math.cos(a), 0)); e0 = math.atan2(rim(a)-cen.z, .09); el = e0+(math.pi/2-e0)*(i/NL); d = hz*math.cos(el)+V((0, 0, math.sin(el)))
            hit = bv.ray_cast(cen+d*.4, -d)[0]; R[i, j] = (hit-cen).length if hit else .1; DIR[i, j] = d
    for _ in range(4): R[:] = np.maximum(R, (np.roll(R, 1, 1)+np.roll(R, -1, 1)+R)/3)
    for _ in range(3):
        R = (np.roll(R, 1, 1)+np.roll(R, -1, 1)+2*R)/4; Q = np.pad(R, ((1, 1), (0, 0)), mode="edge"); R = (Q[:-2]+Q[2:]+2*R)/4
    R[NL] = R[NL].mean(); P = {}
    for i in range(NL+1):
        for j in range(NA):
            a = j*math.tau/NA; vo = max(0, fw*-math.cos(a)*-1 if fw == 1 else math.cos(a)); vo = max(0, math.cos(a)) if fw == -1 else max(0, -math.cos(a))
            P[i, j] = cen+DIR[i, j]*(R[i, j]+.009+.016*vo*math.sin(math.pi*min(i/NL*1.15, 1)))
    if fw == 1:                   # Rand der Oeffnung auf die Ellipse ziehen (sonst Treppenstufen)
        rho = lambda a, i: math.hypot(a/.50, (i-1)/4.6); weg = lambda i, a: i >= 1 and rho(a, i) < 1
        def PB(i, a): j = a/(math.tau/NA); i0 = min(int(i), NL-1); j0_ = math.floor(j); u, w = i-i0, j-j0_; g = lambda r, c: P[r, c % NA]; return (g(i0, j0_)*(1-w)+g(i0, j0_+1)*w)*(1-u)+(g(i0+1, j0_)*(1-w)+g(i0+1, j0_+1)*w)*u
        neu = {}; da = math.tau/NA
        for i in range(2, 9):
            for j in range(-NA//4, NA//4):
                n4 = [weg(i+di, (j+dj+.5)*da) for di in (-1, 0) for dj in (-1, 0)]
                if any(n4) and not all(n4): r_ = max(rho(j*da, i), .3); neu[i, j % NA] = PB(max(1, 1+(i-1)/r_), j*da/r_)
        P.update(neu)
    vs = [P[i, j] for i in range(NL+1) for j in range(NA)]; ix = lambda i, j: i*NA+j % NA; fs = []
    for i in range(NL):
        for j in range(NA):
            a = (j+.5)*math.tau/NA; a = a-math.tau if a > math.pi else a
            if fw == 1 and i >= 1 and (a/.50)**2+((i-1)/4.6)**2 < 1: continue        # Oeffnung ueber dem Verstellband
            fs.append((ix(i, j), ix(i, j+1), ix(i+1, j+1), ix(i+1, j)))
    add(vs, fs, "stoff", "head")
    inn = [cen+(p-cen)*.965 for p in vs]; add(inn, [f[::-1] for f in fs], "rand", "head")        # Innenseite
    tube([P[0, j] for j in range(NA)], .0028, "rand", "head", True); top = P[NL, 0]; tube([top-V((0,0,.002)), top+V((0,0,.004))], .007, "rand", "head")
    for j0 in (0, 11, 21, 32, 43, 53):
        s = [P[i, j0]+(P[i, j0]-cen).normalized()*.0006 for i in range(NL+1) if fw == -1 or i > 5 or 6 < j0 < 58]; tube(s, .0011, "rand", "head", seg=5)
    BR = 17 if fw == -1 else 25; j0 = 0 if fw == -1 else NA//2; vo = []; FT = 6 if fw == -1 else 9      # Schirm
    for q in range(BR):
        j = j0-BR//2+q; p = P[0, j % NA]; t = (q-(BR-1)/2)/((BR-1)/2)
        if fw == -1:
            L0 = .072*max(0, 1-abs(t)**3.2)**.6
            for k in range(FT): f = k/(FT-1); vo.append(V((p.x*(1+.10*f), p.y+fw*L0*f, p.z+.002-.010*f-.010*t*t*(.3+.7*f))))
        else:         # Kappe verkehrt herum: Schirm setzt rundum am Rand an, faellt schraeg in den Nacken, Seiten nach unten gewoelbt
            L0 = .070*max(0, 1-abs(t)**2.8)**.55; m = P[0, j0]
            for k in range(FT):
                f = k/(FT-1); w = L0*f; ab = .52+.22*f          # Neigung nach unten, zur Kante etwas steiler
                vo.append(V((p.x*(1-.05*f), p.y+math.cos(ab)*w, p.z+.001-math.sin(ab)*w-.020*t*t*f)))
    g6 = [(q*FT+k, q*FT+k+1, q*FT+k+FT+1, q*FT+k+FT) for q in range(BR-1) for k in range(FT-1)]
    if fw == -1: g6 = [f[::-1] for f in g6]
    add(vo, [f[::-1] for f in g6], "stoff", "head"); add([p-V((0,0,.003)) for p in vo], g6, KAPPE["unten"], "head")
    tube([vo[q*FT+FT-1]-V((0,0,.0015)) for q in range(BR)], .0021, "rand", "head", seg=6)
    if fw == 1:       # Naehte auf dem Schirm, Verstellband vorne ueber der Stirn
        for k in (3, 5, 7): tube([vo[q*FT+k]+V((0, .0003, .0005)) for q in range(1, BR-1)], .0007, "rand", "head", seg=4)
    if h:                         # Haarkarten unter der Kappe flach anlegen, am Rand weich, Stirn unter dem Schirm frei
        hw_, hi_ = h.matrix_world, h.matrix_world.inverted(); weg_ = set()
        for q in h.data.vertices:
            c = hw_ @ q.co; d = c-cen; a = math.atan2(d.x, -d.y); el = math.atan2(d.z, math.hypot(d.x, d.y)); e0 = math.atan2(rim(a)-cen.z, .09); t = (el-e0)/(math.pi/2-e0)*NL
            if t < -2: continue
            jj = a/(math.tau/NA); j0_ = math.floor(jj); u = jj-j0_; i0 = min(max(int(t), 0), NL-1); w_ = min(max(t-i0, 0), 1); g = lambda i, j: (P[i, j % NA]-cen).length
            grenze = ((g(i0, j0_)*(1-u)+g(i0, j0_+1)*u)*(1-w_)+(g(i0+1, j0_)*(1-u)+g(i0+1, j0_+1)*u)*w_)*.95+max(0, -t)*.006
            if d.length > grenze: q.co = hi_ @ (cen+d*(grenze/d.length))
        if fw == -1:
            for p_ in h.data.polygons:
                m_ = hw_ @ p_.center
                if m_.y < cen.y-.045 and abs(m_.x) < .062: weg_.add(p_.index)
            hb = bmesh.new(); hb.from_mesh(h.data); hb.faces.ensure_lookup_table(); bmesh.ops.delete(hb, geom=[hb.faces[i] for i in weg_], context="FACES"); hb.to_mesh(h.data); hb.free()
    if KAPPE["logo"]:             # Logo-Aufnaeher vorne in der Mitte
        pv, pu, GX, GY = [], [], 9, 7; ct = BVHTree.FromPolygons(vs, fs)
        for r in range(GY):
            for c in range(GX):
                x = (c/(GX-1)-.5)*.066; z = P[0, 0].z+.010+r/(GY-1)*.046; hit = ct.ray_cast(V((x, cen.y-.4, z)), V((0, 1, 0)))[0]
                pv.append(hit+V((0, -.0022, 0))); pu.append((.004+c/(GX-1)*.992, (57+r/(GY-1)*198)/256))
        add(pv, [(r*GX+c, r*GX+c+1, (r+1)*GX+c+1, (r+1)*GX+c) for r in range(GY-1) for c in range(GX-1)], None, "head", pu)
n0_ = len(bm.verts)
if EXTRAS & {"sonnenbrille", "brille_haar"}:      # Sonnenbrille
    ev = [e.matrix_world @ q.co for q in e.data.vertices if (e.matrix_world @ q.co).x > 0]; ex = sum(p.x for p in ev)/len(ev); ez = ey.z-.003
    # Umriss eines Glases (u nach aussen, v nach oben): flache Oberkante, aussen hochgezogen, unten schmaler; Ecken gerundet
    def rund(ecken, n=7):
        out = []; m = len(ecken)
        for i, (x, y, r) in enumerate(ecken):
            a, c, d = V((x, y, 0)), V((*ecken[i-1][:2], 0)), V((*ecken[(i+1) % m][:2], 0)); p, q = a+(c-a).normalized()*r, a+(d-a).normalized()*r
            for k in range(n): f = k/(n-1); w = p*(1-f)**2+a*2*f*(1-f)+q*f*f; out.append((w.x, w.y))
            x2, y2, r2 = ecken[(i+1) % m]; z_ = V((x2, y2, 0)); z_ = z_+(a-z_).normalized()*r2      # gerade Kante unterteilen, damit sie der Rundung folgt
            for k in range(1, 6): w = q.lerp(z_, k/6); out.append((w.x, w.y))
        return out
    INN = rund([(-.0235, .0125, .005), (.0265, .0155, .005), (.0235, -.0135, .009), (-.0165, -.0165, .010)])
    AUS = rund([(-.0262, .0160, .006), (.0312, .0200, .004), (.0268, -.0160, .010), (-.0185, -.0193, .012)])
    cx = ex+.0015; form = lambda x, v: 4.2*x*x-.16*v        # Rundung ums Gesicht, unten naeher an der Wange
    def fy(x, z): hh = bv.ray_cast(V((x, ey.y-.4, z)), V((0, 1, 0)))[0]; return hh.y if hh else 9
    y0 = min(fy(s*(cx+u*f), ez+v*f)-form(cx+u*f, v*f) for s in (-1, 1) for u, v in AUS for f in (1, .7, .4, 0))-.0088
    PT = lambda s, u, v, t=0: V((s*(cx+u), y0+form(cx+u, v)+t, ez+v)); n = len(INN); hin = lambda s, f: f if s == 1 else f[::-1]
    def balken(pts, hoch, dick, col="schwarz"):        # flacher Buegel: rechteckiger Querschnitt mit Fase
        pts = [V(p) for p in pts]; vs, fs = [], []; m = len(pts)
        for i, p in enumerate(pts):
            t = (pts[min(i+1, m-1)]-pts[max(i-1, 0)]).normalized(); q = t.cross(V((0, 0, 1))).normalized(); o = q.cross(t).normalized(); h, d = hoch[i]/2, dick/2; c = min(h, d)*.45
            vs += [p+o*a+q*b_ for a, b_ in ((h, d-c), (h-c, d), (-h+c, d), (-h, d-c), (-h, -d+c), (-h+c, -d), (h-c, -d), (h, -d+c))]
        for i in range(m-1): fs += [(i*8+k, i*8+(k+1) % 8, i*8+8+(k+1) % 8, i*8+8+k) for k in range(8)]
        fs += [tuple(range(8))[::-1], tuple((m-1)*8+k for k in range(8))]; add(vs, fs, col, "head", glatt=False)
    for s in (-1, 1):
        fa = .0011; mitte = lambda f: [(a[0]+(c[0]-a[0])*f, a[1]+(c[1]-a[1])*f) for a, c in zip(AUS, INN)]
        L_ = [[PT(s, u, v, .0042) for u, v in AUS], [PT(s, u, v, fa) for u, v in AUS], [PT(s, u, v) for u, v in mitte(.28)], [PT(s, u, v) for u, v in mitte(.8)], [PT(s, u, v, .0009) for u, v in INN], [PT(s, u, v, .0042) for u, v in INN]]
        for a, c in zip(L_, L_[1:]+L_[:1]): add(a+c, [hin(s, (k, (k+1) % n, n+(k+1) % n, n+k)) for k in range(n)], "schwarz", "head")
        for tief, vorn in ((.0014, True), (.0036, False)):        # Glas: leicht gewoelbt, vorne und hinten
            vs = [PT(s, u*f, v*f, tief-(.0012*(1-f*f) if vorn else 0)) for f in (1, .66, .33) for u, v in INN]+[PT(s, 0, 0, tief-(.0012 if vorn else 0))]
            fs = [(r*n+k, r*n+(k+1) % n, (r+1)*n+(k+1) % n, (r+1)*n+k) for r in (0, 1) for k in range(n)]+[(2*n+k, 2*n+(k+1) % n, 3*n) for k in range(n)]
            add(vs, [hin(s, f) if vorn else hin(-s, f) for f in fs], "glas", "head")
        ear = max((p for p in allv if abs(p.z-ez) < .02), key=lambda p: p.x); a = PT(s, .0300, .0135, .0016); hw = max(p.x for p in allv if abs(p.z-ez-.010) < .008 and p.y < ear.y-.022 and p.y > a.y+.012)+.0032
        xa = s*max(hw, abs(a.x)+.0015); yo = ear.y-.006
        balken([a, V((s*(abs(a.x)+.0022), a.y+.004, a.z)), V((xa*.6+a.x*.4, a.y+.016, a.z)), V((xa, a.y+.036, a.z-.0005)), V((xa, (a.y+yo)/2+.012, a.z-.001)), V((xa, yo, a.z-.002)), V((xa*.985, yo+.012, a.z-.007)), V((xa*.965, yo+.026, a.z-.019))], [.0100, .0100, .0098, .0088, .0070, .0055, .0050, .0045], .0030)
        balken([V((xa+s*.0016, a.y+.040, a.z)), V((xa+s*.0016, a.y+.049, a.z-.0003))], [.0022, .0022], .0006, "metall")
    st = np.linspace(-1, 1, 9); xi = cx-.0245                 # Steg: flach, leicht nach oben gebogen
    balken([V((x*xi, y0+form(x*xi, .008)+.0018-.0012*(1-x*x), ez+.0100+.0022*(1-x*x))) for x in st], [.0062-.0014*(1-x*x) for x in st], .0036)
    for s in (-1, 1): tube([PT(s, -.0225, .003, .0045), V((s*(cx-.0250), y0+form(cx, 0)+.0085, ez-.002)), PT(s, -.0205, -.009, .0045)], .0016, "schwarz", "head", seg=6)
if "brille_haar" in EXTRAS:       # dieselbe Brille, ins Haar hochgeschoben: um die Ohren gekippt, dann nach aussen, bis sie auf Kopf und Haar aufliegt
    bm.verts.ensure_lookup_table(); br = bm.verts[n0_:]; ohr = V((0, ear.y-.004, ez)); w_ = math.radians(CFG.get("brille_kipp", 58)); MR = Matrix.Rotation(-w_, 3, "X")
    kp = [ohr+MR @ (q.co-ohr) for q in br]; hv = BVHTree.FromPolygons([h.matrix_world @ q.co for q in h.data.vertices], [tuple(p.vertices) for p in h.data.polygons]); ho_ = V((0, -math.cos(w_), math.sin(w_))); vorn = [i for i, q in enumerate(br) if (q.co-ohr).y < -.075]
    def drin(p):              # steckt der Punkt in Kopf oder Haar?
        return any(t.ray_cast(p, ho_, .12)[0] is not None for t in (bv, hv))
    d_ = -.03
    while d_ < .08 and sum(drin(kp[i]+ho_*d_) for i in vorn) > len(vorn)*.03: d_ += .001
    print("ZUBEHOER Brille im Haar", round(d_, 3))
    for q, p in zip(br, kp): q.co = p+ho_*d_
def ring(side, f, r, col, breit=0):      # Band um den Unterarm
    a, c = J("lowerarm_"+side), J("hand_"+side); ax = (c-a).normalized(); p0 = a.lerp(c, f); u = ax.cross(V((0, 1, 0))).normalized(); q = ax.cross(u); ps = []
    for k in range(24):
        d = u*math.cos(k*math.tau/24)+q*math.sin(k*math.tau/24); hh = bv.ray_cast(p0+d*.12, -d)[0]; ps.append(((hh-p0).length if hh else .03, d))
    for sh in (np.linspace(-breit, breit, 5) if breit else [0]): tube([p0+ax*sh+d*(l+r*.6) for l, d in ps], r, col, "lowerarm_"+side, True, 6)
    return p0, ax, ps
if "armbaender" in EXTRAS: ring("r", .93, .0022, "band"); ring("r", .90, .0016, "schwarz")
if "armband_schwarz" in EXTRAS: ring("l", .91, .0030, "schwarz", .0035)
if "goldkette" in EXTRAS:         # duennes Kettchen ohne Anhaenger, liegt vorne tiefer als hinten
    kp = []; nj = J("neck_01")
    for k in range(72):
        a = k*math.tau/72; d = V((math.sin(a), -math.cos(a), 0)); vo = (1+math.cos(a))/2; p = V((0, nj.y-.012, nk+.050-.058*vo**1.5)); hh = bv.ray_cast(p+d*.3, -d)[0]; kp.append(hh+d*.0016 if hh else p+d*.06)
    for _ in range(2): kp = [(kp[k-1]+kp[k]*2+kp[(k+1) % 72])/4+V((math.sin(k*math.tau/72), -math.cos(k*math.tau/72), 0))*.0002 for k in range(72)]
    tube(kp, .0011, "gold", "haut", True, 5)
if "uhr" in EXTRAS:
    p0, ax, ps = ring("l", .92, .003, "schwarz", .008); l, d = max(ps, key=lambda t: t[1].x*.8+t[1].z*.6-t[1].y*.0); o = p0+d*(l+.001)
    tube([o, o+d*.009], .0185, "gummi", "lowerarm_l", seg=20); tube([o+d*.009, o+d*.0098], .0155, "metall", "lowerarm_l", seg=20)
if "flipflops" in EXTRAS:
    for s, x in (("l", 1), ("r", -1)):    # Flip-Flops
        fo = [p for p in allv if p.z < .05 and p.x*x > 0]; ym, yM = min(p.y for p in fo), max(p.y for p in fo); n = 16; li, re = [], []
        for k in range(n+1):
            y = ym-.006+(yM-ym+.012)*k/n; nah = [p.x for p in fo if abs(p.y-y) < .016]; li.append((min(nah)-.004, y)); re.append((max(nah)+.004, y))
        def glatt(l): l = list(l); return [((l[max(i-1,0)][0]+2*l[i][0]+l[min(i+1,n)][0])/4, l[i][1]) for i in range(n+1)]
        li, re = glatt(glatt(li)), glatt(glatt(re)); mi = [((a[0]+c[0])/2) for a, c in zip(li, re)]
        for E0 in (0, 1, n-1, n): f = {0: .55, 1: .88, n-1: .9, n: .6}[E0]; li[E0] = (mi[E0]+(li[E0][0]-mi[E0])*f, li[E0][1]); re[E0] = (mi[E0]+(re[E0][0]-mi[E0])*f, re[E0][1])
        o = [V((a, y, 0)) for a, y in li]+[V((a, y, 0)) for a, y in re[::-1]]; m = len(o); zo = min(p.z for p in fo)
        for grp, sel in (("foot_"+s, None),):
            top = [p+V((0,0,zo+.002)) for p in o]; bot = [p+V((0,0,zo-.016)) for p in o]
            fc = [(i, i+1, 2*n+1-i-1, 2*n+1-i) for i in range(n)]
            add(top, [f if x*0 == 0 else f for f in fc], "gummi", grp); add(bot, [f[::-1] for f in fc], "gummi", grp); add(top+bot, [(i, m+i, m+(i+1) % m, (i+1) % m) for i in range(m)], "schwarz", grp)
        fbv = lambda p: bv.find_nearest(p); y1 = ym+.036; zeh = V((mi[4]-x*.018, y1+.012, 0))
        for sd in (-1, 1):
            ys = ym+(yM-ym)*.47; e1 = V(((li if sd == -1 else re)[7][0]*1.0, ys, zo+.004)); st = [zeh+V((0, 0, zo+.02)).lerp(V((0,0,zo+.035)), .5)]
            for k in range(1, 8):
                t = k/8; c = V((zeh.x+(e1.x-zeh.x)*t, zeh.y+(e1.y-zeh.y)*t, .2)); hh = bv.ray_cast(c, V((0,0,-1)), .2)[0]; st.append((hh+V((0,0,.003))) if hh and hh.z > zo+.006 else V((c.x, c.y, zo+.03*(1-t)+.006)))
            st.append(e1); tube(st, .0042, "schwarz", "foot_"+s, seg=6)
print("ZUBEHOER", NAME, len(bm.faces)); parts = [b, e]+([h] if h else [])
if len(bm.faces):
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if False]) if False else None
    zm = bpy.data.meshes.new("zubehoer"); gi = [q[GR] for q in bm.verts]; bm.to_mesh(zm); z = bpy.data.objects.new("zubehoer", zm); sc.collection.objects.link(z)
    for k, g in enumerate(GN):
        if g == "haut":           # liegt auf der Haut: Gewichte der naechsten Koerperpunkte
            for i in [i for i, q in enumerate(gi) if q == k]:
                n_ = min(me.vertices, key=lambda q: (W @ q.co-zm.vertices[i].co).length_squared)
                for x in n_.groups: gn = b.vertex_groups[x.group].name; (z.vertex_groups.get(gn) or z.vertex_groups.new(name=gn)).add([i], x.weight, "REPLACE")
        elif g: (z.vertex_groups.get(g) or z.vertex_groups.new(name=g)).add([i for i, q in enumerate(gi) if q == k], 1, "REPLACE")
    if "flipflops" in EXTRAS:    # Sohle knickt am Ballen mit
        for s in "lr":
            bz = J("ball_"+s).y; gb = z.vertex_groups.new(name="ball_"+s); gf = z.vertex_groups["foot_"+s]
            for i, q in enumerate(gi):
                if GN[q] == "foot_"+s:
                    f = min(max((bz+.012-zm.vertices[i].co.y)/.024, 0), 1); gb.add([i], f, "REPLACE"); gf.add([i], 1-f, "REPLACE")
    zm.materials.append(mat(NAME+"_zubehoer", img(TX, "zubehoer"), .6))
    if EXTRAS & {"sonnenbrille", "brille_haar"}:       # dunkle, spiegelnde Glaeser
        gm = bpy.data.materials.new(NAME+"_glas"); gm.use_nodes = True; g_ = next(x for x in gm.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
        g_.inputs["Base Color"].default_value = (.012, .016, .022, 1); g_.inputs["Roughness"].default_value = .06; g_.inputs["Metallic"].default_value = .0; zm.materials.append(gm)
        for x, gl in zip(zm.polygons, zm.attributes["glas"].data): x.material_index = 1 if gl.value else 0
    z.parent = arm; z.modifiers.new("arm", "ARMATURE").object = arm; parts.append(z)
if CFG["kleid"]:                  # Latzkleid: eigenes Netz, verdeckte Teile des Shirts darunter weg
    KL = kleid_.Kleid(J, b, CFG["kleid"]); ko = KL.bauen(); KL.shorts_enger(teil); ko.data.materials.append(mat(NAME+"_kleid", img(KL.textur(), "kleid", "JPEG", 90), .85)); ko.parent = arm; ko.modifiers.new("arm", "ARMATURE").object = arm; parts.append(ko)
    weg = {p.index for p in me.polygons if teil[p.index] == 1 and all(KL.arm[i] < .3 and KL.verdeckt(KL.co[i]) for i in p.vertices)}; kb = bmesh.new(); kb.from_mesh(me); kb.faces.ensure_lookup_table(); bmesh.ops.delete(kb, geom=[kb.faces[i] for i in weg], context="FACES"); kb.to_mesh(me); kb.free(); print("KLEID verdeckt", len(weg))
bpy.ops.object.select_all(action="DESELECT"); arm.name = NAME
for o in parts+[arm]: o.select_set(True)
bpy.context.view_layer.objects.active = arm
ZIEL = os.environ.get("NPC_ZIEL", ROOT+"/assets/characters/npc"); os.makedirs(ZIEL, exist_ok=True)   # NPC_ZIEL: Probelauf in anderen Ordner
bpy.ops.export_scene.gltf(filepath=f"{ZIEL}/{NAME}.glb", export_format="GLB", use_selection=True, export_animations=False, export_yup=True, export_image_format="AUTO", export_jpeg_quality=88, export_influence_nb=4)
print("GLB", os.path.getsize(f"{ZIEL}/{NAME}.glb")//1024, "KB, Ecken", sum(len(o.data.vertices) for o in parts))
# ---- Kontrollbilder
sc.view_settings.view_transform = "Standard"; wo = bpy.data.worlds.new("w"); sc.world = wo; wo.use_nodes = True; next(n for n in wo.node_tree.nodes if n.type == "BACKGROUND").inputs[0].default_value = (.55,.6,.65,1)
co = bpy.data.objects.new("c", bpy.data.cameras.new("c")); co.data.type = "ORTHO"; sc.collection.objects.link(co); sc.camera = co; l = bpy.data.lights.new("s", "SUN"); l.energy = 2.2; lo = bpy.data.objects.new("s", l); lo.rotation_euler = (.8, .2, .5); sc.collection.objects.link(lo)
def shot(n, an, tz, sca, wd, ht): co.data.ortho_scale = sca; co.location = (math.sin(an)*5, -math.cos(an)*5, tz); co.rotation_euler = (math.pi/2, 0, an); sc.render.resolution_x = wd; sc.render.resolution_y = ht; sc.render.filepath = f"{D}/{NAME}_f{n}.png"; bpy.ops.render.render(write_still=True)
ga = max(2.0, z1*1.12); shot(0, 0, z1/2, ga, 600, 840); shot(1, 2.6, z1/2, ga, 600, 840); shot(2, 0, z1-.13, .42, 600, 600); shot(3, .8, z1-.13, .42, 600, 600); shot(4, 2.4, z1-.13, .42, 600, 600)
if h: h.hide_render = True; shot(9, 0, z1-.13, .42, 600, 600)

waist0 = J("pelvis").z; shot(7, .5, waist0+.02, .95, 700, 900); shot(8, 3.6, waist0+.02, .95, 700, 900)
