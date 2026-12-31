# The link model, its validation and the trade space

This page has the detail behind the [README](../README.md): the parts of the link, the comparison with NASA data, the search for the constellation, and all results.

## How the model was built

**The type of model.** The orbit and the angles are three-dimensional. The radio link is a chain of gains and losses in dB, as a function of time. The antenna gain is a function of one angle, the angle from nadir. The model does not calculate the electromagnetic field. This is the level of detail that the mission analysis needs: the link gives the lowest usable elevation, and that sets the contact time. A detailed 3D antenna model can supply the gain table.

`SatelliteGroundLink` is one radio link, with one part for each line of a link budget:

transmitter → antenna → free space → atmosphere → receiver → demodulator → contact recorder

Each part has one short equation. The values come from [public documents](../ref/README.md), not from the recorded signals:

| Part | Equation or method | Source of the values for the validation |
|---|---|---|
| `SatelliteOrbit` | SatelliteToolbox.jl, two-body orbit with J2 | Published altitude and inclination. The node and the start angle are fitted to the recorded elevation. For the contact times, the complete orbit is the published one |
| `GroundStation` | Distance and angles from the two positions | Position of NASA Goddard, Oregon State University or Svalbard |
| `Transmitter` | 10 log10(power) − circuit loss | Interface document of each satellite |
| `JPSS1Antenna` | Table of gain against the angle from nadir | Measured pattern in the NASA reports. Mean of two cuts |
| `JPSS1LowestGainAntenna` | The same, with another table | Lowest gain in all directions around the antenna, from the interface document |
| `FreeSpacePath` | 20 log10(4π × distance × frequency / c) | Interface document (frequency) |
| `Atmosphere` | Loss straight up / sin(elevation) | The published loss at 5° elevation |
| `GroundReceiver` | Signal + G/T − fixed losses + 228.6 dB | Receiver requirement, or the G/T that NASA measured |
| `Demodulator` | C/N0 − 10 log10(data rate) − required Eb/N0 − implementation loss | Interface document |

The mission link uses the same parts with other values: 8.2 GHz, 50 Mbit/s, 10 W and 550 km. These values, and the patch antenna, are our example. Every satellite of a constellation uses this same model. To try another antenna, replace `PatchAntenna` with `JPSS1Antenna`, or write a part that extends `PartialSatelliteAntenna`.

| Files | Content |
|---|---|
| `dyad/SatelliteOrbit.dyad`, `GroundStation.dyad` | Orbit and ground station |
| `dyad/Transmitter.dyad` to `ContactRecorder.dyad` | One file for each radio part in the table above. `RainLoss.dyad` is extra |
| `dyad/PartialSatelliteAntenna.dyad` | What each antenna has in common. `PatchAntenna`, `JPSS1Antenna` and `JPSS1LowestGainAntenna` extend it |
| `dyad/PartialRadioLink.dyad` | The complete link without the antenna. The four links extend it |
| `dyad/LinkBudget.dyad`, `Constellation.dyad` | The link at one elevation, and many satellites |
| `dyad/MissionExplorer.dyad`, `SatelliteGroundLinkTransient.dyad` | The analyses |
| `dyad/*Test.dyad` | Published link budgets and tests of each component |
| `src/mission/` | Constellation search and the comparison with measured passes |
| `src/explorer/` | The explorer page |

## How the model was validated

We built the link from JPSS-1 documents, compared it with recorded JPSS-1 passes, and then used the same model for two similar satellites. Suomi NPP has almost the same link. Aqua has a different antenna and a lower orbit. All three have the same type of link as the mission: an X-band broadcast to small ground stations, with an Earth-coverage antenna. We did not tune the radio values to the recordings. The mission has a higher data rate (50 Mbit/s, not 15 Mbit/s), and no recording checks that step.

The reference data are twelve recorded passes, four published link budgets, and the contact times that NOAA predicts for one satellite. NASA Goddard recorded ten passes in 2011 and 2018, and Oregon State University recorded two in 2011. We read the passes from plots in public reports. The steps are:

1. **Calculation.** The model gives the margins of the published budgets: JPSS-1 at 5°, and Aqua at 5°, 71° and 90°. The largest difference is 0.06 dB. The gain and most losses are inputs here, so this checks the calculation only.
2. **Geometry.** We fit the node and the start angle of the orbit to the recorded elevation of each pass. The remaining difference is 0.05° to 0.19° RMS.
3. **Shape of the signal.** The recorded signal has no calibrated level. We move each curve up or down once and change nothing else. The shape is then a prediction.
4. **Absolute level.** For seven passes, NASA also gives Eb/N0 at the weakest point. This sets the level of the recording, and we compare it with the model above 20° elevation.
5. **Controls.** We repeat step 3 with the pattern of a patch antenna, with the same gain in all directions, and with other measured patterns. We also compare the recording with a flat line. An Earth-coverage antenna keeps the received level almost constant, so the flat line is the hardest comparison.

| Satellite, pass | Highest elevation | Shape error (dB RMS) | Constant signal level (dB RMS) | Patch pattern (dB RMS) | Same gain in all directions (dB RMS) | Level error (dB)* |
|---|---|---|---|---|---|---|
| JPSS-1, 2018-09-13 | 84° | 1.7 | 2.1 | 6.0 | 4.0 | +0.4 / −0.2 |
| JPSS-1, 2018-09-18 | 74° | 1.3 | 2.1 | 5.5 | 3.6 | −1.1 / −2.0 |
| JPSS-1, 2018-09-23 | 85° | 2.0 | 2.8 | 5.5 | 3.7 | +0.2 / +0.2 |
| JPSS-1, 2018-09-28 | 56° | 1.8 | 1.9 | 5.7 | 4.1 | +1.1 / −0.1 |
| Suomi NPP, 2011-11-22 | 66° | 2.2 | 2.3 | 5.7 | 3.9 | +1.4 / +0.5 |
| Suomi NPP, 2011-12-01 | 65° | 1.4 | 1.9 | 5.3 | 3.6 | −3.2 / −4.3 |
| Suomi NPP, 2011-12-02 | 85° | 1.5 | 1.7 | 6.0 | 4.0 | −2.1 / −1.4 |
| Aqua, 2011-11-26 | 58° | 1.9 | 2.6 | 5.1 | 3.4 | no data |
| Suomi NPP, 2011-11-27 09:48, Oregon | 64° | 1.3 | 1.6 | 5.4 | 3.6 | no data |
| Suomi NPP, 2011-11-27 21:12, Oregon | 67° | 1.4 | 1.7 | 5.5 | 3.7 | no data |
| JPSS-1, 2018-03-11 | 10° | 0.9 | 1.0 | 0.9 | 0.9 | no data |
| Suomi NPP, 2011-11-10 | 9° | 1.2 | 1.5 | 1.2 | 1.2 | no data |

\* Model minus measurement. The first value sets the level at the weakest point of the recording, and the second at the strongest point. For Suomi NPP, the difference between the two points comes from the receiver log, not from the spectrum analyzer.

**What this proves**

- The ten high passes of three satellites agree with an Earth-coverage pattern (1.3 to 2.2 dB) and reject the pattern of a patch antenna (5.1 to 6.0 dB).
- The two passes at Oregon State University have the same error as the passes at NASA (1.3 and 1.4 dB). Thus, the result does not depend on one station and its equipment.
- The model is better than a flat line (1.6 to 2.8 dB) in all ten passes, but the difference is small. The data does not confirm the details of the pattern.
- On average, the absolute level is 0.5 to 1.1 dB too low. One pass is up to 4.3 dB too low. This is a rough check: it uses one NASA value for each pass, and the 2.5 dB implementation loss of the published budget.
- The two low passes prove nothing about the antenna, because the angle at the satellite almost does not change.

**What it does not prove**

- Near the horizon, where a contact starts, the error is larger. From 5° to 10° elevation, the mean error on one side of a high pass is from 3.6 dB too low to 5.1 dB too high. With a link level 3 dB lower, 700 km and 20 W need 15 satellites, not 12. With 4 to 6 dB, they need 18.
- The short, deep decreases of the signal are not in the model. At the weakest point of the four JPSS-1 passes of September 2018, the model is 2.9 to 7.6 dB too high. NASA relates some fast changes to multipath.
- The gain in the model depends only on the angle from nadir. The JPSS-1 interface document shows that the measured gain of the real antenna also changes with the direction around it: at one angle from nadir, the lowest and highest gain are 2 to 8 dB apart. The model cannot show a signal decrease that occurs only on one side of the satellite. The lowest measured gain gives the upper number of satellites.
- The two Oregon passes do not check the absolute level, because the report does not give the G/T of the station.
- No data checks the patch antenna or the number of satellites. The number is a prediction.

## Check of the contact times

The passes above check the geometry with an orbit that is fitted to each pass. This check has no fit. NOAA publishes the orbit of NOAA-20 (JPSS-1) and the predicted contacts with its station in Svalbard. The model starts from that orbit on 17 December 2026 and flies for 23 days.

| | Above the horizon (0°) | Above 5° |
|---|---:|---:|
| Contacts of NOAA / of the model | 312 / 312 | 312 / 312 |
| Error of the start | −2.5 to +3.2 s | −13.4 to +3.4 s |
| Error of the stop | +2.3 to +7.6 s | +2.3 to +17.8 s |
| Mean length of a contact, model minus NOAA | +4.8 s (0.6%) | +5.4 s (0.8%) |

- The NOAA file does not give the elevation limits. We found 0° and 5° from the elevation of the model at the NOAA times.
- The largest errors at 5° are in the lowest passes, where the elevation changes slowly.
- The contacts of the model are approximately 5 s too long. A station height of 480 m, which the model does not include, explains 0.3 s. We did not find the rest of the cause. For the mission, 5 s is small: the longest outage is 9.4 minutes and the limit is 10 minutes.
- The NOAA times are predictions, not measurements. Svalbard is at 78° N, so this checks the method and not the station in Hawaii.

## Antenna pattern and application to the mission

**About the antenna pattern.** NASA prints the same pattern plot for Suomi NPP (2011) and for JPSS-1 (2018). The JPSS-1 interface document has a different range near nadir: 1.3 to 2.9 dBi, against −5.5 dBi in the plot. The plot is probably the Suomi NPP antenna. With the middle of the JPSS-1 range, the shape error of the four JPSS-1 passes of September 2018 is 1.2 to 1.8 dB, which is almost the same. The mission result also stays similar: 14 satellites at 700 km and 20 W, and 18 at 550 km and 10 W. With the Aqua pattern, the numbers are 12 and 18.

**Why this data is applicable to the mission.** The mission uses the same Dyad parts and the same frequency band (8.2 GHz against 7.8 and 8.2 GHz). The angles at the satellite are also similar: 0 to 67° at 550 km, and the pattern covers 0 to 68°. A level error changes both antennas by the same amount, so the page shows the result for a level that is 3 dB lower and 3 dB higher.

## How the number of satellites is found

1. The Dyad link flies one pass straight over the station. This gives the margin at each elevation.
2. The elevations with enough margin are the usable ones.
3. A search tries Walker constellations from few to many satellites, with 1 to 6 planes, all phasings, and inclinations in steps of 1°.
4. Layouts near the limit are searched again in steps of 0.1°. The answer must hold for 30 days. The search also reports smaller constellations that miss the limit by less than half a minute.
5. The tests run the full Dyad model for every satellite of the answer. The longest outage is the same as in the search, within the time step.

The result is the smallest constellation found in this search. It is not a proven minimum. This search is for one station: a second station can also decrease the outage. For a region, see the last section.

## The full trade space

All values are satellites for a 10-minute limit in clear sky:

| Orbit and power | Patch of the model | Best patch | Earth coverage, mean gain | Earth coverage, lowest measured gain |
|---|---|---|---|---|
| 550 km, 10 W | 21 | 21 | 18 | 20 |
| 550 km, 20 W | 20 | 18 | 15 | 18 |
| 700 km, 10 W | 21 | 21 | 15 | 18 |
| 700 km, 20 W | 20 | 18 | 12 | 15 |
| 800 km, 20 W | 20 | 18 | 12 | 14 |

"Best patch" is the best of six realistic patterns (cos^n, n from 0.5 to 4). Use it for a fair comparison.

- **From the first design (550 km, 10 W, patch), no single change saves more than 3 satellites.** The antenna, 700 km and 20 W together change 21 satellites to 12 or 15. At 700 km, the antenna alone saves 6 satellites with its mean gain, and 3 with its lowest gain.
- **800 km has a smaller reserve than 700 km.** With 20 W the numbers are almost the same. With half the power and the lowest gain, 700 km needs 18 satellites and 800 km needs 36.
- **The full Dyad model agrees.** With 700 km and 20 W, the longest outage is 9.4 minutes for 12 satellites with the mean gain, and 9.7 minutes for 15 satellites with the lowest gain.
- **A higher orbit does not help the patch.** It needs 21 satellites with 10 W from 550 to 1000 km.
- **The reserve has a limit.** At 700 km and 20 W, with both links 6 dB weaker: 18 against 24. With 8 dB, the Earth-coverage antenna has no answer.
- **A higher orbit helps the Earth-coverage antenna, until its margin is gone.** With 10 W and a link 3 dB weaker, 800 km has no answer.
- **Rain removes part of the advantage.** At 700 km and 20 W with rain of 10 mm/h: 18 against 20 for the best patch.
- **The patch pattern is an assumption.** Other realistic patches (cos^n, n from 0.5 to 4) need 21 to 24 satellites at 550 km and 10 W.
- The study does not include the cost of 20 W, or the fuel to remove a satellite from a 700 km orbit.
- **At 550 km and 10 W, the choice of antenna is less clear.** The Earth-coverage antenna needs 18 satellites with its mean gain and 20 with its lowest gain. The patch needs 21. With a link 3 dB weaker, the numbers are 20 (mean gain) and 27 (patch). With a link 3 dB stronger, they are 15 and 20.
- **The first patch design is on the limit.** Its longest outage is 9.97 minutes in the search and 10.08 minutes in the full Dyad model.
- **The Earth-coverage antenna has a small margin high above the station.** At 550 km and 10 W, in heavy rain (25 mm/h) and with a link 3 dB weaker, it has no answer. The patch still has an answer, with 36 satellites.

`scripts/explore_tradespace.jl` calculates these values, but not the rain values, which need the rain part in the link.

## The limit of the longest outage

The 10-minute limit is a requirement, not a result. These searches change only the limit, at 700 km and 20 W. The data is the mean of 30 days.

| Permitted outage | Best patch | Earth coverage, mean gain | Earth coverage, lowest gain | Data each day, mean gain | Data each day, lowest gain |
|---|---:|---:|---:|---:|---:|
| 5 min | 24 | 16 | 20 | 423 GB | 404 GB |
| 7 min | 20 | 14 | 20 | 371 GB | 404 GB |
| 10 min | 18 | 12 | 15 | 317 GB | 309 GB |
| 12 min | 15 | 12 | 14 | 317 GB | 289 GB |
| 13 min | 15 | 10 | 12 | 263 GB | 249 GB |
| 18 min | 15 | 8 | 10 | 214 GB | 210 GB |
| 20 min | 12 | 8 | 10 | 214 GB | 210 GB |

- **With 13 minutes, not 10, the mission needs 2 or 3 satellites fewer.** The station then receives 17% to 19% less data. The full Dyad model of three days has a longest outage of 12.6 minutes for 10 satellites with the mean gain and for 12 satellites with the lowest gain.
- **An outage limit is a limit on delay, not on data.** If the data can wait 18 minutes, 8 satellites supply 214 GB each day.
- **The same 12 satellites with the patch antenna supply 125 GB each day, not 316 GB.** This is from the full Dyad model of three days.
- The data is the contact time multiplied by 50 Mbit/s. One station antenna follows one satellite until its contact ends, and then needs 30 seconds to move. The 30 seconds are an assumption, and they change the data of the Earth-coverage designs by less than 1%. Protocol overhead is not included. With contact at all times, the maximum is 540 GB each day.

`scripts/explore_limits.jl` calculates these values.

## A region, and the loss of one satellite

**Why one radio can serve a region.** JPSS-1, Suomi NPP and Aqua transmit their direct broadcast to each station in view. The study assumes the same for the mission: each satellite transmits at 20 W at all times, and each place has the station of the link model.

**Requirement.** At all places from 20° to 50° N: no outage longer than 10 minutes, and not longer than 20 minutes after the loss of one satellite. The two limits and the region are our assumptions.

**Method.** The search is the same as for one station, but the worst place decides. It removes each satellite, one at a time. The last check uses steps of 0.5° in latitude and 30° in longitude, and 10 days. A search with 2.5° steps in latitude alone missed the worst place of one layout. The maximum is 12 planes, and 6 for the station.

| Smallest constellation, 700 km and 20 W | Mean gain | Longest outage: all, one lost | Lowest gain | Longest outage: all, one lost |
|---|---|---|---|---|
| Station in Hawaii | 12 in 2 planes | 9.4, 27.0 min | 15 in 5 planes | 9.6, 25.4 min |
| Station, also after a loss | 16 in 2 planes | 5.3, 17.8 min | 18 in 2 planes | 7.8, 18.6 min |
| Region | 24 in 4 planes | 9.3, 25.5 min | 28 in 7 planes | 9.4, 20.8 min |
| Region, also after a loss | 24 in 6 planes | 9.8, 19.5 min | 28 in 7 planes | 9.3, 19.8 min |

With a maximum of 6 planes, the last row needs 36 satellites with the lowest gain.

**Weaker links.** The same three layouts, with steps of 0.5° in latitude and 5 days. "Worst pass" is a signal 5.1 dB below the model from 5° to 10° elevation, as on one side of one recorded pass:

| Longest outage: all, one lost | Contact from | 24 in 4 planes | 24 in 6 planes | 28 in 7 planes |
|---|---:|---:|---:|---:|
| Mean gain | 6.5° | 9.3, 25.5 min | 10.0, 19.4 min | 7.2, 16.9 min |
| 0.5 dB weaker | 7.0° | 10.0, 26.2 min | 10.5, 20.3 min | 7.5, 17.3 min |
| 1 dB weaker | 7.6° | 10.8, 26.8 min | 11.1, 21.4 min | 7.9, 17.8 min |
| 1.5 dB weaker | 8.2° | 11.7, 28.2 min | 15.6, 29.3 min | 8.3, 18.3 min |
| 2 dB weaker | 8.9° | 12.9, 29.0 min | 15.9, 30.1 min | 8.8, 18.9 min |
| 2.5 dB weaker | 9.6° | 14.5, 30.1 min | 16.2, 31.3 min | 9.3, 19.6 min |
| 3 dB weaker | 10.4° | 30.8, 46.5 min | 16.5, 42.3 min | 9.8, 20.3 min |
| Lowest measured gain | 9.8° | 16.2, 30.6 min | 16.2, 42.1 min | 9.4, 19.8 min |
| Lowest measured gain, 0.2 dB weaker | 10.1° | 17.3, 31.0 min | 16.4, 42.3 min | 9.7, 20.1 min |
| Lowest measured gain, 0.5 dB weaker | 10.5° | 30.9, 47.1 min | 16.6, 42.4 min | 10.0, 20.5 min |
| Worst pass | 10.0° | 16.8, 30.8 min | 16.3, 42.2 min | 9.6, 19.9 min |

- **24 satellites have no reserve.** With 0.5 dB less, neither layout keeps the limits.
- **With the mean gain, 28 satellites in 7 planes keep both limits with a link up to 2.5 dB weaker.** They also keep them with the lowest gain and with the worst pass. With the lowest gain, the inclination must stay between 43.4° and 44.0°. With the mean gain, they also keep the limits from 8° to 53° N.
- **The two reserves do not add.** The 2.5 dB is with the mean gain. With the lowest gain, the 28 satellites have 19.8 min after a loss, and 20.1 min with 0.2 dB less. A measurement of the real antenna and of the signal at low elevation shows if 24, 28 or more satellites are necessary.

**Satellites necessary for each link error.** One search for each error, with the two limits. In the first row, the link is weaker at all elevations. In the second row, only below 10°:

| Link weaker than the model | 0 dB | 0.5 dB | 1 dB | 2 dB | 3 dB | 4 dB | 5 dB | 6 dB |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| At all elevations | 24 | 28 | 28 | 28 | 32 | 35 | 36 | 45 |
| Only below 10° | 24 | – | 28 | 28 | 28 | 28 | 28 | 28 |

With an error only below 10°, contact starts at 10° or lower, so 28 satellites are always sufficient. The worst recorded pass is an error of this type. For the absolute level, the largest measured error is 1.4 dB below the model, which 28 satellites also cover. These are mean values. Short dips of the signal are not included.

**Rain.** With the rain part in the link (constant rain of 10 mm/h, mean gain), contact starts at 12.2°. The 28 satellites then have 17.5 min, and 28.8 min after a loss. The search finds 35 satellites in 7 planes. With the lowest gain and the same rain, it finds 45 satellites in 9 planes. `RainLoss` calculates the rain noise with a station noise of 150 K. This value is not connected to the G/T of `GroundReceiver`, so change the two together.

**Number of planes.** The best layout of 24 satellites with the mean gain, with inclinations in steps of 0.5°:

| Planes | 3 | 4 | 6 | 8 | 12 |
|---|---:|---:|---:|---:|---:|
| All operate | 57.8 min | 10.0 min | 9.8 min | 10.4 min | 9.9 min |
| One lost | 69.9 min | 25.6 min | 19.5 min | 25.0 min | 23.6 min |

**One weak transmitter.** The link model gives the usable elevations of the weak satellite. The other 23 have 20 W:

| Power of the weak satellite | 0 to 3 W | 4 W | 5 W | 10 W | 15 W | 20 W |
|---|---:|---:|---:|---:|---:|---:|
| 6 planes | 19.4 min | 15.8 min | 15.7 min | 14.8 min | 10.3 min | 9.8 min |
| 4 planes | 25.5 min | 25.1 min | 15.5 min | 11.8 min | 10.0 min | 9.3 min |

**After the operator moves the satellites.** The values after a loss are for the time before the other satellites move. If the operator moves the remaining satellites of that plane to equal distances, the longest outage is 13.0 min (24 in 4 planes), 19.3 min (24 in 6 planes) and 17.0 min (28 in 7 planes). Thus, 4 planes are the better layout if this move is fast and the link is as good as the model. The study does not include the time for the move.

**Check with the full Dyad model.** We flew all satellites for three days at the place with the longest outage:

| Layout, gain and place | All operate: search, model | One lost: search, model |
|---|---|---|
| 28 in 7 planes, mean, 40° N, 150° W | 7.2, 7.2 min | 14.5, 14.5 min |
| 28 in 7 planes, mean, 20° N, 150° W | 6.3, 6.4 min | 16.9, 16.9 min |
| 28 in 7 planes, lowest, 37° N, 180° W | 9.3, 9.3 min | 16.2, 16.2 min |
| 28 in 7 planes, lowest, 20° N, 150° W | 8.1, 8.2 min | 19.8, 19.8 min |
| 24 in 6 planes, mean, 29° N, 150° W | 9.8, 9.8 min | 16.4, 16.4 min |
| 24 in 6 planes, mean, 50° N, 165° W | 6.5, 6.5 min | 19.4, 19.3 min |
| 24 in 4 planes, mean, 21° N, 135° W | 9.3, 9.3 min | 22.2, **25.2** min |
| 24 in 4 planes, mean, 30° N, 135° E | 8.0, 8.0 min | 25.5, 25.5 min |

The 3-minute difference comes from one short contact near the lowest usable elevation. The search has the contact and the model does not, and two gaps become one. The search also gives 25.3 minutes if the lowest elevation is 0.1° higher. For 24 satellites in 6 planes, the longest outage of the region increases by only 0.2 minutes with this 0.1°.

**One Dyad model with 24 satellites.** `Constellation` contains the 24 satellites. Its parameters `weak_satellite` and `weak_power` make one of them weak or lost. The `region` tests compare it with the search at the place where a loss is worst, with one lost satellite and with 5 W.

**Not included:** the cost of transmitter power (solar array, battery and heat), the time to move the other satellites or to launch a new one, the cost of more planes, power in eclipse, interference between satellites, and terrain. No flight data checks these numbers.

`scripts/explore_region.jl` and `scripts/check_region.jl` calculate these values.
