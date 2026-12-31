# SatelliteRFMissionDemo

<!-- story:start sources=136cd0e3abd9 body=4d50af0a33c3 - generated from deck/deck.json; edit that and build the deck again -->
**X-Band Satellite Downlink: Antenna, Orbit and Constellation Trade Study.** Link model compared with NASA data, and constellations for one station and for a region.

## Problem

Earth observation satellites send their data to the ground by radio. A ground station receives data only while a satellite is in view. Thus, a short delay needs many satellites.

Satellites with a narrow antenna pattern (a patch antenna) have short contacts with a ground station. The pattern gives a high gain near nadir, but a low gain near the horizon, where most of the contact time is.

**Requirement:** Proposed: one fixed ground station in Hawaii, in clear sky: no outage longer than 10 minutes, with the smallest number of satellites. Region from 20° to 50° north (part 2): the same limit, and 20 minutes after the loss of one satellite.

## Model

The mission link with a wide antenna pattern, measured on a real satellite. It connects each satellite to one place on the ground.

![Mission link, Earth coverage diagram](media/diagrams/SatelliteGroundLinkEarthCoverage.png)

## Result

**Prediction: 12 to 15 satellites for one station, and 24 to 28 for the region.**

![Time without contact against time](media/readme-result.svg)

| Result | Value |
|---|---|
| One ground station in Hawaii, outage of 10 minutes or less. The best patch needs 18 | 12 to 15 satellites |
| Region, 7 planes, lowest measured gain. After a loss: 19.8 minutes, limit 20 minutes | 28 satellites |
| Weaker link that the 28 satellites permit with the mean gain. With the lowest gain, almost no reserve | 2.5 dB |

The antenna sets the contact time of each satellite, so use the Earth-coverage antenna. For the region, use 28 satellites in 7 planes. They cover each link error that we measured, but not two together. Constant rain of 10 mm/h needs 35. No flight data checks these numbers.

**Limits:** The signal error is 5.1 to 6.0 dB with a patch pattern and 1.6 to 2.8 dB with a constant level. The pattern details are not confirmed. Below 10 degrees elevation, the mean error is up to 5.1 dB. No flight data checks the number of satellites.

**Technical notes:** [`docs/notes.md`](docs/notes.md) discusses the model, the decisions behind it and what we learned.
<!-- story:end -->

## Run it

For a tour first, download the [slides](docs/mission-deck.html) and open them in a browser.

You need Dyad 3.6. In Dyad Studio, open this folder and run the analysis `MissionExplorer`. A page opens in a tab, with the start design. Change the antenna or move a slider, and see the number of satellites. The first run in a session compiles the models and can take a few minutes. After that, an answer takes one or two seconds.

In Julia:

```julia
using SatelliteRFMissionDemo
link = compile_link(SatelliteGroundLinkEarthCoverage)
size_mission(link; altitude_km = 700, transmit_power = 20).constellation   # 12 satellites
size_mission(compile_link(SatelliteGroundLink)).constellation              # the start design, 21 satellites
size_region(link; altitude_km = 700, transmit_power = 20).constellation    # 24 satellites, with no link reserve
```

![The MissionExplorer page with the Earth-coverage antenna at 700 km and 20 W: 12 satellites, sliders for the design, and a map](docs/images/explorer.png)

*The `MissionExplorer` analysis with the selected design.*

Select **Region** at the top of the page for the second part. Click a satellite on the map to remove it, and see the gap that it leaves. Decrease the transmitter power to see a weaker link: 12 W is 2.2 dB less.

![The Region page with 28 satellites in 7 planes, 12 W and one lost satellite: a map of the region, and a plot of the longest time without contact, below the 20-minute limit](docs/images/region.png)

*28 satellites in 7 planes with a weak link and one lost satellite. The longest outage is below the 20-minute limit.*

## Add rain to the link

The library has a `RainLoss` component that is not in the link. To connect it, paste this request into the Dyad Agent:

> In PartialRadioLink, connect a RainLoss component between the atmosphere and the receiver, and connect the station elevation to it. Add a top-level parameter rain_rate with the default 10 for RainLoss. In JPSS1GroundLink, set rain_rate to 0. Compile the library and run MissionExplorer. Then run size_region for the Earth-coverage antenna at 700 km and 20 W.

Any coding agent that can run the Dyad compiler can do this. Then select the Earth-coverage antenna, 700 km and 20 W on the page. The number of satellites changes from 12 to 18. The patch antenna on the page changes from 20 to 21.

The tests of the NASA budgets and passes must pass after this change, because `JPSS1GroundLink` has no rain. The `mission`, `region` and `explorer` tests have fixed answers for clear sky, so expect some of them to fail. The constellations on the Region page are also for clear sky, so the page shows them above the limits.

## What the model leaves out

**No real area and no user terminals.** The first part is for one ground station in Hawaii (21.3° N, 157.9° W). The second part is for all places from 20° to 50° north, with the same 3 m station at each place. The 12 satellites for Hawaii are not valid for another latitude. For another station, change `latitude_deg` and `longitude_deg` and run the search again.

**A small reserve in the worst case.** With the lowest measured antenna gain, the 28 satellites have a longest outage of 19.8 minutes after a loss, and the limit is 20. With 0.2 dB less, the outage is 20.1 minutes. The inclination must stay between 43.4° and 44.0°. With the mean gain, the link can be 2.5 dB weaker than the model.

**No cost for transmitter power.** The model has no solar array, battery or heat. Thus, more power always looks better here, and the study assumes 20 W at all times.

Interference, terrain, multipath, antenna pointing errors, orbit corrections, spare satellites and frequency limits. `RainLoss` includes the loss and the noise from rain. It is a simple estimate with constant rain, and it is not in the default link. The noise effect depends on the noise temperature of the station (150 K is our estimate for a 3 m antenna).

## More detail

- [`docs/link-model.md`](docs/link-model.md): the equation and source of each part, the comparison with twelve recorded passes and with NOAA contact times, the search method and the full trade space
- [`docs/notes.md`](docs/notes.md): what we learned, and next steps
- [`data/README.md`](data/README.md): how each data file was made
- [`ref/README.md`](ref/README.md): copies of the NASA and NOAA documents that we used

## Tests

```bash
julia +dyad-3.6.0 --project -e 'using Pkg; Pkg.test()'
```

Run one group with `Pkg.test(test_args = ["budgets"])`. The groups are `budgets`, `passes`, `contacts`, `mission`, `region` and `explorer`.

## License

Available under the [JuliaHub EULA](https://juliahub.com/legal/eula).
