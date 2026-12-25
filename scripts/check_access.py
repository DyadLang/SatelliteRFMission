"""Check the contact times and the longest outage with an independent orbit code (SGP4).

This does not use Dyad, Julia or SatelliteToolbox. It needs `pip install sgp4 numpy`.
Usage: python check_access.py CONTACTS.csv SETUP.json OUTPUT.json
CONTACTS.csv and SETUP.json come from scripts/make_runs.jl.
"""
import csv, json, math, sys
import numpy as np
from sgp4.api import Satrec, WGS84

contacts_file, setup_file, output = sys.argv[1:4]
q = json.load(open(setup_file))
RE, MU, J2 = 6378.137, 398600.4418, 1.08262998905e-3
a, i = RE + q["altitude_km"], math.radians(q["inclination_deg"])
# SGP4 takes the mean motion with the J2 term (Kozai), as in a two-line element set
n0 = math.sqrt(MU / a**3) * 60
n = n0 * (1 + 1.5 * J2 * (RE / a)**2 * (1 - 1.5 * math.sin(i)**2))
la, lo = math.radians(q["latitude_deg"]), math.radians(q["longitude_deg"])
f = 1 / 298.257223563; e2 = f * (2 - f); N = RE / math.sqrt(1 - e2 * math.sin(la)**2)
site = np.array([N * math.cos(la) * math.cos(lo), N * math.cos(la) * math.sin(lo), N * (1 - e2) * math.sin(la)])
up = np.array([math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)])
t = np.arange(0, q["days"] * 86400 + 0.5, 1.0)
jd = q["epoch"] + t / 86400
T = (jd - 2451545.0) / 36525                     # GMST, IAU 1982 (Vallado eq. 3-45)
gmst = np.radians(((67310.54841 + (876600 * 3600 + 8640184.812866) * T + 0.093104 * T**2 - 6.2e-6 * T**3) % 86400) / 240)
theirs = {}
for r in csv.DictReader(open(contacts_file)):
    theirs.setdefault(int(r["satellite"]), []).append((float(r["start_s"]), float(r["end_s"])))
covered = np.zeros(len(t), bool); errors, missed, extra, contacts = [], [], [], 0
for k, (raan, anomaly) in enumerate(q["satellites"], 1):
    s = Satrec()
    s.sgp4init(WGS84, "i", k, q["epoch"] - 2433281.5, 0.0, 0.0, 0.0, 1e-7, 0.0, i, math.radians(anomaly % 360), n, math.radians(raan % 360))
    e, r, _ = s.sgp4_array(np.full(len(t), q["epoch"]), t / 86400); assert not e.any()
    c, g = np.cos(gmst), np.sin(gmst)
    d = np.stack([c * r[:, 0] + g * r[:, 1], c * r[:, 1] - g * r[:, 0], r[:, 2]], 1) - site
    el = np.degrees(np.arcsin(d @ up / np.linalg.norm(d, axis=1)))
    ok = np.zeros(len(t), bool)
    for low, high in q["elevations"]: ok |= (el >= low) & (el <= high)
    covered |= ok
    step = np.diff(np.concatenate([[0], ok.astype(int), [0]]))
    mine = list(zip(t[np.flatnonzero(step == 1)], t[np.flatnonzero(step == -1) - 1]))
    mine = [m for m in mine if m[0] > 0]          # the first contact can start before the simulation
    dyad = theirs.get(k, [])
    for start, end in dyad:                       # the SGP4 contact that overlaps this one
        near = [m for m in mine if m[0] <= end and m[1] >= start]
        if near: errors.append((max(abs(near[0][0] - start), abs(near[0][1] - end)), k, start, end - start)); contacts += 1
        else: missed.append((k, start, end - start))
    extra += [(k, float(m[0]), float(m[1] - m[0])) for m in mine if not any(m[0] <= e and m[1] >= s0 for s0, e in dyad)]
idx = np.flatnonzero(covered); outage = max(np.diff(idx).max(), idx[0], len(t) - 1 - idx[-1]) / 60
long = [e[0] for e in errors if e[3] >= 180]        # contacts of 3 minutes or more
res = {"contacts": contacts, "contacts_3_min": len(long), "worst_time_error_3_min_s": max(long), "only_in_dyad": missed, "only_in_sgp4": extra, "worst_time_error_s": max(errors)[0], "worst_contact": max(errors)[1:],
       "median_time_error_s": float(np.median([e[0] for e in errors])), "sgp4_longest_outage_min": round(float(outage), 2), "dyad_longest_outage_min": q["longest_outage_min"]}
json.dump(res, open(output, "w"), indent=1, default=float); print(json.dumps(res, default=float))
