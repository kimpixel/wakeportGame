# Endtextur: v7-Koerper + v7-Kopf (weich am Hals, Farbe angeglichen), feine Normal Map (Poren) und Rauheit, Augen braun
import bpy,sys,os,numpy as np
d=sys.argv[-1]; N=4096
def load(p,n=None):
    i=bpy.data.images.load(p); i.colorspace_settings.name="Non-Color"
    if n and i.size[0]!=n: i.scale(n,n)
    w,h=i.size; v=np.empty(w*h*4,np.float32); i.pixels.foreach_get(v); bpy.data.images.remove(i); return v.reshape(h,w,4)[...,:3]
def save(a,p,q=None):
    h,w=a.shape[:2]; o=bpy.data.images.new("o",w,h); o.colorspace_settings.name="Non-Color"; b=np.ones((h,w,4),np.float32); b[...,:3]=a if a.ndim==3 else a[...,None]
    o.pixels.foreach_set(np.clip(b,0,1).ravel()); o.filepath_raw=p; o.file_format="PNG"; o.save(); bpy.data.images.remove(o)
def blur(a,r):
    for ax in (0,1):
        for _ in range(3):
            c=np.cumsum(np.pad(a,[(r+1,r) if k==ax else (0,0) for k in range(a.ndim)],mode="wrap"),axis=ax,dtype=np.float64)
            a=((np.take(c,range(2*r+1,c.shape[ax]),axis=ax)-np.take(c,range(0,c.shape[ax]-2*r-1),axis=ax))/(2*r+1)).astype(np.float32)
    return a
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=d+"/up_koerper.glb")
o=bpy.context.selected_objects[0]; me=o.data; me.calc_loop_triangles(); uv=me.uv_layers.active.data; M=1024
Zm=np.full((M,M),-1.,np.float32)
for t in me.loop_triangles:
    p=np.array([uv[l].uv for l in t.loops])*M; z=[(o.matrix_world@me.vertices[v].co).z for v in t.vertices]
    x0,y0=np.floor(p.min(0)-1).astype(int); x1,y1=np.ceil(p.max(0)+1).astype(int); x0,y0=max(x0,0),max(y0,0); x1,y1=min(x1,M-1),min(y1,M-1)
    D=(p[1,0]-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(p[1,1]-p[0,1])
    if abs(D)<1e-9: continue
    X,Y=np.meshgrid(np.arange(x0,x1+1)+.5,np.arange(y0,y1+1)+.5)
    b=((X-p[0,0])*(p[2,1]-p[0,1])-(p[2,0]-p[0,0])*(Y-p[0,1]))/D; c=((p[1,0]-p[0,0])*(Y-p[0,1])-(X-p[0,0])*(p[1,1]-p[0,1]))/D
    m=(b>-.02)&(c>-.02)&(b+c<1.02); s=Zm[y0:y1+1,x0:x1+1]; s[m]=(z[0]+b*(z[1]-z[0])+c*(z[2]-z[0]))[m]
ins=Zm>-.5
for _ in range(14):      # Rand auffuellen, damit die Maske ueber die Inselraender reicht
    for ax,s in((0,1),(0,-1),(1,1),(1,-1)):
        r=np.roll(Zm,s,ax); m=(Zm<-.5)&(r>-.5); Zm[m]=r[m]
w=np.clip((Zm-1.50)/.06,0,1); w=w*w*(3-2*w); w=np.repeat(np.repeat(w,4,0),4,1); w=blur(w,3)[...,None]
K=load(d+"/fal/v7_farbe.png",N); H=load(d+"/fal/kopf_farbe.png",N)
band=np.repeat(np.repeat((Zm>1.49)&(Zm<1.57)&ins,4,0),4,1)&(K.sum(2)>1.2)&(H.sum(2)>1.2)
mk,mh=np.median(K[band],0),np.median(H[band],0); g=mk/mh; print("Hals-Farbe Koerper",mk,"Kopf",mh,"Faktor",g)
half=np.sqrt(g)      # beide zur Mitte
C=(K/half)*(1-w)+(H*half)*w
# Die KI hat Augenweiss und Iris auf die Lidkanten gemalt: durch Lidhaut ersetzen (vom Rand her weich gefuellt, unten rosa Lidrand)
for cy in (2107,1849):
    cx,r=3440,60; c=C[cy-r:cy+r,cx-r:cx+r].astype(np.float64); Y,X=np.mgrid[-r:r,-r:r]
    m=(X/np.where(X>0,23.,24.))**2+(Y/43.)**2<1; f=c.copy(); f[m]=c[~m&((X/30.)**2+(Y/50.)**2<1)].mean(0)
    for _ in range(4000): f[m]=((np.roll(f,1,0)+np.roll(f,-1,0)+np.roll(f,1,1)+np.roll(f,-1,1))/4)[m]
    k=np.where(m&(X>-4),np.clip((1-(X/23.)**2-(Y/43.)**2)*3,0,1)*.5,0)[...,None]; f=f*(1-k)+np.array([.78,.53,.47])*k
    C[cy-r:cy+r,cx-r:cx+r]=f
save(C,d+"/neu_haut_farbe.png")
Lm=C.mean(2); hp=Lm-blur(Lm,6); rng=np.random.default_rng(3)
por=blur(rng.standard_normal((N,N)).astype(np.float32),1); por/=por.std()
skin=np.clip((C[...,0]-C[...,2]-.10)*8,0,1)*np.clip((Lm-.3)*5,0,1)     # nur Haut, nicht Haar/Shorts
h=np.clip(hp,-.08,.08)*14+por*.16*skin
gx=(np.roll(h,-1,1)-np.roll(h,1,1))*.5; gy=(np.roll(h,-1,0)-np.roll(h,1,0))*.5
n=np.stack([-gx,-gy,np.ones_like(h)],2); n/=np.linalg.norm(n,axis=2,keepdims=True); save(n*.5+.5,d+"/neu_haut_normal.png")
R=load(d+"/fal/v7_rau.png",N)[...,0]; print("Rauheit v7",np.percentile(R,[5,50,95]))
rk=load(d+"/fal/kopf_rau.png",N)[...,0]; print("Rauheit Kopf",np.percentile(rk,[5,50,95]))
r=np.where(skin>0,.52+hp*-1.5,.75).astype(np.float32); r=r*skin+.75*(1-skin); save(np.clip(r+por*.02,.35,.9),d+"/neu_haut_rau.png")
E=load(d+"/../../../assets/characters/rider_brown_eye.png"); red=np.clip((E[...,0]-E[...,1]-.08)*8,0,1)*(E.mean(2)<.45); red=blur(red.astype(np.float32),1)[...,None]
v=np.clip(E[...,0:1]*.9+E[...,1:2]*.9,0,1); br=np.concatenate([v*.78+.02,v*.50+.01,v*.30],2); e=E*(1-red)+br*red
e=np.where(e.mean(2,keepdims=True)>.5,e*np.array([.97,.93,.90]),e); save(e.astype(np.float32),d+"/neu_auge.png")
