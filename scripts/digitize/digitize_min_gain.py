# Read the measured minimum gain (RHCP, all directions around the antenna) from Figure B-1 of the
# JPSS-1 RF ICD. First: pdfimages -f 30 -l 30 -png ICD.pdf im
# Usage: python digitize_min_gain.py im-000.png OUTPUT.csv
from PIL import Image
import numpy as np, csv, sys
im=np.array(Image.open(sys.argv[1]).convert('RGB')).astype(float)
X=lambda d:61.5+d*(392.5-61.5)/60; y10,ym=41.5,362.0; G=lambda y:10-(y-y10)*20/(ym-y10)
ref={'blue':(74,126,187),'green':(152,185,84),'red':(190,75,72),'purple':(125,96,160)}
def at(c,d):
    out=[]
    x0=X(d)
    for x in (int(np.floor(x0)),int(np.floor(x0))+1):
        if x>419: continue
        col=im[36:366,x]; w=np.clip(1-np.linalg.norm(col-np.array(ref[c]),axis=1)/60,0,None)
        if w.sum()>0.3: out.append((w*np.arange(36,366)).sum()/w.sum())
    return G(np.mean(out)) if out else np.nan
rows=[]
for d in range(0,65):
    b,g=[at(c,d) for c in ('blue','green')]
    rows.append((d,round(np.nanmin([b,g]),2)))
csv.writer(open(sys.argv[2],'w'), lineterminator='\n').writerows([('off_nadir_deg','min_gain_dbi')]+rows)
