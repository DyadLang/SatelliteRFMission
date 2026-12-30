# Read the predicted contact times of NOAA-20 at Svalbard from a mission schedule file of NOAA (see data/README.md).
# Usage: python read_contacts.py Mission-Schedule-AUX_j01_20261217144415Z_20261218000000Z_ee20270109000000Z_1217_oebu_ops_all-_ops.h5 DATA
# The schedule is XML text inside the file. Station antenna SG3 is used. Times are seconds after 17 December 2026, 00:00 UTC.
import re, sys, csv; from datetime import datetime
text = open(sys.argv[1], "rb").read().decode("latin1"); zero = datetime(2026, 12, 17); windows = {"HorizonVisibility": [], "DataVisibility": []}
for event in re.findall(r"<event>.*?</event>", text, re.S):
    kind = re.search("<eventType>(.*?)<", event)[1]
    if kind in windows and "<resource>SG3<" in event:
        windows[kind].append([int((datetime.fromisoformat(re.search(f"<{k}>(.*?)<", event)[1]) - zero).total_seconds()) for k in ("startTime", "stopTime")])
with open(f"{sys.argv[2]}/noaa20_svalbard_contacts.csv", "w", newline="") as o:
    w = csv.writer(o, lineterminator="\n"); w.writerow(("horizon_rise", "horizon_set", "data_start", "data_stop"))
    for a, b in windows["HorizonVisibility"]:
        (c, d), = [x for x in windows["DataVisibility"] if a <= x[0] <= b]; w.writerow((a, b, c, d))
