# SatelliteRFMissionDemo

<!-- story:start sources=e0815a309e71 body=f9e8690257e5 - generated from deck/deck.json; edit that and build the deck again -->
**X-Band Satellite Downlink: Antenna, Orbit and Constellation Trade Study.** Link model compared with NASA data, and constellation size.

## Problem

A satellite sends data to one ground station. Contact is possible only while the link margin is sufficient. A narrow antenna pattern gives a high gain near nadir, but a low gain near the horizon, where most of the contact time is.

`M = EIRP(θ) − L + R`

Link margin M in decibels. EIRP(θ) is the radiated power at the angle θ from nadir. L is the loss in space and air. R contains the receiver terms.

**Significance**

- **Low gain near the horizon shortens each contact.** The outages are then longer, and more satellites are necessary to fill them.
- **A wide pattern decreases the gain near nadir.** The link then needs more transmitter power or a shorter distance.
- **An error in the link margin changes the constellation.** The margin sets the lowest usable elevation. Thus, the link model must agree with measured data.

**Requirement:** No outage longer than 10 minutes at one ground station in Hawaii, in clear sky, with the smallest number of satellites.

## Model and analyses

**Mission link, Earth coverage.** The mission link with a wide antenna pattern, measured on a real satellite. The start design has a patch antenna. All other parts are the same.

![Mission link, Earth coverage diagram](media/diagrams/SatelliteGroundLinkEarthCoverage.png)

**JPSS-1 link.** The reference case, with values from JPSS-1 documents. With other values, the same model represents Suomi NPP and Aqua.

![JPSS-1 link diagram](media/diagrams/JPSS1GroundLink.png)

**Link budget.** The same radio parts at one constant elevation. This model gives the comparison with published link budgets.

![Link budget diagram](media/diagrams/LinkBudget.png)

**Mission link with rain.** One more component adds the loss and the noise from rain.

![Mission link with rain diagram](media/diagrams/SatelliteGroundLinkWithRain.png)

1. **Verification with link budgets:** Four published budgets for two satellites.
2. **Validation with recorded passes:** JPSS-1 first, then Suomi NPP and Aqua. All three have the same type of X-band broadcast link.
3. **Constellation trade study:** Two antenna types, 550 to 800 km, 10 to 20 W, clear sky.
4. **Rain sensitivity:** 700 km and 20 W, with rain of 0 to 25 mm/h.

## Live demonstration

Paste this request into the Dyad Agent:

> In PartialRadioLink, connect a RainLoss component between the atmosphere and the receiver. Connect the station elevation to RainLoss. Add a top-level parameter rain_rate with the default 10, and use it in RainLoss. In JPSS1GroundLink, set rain_rate to 0. Compile the library. Run the analysis MissionExplorer.

**Before.** Clear sky. Contact starts at 7 degrees. Best patch: 18.

**After.** Saved result, edited by hand. Contact starts at 12 degrees. Best patch: 20.

## Verification

Eight high passes agree with an Earth-coverage pattern.

| Result | Value |
|---|---|
| JPSS-1: four high passes | 1.3 to 2.0 dB RMS |
| Suomi NPP and Aqua: four high passes | 1.4 to 2.2 dB RMS |

**Reference:** NASA Goddard recordings, 2011 and 2018.

**Limits:** A patch pattern gives 5.1 to 6.0 dB. A constant level gives 1.7 to 2.8 dB, thus the pattern details are not confirmed. Below 10 degrees elevation, the mean error is up to 5.1 dB. No flight data checks the number of satellites.

## Conclusion

**Prediction: 12 to 15 satellites at 700 km and 20 W, with no outage longer than 10 minutes.**

| Result | Value |
|---|---|
| Start design: patch antenna, 550 km, 10 W | 21 satellites |
| Best of six patch patterns, 700 km, 20 W | 18 satellites |
| Earth-coverage antenna, 700 km, 20 W: mean gain to lowest gain | 12 to 15 satellites |

Three changes together solve the conflict between antenna gain and contact time: antenna, altitude and power. The recorded passes agree with an Earth-coverage pattern, but no flight data checks the number of satellites. The result is for clear sky. In constant rain of 10 mm/h, the mission needs 18 satellites.
<!-- story:end -->

## Start

For a tour first, download the [slides](docs/mission-deck.html) and open them in a browser.

You need Dyad 3.6. In Dyad Studio, open this folder and run the analysis `MissionExplorer`. A page opens in a tab, with the start design. Change the antenna or move a slider, and see the number of satellites. The first run in a session compiles the models and can take a few minutes. After that, an answer takes one or two seconds.

In Julia:

```julia
using SatelliteRFMissionDemo
link = compile_link(SatelliteGroundLinkEarthCoverage)
size_mission(link; altitude_km = 700, transmit_power = 20).constellation   # 12 satellites
size_mission(compile_link(SatelliteGroundLink)).constellation              # the start design, 21 satellites
```

![The MissionExplorer page with the Earth-coverage antenna at 700 km and 20 W: 12 satellites, sliders for the design, and a map](docs/images/explorer.png)

*The `MissionExplorer` analysis with the selected design.*

## After the rain change

The library has a `RainLoss` component that is not in the link. The request in [Live demonstration](#live-demonstration) connects it. Any coding agent that can run the Dyad compiler can do this.

Then select the Earth-coverage antenna, 700 km and 20 W on the page. The number of satellites changes from 12 to 18. The patch antenna on the page changes from 20 to 21.

The tests of the NASA budgets and passes must pass after this change, because `JPSS1GroundLink` has no rain. The `mission` and `explorer` tests have fixed answers for clear sky, so expect some of them to fail.

## How the model was built

**The type of model.** The orbit and the angles are three-dimensional. The radio link is a chain of gains and losses in dB, as a function of time. The antenna gain is a function of one angle, the angle from nadir. The model does not calculate the electromagnetic field. This is the level of detail that the mission analysis needs: the link gives the lowest usable elevation, and that sets the contact time. A detailed 3D antenna model can supply the gain table.

`SatelliteGroundLink` is one radio link, with one part for each line of a link budget:

transmitter → antenna → free space → atmosphere → receiver → demodulator → contact recorder

Each part has one short equation. The values come from public documents, not from the recorded signals:

| Part | Equation or method | Source of the values for the validation |
|---|---|---|
| `SatelliteOrbit` | SatelliteToolbox.jl, two-body orbit with J2 | Published altitude and inclination. The node and the start angle are fitted to the recorded elevation |
| `GroundStation` | Distance and angles from the two positions | Position of NASA Goddard |
| `Transmitter` | 10 log10(power) − circuit loss | Interface document of each satellite |
| `JPSS1Antenna` | Table of gain against the angle from nadir | Measured pattern in the NASA reports. Mean of two cuts |
| `FreeSpacePath` | 20 log10(4π × distance × frequency / c) | Interface document (frequency) |
| `Atmosphere` | Loss straight up / sin(elevation) | The published loss at 5° elevation |
| `GroundReceiver` | Signal + G/T − fixed losses + 228.6 dB | Receiver requirement, or the G/T that NASA measured |
| `Demodulator` | C/N0 − 10 log10(data rate) − required Eb/N0 − implementation loss | Interface document |

The mission link uses the same parts with other values: 8.2 GHz, 50 Mbit/s, 10 W and 550 km. These values, and the patch antenna, are our example. Every satellite of a constellation uses this same model. To try another antenna, replace `PatchAntenna` with `JPSS1Antenna`, or write a part that extends `PartialSatelliteAntenna`.

| Files | Content |
|---|---|
| `dyad/SatelliteOrbit.dyad`, `GroundStation.dyad` | Orbit and ground station |
| `dyad/Transmitter.dyad` to `ContactRecorder.dyad` | One file for each radio part in the table above. `RainLoss.dyad` is extra |
| `dyad/PartialSatelliteAntenna.dyad` | What each antenna has in common. `PatchAntenna` and `JPSS1Antenna` extend it |
| `dyad/PartialRadioLink.dyad` | The complete link without the antenna. The three links extend it |
| `dyad/LinkBudget.dyad`, `Constellation.dyad` | The link at one elevation, and many satellites |
| `dyad/MissionExplorer.dyad`, `SatelliteGroundLinkTransient.dyad` | The analyses |
| `dyad/*Test.dyad` | Published link budgets and tests of each component |
| `src/mission/` | Constellation search and the comparison with measured passes |
| `src/explorer/` | The explorer page |

## How the model was validated

We built the link from JPSS-1 documents, compared it with recorded JPSS-1 passes, and then used the same model for two similar satellites. Suomi NPP has almost the same link. Aqua has a different antenna and a lower orbit. All three have the same type of link as the mission: an X-band broadcast to small ground stations, with an Earth-coverage antenna. We did not tune the radio values to the recordings. The mission has a higher data rate (50 Mbit/s, not 15 Mbit/s), and no recording checks that step.

The reference data are ten passes that NASA Goddard recorded in 2011 and 2018, and four published link budgets. We read the passes from plots in public reports. The steps are:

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
| JPSS-1, 2018-03-11 | 10° | 0.9 | 1.0 | 0.9 | 0.9 | no data |
| Suomi NPP, 2011-11-10 | 9° | 1.2 | 1.5 | 1.2 | 1.2 | no data |

\* Model minus measurement. The first value sets the level at the weakest point of the recording, and the second at the strongest point. For Suomi NPP, the difference between the two points comes from the receiver log, not from the spectrum analyzer.

**What this proves**

- The eight high passes of three satellites agree with an Earth-coverage pattern (1.3 to 2.2 dB) and reject the pattern of a patch antenna (5.1 to 6.0 dB).
- The model is better than a flat line (1.7 to 2.8 dB) in all eight passes, but the difference is small. The data does not confirm the details of the pattern.
- On average, the absolute level is 0.5 to 1.1 dB too low. One pass is up to 4.3 dB too low. This is a rough check: it uses one NASA value for each pass, and the 2.5 dB implementation loss of the published budget.
- The two low passes prove nothing about the antenna, because the angle at the satellite almost does not change.

**What it does not prove**

- Near the horizon, where a contact starts, the error is larger. From 5° to 10° elevation, the mean error on one side of a high pass is from 3.6 dB too low to 5.1 dB too high. With a link level 3 dB lower, 700 km and 20 W need 15 satellites, not 12. With 4 to 6 dB, they need 18.
- The short, deep decreases of the signal are not in the model. At the weakest point of the four JPSS-1 passes of September 2018, the model is 2.9 to 7.6 dB too high. NASA relates some fast changes to multipath.
- No data checks the patch antenna or the number of satellites. The number is a prediction.

**About the antenna pattern.** NASA prints the same pattern plot for Suomi NPP (2011) and for JPSS-1 (2018). The JPSS-1 interface document has a different range near nadir: 1.3 to 2.9 dBi, against −5.5 dBi in the plot. The plot is probably the Suomi NPP antenna. With the middle of the JPSS-1 range, the shape error of the four JPSS-1 passes of September 2018 is 1.2 to 1.8 dB, which is almost the same. The mission result also stays similar: 14 satellites at 700 km and 20 W, and 18 at 550 km and 10 W. With the Aqua pattern, the numbers are 12 and 18.

**Why this data is applicable to the mission.** The mission uses the same Dyad parts and the same frequency band (8.2 GHz against 7.8 and 8.2 GHz). The angles at the satellite are also similar: 0 to 67° at 550 km, and the pattern covers 0 to 68°. A level error changes both antennas by the same amount, so the page shows the result for a level that is 3 dB lower and 3 dB higher.

## How the number of satellites is found

1. The Dyad link flies one pass straight over the station. This gives the margin at each elevation.
2. The elevations with enough margin are the usable ones.
3. A search tries Walker constellations from few to many satellites, with 1 to 6 planes, all phasings, and inclinations in steps of 1°.
4. Layouts near the limit are searched again in steps of 0.1°. The answer must hold for 30 days. The search also reports smaller constellations that miss the limit by less than half a minute.
5. The tests run the full Dyad model for every satellite of the answer. The longest outage is the same as in the search, within the time step.

The result is the smallest constellation found in this search. It is not a proven minimum. The study is for one station: a second station can also decrease the outage.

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

## What the model leaves out

Interference, terrain, multipath, antenna pointing errors, orbit corrections, spare satellites, frequency limits, and power limits in eclipse. `RainLoss` includes the loss and the noise from rain. It is a simple estimate with constant rain, and it is not in the default link. The noise effect depends on the noise temperature of the station (150 K is our estimate for a 3 m antenna).

## Tests

```bash
julia +dyad-3.6.0 --project -e 'using Pkg; Pkg.test()'
```

Run one group with `Pkg.test(test_args = ["budgets"])`. The groups are `budgets`, `passes`, `mission` and `explorer`.

The data sources are in `data/README.md`.

## License

Available under the [JuliaHub EULA](https://juliahub.com/legal/eula).
