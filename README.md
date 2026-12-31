# SatelliteRFMissionDemo

<!-- story:start sources=38e637ba2b8e body=8a5672aa1ba1 - generated from deck/deck.json; edit that and build the deck again -->
**X-Band Satellite Downlink: Antenna, Orbit and Constellation Trade Study.** Link model compared with NASA data, and constellation size.

## Problem

Satellites with a narrow antenna pattern (a patch antenna) have short contacts with a ground station. Contact is possible only while the link margin is sufficient. The narrow pattern gives a high gain near nadir, but a low gain near the horizon, where most of the contact time is.

**Requirement:** No outage longer than 10 minutes at one fixed ground station in Hawaii, in clear sky, with the smallest number of satellites.

## Model

The mission link with a wide antenna pattern, measured on a real satellite. It connects each satellite to one fixed station.

![Mission link, Earth coverage diagram](media/diagrams/SatelliteGroundLinkEarthCoverage.png)

## Result

**Prediction: 12 to 15 satellites at 700 km and 20 W, with no outage longer than 10 minutes.**

![Time without contact against time](media/readme-result.svg)

| Result | Value |
|---|---|
| Start design: patch antenna, 550 km, 10 W | 21 satellites |
| Best of six patch patterns, 700 km, 20 W | 18 satellites |
| Earth-coverage antenna, 700 km, 20 W: mean gain to lowest gain | 12 to 15 satellites |

The antenna sets the contact time of each satellite, and thus the size of the constellation. One station antenna receives 317 GB each day from 12 satellites. With a limit of 13 minutes, the mission needs 10 to 12 satellites. No flight data checks these numbers. The result is for clear sky and one fixed station (21.3° N, 157.9° W). Constant rain of 10 mm/h increases 12 to 18.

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
```

![The MissionExplorer page with the Earth-coverage antenna at 700 km and 20 W: 12 satellites, sliders for the design, and a map](docs/images/explorer.png)

*The `MissionExplorer` analysis with the selected design.*

## Add rain to the link

The library has a `RainLoss` component that is not in the link. To connect it, paste this request into the Dyad Agent:

> In PartialRadioLink, connect a RainLoss component between the atmosphere and the receiver. Connect the station elevation to RainLoss. Add a top-level parameter rain_rate with the default 10, and use it in RainLoss. In JPSS1GroundLink, set rain_rate to 0. Compile the library. Run the analysis MissionExplorer.

Any coding agent that can run the Dyad compiler can do this. Then select the Earth-coverage antenna, 700 km and 20 W on the page. The number of satellites changes from 12 to 18. The patch antenna on the page changes from 20 to 21.

The tests of the NASA budgets and passes must pass after this change, because `JPSS1GroundLink` has no rain. The `mission` and `explorer` tests have fixed answers for clear sky, so expect some of them to fail.

## What the model leaves out

**One fixed station.** All results are for one ground station in Hawaii (21.3° N, 157.9° W), and the search selects the orbit inclination for its latitude. The number of satellites is not valid for another station, for many stations or for users at any location on the Earth. To study another station, change `latitude_deg` and `longitude_deg` and run the search again.

Interference, terrain, multipath, antenna pointing errors, orbit corrections, spare satellites, frequency limits, and power limits in eclipse. `RainLoss` includes the loss and the noise from rain. It is a simple estimate with constant rain, and it is not in the default link. The noise effect depends on the noise temperature of the station (150 K is our estimate for a 3 m antenna).

## More detail

- [`docs/link-model.md`](docs/link-model.md): the equation and source of each part, the comparison with twelve recorded passes and with NOAA contact times, the search method and the full trade space
- [`docs/notes.md`](docs/notes.md): what we learned, and next steps
- [`data/README.md`](data/README.md): how each data file was made
- [`ref/README.md`](ref/README.md): copies of the NASA and NOAA documents that we used

## Tests

```bash
julia +dyad-3.6.0 --project -e 'using Pkg; Pkg.test()'
```

Run one group with `Pkg.test(test_args = ["budgets"])`. The groups are `budgets`, `passes`, `contacts`, `mission` and `explorer`.

## License

Available under the [JuliaHub EULA](https://juliahub.com/legal/eula).
