# Wakeboard-Helm, die eine Form für alle (Fahrer, NPCs, Strand): symmetrische Schale, runde Loecher, Ohrpolster, Kinnriemen am Kinn anliegend.
# blender -b --factory-startup --python tools/character/build_helm.py -- . assets/characters/helmet.glb   (Ursprung = Kopf-Knochen, vorne = -Y)
import bpy,bmesh,os,sys,math,numpy as np
from mathutils import Vector as V,Matrix
R,OUT=sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
bpy.ops.import_scene.gltf(filepath=R+"/assets/characters/rider.glb")
arm=next(o for o in sc.objects if o.type=="ARMATURE"); H=arm.matrix_world@arm.data.bones["head"].head_local
body=next(o for o in sc.objects if o.name.startswith("rider.body")); BM=[body.matrix_world@v.co-H for v in body.data.vertices]; ED=[tuple(e.vertices) for e in body.data.edges]
def mat(n,c,r):
    m=bpy.data.materials.new(n); m.use_nodes=True; b=next(k for k in m.node_tree.nodes if k.type=="BSDF_PRINCIPLED"); b.inputs["Base Color"].default_value=(*c,1); b.inputs["Roughness"].default_value=r; return m
SCH=mat("helm_schale",(.012,.012,.014),.42); POL=mat("helm_polster",(.006,.006,.007),.9); GUR=mat("helm_gurt",(.010,.010,.011),.8); PLA=mat("helm_schnalle",(.02,.02,.022),.35)
def obj(n,bm,ms):
    me=bpy.data.meshes.new(n); bm.to_mesh(me); bm.free(); o=bpy.data.objects.new(n,me); sc.collection.objects.link(o)
    for m in ms: me.materials.append(m)
    for p in me.polygons: p.use_smooth=True
    return o
def aktiv(o):
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active=o
def mod(o,t,**k):
    m=o.modifiers.new(t,t)
    for a,b in k.items(): setattr(m,a,b)
    aktiv(o); bpy.ops.object.modifier_apply(modifier=m.name)
# ---------- Schale
C=V((0,-.008,.055)); A,B,T,LOW,E=.108,.138,.127,.24,2.3; DICK=.011
RIM=[(0,.071),(30,.070),(55,.062),(72,.050),(92,.058),(112,.040),(135,.012),(160,.003),(180,.002)]
def rim(az):
    d=abs((math.degrees(az)+180)%360-180); i=next(k for k in range(len(RIM)-1) if d<=RIM[k+1][0]); t=(d-RIM[i][0])/(RIM[i+1][0]-RIM[i][0]); g=lambda k:RIM[abs(k) if k<len(RIM) else 2*len(RIM)-2-k][1]
    a,b,c,e=g(i-1),g(i),g(i+1),g(i+2); return b+.5*t*((c-a)+t*((2*a-5*b+4*c-e)+t*(3*(b-c)+e-a)))
def rad(z,o=0):     # Kruemmung in der Hoehe z: Anteil 0..1
    h=(z-C.z)/((T-o) if z>C.z else LOW); return max(1-abs(h)**E,0)**(1/E)
def ring(az,k,o=0): # Punkt auf Ellipse quer (Superellipse 2.15)
    s,c=math.sin(az),math.cos(az); r=(abs(s)**2.15+abs(c)**2.15)**(-1/2.15); return V((s*r*(A-o)*k,-c*r*(B-o)*k,0))
def pt(az,t,o=0):   # t 0 Scheitel .. 1 Rand
    zr=rim(az); top=C.z+T-o; pr=math.acos(max(-1,min(1,(zr-C.z)/((T-o) if zr>C.z else LOW)))); ph=t*pr
    if ph<=math.pi/2: z=C.z+(T-o)*math.cos(ph)**(2/E) if ph<math.pi/2 else C.z
    else: z=C.z-LOW*(-math.cos(ph))
    p=ring(az,rad(z,o),o); return V((p.x,p.y+C.y,z))
NA,NE=48,12
bm=bmesh.new(); L=[]
for o in(0,DICK):
    top=bm.verts.new((0,C.y,C.z+T-o)); L.append((top,[[bm.verts.new(pt(2*math.pi*i/NA,(j+1)/NE,o)) for j in range(NE)] for i in range(NA)]))
for k,(top,g) in enumerate(L):
    for i in range(NA):
        n=g[(i+1)%NA]; f=[bm.faces.new((top,g[i][0],n[0]))]+[bm.faces.new((g[i][j],g[i][j+1],n[j+1],n[j])) for j in range(NE-1)]
        for q in f: q.material_index=k
for i in range(NA): bm.faces.new((L[0][1][i][-1],L[1][1][i][-1],L[1][1][(i+1)%NA][-1],L[0][1][(i+1)%NA][-1]))
bmesh.ops.recalc_face_normals(bm,faces=bm.faces); sh=obj("Schale",bm,[SCH,POL])
# Luftloecher: abgerundete Langloecher, spiegelgleich (Winkel, Lage 0..1, halbe Laenge, halbe Breite)
bm=bmesh.new()
for az,t,l,w in((20,.80,.0095,.0095),(26,.50,.012,.0065),(90,.42,.013,.0065),(150,.46,.012,.0065),(162,.72,.0095,.0095)):
    for s in(1,-1):
        a=math.radians(az*s); p=pt(a,t); d=1e-3; u=(pt(a,t-.02)-pt(a,t+.02)).normalized(); v=(pt(a+.02,t)-pt(a-.02,t)).normalized(); n=u.cross(v).normalized(); n=n if n.dot(p-C)>0 else -n
        rs=[]
        for h in(-.03,.02):
            c=[]
            for k in range(14):
                b=2*math.pi*k/14; c.append(bm.verts.new(p+n*h+u*(math.cos(b)*w+math.copysign(l-w,math.cos(b)))+v*math.sin(b)*w))
            rs.append(c)
        bm.faces.new(rs[0]); bm.faces.new(rs[1][::-1])
        for k in range(14): bm.faces.new((rs[0][k],rs[1][k],rs[1][(k+1)%14],rs[0][(k+1)%14]))
bmesh.ops.recalc_face_normals(bm,faces=bm.faces); cut=obj("cut",bm,[POL])
mod(sh,"BOOLEAN",object=cut,operation="DIFFERENCE",solver="EXACT"); bpy.data.objects.remove(cut)
mod(sh,"BEVEL",width=.0016,segments=2,limit_method="ANGLE",angle_limit=math.radians(50),use_clamp_overlap=True)
mod(sh,"TRIANGULATE")
# glatte Normalen: auf der Aussen-/Innenflaeche die der idealen Form (sonst sieht man die Schnitte der Loecher)
def ideal(p):
    e=1e-4
    def f(q): z=q.z-C.z; return (abs(q.x/A)**2.15+abs((q.y-C.y)/B)**2.15)**(E/2.15)+abs(z/(T if z>0 else LOW))**E
    return V([(f(p+V([e*(i==k) for i in range(3)]))-f(p-V([e*(i==k) for i in range(3)])))/(2*e) for k in range(3)]).normalized()
me=sh.data; me.update(); cn=[c.vector.copy() for c in me.corner_normals]; nn=[]
for p in me.polygons:
    for li in p.loop_indices:
        i=ideal(me.vertices[me.loops[li].vertex_index].co); d=p.normal.dot(i); nn.append(i if d>.93 else -i if d<-.93 else cn[li])
me.normals_split_custom_set(nn)
# ---------- Ohrpolster
def aussen(z):      # Aussenflaeche des Polsters quer: oben unter der Schale, in der Mitte am dicksten, unten zum Kiefer
    k=lambda a,b:(lambda t:t*t*(3-2*t))(max(0,min(1,(z-a)/(b-a)))); return .1010-.0060*k(.030,.060)-.0195*(1-k(-.045,.012))
teile=[]
def naht(o): teile.append(o); return o
UM=[(-.040,.075),(-.041,.045),(-.036,.012),(-.028,-.018),(-.012,-.036),(.010,-.034),(.026,-.014),(.037,.014),(.042,.045),(.040,.072)]
def kurve(P,n,zu=True):
    r=[]; N=len(P)
    for i in range(N if zu else N-1):
        a,b,c,d=[V(P[k%N] if zu else P[max(0,min(N-1,k))]) for k in(i-1,i,i+1,i+2)]
        for q in range(n): t=q/n; r.append(b+.5*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*(b-c)+d-a))))
    return r if zu else r+[V(P[-1])]
for s in(1,-1):
    bm=bmesh.new(); um=kurve([(y,z,0) for y,z in UM],3); m=V((0,.022,0)); Rg=[]
    for x_in,f in((.0,.0),(.0,.55),(.0,.88),(.003,1.),(.008,1.),(.011,.88),(.011,.0)):
        row=[]
        for q in (um if f else [m]):
            c=m+(q-m)*f; row.append(bm.verts.new((s*(aussen(c.y)-x_in),c.x,c.y)))
        Rg.append(row)
    n=len(um)
    for a,b in zip(Rg,Rg[1:]):
        for k in range(n):
            q=[a[k%len(a)],a[(k+1)%n] if len(a)>1 else None,b[(k+1)%n] if len(b)>1 else None,b[k%len(b)]]; bm.faces.new([w for w in q if w])
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); naht(obj("Polster",bm,[POL]))
# ---------- Riemen (flaches Band, 16 mm breit, 1,8 mm dick)
gurt=[]
def band(P,aus,breit=.008,dick=.0009,m=GUR):
    bm=bmesh.new(); r=[]
    for i,p in enumerate(P):
        t=(P[min(i+1,len(P)-1)]-P[max(i-1,0)]).normalized(); n=aus[i]; n=(n-t*n.dot(t)).normalized(); w=t.cross(n)*breit; n=n*dick; r.append([bm.verts.new(p+a) for a in(-w-n,w-n,w+n,-w+n)])
    for a,b in zip(r,r[1:]):
        for k in range(4): bm.faces.new((a[k],a[(k+1)%4],b[(k+1)%4],b[k]))
    bm.faces.new(r[0]); bm.faces.new(r[-1]); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); o=obj("Band",bm,[m]); 
    for p in o.data.polygons: p.use_smooth=False
    gurt.append(o); return o
SL=V((0,-.010,-.044))    # Schieber unter dem Ohr
for s in(1,-1):
    for y0,z0 in((-.047,.070),(.043,.066)):
        P=[V((0,y0,z0)).lerp(V((0,SL.y,SL.z)),k/12) for k in range(13)]
        band([V((s*(aussen(p.z)+.0016),p.y,p.z)) for p in P],[V((s,0,0))]*13)
# Kinnband: Kopf mit der Ebene Schieber -> unters Kinn schneiden, straff darum (konvexe Huelle)
dr=V((0,-.066,-.050)).normalized(); no=V((1,0,0)).cross(dr); pts=[]
for a,b in ED:
    p,q=BM[a],BM[b]
    if max(p.length,q.length)>.2: continue
    da,db=(p-SL).dot(no),(q-SL).dot(no)
    if da*db<0: h=p.lerp(q,da/(da-db)); u=(h-SL).dot(dr); pts.append((h.x,u)) if u>0 else None
x0=aussen(SL.z)+.0016; pts=[(abs(x)*g,u) for x,u in pts for g in(1,-1)]+[(x0,0),(-x0,0)]
def hull(P):
    P=sorted(set(P)); h=[]
    for p in P:       # nur die Seite zum Kinn (u gross)
        while len(h)>1 and (h[-1][0]-h[-2][0])*(p[1]-h[-2][1])-(h[-1][1]-h[-2][1])*(p[0]-h[-2][0])>=0: h.pop()
        h.append(p)
    return h
h=hull(pts); ln=[0]
for a,b in zip(h,h[1:]): ln.append(ln[-1]+math.dist(a,b))
N=28; G=np.array([[np.interp(ln[-1]*k/N,ln,[q[i] for q in h]) for i in(0,1)] for k in range(N+1)])
for _ in range(6): G[1:-1]=(G[:-2]+2*G[1:-1]+G[2:])/4
tg=np.gradient(G,axis=0); nr=np.stack([-tg[:,1],tg[:,0]],1); nr/=np.linalg.norm(nr,axis=1)[:,None]; nr*=np.where((nr*(G-[0,.03])).sum(1)<0,-1,1)[:,None]; w=np.clip(np.minimum(np.arange(N+1),N-np.arange(N+1))/5,0,1)[:,None]; G+=nr*.0035*w
K=[SL+V((x,0,0))+dr*u for x,u in G]; KA=[V((a,0,0))+dr*b for a,b in nr]; band(K,KA); print("KINN tiefster Punkt",tuple(round(c,3) for c in K[N//2]),"Laenge",round(ln[-1],3))
def klotz(p,t,n,l,b,d,m):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); t=t.normalized(); n=(n-t*n.dot(t)).normalized(); w=t.cross(n); M=Matrix((t*l,w*b,n*d)).transposed().to_4x4(); M.translation=p; bm.transform(M); bmesh.ops.recalc_face_normals(bm,faces=bm.faces); o=obj("Klotz",bm,[m]); mod(o,"BEVEL",width=.0018,segments=2); gurt.append(o)
for s in(1,-1): klotz(V((s*x0,SL.y,SL.z)),V((0,-.4,-1)),V((s,0,0)),.017,.021,.0055,GUR)
i=int(N*.80); klotz(K[i]+KA[i]*.0015,K[i+1]-K[i-1],KA[i],.034,.021,.0065,GUR)
# Nieten an der Schale
for s in(1,-1):
    for az in(68,116):
        a=math.radians(az*s); p=pt(a,.93); n=ideal(p); bm=bmesh.new(); bmesh.ops.create_uvsphere(bm,u_segments=12,v_segments=6,radius=1); q=n.to_track_quat("Z","Y").to_matrix().to_4x4(); bm.transform(Matrix.Translation(p)@q@Matrix.Diagonal((.0048,.0048,.0018,1))); teile.append(obj("Niete",bm,[POL]))
def join(L,n):
    aktiv(L[0]); [o.select_set(True) for o in L]; bpy.ops.object.join(); L[0].name=n; return L[0]
helm=join([sh]+teile,"Helm"); rie=join(gurt,"Riemen")
for o in(helm,rie): o.data.calc_loop_triangles(); print("DREIECKE",o.name,len(o.data.loop_triangles))
# Abstand: Kopf-Punkte innerhalb der Innenschale?
bad=0
for p in BM:
    if p.length<.2 and abs(p.x)<.12 and p.z>rim(math.atan2(p.x,-(p.y-C.y)))+.004:
        z=p.z-C.z; f=(abs(p.x/(A-DICK))**2.15+abs((p.y-C.y)/(B-DICK))**2.15)**(E/2.15)+abs(z/((T-DICK) if z>0 else LOW))**E; bad+=f>1
print("KOPF durch Schale:",bad)
aktiv(helm); rie.select_set(True); bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT),use_selection=True,export_yup=True)
