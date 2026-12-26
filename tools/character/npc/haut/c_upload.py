# Upload-Netze: ganzer Koerper in Badeshorts und nur der Kopf; alles in EINEM UV-Satz (Haut-UV unveraendert,
# Augen in eine freie Ecke des Atlas gelegt, Shorts ersetzen die Haut darunter und behalten deren UV)
import bpy, sys, os, bmesh
from mathutils import Vector
src,out=sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.open_mainfile(filepath=src)
sc=bpy.context.scene
arm=next(o for o in bpy.data.objects if o.type=="ARMATURE")
body=bpy.data.objects["rider.body"]; eyes=bpy.data.objects["rider.low-poly"]
Z=lambda n:(arm.matrix_world@arm.data.bones[n].head_local).z
dg=bpy.context.evaluated_depsgraph_get()
def bake(o,name):
    me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); n=bpy.data.objects.new(name,me); n.matrix_world=o.matrix_world.copy()
    sc.collection.objects.link(n); return n
b=bake(body,"koerper"); e=bake(eyes,"augen")
print("koerper verts",len(b.data.vertices),"augen",len(e.data.vertices))
us=[l.uv.copy() for l in e.data.uv_layers.active.data]
print("augen-uv",min(u.x for u in us),max(u.x for u in us),min(u.y for u in us),max(u.y for u in us))
# exakt freie Ecke suchen (Raster 512)
import numpy as np
N=512; occ=np.zeros((N,N),bool); uv=b.data.uv_layers.active.data
for p in b.data.polygons:
    q=[uv[l].uv for l in p.loop_indices]
    x0,x1=min(u.x for u in q),max(u.x for u in q); y0,y1=min(u.y for u in q),max(u.y for u in q)
    occ[max(0,int(y0*N)):int(y1*N)+1,max(0,int(x0*N)):int(x1*N)+1]=True
print("uv-bereich koerper",min(l.uv.x for l in uv),max(l.uv.x for l in uv),min(l.uv.y for l in uv),max(l.uv.y for l in uv))
best=(0,0,0)
dp=np.zeros((N+1,N+1),int)
for y in range(N):
    for x in range(N):
        if not occ[y,x]:
            dp[y+1,x+1]=1+min(dp[y,x],dp[y,x+1],dp[y+1,x])
            if dp[y+1,x+1]>best[0]: best=(dp[y+1,x+1],x,y)
s,x,y=best; s0=(s-8)/N; ox=(x-s+1+4)/N; oy=(y-s+1+4)/N
print("freies Quadrat",s,"px von 512 bei",ox,oy,"Kante",s0)
for l in e.data.uv_layers.active.data: l.uv=Vector((ox+l.uv.x*s0,oy+l.uv.y*s0))
open(os.path.join(out,"augen_uv.txt"),"w").write(f"{ox} {oy} {s0}")
# Shorts: Hautflaechen zwischen Bund und Saum, nach aussen geschoben (UV bleibt)
waist=Z("pelvis")+.075; hem=Z("calf_l")+.05; crotch=Z("thigh_l")-.12
inarm={i for i,v in enumerate(b.data.vertices) if False}
bones={g.index for g in b.vertex_groups if g.name.split("_")[0] in ("upperarm","lowerarm","hand","thumb","index","middle","ring","pinky")} if b.vertex_groups else set()
hand_x=abs((arm.matrix_world@arm.data.bones["lowerarm_l"].head_local).x)-.08
bm=bmesh.new(); bm.from_mesh(b.data); M=b.matrix_world
isS={}
for f in bm.faces:
    c=M@f.calc_center_median(); isS[f]= hem<c.z<waist and abs(c.x)<hand_x-.02
fs=[f for f in bm.faces if isS[f]]
r=bmesh.ops.split(bm,geom=fs)
nf=[g for g in r["geom"] if isinstance(g,bmesh.types.BMFace)]
vs={v for f in nf for v in f.verts}
for _ in range(25):   # Haut glaetten -> Stoff, keine Koerperform im Schritt
    new={v:v.co.lerp(sum((e.other_vert(v).co for e in v.link_edges),Vector())/len(v.link_edges),.5) for v in vs if not v.is_boundary}
    for v,c in new.items(): v.co=c
bm.normal_update()
for v in vs:
    z=(M@v.co).z; t=min(max((crotch+.1-z)/(crotch+.1-hem),0),1); v.co+=v.normal*(.012+.02*t)
bm.to_mesh(b.data); bm.free()
# ein Material
m=bpy.data.materials.new("haut"); m.use_nodes=True
bs=next(n for n in m.node_tree.nodes if n.type=="BSDF_PRINCIPLED"); bs.inputs["Base Color"].default_value=(.6,.6,.6,1); bs.inputs["Roughness"].default_value=.6
for o in (b,e):
    o.data.materials.clear(); o.data.materials.append(m); o.data.uv_layers.active.name="UVMap"
    for p in o.data.polygons: p.use_smooth=True
for o in list(bpy.data.objects):
    if o not in (b,e): bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="DESELECT"); b.select_set(True); e.select_set(True); bpy.context.view_layer.objects.active=b; bpy.ops.object.join()
for k in list(b.data.attributes):
    if k.name.startswith("custom"): pass
bpy.ops.object.vertex_group_remove(all=True) if b.vertex_groups else None
def exp(n): bpy.ops.export_scene.gltf(filepath=os.path.join(out,n),export_format="GLB",use_selection=True,export_animations=False,export_skins=False)
exp("up_koerper.glb")
# Kopf + Hals + Schulteransatz
k=b.copy(); k.data=b.data.copy(); sc.collection.objects.link(k)
bm=bmesh.new(); bm.from_mesh(k.data); cut=1.44
bmesh.ops.delete(bm,geom=[f for f in bm.faces if (M@f.calc_center_median()).z<cut or abs((M@f.calc_center_median()).x)>.16],context="FACES")
bm.to_mesh(k.data); bm.free(); b.select_set(False); k.select_set(True); bpy.context.view_layer.objects.active=k
exp("up_kopf.glb")
print("HOEHEN neck",Z if False else "")
k.location.x=1.5
cam=bpy.data.cameras.new("c"); cam.type="ORTHO"; cam.ortho_scale=3.4; co=bpy.data.objects.new("c",cam); co.location=(.6,-5,.93); co.rotation_euler=(1.5708,0,0); sc.collection.objects.link(co); sc.camera=co
l=bpy.data.lights.new("s","SUN"); l.energy=3; lo=bpy.data.objects.new("s",l); lo.rotation_euler=(.9,.3,.5); sc.collection.objects.link(lo)
sc.render.resolution_x=1200; sc.render.resolution_y=800; sc.render.filepath=os.path.join(out,"up_check.png"); bpy.ops.render.render(write_still=True)
