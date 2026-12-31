# Checks against public data: twelve recorded passes of three satellites, and the contact
# times that NOAA predicts for one of them.

const JPSS1_PASSES = (
    (date = "2018-09-13", start = 2458375.25, max_elevation_deg = 84),
    (date = "2018-09-18", start = 2458379.5 + 18.1 / 24, max_elevation_deg = 74),
    (date = "2018-09-23", start = 2458384.5 + (6 + 5 / 6) / 24, max_elevation_deg = 85),
    (date = "2018-09-28", start = 2458389.5 + 18.3 / 24, max_elevation_deg = 56),
)

const _DATA = joinpath(@__DIR__, "..", "..", "data")
# Each satellite: the values that differ from `JPSS1GroundLink`, and its antenna table
const _JPSS1 = (satellite = "JPSS-1", changes = (;), antenna = nothing)
# Suomi NPP: 9.1 W and 2.55 dB circuit loss from its interface document (429-03-02-24), 15
# Mbit/s, 1.40 dB of other losses. The station G/T is the only value that `ebn0_db` changes.
const _SNPP = (
    satellite = "Suomi NPP",
    changes = (
        transmit_power = 9.1, circuit_loss_db = 2.55,
        fixed_loss_db = 1.4, data_rate_mbps = 15,
    ),
    antenna = nothing,
)
# Aqua: 25.12 W and 3 dB from its interface document (422-11-19-11), and its own antenna
const _AQUA = (
    satellite = "Aqua",
    changes = (
        altitude_km = 705, inclination_deg = 98.2, frequency_ghz = 8.16,
        transmit_power = 25.12, circuit_loss_db = 3, data_rate_mbps = 15,
    ),
    antenna = "aqua_antenna_gain.csv",
)

# The two passes that Oregon State University recorded. The report does not give the position or
# the G/T of the station, so the position is the one of the university in Corvallis.
const _OREGON = (;
    _SNPP..., weakest = nothing, station = "Oregon State University",
    changes = (; _SNPP.changes..., latitude_deg = 44.56, longitude_deg = -123.28),
)

"""
All twelve recorded passes, ten at NASA Goddard and two at Oregon State University. `weakest` is the absolute signal that NASA gives for seven of them:
Eb/N0 [dB] at the weakest point, its elevation [deg], the difference to the strongest point
in the receiver log [dB] (the reports also give a larger value from a spectrum analyzer for
Suomi NPP), and the measured G/T of the station straight up [dB/K].
"""
const MEASURED_PASSES = (
    (; JPSS1_PASSES[1]..., _JPSS1..., weakest = (8.0, 47.54, 11.3, 24.784)),
    (; JPSS1_PASSES[2]..., _JPSS1..., weakest = (11.5, 68.37, 10.6, 24.784)),
    (; JPSS1_PASSES[3]..., _JPSS1..., weakest = (8.0, 34.32, 11.1, 24.784)),
    (; JPSS1_PASSES[4]..., _JPSS1..., weakest = (6.6, 48.53, 13.1, 24.784)),
    (
        date = "2011-11-22", start = 2455888.238384, max_elevation_deg = 66,
        file = "pass_snpp_2011-11-22.csv", _SNPP..., weakest = (5.0, 34.69, 13.1, 24.56),
    ),
    (
        date = "2011-12-01", start = 2455897.259988, max_elevation_deg = 65,
        file = "pass_snpp_2011-12-01.csv", _SNPP..., weakest = (11.7, 46.49, 12.0, 24.56),
    ),
    (
        date = "2011-12-02", start = 2455898.246984, max_elevation_deg = 85,
        file = "pass_snpp_2011-12-02.csv", _SNPP..., weakest = (8.6, 35.13, 11.0, 24.56),
    ),
    (
        date = "2011-11-26", start = 2455891.806905, max_elevation_deg = 58,
        file = "pass_aqua_2011-11-26.csv", _AQUA..., weakest = nothing,
    ),
    (
        date = "2018-03-11", start = 2458189.174929, max_elevation_deg = 10,
        file = "pass_jpss1_2018-03-11.csv", _JPSS1..., weakest = nothing,
    ),
    (
        date = "2011-11-10", start = 2455875.717889, max_elevation_deg = 9,
        file = "pass_snpp_2011-11-10.csv", _SNPP..., weakest = nothing,
    ),
    (;
        date = "2011-11-27a", start = 2455892.908333, max_elevation_deg = 64,
        file = "pass_oregon_2011-11-27a.csv", _OREGON...,
    ),
    (;
        date = "2011-11-27b", start = 2455893.383333, max_elevation_deg = 67,
        file = "pass_oregon_2011-11-27b.csv", _OREGON...,
    ),
)

"The recorded pass: seconds after `start`, elevation [deg] and signal level [dB]."
function measured_pass(pass)
    file = get(pass, :file, "pass_$(pass.date).csv")
    # The Oregon files have a fourth column, the recorded Eb/N0
    t, elevation_deg, signal_db = read_columns(joinpath(_DATA, file))
    return (; t, elevation_deg, signal_db)
end

"The gain table `file` in the data folder, as a function of the angle from nadir [deg]."
function antenna_table(file)
    angle, gain = read_columns(joinpath(_DATA, file))
    return a -> table_value(angle, gain, a)
end

# Two losses are parameters of a part, not of the complete link
function _parameter(sys, name)
    return name === :circuit_loss_db ? sys.transmitter.circuit_loss_db :
        name === :fixed_loss_db ? sys.receiver.fixed_loss_db : getproperty(sys, name)
end

_mean(x) = sum(x) / length(x)
_rms(x) = sqrt(sum(abs2, x) / length(x))

"""
    compare_pass(link, pass; antenna_gain = nothing)

Fly one measured pass with the Dyad model and compare it with the NASA recording.

The orbit has two unknown values, the node and the start angle. They are fitted to the
recorded elevation only. The signal level is then a prediction, except for one offset,
because the recorded level is not calibrated. The result has the RMS difference over the
full pass. `constant_level_rms_db` is the same for a flat line, a signal that does not
change. An Earth-coverage antenna keeps the received level almost constant, so this is the
hardest simple comparison. `low_elevation_error_db` is the mean difference, model minus
measurement, from 5 to 10 degrees elevation, while the satellite rises and while it sets.

`antenna_gain`, a function of the angle from nadir [deg], replaces the gain of the antenna
in the link. All parts of the link add in dB, so this is the same as a link with that
antenna.

`level_error_db` compares absolute levels, for passes where NASA gives Eb/N0 at the weakest
point. That value sets the level of the recording. The result is the mean difference, model
minus measurement, above 20 degrees elevation. The first value uses the weakest point of the
recording, and the second uses the strongest point. The model includes the implementation
loss of the link.
"""
function compare_pass(
        link::CompiledLink,
        pass;
        antenna_gain = get(pass, :antenna, nothing) === nothing ? nothing :
            antenna_table(pass.antenna)
    )
    data = measured_pass(pass)
    changes = get(pass, :changes, (;))
    if !isempty(changes)
        link = CompiledLink(
            link.sys,
            remake(
                link.prob; p = [
                    _parameter(link.sys, k) => Float64(v)
                        for (k, v) in pairs(changes)
                ]
            )
        )
    end
    peak = argmax(data.elevation_deg)
    stop = last(data.t) + 10
    value(k) = parameter_value(link, k)
    elevation(x) = begin
        s = fly(
            link; stop, saveat = 2.0, epoch = pass.start,
            raan_deg = x[1], anomaly_deg = x[2]
        )
        table_value.(Ref(s.t), Ref(s.elevation_deg), data.t)
    end
    # First guesses: the satellite is over the station latitude at the peak, going north or
    # south, and passes east or west of the station
    rate = rad2deg(_orbit_rates(value(:altitude_km), value(:inclination_deg)).argument)
    lat, inc = deg2rad(value(:latitude_deg)), deg2rad(value(:inclination_deg))
    up = rad2deg(asin(sin(lat) / sin(inc)))
    station = rad2deg(jd_to_gmst(pass.start + data.t[peak] / 86400)) + value(:longitude_deg)
    fits = map(
        [
            (going, side) for going in (:north, :south)
                for side in (-1.0, 1.0) .* (maximum(data.elevation_deg) < 15 ? 22 : 5)
        ]
    ) do (
                going, side,
            )
        u = going === :north ? up : 180 - up
        along = atand(cos(inc) * sind(u), cosd(u))
        _least_squares(
            elevation, data.elevation_deg, [
                station + side - along, u - rate * data.t[peak],
            ]
        )
    end
    x, elevation_rms = argmin(last, fits)
    s = fly(
        link; stop, saveat = 1.0, epoch = pass.start, raan_deg = x[1], anomaly_deg = x[2]
    )
    gain = antenna_gain === nothing ? s.gain_dbi : antenna_gain.(s.off_nadir_deg)
    model = table_value.(Ref(s.t), Ref(s.cn0 .- s.gain_dbi .+ gain), data.t)
    offset = _mean(data.signal_db .- model)
    constant = table_value.(Ref(s.t), Ref(s.cn0 .- s.gain_dbi), data.t)
    no_pattern = data.signal_db .- constant
    level = get(pass, :weakest, nothing) === nothing ? nothing :
        _level_error(
            data,
            model .- 10 * log10(1.0e6 * value(:data_rate_mbps)) .-
            link.prob.ps[link.sys.demodulator.implementation_loss_db] .-
            value(:gt_zenith_db),
            pass.weakest
        )
    low(range) = (
        k = [i for i in range if 5 <= data.elevation_deg[i] < 10];
        isempty(k) ? NaN : _mean((model .+ offset .- data.signal_db)[k])
    )
    return (;
        pass.date, level_error_db = level,
        low_elevation_error_db = (low(1:(peak - 1)), low(peak:length(data.t))),
        constant_level_rms_db = _rms(data.signal_db .- _mean(data.signal_db)),
        raan_deg = mod(x[1], 360), anomaly_deg = mod(x[2], 360), data.t,
        data.elevation_deg, data.signal_db, model_elevation_deg = elevation(x),
        model_db = model .+ offset, offset_db = offset, elevation_rms_deg = elevation_rms,
        rms_db = _rms(data.signal_db .- model .- offset),
        constant_gain_rms_db = _rms(no_pattern .- _mean(no_pattern)),
    )
end

# The orbit of NOAA-20 (JPSS-1) in the public element set of 17 December 2026, 00:00 UTC
# (catalog number 43013): angles [deg] and revolutions in one day
const _NOAA20_ORBIT = (
    epoch = 2461391.5, inclination = 98.7396, node = 288.8245, perigee = 100.8652,
    mean_anomaly = 352.2157, revolutions = 14.19555429,
)
const _SVALBARD = (latitude_deg = 78.23, longitude_deg = 15.4)

# The altitude [km] of the circular orbit with the published period. The published mean motion
# contains a J2 term, which the propagator adds again.
function _circular_altitude(orbit)
    μ, J2 = 3.986004418e14, 1.08262668e-3
    n = orbit.revolutions * 2π / 86400
    a = cbrt(μ / n^2)
    for _ in 1:20
        j2 = 0.75J2 * (EARTH_RADIUS / a)^2 * (3cosd(orbit.inclination)^2 - 1)
        a = cbrt(μ / n^2 * (1 + j2)^2)
    end
    return (a - EARTH_RADIUS) / 1.0e3
end

"""
    compare_contacts(link; days = 24)

Compare the contact times of the model with the times that NOAA predicts for NOAA-20 (JPSS-1)
and its station in Svalbard. The model starts from the published orbit, and nothing is fitted.

NOAA gives two windows for each contact. They agree with an elevation of 0 and 5 degrees. For
each window, the result has `day`, `level_deg`, the start and stop of the model minus those of
NOAA [s], and both durations [s]. `extra` is the number of contacts that only the model has.
"""
function compare_contacts(link::CompiledLink; days = 24)
    columns = read_columns(joinpath(_DATA, "noaa20_svalbard_contacts.csv"))
    keep = findall(<(86400 * days), columns[2])
    rise, set, start, stop = getindex.(columns, Ref(keep))
    orbit = _NOAA20_ORBIT
    s = fly(
        link; stop = last(set) + 600, saveat = 5.0, orbit.epoch,
        altitude_km = _circular_altitude(orbit), inclination_deg = orbit.inclination,
        raan_deg = orbit.node, anomaly_deg = mod(orbit.perigee + orbit.mean_anomaly, 360),
        _SVALBARD...
    )
    rows, extra = NamedTuple[], 0
    for (level, from, to) in ((0.0, rise, set), (5.0, start, stop))
        above = s.elevation_deg .>= level
        edges = findall(!=(0), diff(Int.(above)))
        time(k) = s.t[k] + (s.t[k + 1] - s.t[k]) * (level - s.elevation_deg[k]) /
            (s.elevation_deg[k + 1] - s.elevation_deg[k])
        up, down = time.(filter(k -> !above[k], edges)), time.(filter(k -> above[k], edges))
        extra += count(t -> first(from) - 300 < t < last(to) + 300, up) - length(from)
        for (a, b) in zip(from, to)
            u, d = up[argmin(abs.(up .- a))], down[argmin(abs.(down .- b))]
            push!(
                rows, (;
                    day = a / 86400, level_deg = level, start_error_s = u - a,
                    stop_error_s = d - b, noaa_s = b - a, model_s = d - u,
                )
            )
        end
    end
    return (; rows, extra)
end

function _level_error(data, model_without_station, (ebn0, elevation, range, station_gt))
    near = findall(e -> abs(e - elevation) < 3, data.elevation_deg)
    high = data.elevation_deg .> 20
    difference = _mean((model_without_station .+ station_gt .- data.signal_db)[high])
    return (
        difference - (ebn0 - minimum(data.signal_db[near])),
        difference - (ebn0 + range - maximum(data.signal_db)),
    )
end

# Least squares in two values: Gauss-Newton with a shorter step when the fit gets worse.
function _least_squares(f, target, x; steps = 25)
    y = f(x)
    best = _rms(y .- target)
    for _ in 1:steps
        a, b = ((f(x .+ d) .- y) ./ 0.01 for d in ([0.01, 0.0], [0.0, 0.01]))
        r = target .- y
        aa, bb, ab, ar, br = sum(abs2, a), sum(abs2, b), sum(a .* b), sum(a .* r),
            sum(b .* r)
        change = [bb * ar - ab * br, aa * br - ab * ar] ./ (aa * bb - ab^2)
        scale = min(1.0, 5 / maximum(abs, change))
        while scale > 1.0e-3
            new = f(x .+ scale .* change)
            _rms(new .- target) < best && break
            scale /= 2
        end
        scale > 1.0e-3 || break
        x = x .+ scale .* change
        y = f(x)
        gain = best - _rms(y .- target)
        best -= gain
        gain < 1.0e-6 && break
    end
    return x, best
end
