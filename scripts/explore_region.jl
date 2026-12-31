# The region study: 20° to 50° north at all longitudes, 700 km and 20 W, with the failure of
# one satellite. Writes the results as CSV files. The parts can run at the same time:
#
#   julia +dyad-3.6.0 --threads=8 --project=. scripts/explore_region.jl PART OUTPUT_FOLDER
#
# PART: latitudes, planes, power, moved, level-four_planes, level-six_planes,
# level-seven_planes, inclination, sizes-mean, sizes-lowest, errors-all or errors-low.
using SatelliteRFMissionDemo
const RFM = SatelliteRFMissionDemo
using SatelliteRFMissionDemo: REGION_DESIGN, REGION_FLEETS, lowest_gain_elevations

const EPOCH = 2461041.5
const LIMIT, FAILED_LIMIT = 10.0, 20.0
const DENSE = (;
    latitudes = 20.0:1.0:50.0, longitudes = -180.0:15.0:165.0, dt = 5.0, days = 10,
    epoch = EPOCH,
)

function write_rows(file, header, rows)
    path = joinpath(ARGS[2], file)
    write(path, join([header; [join(r, ",") for r in rows]], "\n"), "\n")
    print(read(path, String))
    return
end

"The outage at each latitude: the fleet for Hawaii and the fleet for the region."
function latitudes(link, elevations)
    grid = (; DENSE..., latitudes = sort([0.0:1.0:55.0; 21.3]))
    outages = [
        region_outage(REGION_FLEETS[k], elevations; grid...)
            for k in (:station, :six_planes, :seven_planes)
    ]
    rows = [
        (
            latitude, (
                round(maximum(x); digits = 3) for r in outages
                    for x in (r.all[k, :], r.failed[k, :, :])
            )...,
        ) for (k, latitude) in enumerate(grid.latitudes)
    ]
    names = join(("$(k)_$(x)_min" for k in ("station", "six", "seven") for x in ("all", "failed")), ",")
    header = "latitude_deg,$names"
    return write_rows("region_latitudes.csv", header, rows)
end

"24 satellites in different numbers of planes: the layout with the shortest outage after a
failure, if one keeps the normal limit."
function planes(link, elevations)
    check = (; DENSE..., longitudes = -180.0:30.0:150.0, dt = 10.0, days = 5)
    rows = map((3, 4, 6, 8, 12)) do p
        tries = [
            WalkerConstellation(;
                satellites = 24, planes = p, phasing = f, inclination_deg = i,
                REGION_DESIGN.altitude_km
            ) for i in 38.0:0.5:52.0 for f in 0:(p - 1)
        ]
        # First a coarse grid and four satellites, then all of them on the dense grid
        score(c; grid...) = begin
            r = region_outage(c, elevations; grid...)
            (max(worst_outage(r) - LIMIT, 0.0), worst_failed_outage(r))
        end
        coarse = (;
            epoch = EPOCH, latitudes = 20.0:5.0:50.0, longitudes = [-157.9, -67.9, 22.1],
            days = 2, dt = 20.0, satellites = 1:4,
        )
        # Samples make an outage up to 0.3 min longer on the coarse grid
        rough = [score(c; coarse...) for c in tries]
        first_ones = sortperm(rough; by = s -> (max(s[1] - 0.4, 0.0), s[2]))[1:5]
        best = argmin(c -> score(c; check...), tries[first_ones])
        r = region_outage(best, elevations; DENSE...)
        (
            p, best.phasing, best.inclination_deg, round(worst_outage(r); digits = 3),
            round(worst_failed_outage(r); digits = 3),
        )
    end
    return write_rows(
        "region_planes.csv", "planes,phasing,inclination_deg,all_min,failed_min", rows
    )
end

"The outage after one transmitter becomes weak, for the power that remains."
function power(link, elevations)
    rows = map((0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 15.0, 20.0)) do p
        weak = p == 0 ? Tuple{Float64, Float64}[] :
            RFM._link_elevations(link; REGION_DESIGN..., transmit_power = p).elevations
        outage(k) = round(
            worst_failed_outage(
                region_outage(
                    REGION_FLEETS[k], elevations; DENSE...,
                    failed_elevations = weak
                )
            ); digits = 3
        )
        from = isempty(weak) ? "" : round(weak[1][1]; digits = 2)
        (p, outage(:six_planes), outage(:four_planes), from, length(weak))
    end
    header = "power_w,six_planes_min,four_planes_min,usable_from_deg,usable_ranges"
    return write_rows("region_power.csv", header, rows)
end

"The smallest fleets: one station or the region, with and without a failure."
function sizes(gain, elevations)
    station = (;
        latitudes = [21.3], longitudes = [-157.9], inclinations = 20.0:1.0:55.0,
        check_days = 30,
    )
    region = (;)
    cases = [
        (name, place, limit, max_planes)
            for (name, place) in (("station", station), ("region", region))
            for limit in (Inf, FAILED_LIMIT) for max_planes in (6, 12)
    ]
    rows = map(cases) do (name, place, limit, max_planes)
        c = smallest_region_constellation(
            elevations; REGION_DESIGN.altitude_km, epoch = EPOCH, max_outage_min = LIMIT,
            max_failed_outage_min = limit, max_planes, place...
        )
        grid = name == "region" ? DENSE :
            (; epoch = EPOCH, place.latitudes, place.longitudes, dt = 5.0, days = 30)
        r = region_outage(c, elevations; grid...)
        (
            gain, name, isfinite(limit) ? "one failure" : "none", max_planes, c.satellites,
            c.planes,
            c.phasing, round(c.inclination_deg; digits = 1),
            round(worst_outage(r); digits = 3), round(worst_failed_outage(r); digits = 3),
        )
    end
    header = "gain,place,failure,max_planes,satellites,planes,phasing,inclination_deg,all_min,failed_min"
    return write_rows("region_sizes_$gain.csv", header, rows)
end

"""
The smallest constellation for each error of the link level, with both limits. The error is at
all elevations (`"all"`) or only below 10 degrees (`"low"`).
"""
function errors(where_, curve)
    rows = map(where_ == "all" ? (0.0:0.5:6.0) : (0.0:1.0:6.0)) do weaker
        loss = where_ == "all" ? weaker : weaker .* (curve.elevation_deg .< 10.0)
        elevations = usable_elevations(
            (; curve.elevation_deg, margin_db = curve.margin_db .- loss);
            required_margin_db = 3.0, min_elevation_deg = 5.0
        )
        c = smallest_region_constellation(
            elevations; REGION_DESIGN.altitude_km, epoch = EPOCH, max_outage_min = LIMIT,
            max_failed_outage_min = FAILED_LIMIT, min_satellites = 20
        )
        r = region_outage(c, elevations; DENSE...)
        (
            where_, weaker, round(elevations[1][1]; digits = 2), c.satellites, c.planes,
            c.phasing, round(c.inclination_deg; digits = 1),
            round(worst_outage(r); digits = 3), round(worst_failed_outage(r); digits = 3),
        )
    end
    header = "error_at,weaker_db,usable_from_deg,satellites,planes,phasing,inclination_deg,all_min,failed_min"
    return write_rows("region_errors_$where_.csv", header, rows)
end

"""
The links of the uncertainty study: a weaker signal at all elevations, the lowest measured
gain, and the worst recorded pass, which is 5.1 dB below the model from 5 to 10 degrees.
"""
function weaker_links(curve)
    usable(margin) = usable_elevations(
        (; curve.elevation_deg, margin_db = margin); required_margin_db = 3.0,
        min_elevation_deg = 5.0
    )
    return [
        [("$(d) dB", d, usable(curve.margin_db .- d)) for d in 0.0:0.5:3.0];
        [("lowest gain", "", lowest_gain_elevations(curve))];
        [
            (
                "lowest gain and $(d) dB weaker", d,
                lowest_gain_elevations(curve; required_margin_db = 3.0 + d),
            ) for d in (0.2, 0.5)
        ];
        [
            (
                "worst pass", "",
                usable(curve.margin_db .- 5.1 .* (curve.elevation_deg .< 10.0)),
            ),
        ]
    ]
end

"The outage of one layout with weaker links."
function level(name, curve)
    grid = (; DENSE..., latitudes = 20.0:0.5:50.0, days = 5)
    rows = map(weaker_links(curve)) do (case, weaker, elevations)
        r = region_outage(REGION_FLEETS[name], elevations; grid...)
        (
            name, case, weaker, round(elevations[1][1]; digits = 2),
            round(worst_outage(r); digits = 3), round(worst_failed_outage(r); digits = 3),
        )
    end
    header = "fleet,link,weaker_db,usable_from_deg,all_min,failed_min"
    return write_rows("region_level_$name.csv", header, rows)
end

"The layout with 28 satellites if the inclination is not exact, with the lowest gain."
function inclination(elevations)
    c = REGION_FLEETS.seven_planes
    rows = map(42.8:0.2:44.4) do i
        moved = WalkerConstellation(;
            c.satellites, c.planes, c.phasing, inclination_deg = i, c.altitude_km
        )
        r = region_outage(moved, elevations; DENSE...)
        (i, round(worst_outage(r); digits = 3), round(worst_failed_outage(r); digits = 3))
    end
    return write_rows("region_inclination.csv", "inclination_deg,all_min,failed_min", rows)
end

"""
After a loss, the operator can move the other satellites of that plane to equal distances.
The longest outage in the region then, for the best start angle of the moved satellites.
"""
function moved(elevations)
    node0 = -RFM.jd_to_gmst(EPOCH)
    grids = [
        RFM._search_grid(;
            REGION_DESIGN.altitude_km, latitude_deg, elevations, dt = 10.0, days = 5
        ) for latitude_deg in DENSE.latitudes
    ]
    rows = map((:four_planes, :six_planes, :seven_planes)) do name
        c = REGION_FLEETS[name]
        each, rates = c.satellites ÷ c.planes, RFM._orbit_rates(c.altitude_km, c.inclination_deg)
        starts = range(0, 2π / (each - 1); length = 13)[1:12]
        places = [(g, deg2rad(o)) for g in grids for o in DENSE.longitudes]
        outages = Matrix{Float64}(undef, length(places), length(starts))
        Threads.@threads :dynamic for at in eachindex(places)
            g, longitude = places[at]
            contacts, _, number = RFM._place_contacts(c, g, g, node0, longitude)
            others = number .- vec(sum(view(contacts, :, 1:each); dims = 2))
            v = Matrix{Float64}(undef, g.steps, 4)
            RFM._plane_vectors!(v, g, rates, deg2rad(c.inclination_deg), node0, longitude)
            for (k, start) in enumerate(starts)
                covered = others .> 0
                for s in 0:(each - 2)
                    RFM._add_contacts!(covered, v, g, start + 2π * s / (each - 1))
                end
                outages[at, k] = longest_outage(covered, g.dt)
            end
        end
        (name, round(minimum(maximum(outages; dims = 1)); digits = 3))
    end
    return write_rows("region_moved.csv", "fleet,moved_min", rows)
end

link = compile_link(SatelliteGroundLinkEarthCoverage)
nominal = RFM._link_elevations(link; REGION_DESIGN...)
part = ARGS[1]
part == "latitudes" && latitudes(link, nominal.elevations)
part == "planes" && planes(link, nominal.elevations)
part == "power" && power(link, nominal.elevations)
part == "moved" && moved(nominal.elevations)
startswith(part, "level-") && level(Symbol(part[7:end]), nominal.curve)
part == "inclination" && inclination(lowest_gain_elevations(nominal.curve))
startswith(part, "errors-") && errors(part[8:end], nominal.curve)
part == "sizes-mean" && sizes("mean", nominal.elevations)
part == "sizes-lowest" && sizes("lowest", lowest_gain_elevations(nominal.curve))
