# Technical notes

These notes record what we learned about the size of a constellation that must keep a radio link to one ground station. They are for an engineer who wants to check, change or reuse the work. The equations, the comparison with NASA data and all results are in [`link-model.md`](link-model.md).

## One number connects the radio to the constellation

The margin of the link changes along a pass. For the constellation, only one result of the radio matters: the range of elevation in which the margin is sufficient. This range sets the area around the station in which a satellite has contact.

We flew the same 12 satellites (700 km, 35.5° inclination, two planes, 20 W) with two antennas for three days:

| | Patch antenna | Earth-coverage antenna |
|---|---:|---:|
| Lowest usable elevation | 18.6° | 6.5° |
| Radius of the contact area, as an angle at the center of the Earth | 12.8° | 19.9° |
| Time with contact | 23% | 59% |
| Longest outage | 157 min | 9.4 min |
| Data each day, one station antenna, 50 Mbit/s | 125 GB | 316 GB |

The radius follows from `ψ = acos(R/(R+h) cos ε) − ε`, with the radius of the Earth R, the altitude h and the elevation ε. The contact area of the second antenna is 2.4 times larger, and its time with contact is 2.5 times longer.

**The longest outage does not follow from the area.** It is 17 times longer with the patch antenna. As the Earth turns, the station is at times 17.2° from the nearest orbit plane: `sin d = cos i sin φ`, with the inclination i and the station latitude φ. This is more than 12.8° and less than 19.9°. The patch antenna then has no contact with any satellite, and the other antenna always has a plane in range.

## The result is for one station

The one station is at 21.3° N, 157.9° W. The search tries inclinations from 20° to 55°, because an inclination near the latitude of the station gives the most time above it. The study does not calculate contact at other locations.

The latitude has a large effect. These are separate searches, each for one station, at 550 km and 10 W:

| Latitude of the station | 0° | 10° | 21.3° | 35° | 50° | 65° |
|---|---:|---:|---:|---:|---:|---:|
| Satellites, patch antenna | 8 | 18 | 21 | 24 | 24 | 20 |
| Satellites, Earth-coverage antenna | 6 | 12 | 18 | 18 | 18 | 14 |

## Results that surprised us

- **A higher orbit does not help the narrow antenna.** From 550 to 1000 km, the patch antenna needs 21 satellites with 10 W. The longer distance increases the lowest usable elevation from 22° to 32°, which cancels the larger view.
- **A wide antenna can lose the link directly above the station.** Its gain is lowest near nadir. At 700 km and 10 W, there is no contact above 88°.
- **The number of satellites changes in steps.** All planes have the same number of satellites, thus small changes of the margin have no effect, and then three satellites are necessary at once.
- **The reserve is more important than the best number.** At 10 W, 800 km needs 14 satellites with the mean gain, but 36 with the lowest measured gain. At 700 km, the numbers are 15 and 18. We selected 700 km for this reason.

## Model decisions

- **The gain depends on one angle.** We use the mean of two measured cuts. The real gain also changes with the direction around the antenna, so the model does not show a signal decrease on one side of the satellite. The lowest gain of the measured pattern gives the upper number of the result, 15.
- **Circular orbits with J2.** There is no drag, no orbit correction and no spare satellite.
- **Walker layouts with up to six planes.** Other layouts can be better, thus the result is not a proven minimum.

## Numerical detail

- The search uses only geometry, after one simulated pass gives the usable elevations. It first rejects layouts with steps of 60 s, then uses 10 s, and 2 s for a result near the limit. The answer must hold for 30 days.
- The complete link model then flies each satellite of the answer for three days, with steps of 5 s. For the 12 satellites, the search gives 9.5 min and the complete model 9.4 min.
- **Do not trust a result on the limit.** For the start design, the search gives 9.97 min and the complete model 10.08 min.
- Limit the solver step (30 s here), or a solver can pass over a short contact.

## Verification

- The calculated margins agree with [four published link budgets](../ref/README.md) within 0.06 dB. The gain and the losses are inputs there, so this checks only the calculation.
- The contact times agree with the times that NOAA predicts for NOAA-20 and Svalbard. With no fit, the model has the same 312 contacts in 22 days, within 8 s at the horizon. They are 5 s too long, and we did not find the full cause.
- The shape of the signal agrees with ten high passes of three satellites at two stations, with an error of 1.3 to 2.2 dB RMS. A constant level gives 1.6 to 2.8 dB, so the details of the pattern are not confirmed.
- **Not verified:** the patch pattern, the number of satellites and the higher data rate of the mission. The error is largest below 10° elevation, where each contact starts.

## To change it

- **Transmitter power, data rate and station G/T** move the margin by the same amount in dB. With a level 3 dB lower, 700 km and 20 W need 15 satellites, not 12.
- **Longest outage** has a strong effect. At 700 km and 20 W, a limit of 13 min needs 10 to 12 satellites, not 12 to 15, but the station receives 17% to 19% less data. If the mission needs data and not a short delay, use a requirement in GB each day.

## Next steps

None of these is done.

1. **Replace the one station with a grid of points on the ground, and use the worst outage of all points.** This answers whether the constellation serves a region, or the whole Earth, and not only one site. The search must then include high inclinations. It needs the area to cover and the G/T of the user terminals.
2. **Compare the model with a pass that has a calibrated signal level below 10° elevation.** It needs one recording and the measured pattern of the same antenna.
3. **Replace the constant rain with rain statistics for the station.** Constant rain for 30 days is a severe case. Statistics give the part of the year in which the 10-minute limit is met. It needs a rain rate distribution for the site.
