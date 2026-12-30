# What does the 10-minute limit cost? The number of satellites and the data of each day, for
# different limits of the longest outage, at 700 km and 20 W. Run it from the package
# folder:
#   julia +dyad-3.6.0 --project -t 8 scripts/explore_limits.jl OUTPUT_FOLDER
using SatelliteRFMissionDemo
const RFM = SatelliteRFMissionDemo
include("explore_tradespace.jl")

const DESIGN = (; altitude_km = 700.0, transmit_power = 20.0)
const LIMITS = [5:20; 25; 30]

"The usable elevations with the lowest measured gain of the JPSS-1 antenna."
function low_gain_elevations(m)
    low = RFM.antenna_table("jpss1_antenna_min_gain.csv")
    el, h = m.curve.elevation_deg, m.values.altitude_km
    angle = asind.(6378.137 / (6378.137 + h) .* cosd.(el))
    margin = m.curve.margin_db .+ low.(angle) .- RFM.jpss1_antenna_gain.(angle)
    curve = (elevation_deg = el, margin_db = margin)
    return usable_elevations(
        curve; m.values.required_margin_db, m.values.min_elevation_deg
    )
end

"The smallest constellation for each limit. A layout also meets each longer limit."
function sweep(ranges, v)
    best = nothing
    return map(LIMITS) do limit
        most = best === nothing ? 80 : best.satellites
        c = smallest_constellation(
            ranges; v.altitude_km, v.latitude_deg, v.longitude_deg, v.epoch,
            max_outage_min = Float64(limit), max_satellites = most
        ).constellation
        c === nothing || (best = c)
        best
    end
end

function run_limits(out, patch, coverage)
    m = size_mission(coverage; DESIGN...)
    v = m.values
    cases = Any[("mean", m.elevations), ("lowest", low_gain_elevations(m))]
    for n in (0.5, 1, 1.5, 2, 3, 4)
        p = size_mission(patch_link(patch, n); DESIGN...)
        push!(cases, ("patch n=$n", p.elevations))
    end
    return open(joinpath(out, "limits.csv"), "w") do io
        println(
            io, "antenna,limit_min,satellites,planes,phasing,inclination_deg,outage_min,",
            "contact_percent,data_gb_day,data_worst_day_gb,data_no_switch_gb_day"
        )
        for (name, ranges) in cases, (limit, c) in zip(LIMITS, sweep(ranges, v))
            c === nothing && continue
            seen = RFM.geometric_contacts(
                c, ranges; v.latitude_deg, v.longitude_deg, v.epoch
            )
            covered = reduce((a, b) -> a .| b, seen)
            rate = parameter_value(coverage, :data_rate_mbps)
            data = daily_data(seen, 10.0; data_rate_mbps = rate)
            whole = daily_data(seen, 10.0; data_rate_mbps = rate, switch_s = 0)
            row = (
                name, limit, c.satellites, c.planes, c.phasing, c.inclination_deg,
                round(c.longest_outage_min; digits = 2),
                round(100 * sum(covered) / length(covered); digits = 2),
                round(sum(data) / length(data); digits = 1),
                round(minimum(data); digits = 1),
                round(sum(whole) / length(whole); digits = 1),
            )
            println(io, join(row, ","))
        end
    end
end

"The same 12 satellites with each antenna in the full link model, for three days."
function run_data(out, patch, coverage)
    c = size_mission(coverage; DESIGN...).constellation
    return open(joinpath(out, "data_full.csv"), "w") do io
        println(io, "antenna,satellites,data_gb_day,data_no_switch_gb_day,contact_percent")
        for (name, link) in (("patch", patch), ("coverage", coverage))
            f = fly_constellation(link, c; saveat = 5.0, transmit_power = 20.0)
            rate = parameter_value(link, :data_rate_mbps)
            data(s) = daily_data(f.contacts, f.dt; data_rate_mbps = rate, switch_s = s)
            mean(s) = sum(data(s)) / length(data(s))
            share = 100 * sum(f.covered) / length(f.covered)
            values = round.((mean(30), mean(0), share); digits = 2)
            println(io, join((name, c.satellites, values...), ","))
        end
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    out, patch, coverage = mkpath(ARGS[1]), compile_link(SatelliteGroundLink),
        compile_link(SatelliteGroundLinkEarthCoverage)
    run_data(out, patch, coverage)
    run_limits(out, patch, coverage)
end
