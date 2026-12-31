# Technical notes

What we learned about the size of a constellation that must keep a radio link to one ground station, or to a region. The equations, the comparison with NASA data and all results are in [`link-model.md`](link-model.md).

## One number connects the radio to the constellation

The margin of the link changes along a pass. For the constellation, only one result of the radio matters: the range of elevation in which the margin is sufficient. This range sets the area around the station in which a satellite has contact.

We flew the same 12 satellites (700 km, 35.5° inclination, two planes, 20 W) with two antennas for three days:

| | Patch antenna | Earth-coverage antenna |
|---|---:|---:|
| Lowest usable elevation | 18.6° | 6.5° |
| Radius of the contact area, as an angle at the center of the Earth | 12.8° | 19.9° |
| Time with contact | 23% | 59% |
| Longest outage | 157 min | 9.4 min |

The radius follows from `ψ = acos(R/(R+h) cos ε) − ε`, with the radius of the Earth R, the altitude h and the elevation ε. **The longest outage does not follow from the area.** It is 17 times longer with the patch antenna. As the Earth turns, the station is at times 17.2° from the nearest orbit plane: `sin d = cos i sin φ`, with the inclination i and the station latitude φ. This is more than 12.8° and less than 19.9°. The patch antenna then has no contact with any satellite, and the other antenna always has a plane in range.

## From one station to a region

The 12 satellites (35.5° inclination) do not serve other latitudes: at 40° N, the longest outage is 202 min. For a region from 20° to 50° N, the limits are 10 min, and 20 min after the loss of one satellite. Each value is the longest outage, with all satellites and after a loss:

| Layout | Mean gain | Link 1 dB weaker | Lowest measured gain |
|---|---:|---:|---:|
| 24 in 4 planes, 41.4° | 9.3, 25.5 min | 10.8, 26.8 min | 16.2, 30.6 min |
| 24 in 6 planes, 44.2° | 10.0, 19.4 min | 11.1, 21.4 min | 16.2, 42.1 min |
| **28 in 7 planes, 43.6°** | 7.2, 16.9 min | 7.9, 17.8 min | 9.4, 19.8 min |

- **The smallest constellation is not the one to select.** 24 satellites keep the limits only if the link is as good as the model. With the mean gain, the 28 satellites permit a link 2.5 dB weaker, and they keep both limits from 8° to 53° N. With the lowest gain, 0.2 dB less is too much.
- **28 satellites cover each link error that we measured, but not two together.** The worst recorded pass is 5.1 dB below the model under 10° elevation. Contact then starts at 10°, and the outages are 9.6 and 19.9 min.
- **A weaker link can change the best layout.** After a loss, 6 planes are better than 4 with the mean gain, but not from 1.5 to 2.5 dB weaker.
- **Why more planes help after a loss.** The next plane is 60° away with 6 planes, not 90° as with 4. Its satellites close most of the gap.
- **A weak satellite can be equal to a lost one.** With 3 W of 20 W, it has contact only above 63° elevation.

## Results that surprised us

- **A higher orbit does not help the narrow antenna.** From 550 to 1000 km, the patch antenna needs 21 satellites with 10 W. The longer distance increases the lowest usable elevation from 22° to 32°.
- **The reserve is more important than the best number.** At 10 W, 800 km needs 14 satellites with the mean gain, but 36 with the lowest measured gain. At 700 km, the numbers are 15 and 18.

## Model decisions

- **The gain depends on one angle.** We use the mean of two measured cuts. The real gain also changes with the direction around the antenna. The lowest measured gain gives the upper numbers, 15 and 28.
- **Circular orbits with J2.** There is no drag, no orbit correction and no spare satellite.
- **Walker layouts, with a limit on the planes:** 6 for the station and 12 for the region. The result is not a proven minimum.

## Numerical detail

- The search uses only geometry, after one simulated pass gives the usable elevations. It first rejects layouts with steps of 60 s, then uses 10 s, and 2 s for a result near the limit. The answer must hold for 30 days.
- The complete link model then flies each satellite of the answer for three days, with steps of 5 s.
- **Do not trust a result on the limit.** For the start design, the search gives 9.97 min and the complete model 10.08 min.
- **A short contact can divide one long outage into two.** The search and the complete model differ by less than 0.1° of elevation. At one place (24 satellites in 4 planes, one lost), this changes 22.2 min to 25.2 min. Thus, compare the worst place of the region: the two agree within 0.1 min for each layout.

## Verification

- The calculated margins agree with [four published link budgets](../ref/README.md) within 0.06 dB.
- The contact times agree with the times that NOAA predicts for NOAA-20 and Svalbard. With no fit, the model has the same 312 contacts in 22 days, within 8 s at the horizon.
- The shape of the signal agrees with ten high passes of three satellites at two stations, with an error of 1.3 to 2.2 dB RMS. A constant level gives 1.6 to 2.8 dB, so the details of the pattern are not confirmed.
- **Not verified:** the patch pattern, the number of satellites and the higher data rate of the mission. The error is largest below 10° elevation, where each contact starts.

## To change it

- **Transmitter power, data rate and station G/T** move the margin by the same amount in dB. With a level 3 dB lower, the station needs 15 satellites, not 12.
- **Longest outage** has a strong effect. With 13 min, the station needs 10 to 12 satellites, but it receives 17% to 19% less data.

## Next steps

1. **Give the region its real shape and its own receivers.** The study uses the same 3 m station at all places and full bands of latitude. It needs the area, the G/T of the user terminals and the terrain.
2. **Compare the model with a pass that has a calibrated signal level below 10° elevation.** It needs one recording and the measured pattern of the same antenna.
3. **Replace the constant rain with rain statistics for the station.** Constant rain for 30 days is a severe case. Statistics give the part of the year in which the 10-minute limit is met. It needs a rain rate distribution for the site.
