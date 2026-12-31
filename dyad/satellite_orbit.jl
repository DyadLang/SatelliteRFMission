# Julia code for the external component `SatelliteOrbit` (dyad/SatelliteOrbit.dyad) and for
# the table that `JPSS1Antenna` uses.

using ModelingToolkit
using ModelingToolkit: t_nounits as t
using Symbolics
using SymbolicUtils
using SatelliteToolbox
using ForwardDiff: ForwardDiff

"Equatorial radius of the Earth, WGS-84 [m]."
const EARTH_RADIUS = 6_378_137.0

const _J2Propagator = typeof(
    Propagators.init(
        Val(:J2),
        KeplerianElements(2.4610415e6, 6.9e6, 0.0, 0.8, 0.0, 0.0, 0.0)
    )
)

"Speed of the Earth's rotation [rad/s]."
const EARTH_RATE = 2π * 1.00273790935 / 86400

"A satellite that the solver can ask for its position. The last answer is kept."
mutable struct EarthFixedEphemeris
    propagator::_J2Propagator
    epoch::Float64
    last_time::Float64
    last_position::NTuple{3, Float64}
end

function earth_fixed_ephemeris(
        altitude_km, inclination_deg, raan_deg, anomaly_deg, eccentricity, epoch
    )
    orbit = KeplerianElements(
        Float64(epoch), EARTH_RADIUS + 1.0e3 * altitude_km, Float64(eccentricity),
        deg2rad(inclination_deg), deg2rad(mod(raan_deg, 360)), 0.0,
        deg2rad(mod(anomaly_deg, 360))
    )
    return EarthFixedEphemeris(
        Propagators.init(Val(:J2), orbit), Float64(epoch), NaN, (
            NaN, NaN, NaN,
        )
    )
end
@register_symbolic earth_fixed_ephemeris(
    altitude_km::Real, inclination_deg::Real, raan_deg::Real,
    anomaly_deg::Real, eccentricity::Real, epoch::Real
)::EarthFixedEphemeris

function _propagate(eph::EarthFixedEphemeris, time::Float64)
    r, _ = Propagators.propagate!(eph.propagator, time)
    s, c = sincos(jd_to_gmst(eph.epoch + time / 86400))      # the Earth turns to the east
    return (c * r[1] + s * r[2], c * r[2] - s * r[1], r[3])
end

"Position [m] in Earth-fixed axes, `time` seconds after the epoch."
function earth_fixed_position(eph::EarthFixedEphemeris, time::Float64)
    if time != eph.last_time
        eph.last_position = _propagate(eph, time)
        eph.last_time = time
    end
    return eph.last_position
end
function earth_fixed_coordinate(eph::EarthFixedEphemeris, k, time)
    return earth_fixed_position(eph, Float64(time))[Int(k)]
end
# Implicit solvers ask for the derivative with respect to time. The propagator takes only
# plain numbers, so the derivative comes from the positions 0.1 s before and after.
function earth_fixed_coordinate(
        eph::EarthFixedEphemeris, k, time::ForwardDiff.Dual{T}
    ) where {T}
    at = Float64(ForwardDiff.value(time))
    slope = (_propagate(eph, at + 0.1)[Int(k)] - _propagate(eph, at - 0.1)[Int(k)]) / 0.2
    return ForwardDiff.Dual{T}(
        earth_fixed_position(eph, at)[Int(k)], slope *
            ForwardDiff.partials(time)
    )
end
@register_symbolic earth_fixed_coordinate(
    eph::SymbolicUtils.FnType{Tuple, Real}, k::Int, time::Real
)

"The Julia side of the Dyad component `SatelliteOrbit`: three outputs from one ephemeris."
function SatelliteOrbit(;
        name, altitude_km = 550.0, inclination_deg = 45.0, raan_deg = 0.0,
        anomaly_deg = 0.0, eccentricity = 0.0, epoch = 2461041.5
    )
    vars = @variables begin
        x(t), [output = true, description = "Earth-fixed x [m]"]
        y(t), [output = true, description = "Earth-fixed y [m]"]
        z(t), [output = true, description = "Earth-fixed z [m]"]
    end
    pars = @parameters begin
        (altitude_km = altitude_km),
            [description = "Altitude above the equatorial radius [km]"]
        (inclination_deg = inclination_deg), [description = "Inclination [deg]"]
        (raan_deg = raan_deg), [description = "Right ascension of the ascending node [deg]"]
        (anomaly_deg = anomaly_deg), [description = "Angle from the ascending node [deg]"]
        (eccentricity = eccentricity), [description = "Eccentricity"]
        (epoch = epoch), [description = "Start time, Julian date (UTC)"]
    end
    ephemeris = only(@parameters (ephemeris::EarthFixedEphemeris)(..))
    bindings = Dict()
    bindings[ephemeris] = earth_fixed_ephemeris(pars...)
    eqs = [v ~ earth_fixed_coordinate(ephemeris, k, t) for (k, v) in enumerate(vars)]
    return System(eqs, t, collect(vars), [collect(pars); ephemeris]; name, bindings)
end

"Linear table lookup. Outside the table, the end value is used."
function table_value(xs, ys, x)
    x <= first(xs) && return first(ys)
    x >= last(xs) && return last(ys)
    k = searchsortedlast(xs, x)
    return ys[k] + (ys[k + 1] - ys[k]) * (x - xs[k]) / (xs[k + 1] - xs[k])
end

"Read a CSV file with a header line and only numbers. Returns one vector for each column."
function read_columns(file)
    rows = [
        parse.(Float64, split(l, ','))
            for l in Iterators.drop(eachline(file), 1) if !isempty(l)
    ]
    return [getindex.(rows, k) for k in eachindex(first(rows))]
end

include_dependency(joinpath(@__DIR__, "..", "data", "jpss1_antenna_gain.csv"))
const _JPSS1_GAIN = read_columns(joinpath(@__DIR__, "..", "data", "jpss1_antenna_gain.csv"))
"Measured JPSS-1 antenna gain [dBi] at an angle from nadir [deg]."
jpss1_antenna_gain(angle_deg) = table_value(_JPSS1_GAIN[1], _JPSS1_GAIN[2], angle_deg)
@register_symbolic jpss1_antenna_gain(angle_deg::Real)

include_dependency(joinpath(@__DIR__, "..", "data", "jpss1_antenna_min_gain.csv"))
const _JPSS1_LOWEST_GAIN =
    read_columns(joinpath(@__DIR__, "..", "data", "jpss1_antenna_min_gain.csv"))
"Lowest measured gain [dBi] in all directions around the same antenna."
jpss1_lowest_gain(angle_deg) =
    table_value(_JPSS1_LOWEST_GAIN[1], _JPSS1_LOWEST_GAIN[2], angle_deg)
@register_symbolic jpss1_lowest_gain(angle_deg::Real)
