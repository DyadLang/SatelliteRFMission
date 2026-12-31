# How many satellites does a region need, also when one satellite fails?
#
# Direct broadcast satellites send to every station that sees them, so one radio serves all
# places. The place with the longest outage decides the number of satellites. The search
# uses only geometry, as in constellation.jl. The full Dyad model checks the answer.

"The region of the study: 20° to 50° north, at all longitudes."
const REGION_LATITUDES = 20.0:2.5:50.0
_longitudes(n) = range(-180.0; step = 360 / n, length = n)

"The radio design of the region study: the selected design for one station."
const REGION_DESIGN = (; altitude_km = 700.0, transmit_power = 20.0)

function _region_fleet(satellites, planes, phasing, inclination_deg)
    return WalkerConstellation(;
        satellites, planes, phasing, inclination_deg, REGION_DESIGN.altitude_km
    )
end

"""
The constellations of the region study, from the searches in `scripts/explore_region.jl`.
With the mean gain of the antenna, 24 satellites are the smallest number: `four_planes` keeps
the normal limit, and `six_planes` also the limit after a loss. `seven_planes` keeps both
limits with the lowest measured gain too. `station` is the one for Hawaii.
"""
const REGION_FLEETS = (
    six_planes = _region_fleet(24, 6, 1, 44.2),
    four_planes = _region_fleet(24, 4, 1, 41.4),
    seven_planes = _region_fleet(28, 7, 2, 43.6),
    station = _region_fleet(12, 2, 0, 35.5),
)

"Outages [min] of a constellation in a region. See [`region_outage`](@ref)."
struct RegionOutage
    latitudes::Vector{Float64}
    longitudes::Vector{Float64}
    all::Matrix{Float64}                 # latitude, longitude
    failed::Array{Float64, 3}            # latitude, longitude, satellite that fails
end
"Longest outage at any place, with every satellite [min]."
worst_outage(r::RegionOutage) = maximum(r.all)
"Longest outage at any place, after the failure of any one satellite [min]."
worst_failed_outage(r::RegionOutage) = maximum(r.failed)
function Base.show(io::IO, r::RegionOutage)
    return print(
        io, "longest outage ", round(worst_outage(r); digits = 1),
        " min with all satellites, ", round(worst_failed_outage(r); digits = 1),
        " min after one failure"
    )
end

# The contacts at one place, for each time and satellite: with a satellite that operates
# correctly, and with one that has only the elevations of `weak`
function _place_contacts(c, strong::_SearchGrid, weak::_SearchGrid, node0, longitude)
    rates, each = _orbit_rates(c.altitude_km, c.inclination_deg), c.satellites ÷ c.planes
    v = Matrix{Float64}(undef, strong.steps, 4)
    contacts, reduced = [fill(false, strong.steps, c.satellites) for _ in 1:2]
    for p in 0:(c.planes - 1)
        _plane_vectors!(
            v, strong, rates, deg2rad(c.inclination_deg), 2π * p / c.planes + node0,
            longitude
        )
        for s in 0:(each - 1)
            angle = 2π * (s / each + c.phasing * p / c.satellites)
            _add_contacts!(view(contacts, :, p * each + s + 1), v, strong, angle)
            _add_contacts!(view(reduced, :, p * each + s + 1), v, weak, angle)
        end
    end
    return contacts, reduced, vec(sum(contacts; dims = 2))
end

# At one place: the outage with all satellites, and with each one of `satellites` failed
function _place_outages(c, strong, weak, node0, longitude, satellites)
    contacts, reduced, number = _place_contacts(c, strong, weak, node0, longitude)
    failed = map(satellites) do k
        @views longest_outage(number .- contacts[:, k] .+ reduced[:, k] .> 0, strong.dt)
    end
    return longest_outage(number .> 0, strong.dt), failed
end

"""
    region_outage(c, elevations; failed_elevations = [], latitudes, longitudes, days = 10, ...)

Longest outage of the constellation `c` at each place of a region, with all satellites and
after the failure of one satellite. `elevations` are the usable elevations of a satellite
that operates correctly, from [`usable_elevations`](@ref). `failed_elevations` are the ones
of the satellite that fails: none if it is lost, or a smaller range if its transmitter is
weak. `satellites` selects the ones that can fail, one at a time.
"""
function region_outage(
        c::WalkerConstellation, elevations;
        epoch, failed_elevations = Tuple{Float64, Float64}[],
        latitudes = REGION_LATITUDES, longitudes = _longitudes(8), days = 10, dt = 10.0,
        satellites = 1:c.satellites
    )
    node0 = -jd_to_gmst(epoch)
    grids = map(latitudes) do latitude_deg
        grid(e) = _search_grid(; c.altitude_km, latitude_deg, elevations = e, dt, days)
        (grid(elevations), grid(failed_elevations))
    end
    all = Matrix{Float64}(undef, length(latitudes), length(longitudes))
    failed = Array{Float64}(undef, size(all)..., length(satellites))
    Threads.@threads :dynamic for at in CartesianIndices(all)
        all[at], failed[at, :] = _place_outages(
            c, grids[at[1]]..., node0, deg2rad(longitudes[at[2]]), satellites
        )
    end
    return RegionOutage(collect(latitudes), collect(longitudes), all, failed)
end

"""
    smallest_region_constellation(elevations; altitude_km, epoch, max_outage_min, max_failed_outage_min, ...)

The first Walker constellation, from few to many satellites, with an outage of not more than
`max_outage_min` at every place and not more than `max_failed_outage_min` after the loss of any
one satellite. For equal numbers of satellites, it is the one with the most reserve. It is
the smallest one found in this search, not a proven minimum. Use
`max_failed_outage_min = Inf` to ignore failures.
"""
function smallest_region_constellation(
        elevations; altitude_km, epoch, max_outage_min, max_failed_outage_min,
        latitudes = REGION_LATITUDES, longitudes = _longitudes(12),
        inclinations = 30.0:1.0:75.0, min_satellites = 1, max_satellites = 60, max_planes = 12,
        check_days = 10
    )
    isempty(elevations) && return nothing
    limits = (max_outage_min, max_failed_outage_min)
    # The layouts that miss no limit by more than `allow` minutes, most reserve first
    function keep(tries, allow, number; failures, grid...)
        outages = map(tries) do c
            satellites = 1:min(isfinite(max_failed_outage_min) ? failures : 0, c.satellites)
            r = region_outage(c, elevations; epoch, satellites, grid...)
            (worst_outage(r), maximum(r.failed; init = 0.0))
        end
        good = filter(k -> all(outages[k] .<= limits .+ allow), eachindex(tries))
        sort!(good; by = k -> maximum(outages[k] ./ limits))
        return [
            WalkerConstellation(
                c.satellites, c.planes, c.phasing, c.inclination_deg, c.altitude_km, o
            ) for k in first(good, number) for (c, o) in ((tries[k], outages[k][1]),)
        ]
    end
    edges = unique([first(latitudes), last(latitudes)])
    for n in min_satellites:max_satellites
        layout(p, f, i) = WalkerConstellation(;
            satellites = n, planes = p, phasing = f, inclination_deg = i, altitude_km
        )
        tries = [
            layout(p, f, i) for i in inclinations for p in 1:min(n, max_planes) if n % p == 0
                for f in 0:(p - 1)
        ]
        # The edges of the region reject most layouts. Samples make an outage look longer, by
        # up to two steps, so the first limits allow for that.
        quick = (; latitudes = edges, longitudes = longitudes[1:1], days = 1, dt = 60.0)
        normal = (; latitudes, longitudes = longitudes[1:3:end], days = 3, dt = 20.0)
        # The worst place can be between the places of the search, so the check has more
        exact = (;
            latitudes = first(latitudes):0.5:last(latitudes), longitudes, days = check_days,
            dt = 10.0,
        )
        tries = keep(tries, 3, 60; failures = 2, quick...)
        tries = keep(tries, 1, 6; failures = 4, normal...)
        # Small inclination steps around the best layouts, then the long check
        tries = unique(
            c -> (c.planes, c.phasing, c.inclination_deg),
            [
                layout(c.planes, c.phasing, c.inclination_deg + d) for c in tries
                    for d in -0.6:0.2:0.6
            ]
        )
        tries = keep(tries, 0.7, 4; failures = 4, normal...)
        tries = keep(tries, 0, 1; failures = n, exact...)
        isempty(tries) || return only(tries)
    end
    return nothing
end

"""
    size_region(link; max_outage_min = 10, max_failed_outage_min = 20, max_planes = 12, changes...)

From a radio design to the number of satellites for a region: run one Dyad pass, find the
usable elevations, and search for the smallest constellation that keeps both limits. The
default region is 20° to 50° north, at all longitudes. Each place has the ground station of
the Dyad model.
"""
function size_region(
        link::CompiledLink; max_outage_min = 10.0, max_failed_outage_min = 20.0,
        max_planes = 12, level_error_db = 0.0, search = (;), changes...
    )
    (; curve, elevations, altitude_km, epoch) = _link_elevations(link; level_error_db, changes...)
    constellation = smallest_region_constellation(
        elevations; altitude_km, epoch, max_outage_min, max_failed_outage_min, max_planes,
        search...
    )
    return (; curve, elevations, constellation, epoch)
end

"""
The usable elevations with the lowest measured gain of the JPSS-1 antenna, not the mean. A
change of gain in dB is the same change of margin, so the curve of the mean gain only moves.
The simulation of `SatelliteGroundLinkLowestGain` agrees within 0.05 degrees.
"""
function lowest_gain_elevations(
        mean_curve; altitude_km = REGION_DESIGN.altitude_km, required_margin_db = 3.0,
        min_elevation_deg = 5.0
    )
    low = antenna_table("jpss1_antenna_min_gain.csv")
    ratio = EARTH_RADIUS / (EARTH_RADIUS + 1.0e3altitude_km)
    angle = asind.(ratio .* cosd.(mean_curve.elevation_deg))
    margin_db = mean_curve.margin_db .+ low.(angle) .- jpss1_antenna_gain.(angle)
    return usable_elevations(
        (; mean_curve.elevation_deg, margin_db); required_margin_db, min_elevation_deg
    )
end

"The margin curve and the usable elevations of one radio design."
function _link_elevations(link::CompiledLink; level_error_db = 0.0, changes...)
    value(k) = Float64(get(changes, k, parameter_value(link, k)))
    curve = link_curve(link; changes...)
    elevations = usable_elevations(
        curve; required_margin_db = value(:required_margin_db) - level_error_db,
        min_elevation_deg = value(:min_elevation_deg)
    )
    return (; curve, elevations, altitude_km = value(:altitude_km), epoch = value(:epoch))
end
