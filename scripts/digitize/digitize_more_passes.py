# Read six more passes, and the highest gain of the JPSS-1 antenna, from the public reports. First:
#   pdfimages -png SNPP_report.pdf IMAGES/ni ; pdfimages -png JPSS-1_report.pdf IMAGES/ji
#   pdfimages -f 30 -l 30 -png JPSS-1_ICD.pdf IMAGES/icd
# Usage: python digitize_more_passes.py IMAGES DATA
import sys; IMAGES, DATA = sys.argv[1:3]
from PIL import Image
import numpy as np, csv
# name, image, frame, elev(y10,px per 10deg), sig(y_ref,db_ref,px/dB), time(x_ref,sec offset of ref from start label,px/s)
P=[("snpp_2011-11-10","ni-005",(61,942,51,713),(676,78.2),(77,-32,60.4),(245,141.2/60)),
("aqua_2011-11-26","ni-006",(61,942,51,713),(676,78.2),(66,-25,30.8),(114,197.6/150)),
("snpp_2011-11-22","ni-013",(61,942,51,713),(676,78.2),(111,-30,33.7),(191,175.2/150)),
("snpp_2011-12-01","ni-014",(61,942,51,713),(675,78.0),(63,-26,33.9),(113,174.5/150)),
("snpp_2011-12-02","ni-015",(61,942,51,713),(674,77.9),(54,-28,37.1),(199,175/150)),
("jpss1_2018-03-11","ji-004",(79,916,39,638),(571,66.5),(39,-34,74.9),(79,104.6/60))]
for n,f,(x0,x1,y0,y1),(e10,pe),(ys,db,ps),(xr,pt) in P:
    a=np.array(Image.open(f'{IMAGES}/{f}.png').convert('RGB')).astype(int); r,g,b=a[...,0],a[...,1],a[...,2]
    gm=(g>r+60)&(g>b+60); bm=(b>r+50)&(b>g+20)
    rows=[]
    for x in range(x0+9,x1-1):
        yg=np.flatnonzero(gm[y0+1:y1,x])+y0+1; yb=np.flatnonzero(bm[y0+1:y1,x])+y0+1
        if n.startswith('jpss'): yg=yg[(yg>75)|(x>x0+230)]; yb=yb[(yb>90)|(x>x0+230)]
        else: yb=yb[(yb>95)|(x>220)]
        if len(yg) and len(yb): rows.append((round((x-xr)/pt,1),round(10+(e10-yb.mean())/pe*10,2),round(db-(yg.mean()-ys)/ps,2)))
    first=rows[0][0]; rows=[(round(a-first,1),b,c) for a,b,c in rows]   # seconds from the first point
    csv.writer(open(f'{DATA}/pass_{n}.csv','w'),lineterminator='\n').writerows([('seconds','elevation_deg','signal_db')]+rows)
    R=np.array(rows); print(n,len(rows),'t',R[0,0],R[-1,0],'el',R[:,1].min(),R[:,1].max(),'sig',R[:,2].min(),R[:,2].max(),'min at el',R[np.argmin(np.where(R[:,1]>20,R[:,2],99)),1])
# JPSS-1 max gain (ICD fig B-1): red and purple by hue
im=np.array(Image.open(f'{IMAGES}/icd-000.png').convert('RGB')).astype(float)
X=lambda d:61.5+d*(392.5-61.5)/60; G=lambda y:10-(y-41.5)*20/(362-41.5)
def at(d,test):
    o=[]
    for x in (int(np.floor(X(d))),int(np.floor(X(d)))+1):
        c=im[36:300,x]; w=test(c); w=np.clip(w,0,None)
        if w.sum()>20: o.append((w*np.arange(36,300)).sum()/w.sum())
    return G(np.mean(o)) if o else np.nan
red=lambda c:np.where((c[:,0]-c[:,1]>50)&(c[:,0]-c[:,2]>40),c[:,0]-c[:,1],0)
pur=lambda c:np.where((c[:,2]-c[:,1]>25)&(c[:,0]-c[:,1]>12)&(c[:,2]>c[:,0]),c[:,2]-c[:,1],0)
mx=[np.nanmax([at(d,red),at(d,pur)]) for d in range(65)]
csv.writer(open(f'{DATA}/jpss1_antenna_max_gain.csv','w'),lineterminator='\n').writerows([('off_nadir_deg','max_gain_dbi')]+[(d,round(float(v),2)) for d,v in enumerate(mx)])
