# The full Dyad model of every satellite at the place in the region with the longest outage,
# to check the fast search. One call checks one fleet and one case, so several can run at the
# same time:
#
#   julia +dyad-3.6.0 --project=. scripts/check_region.jl NAME CASE GAIN OUTPUT_FOLDER
#
# NAME: a name in REGION_FLEETS. CASE: all, or failed (the place where the failure of one
# satellite is worst). GAIN: mean, or lowest (the link with `JPSS1LowestGainAntenna`).
using SatelliteRFMissionDemo
const RFM = SatelliteRFMissionDemo
using SatelliteRFMissionDemo: REGION_DESIGN, REGION_FLEETS

name, case, gain, out = ARGS
constellation = REGION_FLEETS[Symbol(name)]
link = compile_link(
    gain == "lowest" ? SatelliteGroundLinkLowestGain : SatelliteGroundLinkEarthCoverage
)
elevations = RFM._link_elevations(link; REGION_DESIGN...).elevations
region = region_outage(
    constellation, elevations; epoch = parameter_value(link, :epoch), days = 3, dt = 5.0,
    latitudes = 20.0:1.0:50.0, longitudes = -180.0:15.0:165.0
)
worst = argmax(case == "all" ? region.all : dropdims(maximum(region.failed; dims = 3); dims = 3))
latitude_deg, longitude_deg = region.latitudes[worst[1]], region.longitudes[worst[2]]
full = fly_constellation(
    link, constellation; saveat = 5.0, days = 3, latitude_deg, longitude_deg,
    REGION_DESIGN...
)
number = reduce(+, full.contacts)
failed = maximum(longest_outage(number .- c .> 0, full.dt) for c in full.contacts)
write(
    joinpath(out, "region_check_$(name)_$(case)_$gain.csv"),
    "fleet,case,gain,latitude_deg,longitude_deg,search_min,full_min,search_failed_min,full_failed_min\n",
    join(
        (
            name, case, gain, latitude_deg, longitude_deg, region.all[worst],
            full.longest_outage_min, maximum(region.failed[worst, :]), failed,
        ), ","
    ), "\n"
)
