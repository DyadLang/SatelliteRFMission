# Explore the trade space around the mission in the README, and look for cases where the
# conclusion about the antennas changes. Run it from the package folder:
#   julia +dyad-3.6.0 --project -t 8 scripts/explore_tradespace.jl OUTPUT_FOLDER
using SatelliteRFMissionDemo

"""
    patch_link(link, n)

The patch link with the pattern cos^n. The peak gain follows from `n`, so that each pattern
is possible: an antenna that sends cos^n power to one half of space has a directivity of
2(n+1). The loss of 0.78 dB is the value that gives the 7.0 dBi of the default patch (n =
2).
"""
patch_peak_dbi(n) = 10 * log10(2 * (n + 1)) - 0.78
function patch_link(link, n)
    s = link.sys
    return RFM.CompiledLink(
        s,
        RFM.remake(
            link.prob;
            p = [
                s.antenna.rolloff => Float64(n), s.antenna.peak_gain_dbi =>
                    patch_peak_dbi(n),
            ]
        )
    )
end

function run_tradespace(out, patch, coverage)
    default = (;
        altitude_km = 550, transmit_power = 10, max_planes = 6,
        latitude_deg = 21.3, max_outage_min = 10, level_error_db = 0,
    )
    antennas = [("patch n=2", patch), ("coverage", coverage)]
    others = [("patch n=$n", patch_link(patch, n)) for n in (0.5, 1, 1.5, 3, 4)]
    changes = Any[(;)]
    append!(changes, [(; altitude_km = h) for h in (500, 600, 700, 800, 1000, 1200)])
    append!(changes, [(; transmit_power = p) for p in (5, 20, 40)])
    append!(changes, [(; max_planes = p) for p in (1, 2, 3)])
    append!(changes, [(; latitude_deg = l) for l in (0, 10, 35, 50, 65)])
    append!(changes, [(; max_outage_min = m) for m in (5, 20, 30)])
    # Altitude and power together: a high orbit sees more, but it needs more power
    append!(
        changes,
        [
            (; altitude_km = h, transmit_power = p) for h in (700, 800, 1000, 1200)
                for p in (5, 20, 40)
        ]
    )
    cases = [(a, l, c) for c in changes for (a, l) in antennas]
    append!(cases, [(a, l, (; level_error_db = d)) for (a, l) in antennas for d in (-3, 3)])
    append!(
        cases,
        [
            (a, l, c) for (a, l) in others
                for c in (
                    (;), (; level_error_db = -3), (; level_error_db = 3),
                    (; transmit_power = 20), (; altitude_km = 800),
                )
        ]
    )
    return open(joinpath(out, "tradespace.csv"), "w") do io
        println(
            io,
            "antenna,",
            join(keys(default), ","),
            ",usable_from_deg,usable_to_deg,satellites,planes,",
            "inclination_deg,longest_outage_min"
        )
        for (name, link, c) in cases
            v = merge(default, c)
            m = size_mission(link; v...)
            e, k = m.elevations, m.constellation
            row = Any[
                name, values(v)..., isempty(e) ? "" : round(e[1][1]; digits = 2),
                isempty(e) ? "" : round(e[end][2]; digits = 2),
            ]
            append!(
                row,
                k === nothing ? ["", "", "", ""] :
                    [
                        k.satellites, k.planes, k.inclination_deg,
                        round(k.longest_outage_min; digits = 2),
                    ]
            )
            println(io, join(row, ","))
            flush(io)
        end
    end
end

"""
The number of satellites with the lowest measured gain of the JPSS-1 antenna, not the mean
gain. A change of gain in dB is the same change of margin in dB, so the margin curve only
moves.
"""
function run_min_gain(out, coverage)
    table = joinpath(@__DIR__, "..", "data", "jpss1_antenna_min_gain.csv")
    rows = [
        parse.(Float64, split(l, ","))
            for l in readlines(table)[2:end]
    ]
    angle = first.(rows)
    change = last.(rows) .- RFM.jpss1_antenna_gain.(angle)
    return open(joinpath(out, "tradespace_min_gain.csv"), "w") do io
        println(
            io,
            "altitude_km,transmit_power_w,satellites_mean_gain,",
            "satellites_min_gain,usable_from_min_gain_deg"
        )
        for h in (550, 600, 700, 800), p in (10, 20, 40)

            m = size_mission(coverage; altitude_km = h, transmit_power = p)
            v, el = m.values, m.curve.elevation_deg
            off_nadir = asind.(6378.137 / (6378.137 + h) .* cosd.(el))
            curve = (
                elevation_deg = el,
                margin_db = m.curve.margin_db .+
                    RFM.table_value.(Ref(angle), Ref(change), off_nadir),
            )
            ranges = RFM.usable_elevations(curve; v.required_margin_db, v.min_elevation_deg)
            k = RFM.smallest_constellation(
                ranges; v.altitude_km, v.latitude_deg,
                v.longitude_deg, v.epoch, max_outage_min = 10.0
            ).constellation
            println(
                io,
                join(
                    (
                        h, p, m.constellation.satellites, k === nothing ? "" : k.satellites,
                        isempty(ranges) ? "" : round(ranges[1][1]; digits = 2),
                    ),
                    ","
                )
            )
        end
    end
end

"The number of satellites with two more measured antenna patterns."
function run_other_patterns(out, coverage)
    low, high, aqua = RFM.antenna_table.(
        (
            "jpss1_antenna_min_gain.csv",
            "jpss1_antenna_max_gain.csv", "aqua_antenna_gain.csv",
        )
    )
    return open(joinpath(out, "patterns_other.csv"), "w") do io
        println(io, "altitude_km,transmit_power_w,jpss1_icd_middle,aqua_pattern")
        for (h, p) in ((550, 10), (550, 20), (700, 10), (700, 20), (800, 20))
            m = size_mission(coverage; altitude_km = h, transmit_power = p)
            v, el = m.values, m.curve.elevation_deg
            off_nadir = asind.(6378.137 / (6378.137 + h) .* cosd.(el))
            counts = map((a -> (low(a) + high(a)) / 2, aqua)) do gain
                curve = (
                    elevation_deg = el,
                    margin_db = m.curve.margin_db .+ gain.(off_nadir) .-
                        RFM.jpss1_antenna_gain.(off_nadir),
                )
                ranges = RFM.usable_elevations(
                    curve; v.required_margin_db, v.min_elevation_deg
                )
                k = RFM.smallest_constellation(
                    ranges; v.altitude_km, v.latitude_deg,
                    v.longitude_deg, v.epoch, max_outage_min = 10.0
                ).constellation
                k === nothing ? "" : k.satellites
            end
            println(io, join((h, p, counts...), ","))
        end
    end
end

"Altitude and power together, for the nominal link and for a link that is 3 dB weaker."
function run_grid(out, patch, coverage)
    return open(joinpath(out, "tradespace_grid.csv"), "w") do io
        println(
            io, "antenna,altitude_km,transmit_power_w,level_error_db,",
            "satellites,usable_from_deg"
        )
        for (a, l) in (("patch", patch), ("coverage", coverage)),
                h in (550, 600, 650, 700, 750, 800, 900, 1000), p in (10, 20), d in (-3, 0)
            m = size_mission(l; altitude_km = h, transmit_power = p, level_error_db = d)
            k, e = m.constellation, m.elevations
            println(
                io,
                join(
                    (
                        a, h, p, d, k === nothing ? "" : k.satellites,
                        isempty(e) ? "" : round(e[1][1]; digits = 2),
                    ),
                    ","
                )
            )
        end
    end
end

"All patch patterns at each altitude and power. A fair comparison uses the best one."
function run_patch_shapes(out, patch)
    return open(joinpath(out, "tradespace_patch_shape.csv"), "w") do io
        println(io, "altitude_km,transmit_power_w,pattern_n,satellites")
        for p in (20, 10, 40), h in (700, 550, 600, 800), n in (0.5, 1, 1.5, 2, 3, 4)
            link = patch_link(patch, n)
            k = size_mission(link; altitude_km = h, transmit_power = p).constellation
            println(io, join((h, p, n, k === nothing ? "" : k.satellites), ","))
        end
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    const RFM = SatelliteRFMissionDemo
    out, patch, coverage = mkpath(ARGS[1]), compile_link(SatelliteGroundLink),
        compile_link(SatelliteGroundLinkEarthCoverage)
    run_tradespace(out, patch, coverage)
    run_grid(out, patch, coverage)
    run_min_gain(out, coverage)
    run_other_patterns(out, coverage)
    run_patch_shapes(out, patch)
end
