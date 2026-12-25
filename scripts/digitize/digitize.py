"""Read the JPSS-1 antenna pattern and four measured passes from the NASA commissioning report plots.

Usage: python digitize.py FOLDER_WITH_PNGS OUTPUT_FOLDER
Get the PNG files with `pdfimages -png` from the report (see data/README.md).
"""
import sys, csv, numpy as np
from PIL import Image
src, out = sys.argv[1:3]
im = np.array(Image.open(f"{src}/pat-000.png").convert("RGB")).astype(int); s = im.sum(2)
def curve(r0, r1):                       # copolar gain: the first dark pixel from the top, 10 dB to -20 dB
    th, g = [], []; vg = [333.3 + 4.017*k for k in range(-60, 61, 20)]
    for x in range(55, 612):
        if min(abs(x-v) for v in vg) < 2: continue
        for y in range(r0+3, r1-2):
            if min(abs(y-(r0+k*(r1-r0)/6)) for k in range(7)) < 1.8: continue
            if s[y, x] < 480: th.append((x-333.3)/4.017); g.append(10-30*(y-r0)/(r1-r0)); break
    th, g = np.array(th), np.array(g)
    med = np.array([np.median(g[max(0, i-9):i+10]) for i in range(len(g))]); k = (g > -6.6) & (abs(g-med) < 2.5)
    return th[k], g[k]
cuts = [curve(33, 220), curve(290, 477)]
ang = np.arange(0, 69)
gain = np.mean([np.interp(sg*ang, *c) for c in cuts for sg in (1, -1)], 0)
w = csv.writer(open(f"{out}/jpss1_antenna_gain.csv", "w")); w.writerow(["off_nadir_deg", "gain_dbi"])
w.writerows([int(a), round(float(g), 2)] for a, g in zip(ang, gain))
# Plot frame: x 79..916 px is the time axis, y 39..638 px is the signal axis and 90..0 deg elevation.
# The signal and time axes are different on each plot: date, start of the axis (UTC), length in minutes, top and bottom in dB.
passes = [("2018-09-13", "18:00", 14, -32, -46), ("2018-09-18", "18:06", 14, -30, -48),
          ("2018-09-23", "06:50", 16, -32, -50), ("2018-09-28", "18:18", 16, -32, -48)]
for k, (name, start, minutes, top, bottom) in enumerate(passes):
    a = np.array(Image.open(f"{src}/p-00{k}.png").convert("RGB")).astype(int); r, g, b = a[..., 0], a[..., 1], a[..., 2]
    gm = (g > 150) & (r < 90) & (b < 90); bm = (b > 150) & (r < 110) & (g < 170); rows = []
    for x in range(84, 913):
        yb, yg = np.flatnonzero(bm[75:637, x])+75, np.flatnonzero(gm[42:637, x])+42
        yg = yg[(yg > 60) | (x > 290)]           # skip the legend line
        if len(yb) and len(yg):
            rows.append([round((x-79)/837*minutes*60, 1), round(90*(638-yb.mean())/599, 2), round(top+(bottom-top)*(yg.mean()-39)/599, 2)])
    w = csv.writer(open(f"{out}/pass_{name}.csv", "w")); w.writerow([f"seconds_after_{start}_utc", "elevation_deg", "signal_db"]); w.writerows(rows)
    sig = [q[2] for q in rows]; print(name, len(rows), "max elevation", max(q[1] for q in rows), "signal range", round(max(sig)-min(sig), 1))
