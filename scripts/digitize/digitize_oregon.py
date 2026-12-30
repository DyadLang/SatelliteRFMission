# Read the two Suomi NPP passes that Oregon State University recorded (Figures 12 and 13 of the 2011 report). First:
#   pdfimages -f 17 -l 18 -png SNPP_report.pdf IMAGES/im
# Usage: python digitize_oregon.py IMAGES DATA
# Green is the signal level (left axis) and blue is Eb/N0 (right axis). The plot is 850 pixels wide.
import sys, csv; IMAGES, DATA = sys.argv[1:3]
from PIL import Image
import numpy as np
# name, image, seconds across the plot, top of the signal axis [dB], first pixel column with a stable signal
P = [("oregon_2011-11-27a", "im-000", 840, -18, 116), ("oregon_2011-11-27b", "im-001", 960, -20, 190)]
for name, f, span, top, first in P:
    a = np.array(Image.open(f"{IMAGES}/{f}.png").convert("RGB")).astype(int); r, g, b = a[..., 0], a[..., 1], a[..., 2]
    green, blue = (g > r + 60) & (g > b + 60), (b > r + 50) & (b > g + 20)
    rows = []
    for x in range(first, 857):
        e, s, n = (np.flatnonzero(m[y0:y1, x]) + y0 for m, y0, y1 in ((blue, 79, 281), (green, 443, 747), (blue, 443, 747)))
        if x > 770: e = e[e > 195]                       # not the legend
        if len(e) and len(s) and len(n):
            rows.append(((x - 75) * span / 850, 90 * (281 - e.mean()) / 204, top - 10 * (s.mean() - 441) / 307, 20 * (748 - n.mean()) / 307))
    with open(f"{DATA}/pass_{name}.csv", "w", newline="") as o:
        w = csv.writer(o, lineterminator="\n"); w.writerow(("seconds", "elevation_deg", "signal_db", "ebn0_db")); w.writerows((round(t, 1), round(e, 2), round(s, 2), round(n, 2)) for t, e, s, n in rows)
    R = np.array(rows); print(name, len(R), R.min(0).round(1), R.max(0).round(1))
