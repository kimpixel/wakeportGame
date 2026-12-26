import bpy,sys,numpy as np
a=sys.argv[sys.argv.index("--")+1:]; out,cols=a[0],int(a[1]); I=[]
for p in a[2:]:
    i=bpy.data.images.load(p); i.colorspace_settings.name="sRGB"; w,h=i.size; v=np.empty(w*h*4,np.float32); i.pixels.foreach_get(v); I.append(v.reshape(h,w,4)[::-1])
rows=[np.concatenate(I[r:r+cols],1) for r in range(0,len(I),cols)]; A=np.concatenate(rows,0)[::-1]
o=bpy.data.images.new("o",A.shape[1],A.shape[0]); o.pixels.foreach_set(A.astype(np.float32).ravel()); o.filepath_raw=out; o.file_format="PNG"; o.save()
