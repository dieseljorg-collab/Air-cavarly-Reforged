"""Finds flicker: places where two faces lie in one plane. Compares the pairs of tiles of tools/pits/look.gd.
python tools/pits/flicker.py f16 [more] -> tile and place of every patch that changes by more than a small shift can explain
(thin lines, letters and far away edges show up too: look at the tile)."""
import sys,glob,os
import numpy as np
from PIL import Image
from scipy import ndimage as nd
for i in sys.argv[1:]:
    d=f"/tmp/shots/{i}_t"
    fs=sorted(glob.glob(d+"/*_0.png"))
    for f in fs:
        a=Image.open(f).convert("RGB"); b=Image.open(f[:-5]+"1.png").convert("RGB")
        A=np.asarray(a,float);B=np.asarray(b,float)
        m=np.abs(A-B).max(-1)>45
        # a one pixel shift of edges is not flicker: compare with neighbourhood range
        lo=nd.minimum_filter(A,(3,3,1));hi=nd.maximum_filter(A,(3,3,1))
        m&=((B<lo-14)|(B>hi+14)).any(-1)
        dens=nd.uniform_filter(m.astype(float),15)
        l,n=nd.label(dens>.06)
        for k,s in enumerate(nd.find_objects(l)):
            c=int(m[s].sum())
            if c>=12: print(i,os.path.basename(f)[:-6],"x",s[1].start,s[1].stop,"y",s[0].start,s[0].stop,"n",c)
