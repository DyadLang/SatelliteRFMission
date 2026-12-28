# Running a Dyad radio link model for one satellite.
#
# Each model is compiled once. A new radio value, orbit or station is a `remake` of the
# same problem, so it takes milliseconds.

"A compiled `SatelliteGroundLink`, or any component with the same parameters."
struct CompiledLink
    sys::Any
    prob::Any
end

const _NOTHING_CHANGED = (;)

"""
    compile_link(model = SatelliteGroundLink; overrides = [])

Compile a radio link model. `model` is a Dyad component or an instance of one. This takes
about a minute the first time in a session.
"""
function compile_link(model = SatelliteGroundLink; overrides = [])
    instance = model isa Function ? model(; name = :link) : model
    sys = simplify_model(instance)
    return CompiledLink(sys, ODEProblem(sys, collect(overrides), (0.0, 1.0)))
end

"The value of a top-level parameter of a compiled link, such as `:transmit_power`."
function parameter_value(link::CompiledLink, name::Symbol)
    return Float64(link.prob.ps[getproperty(link.sys, name)])
end

# Numbers are changed through the top-level parameters of the Dyad model.
function _changes(link, changes)
    return [getproperty(link.sys, k) => Float64(v) for (k, v) in pairs(changes)]
end

"""
    fly(link; stop, saveat = 10.0, changes...)

Simulate the Dyad link model for `stop` seconds. `changes` are top-level parameters, such as
`transmit_power = 5`. Returns the time, elevation [deg], margin [dB] and usable signal.
"""
function fly(link::CompiledLink; stop, saveat = 10.0, changes...)
    problem = remake(link.prob; p = _changes(link, changes), tspan = (0.0, Float64(stop)))
    # Short steps, so that the solver does not step over a contact.
    solution = solve(problem, Tsit5(); saveat, dtmax = 30.0)
    SciMLBase.successful_retcode(solution) ||
        error("The simulation stopped early: $(solution.retcode)")
    sys = link.sys
    return (
        t = solution.t,
        elevation_deg = rad2deg.(solution[sys.station.elevation]),
        off_nadir_deg = rad2deg.(solution[sys.station.off_nadir]),
        range_km = solution[sys.station.range] ./ 1.0e3,
        gain_dbi = solution[sys.antenna.gain_dbi],
        cn0 = solution[sys.receiver.cn0],
        margin_db = solution[sys.demodulator.margin],
        usable = solution[sys.recorder.usable] .> 0.5,
        contact_time = solution[sys.recorder.contact_time],
        data_gbit = solution[sys.recorder.data_gbit],
    )
end

"Mean motion with J2, node drift, and Earth rotation [rad/s] for a circular orbit."
function _orbit_rates(altitude_km, inclination_deg)
    a, i = EARTH_RADIUS + 1.0e3altitude_km, deg2rad(inclination_deg)
    # From SatelliteToolbox, so the search uses the same orbit as the Dyad model
    node = SatelliteToolbox.raan_time_derivative(a, 0.0, i; perturbation = :J2)
    argument = SatelliteToolbox.orbital_angular_velocity(a, 0.0, i; perturbation = :J2)
    return (; argument, node, earth = EARTH_RATE)
end

_geocentric_latitude(latitude_deg) = atan(0.99330562000986 * tand(latitude_deg))

"""
    link_curve(link; changes...)

Link margin at each elevation, from one Dyad simulation of a pass straight over the station.
The parts of the model that the user added are included, because the full model runs.
"""
function link_curve(link::CompiledLink; changes...)
    value(name) = Float64(get(changes, name, parameter_value(link, name)))
    altitude, epoch = value(:altitude_km), value(:epoch)
    latitude, longitude = value(:latitude_deg), value(:longitude_deg)
    rate = _orbit_rates(altitude, 90.0).argument
    a = EARTH_RADIUS + 1.0e3altitude
    # Time from the horizon to the zenith
    rise = (acos(EARTH_RADIUS / a) + 0.02) / rate
    node = rad2deg(jd_to_gmst(epoch + rise / 86400)) + longitude
    start = rad2deg(_geocentric_latitude(latitude) - rate * rise)
    pass = fly(
        link; saveat = 0.5, stop = rise, changes...,
        inclination_deg = 90, raan_deg = node, anomaly_deg = start
    )
    up = pass.elevation_deg .>= 0
    return (elevation_deg = pass.elevation_deg[up], margin_db = pass.margin_db[up])
end

"""
    usable_elevations(curve; required_margin_db, min_elevation_deg)

The ranges of elevation [deg] where the margin is high enough, as a vector of (low, high).
"""
function usable_elevations(curve; required_margin_db, min_elevation_deg)
    el, m = curve
    ranges = Tuple{Float64, Float64}[]
    low = nothing
    for k in eachindex(el)
        good = m[k] >= required_margin_db && el[k] >= min_elevation_deg
        if good && low === nothing
            # Straight line between the two samples, for the exact crossing
            low = k == 1 ? el[1] :
                max(min_elevation_deg, _crossing(el, m, k, required_margin_db))
        elseif !good && low !== nothing
            push!(ranges, (low, _crossing(el, m, k, required_margin_db)))
            low = nothing
        end
    end
    low === nothing || push!(ranges, (low, 90.0))
    return ranges
end
function _crossing(el, m, k, level)
    # Without a crossing between the samples, another limit (the lowest elevation) decides
    m[k] != m[k - 1] && (m[k - 1] - level) * (m[k] - level) <= 0 || return el[k - 1]
    return el[k - 1] + (el[k] - el[k - 1]) * (level - m[k - 1]) / (m[k] - m[k - 1])
end
