# How many satellites does the mission need?
#
# All satellites have the same altitude and radio, so one Dyad pass gives the usable
# elevations for all of them. The search then needs only orbit geometry. `fly_constellation`
# runs the full Dyad model for every satellite of the answer, to check the search.

"A Walker constellation of circular orbits, and its longest time without a usable link."
Base.@kwdef struct WalkerConstellation
    satellites::Int
    planes::Int
    phasing::Int
    inclination_deg::Float64
    altitude_km::Float64
    longest_outage_min::Float64 = NaN
end
function Base.show(io::IO, c::WalkerConstellation)
    return print(
        io, c.satellites, " satellites in ", c.planes,
        c.planes == 1 ? " plane" : " planes",
        " at ", round(c.inclination_deg; digits = 1), "°, ",
        round(Int, c.altitude_km), " km (longest outage ",
        round(c.longest_outage_min; digits = 1), " min)"
    )
end

"Node and position angle [deg] of each satellite, as in the Dyad `Constellation`."
function walker_elements(c::WalkerConstellation)
    each = c.satellites ÷ c.planes
    return vec(
        [
            (
                raan_deg = 360p / c.planes,
                anomaly_deg = 360s / each + 360c.phasing * p / c.satellites,
            )
                for s in 0:(each - 1), p in 0:(c.planes - 1)
        ]
    )
end

"Fixed values of one search: the station, the time grid and the usable elevations."
struct _SearchGrid
    dt::Float64
    steps::Int
    radius::Float64
    up_station::Float64                        # station position along its own vertical [m]
    # Station distance from the Earth's center [m]
    distance_station::Float64
    sines::Vector{Tuple{Float64, Float64}}     # usable ranges of sin(elevation)
    # Local vertical: along the equator, along the pole
    vertical::Tuple{Float64, Float64}
    # Station direction: along the equator, along the pole
    direction::Tuple{Float64, Float64}
end

function _search_grid(; altitude_km, latitude_deg, elevations, dt, days)
    radius = EARTH_RADIUS + 1.0e3altitude_km
    e2 = 0.00669437999014
    n = EARTH_RADIUS / sqrt(1 - e2 * sind(latitude_deg)^2)
    x, z = n * cosd(latitude_deg), n * (1 - e2) * sind(latitude_deg)
    distance = hypot(x, z)
    return _SearchGrid(
        dt, round(Int, 86400days / dt) + 1, radius,
        x * cosd(latitude_deg) + z * sind(latitude_deg), distance,
        [(sind(lo), hi >= 90 ? 1.1 : sind(hi)) for (lo, hi) in elevations],
        (cosd(latitude_deg), sind(latitude_deg)), (x / distance, z / distance)
    )
end

# For one plane, the vertical part of the unit position is cos(u0) C + sin(u0) S, where u0
# is the start angle of a satellite. C and S are the same for all satellites of the plane.
function _plane_vectors!(v, g::_SearchGrid, rates, inclination, node, longitude)
    si, ci = sincos(inclination)
    return @inbounds for k in 1:g.steps
        time = (k - 1) * g.dt
        sΩ, cΩ = sincos(node + (rates.node - rates.earth) * time - longitude)
        su, cu = sincos(rates.argument * time)
        a1, b1 = g.vertical[1] * cΩ, -g.vertical[1] * sΩ * ci + g.vertical[2] * si
        a2, b2 = g.direction[1] * cΩ, -g.direction[1] * sΩ * ci + g.direction[2] * si
        v[k, 1], v[k, 2] = a1 * cu + b1 * su, b1 * cu - a1 * su
        v[k, 3], v[k, 4] = a2 * cu + b2 * su, b2 * cu - a2 * su
    end
end

function _add_contacts!(covered, v, g::_SearchGrid, angle)
    s, c = sincos(angle)
    for (low, high) in g.sines
        @inbounds @simd for k in eachindex(covered)
            up = g.radius * (c * v[k, 1] + s * v[k, 2]) - g.up_station
            distance = sqrt(
                g.radius^2 + g.distance_station^2 -
                    2g.radius * g.distance_station * (c * v[k, 3] + s * v[k, 4])
            )
            covered[k] |= (up >= low * distance) & (up <= high * distance)
        end
    end
    return
end

"""
    longest_outage(covered, dt)

Longest time in minutes between two samples with a usable link. The real outage is never
longer than this value. The start and the end of the simulation count too.
"""
function longest_outage(covered, dt)
    longest, last_good = 0, 0
    for k in eachindex(covered)
        if covered[k]
            k > last_good + 1 && (longest = max(longest, k - last_good))
            last_good = k
        end
    end
    n = length(covered)
    last_good < n && (longest = max(longest, n + 1 - last_good))
    return longest * dt / 60
end

function _outage(c::WalkerConstellation, g::_SearchGrid, node0, longitude)
    rates, each = _orbit_rates(c.altitude_km, c.inclination_deg), c.satellites ÷ c.planes
    covered, v = fill(false, g.steps), Matrix{Float64}(undef, g.steps, 4)
    for p in 0:(c.planes - 1)
        _plane_vectors!(
            v, g, rates, deg2rad(c.inclination_deg), 2π * p / c.planes + node0, longitude
        )
        for s in 0:(each - 1)
            _add_contacts!(covered, v, g, 2π * (s / each + c.phasing * p / c.satellites))
        end
    end
    return longest_outage(covered, g.dt)
end

"""
    smallest_constellation(elevations; altitude_km, max_outage_min, ...)

Try Walker constellations from few to many satellites. Return the first one whose longest
outage is not more than `max_outage_min`, and the smaller ones that miss the limit by less
than `near_min` minutes. A search on a coarse grid can reject a good layout, so each layout
that comes near the limit is searched again with small inclination steps. The answer must
hold for `check_days` days. It is the smallest one found in this search, not a proven
minimum. `elevations` comes from [`usable_elevations`](@ref).
"""
function smallest_constellation(
        elevations; altitude_km, latitude_deg, longitude_deg, epoch, max_outage_min,
        inclinations = _inclinations(latitude_deg),
        min_satellites = 1, max_satellites = 80, max_planes = 6,
        days = 3, check_days = 30, near_min = 0.5
    )
    near = WalkerConstellation[]
    isempty(elevations) && return (; constellation = nothing, near_misses = near)
    grid(dt, days) = _search_grid(; altitude_km, latitude_deg, elevations, dt, days)
    quick, normal, long, exact = grid(60.0, 1), grid(10.0, days), grid(10.0, check_days),
        grid(2.0, check_days)
    node0, longitude = -jd_to_gmst(epoch), deg2rad(longitude_deg)
    layout(n, p, f, i, outage = NaN) = WalkerConstellation(;
        satellites = n, planes = p, phasing = f,
        inclination_deg = i, altitude_km, longest_outage_min = outage
    )
    # The layouts with an outage of not more than `limit`, best first
    function keep(tries, grid, limit)
        found = Vector{Float64}(undef, length(tries))
        Threads.@threads for k in eachindex(tries)
            found[k] = _outage(tries[k], grid, node0, longitude)
        end
        order = filter(k -> found[k] <= limit, sortperm(found))
        return [
            layout(c.satellites, c.planes, c.phasing, c.inclination_deg, found[k])
                for k in order for c in (tries[k],)
        ]
    end
    for n in min_satellites:max_satellites
        tries = [
            layout(n, p, f, i) for i in inclinations
                for p in 1:min(n, max_planes) if n % p == 0 for f in 0:(p - 1)
        ]
        # Samples make an outage look longer, by up to two steps. The first limits allow for
        # that.
        good = keep(keep(tries, quick, max_outage_min + 3), normal, max_outage_min + 1)
        isempty(good) && continue
        # Small inclination steps around the best layouts, then the long check
        fine = unique(
            c -> (c.planes, c.phasing, c.inclination_deg),
            [
                layout(n, c.planes, c.phasing, round(c.inclination_deg + d; digits = 1))
                    for c in first(good, 4) for d in -0.5:0.1:0.5
            ]
        )
        checked = keep(first(keep(fine, normal, max_outage_min + 1), 8), long, Inf)
        isempty(checked) && continue
        best = checked[1]
        # A result close to the limit gets 2 s steps
        if max_outage_min < best.longest_outage_min <= max_outage_min + near_min + 1 / 3
            best = keep(first(checked, 4), exact, Inf)[1]
        end
        best.longest_outage_min <= max_outage_min &&
            return (; constellation = best, near_misses = near)
        best.longest_outage_min <= max_outage_min + near_min && push!(near, best)
    end
    return (; constellation = nothing, near_misses = near)
end

# Lower inclinations keep the satellites near a low-latitude station. Higher ones waste
# time.
function _inclinations(latitude)
    (lo = clamp(5floor(abs(latitude) / 5), 5, 55); collect(range(lo, lo + 35; step = 1.0)))
end

const MISSION_VALUES = (
    :altitude_km, :latitude_deg, :longitude_deg,
    :epoch, :required_margin_db, :min_elevation_deg,
)

"""
    size_mission(link; max_outage_min = 10, max_planes = 6, level_error_db = 0, changes...)

From a radio design to a number of satellites: run one Dyad pass, find the usable
elevations, and search for the smallest constellation with not more than `max_planes` orbit
planes, because each plane usually needs its own launch. `level_error_db` moves the margin
up or down, to see the effect of an uncertain link level.
"""
function size_mission(
        link::CompiledLink; max_outage_min = 10.0, max_planes = 6,
        level_error_db = 0.0, search = (;), changes...
    )
    values = NamedTuple(
        k => Float64(get(changes, k, parameter_value(link, k)))
            for k in MISSION_VALUES
    )
    curve = link_curve(link; changes...)
    ranges = usable_elevations(
        curve; required_margin_db = values.required_margin_db - level_error_db,
        values.min_elevation_deg
    )
    found = smallest_constellation(
        ranges; values.altitude_km, values.latitude_deg, values.longitude_deg,
        values.epoch, max_outage_min, max_planes, search...
    )
    return (;
        curve, elevations = ranges, found.constellation,
        found.near_misses, values, max_outage_min, max_planes,
    )
end

"""
    fly_constellation(link, constellation; days = 3, saveat = 10, changes...)

Run the full Dyad link model for every satellite of a constellation. This checks the fast
search. Returns the contacts of each satellite and the longest outage in minutes.
"""
function fly_constellation(
        link::CompiledLink, c::WalkerConstellation; days = 3, saveat = 10.0, changes...
    )
    contacts = map(walker_elements(c)) do e
        fly(
            link; stop = 86400days, saveat, changes...,
            c.altitude_km, c.inclination_deg, e...
        ).usable
    end
    covered = reduce((a, b) -> a .| b, contacts)
    return (;
        contacts, covered, dt = saveat,
        longest_outage_min = longest_outage(covered, saveat),
    )
end

"""
    daily_data(contacts, dt; data_rate_mbps, switch_s = 30)

Data in GB that one station antenna receives in each full day. `contacts` has one vector of
samples for each satellite, as from [`fly_constellation`](@ref). The antenna follows one
satellite until its contact ends, then moves to the satellite with the longest remaining
contact. It receives no data for `switch_s` seconds after a contact ends. The data rate is
constant, and protocol overhead is not included.
"""
function daily_data(contacts, dt; data_rate_mbps, switch_s = 30.0)
    steps = length(first(contacts))
    # Last sample of the contact that each satellite has at each sample, or 0
    ends = map(contacts) do c
        e = zeros(Int, steps)
        for k in steps:-1:1
            c[k] && (e[k] = k < steps && c[k + 1] ? e[k + 1] : k)
        end
        e
    end
    receives, ready, k = fill(false, steps), 1, 1
    while k <= steps
        last = maximum(e[k] for e in ends)
        if last == 0
            k += 1
            continue
        end
        receives[max(k, ready):last] .= true
        k = last + 1
        ready = k + ceil(Int, switch_s / dt)
    end
    day = round(Int, 86400 / dt)
    return [
        sum(@view receives[(day * (d - 1) + 1):(day * d)]) * dt * data_rate_mbps / 8000
            for d in 1:((steps - 1) ÷ day)
    ]
end

"The contacts of each satellite of a constellation from the fast geometry, as in the search."
function geometric_contacts(
        c::WalkerConstellation, elevations;
        latitude_deg, longitude_deg, epoch, days = 30, dt = 10.0
    )
    g = _search_grid(; c.altitude_km, latitude_deg, elevations, dt, days)
    rates = _orbit_rates(c.altitude_km, c.inclination_deg)
    v = Matrix{Float64}(undef, g.steps, 4)
    return map(walker_elements(c)) do e
        covered = fill(false, g.steps)
        _plane_vectors!(
            v, g, rates, deg2rad(c.inclination_deg),
            deg2rad(e.raan_deg) - jd_to_gmst(epoch), deg2rad(longitude_deg)
        )
        _add_contacts!(covered, v, g, deg2rad(e.anomaly_deg))
        covered
    end
end
