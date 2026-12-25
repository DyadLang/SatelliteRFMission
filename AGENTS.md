# Instructions for AI agents

This is a Dyad 3.6 project. The main points:

- Edit the `.dyad` files in `dyad/`. Never edit `generated/`: the Dyad compiler writes it.
- After an edit, compile: `JULIAUP_CHANNEL=dyad-3.6.0 dyad compile .`
- Then test the link budgets: `julia +dyad-3.6.0 --project -e 'using Pkg; Pkg.test(test_args = ["budgets"])'`. The published NASA margins must not change when you add a part to the mission link.
- The complete links are in `dyad/system.dyad`. `RadioLinkBase` has all parts except the satellite antenna. A part that you add there is in every link, also in `JPSS1GroundLink`. If the part is for the mission only, set it to have no effect in `JPSS1GroundLink`. For rain, add a top-level parameter `rain_rate` to `RadioLinkBase`, and set `rain_rate = 0` in `JPSS1GroundLink`.
- Signals between the radio parts are levels in dBW. A loss has `signal_in`, `signal_out` and, if necessary, `elevation`. `RainLoss` is an example.
- `path` is a reserved word in Dyad. Do not use it as a name.
- Give each new part a place on the diagram, in the `_links` metadata, and an icon in `assets/`.
- The `mission` and `explorer` tests have fixed answers (21 and 18 satellites). They are expected to fail if you change the mission link.
- Names of top-level parameters of `RadioLinkBase` are used in `src/mission/link.jl` and `src/explorer/explorer.jl`. Change them together.

## Structure

- `dyad/satellite_orbit.jl` is the Julia side of `SatelliteOrbit`. The propagator is an opaque parameter that is built from the other parameters, so `remake` with a new orbit works without a new compile.
- `src/mission/link.jl`: `compile_link`, `fly` (one simulation), `link_curve` (one overhead pass).
- `src/mission/constellation.jl`: `size_mission`, `smallest_constellation` (geometry only), `fly_constellation` (full Dyad model for each satellite).
- `src/mission/validation.jl`: comparison with the NASA passes.
- `src/explorer/`: the page. It has no dependencies. `spec.jl` is included before the generated code.
- `scripts/make_runs.jl` saves the results. `scripts/check_access.py` checks them with SGP4.
