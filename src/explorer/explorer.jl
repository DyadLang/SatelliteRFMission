# The Dyad analysis `MissionExplorer`: a page in Dyad Studio, from radio design to
# constellation.
#
# Running the analysis compiles its two radio links once and starts a small web server for
# this computer only. The page (explorer.html) asks it for a new answer each time a slider
# moves. A second page (region.html) shows a region and the failure of one satellite.

using Sockets: Sockets, @ip_str, accept, listenany

_json(x::Bool) = string(x)
_json(x::Integer) = string(x)
_json(x::Real) = isfinite(x) ? string(round(Float64(x); sigdigits = 9)) : "null"
_json(::Nothing) = "null"
_json(x::AbstractString) = '"' * escape_string(x) * '"'
_json(x::Union{AbstractVector, Tuple}) = "[" * join(_json.(x), ",") * "]"
_json(x::NamedTuple) = "{" * join(("\"$k\":$(_json(v))" for (k, v) in pairs(x)), ",") * "}"

"""
    MissionExplorerServer

The two compiled radio links and the server that shows them. `close(server)` stops it.
"""
mutable struct MissionExplorerServer
    const links::Vector{CompiledLink}
    const names::Vector{String}
    const mission::@NamedTuple{max_outage_min::Float64, max_planes::Int}
    const server::Sockets.TCPServer
    const port::Int
    task::Task
    function MissionExplorerServer(links, names, mission, server, port)
        return new(links, names, mission, server, port)
    end
end
Base.isopen(x::MissionExplorerServer) = isopen(x.server)
# Waits for the background task: Julia crashes if it exits while another thread compiles.
function Base.close(x::MissionExplorerServer)
    close(x.server)
    return wait(x.task; throw = false)
end
address(x::MissionExplorerServer) = "http://localhost:$(x.port)"

# Sliders: a mission value, or a parameter of the Dyad model, label, unit, range, step
const EXPLORER_SLIDERS = (
    (
        field = "max_outage_min", label = "Longest outage",
        unit = "min", min = 2, max = 60, step = 1,
    ),
    (
        field = "max_planes", label = "Most orbit planes",
        unit = "", min = 1, max = 16, step = 1,
    ),
    (
        field = "transmit_power", label = "Transmitter power",
        unit = "W", min = 1, max = 40, step = 1,
    ),
    (
        field = "data_rate_mbps", label = "Data rate",
        unit = "Mbit/s", min = 5, max = 150, step = 5,
    ),
    (
        field = "gt_zenith_db", label = "Ground station G/T",
        unit = "dB/K", min = 15, max = 32, step = 0.5,
    ),
    (
        field = "altitude_km", label = "Orbit altitude",
        unit = "km", min = 400, max = 1200, step = 10,
    ),
)

function explorer_setup(x::MissionExplorerServer)
    link = x.links[1]
    value(s) = get(() -> parameter_value(link, Symbol(s.field)), x.mission, Symbol(s.field))
    return (;
        antennas = x.names,
        sliders = [(; s..., value = value(s)) for s in EXPLORER_SLIDERS],
        latitude = parameter_value(link, :latitude_deg),
        longitude = parameter_value(link, :longitude_deg),
        required_margin = parameter_value(link, :required_margin_db),
        epoch_gmst = rem2pi(jd_to_gmst(parameter_value(link, :epoch)), RoundDown),
    )
end

"The link, mission values and parameters in a query such as `link=2&transmit_power=5`."
function _read_query(x::MissionExplorerServer, query)
    which, mission, changes = 1, x.mission, Pair{Symbol, Float64}[]
    for part in split(query, '&'; keepempty = false)
        key, text = split(part, '='; limit = 2)
        if key == "link"
            which = clamp(parse(Int, text), 1, length(x.links))
        else
            slider = only(s for s in EXPLORER_SLIDERS if s.field == key)
            number = clamp(parse(Float64, text), slider.min, slider.max)
            if key == "max_outage_min"
                mission = (; mission..., max_outage_min = number)
            elseif key == "max_planes"
                mission = (; mission..., max_planes = round(Int, number))
            else
                push!(changes, Symbol(key) => number)
            end
        end
    end
    return which, mission, (; changes...)
end

_count(m) = m.constellation === nothing ? nothing : m.constellation.satellites

"The number of satellites, the margin curve, and the orbits that the page draws."
function explorer_answer(x::MissionExplorerServer, query)
    which, mission, changes = _read_query(x, query)
    m = size_mission(x.links[which]; mission..., changes...)
    c = m.constellation
    keep = unique([1:10:length(m.curve.elevation_deg); length(m.curve.elevation_deg)])
    fleet = c === nothing ? nothing :
        begin
            rates = _orbit_rates(c.altitude_km, c.inclination_deg)
            e = walker_elements(c)
            (;
                c.satellites, c.planes, c.phasing, c.inclination_deg,
                c.altitude_km, c.longest_outage_min,
                node = [q.raan_deg for q in e], angle = [q.anomaly_deg for q in e],
                node_rate = rates.node, angle_rate = rates.argument,
                earth_rate = rates.earth,
            )
        end
    return (;
        fleet, elevation = m.curve.elevation_deg[keep], margin = m.curve.margin_db[keep],
        usable = [[a, b] for (a, b) in m.elevations],
        near = [(; q.satellites, q.longest_outage_min) for q in m.near_misses],
    )
end

"The number of satellites if the real link level is 3 dB lower or higher."
function explorer_range(x::MissionExplorerServer, query)
    which, mission, changes = _read_query(x, query)
    return [
        _count(size_mission(x.links[which]; mission..., level_error_db = d, changes...))
            for d in (-3.0, 3.0)
    ]
end

const TRADE_POWERS = (2, 5, 10, 20, 40)
"The number of satellites for five transmitter powers, for both links."
function explorer_trade(x::MissionExplorerServer, query)
    _, mission, changes = _read_query(x, query)
    counts = map(x.links) do link
        # Less power never needs fewer satellites, so each search starts at the last answer
        least = 1
        reverse(
            map(reverse(TRADE_POWERS)) do p
                n = _count(
                    size_mission(
                        link; mission..., changes..., transmit_power = p,
                        search = (; min_satellites = least)
                    )
                )
                least = something(n, 81)
                n
            end
        )
    end
    return (; power = collect(TRADE_POWERS), counts = collect.(counts))
end

# --- The page for a region (region.html) ---

const REGION_FAILED_LIMIT_MIN = 20.0
const REGION_CHECK_DAYS = 3
const REGION_NOTES = (station = ", for one station", seven_planes = ", with link reserve")
# The places on the map, and in the plot below it
const REGION_CELLS = (; latitudes = REGION_LATITUDES, longitudes = -177.5:5.0:177.5)

function region_setup(x::MissionExplorerServer)
    return (;
        antennas = x.names, power = REGION_DESIGN.transmit_power,
        south = first(REGION_LATITUDES), north = last(REGION_LATITUDES),
        latitudes = collect(REGION_CELLS.latitudes),
        longitudes = collect(REGION_CELLS.longitudes),
        fleets = [
            (; c.satellites, c.planes, note = get(REGION_NOTES, k, ""))
                for (k, c) in pairs(REGION_FLEETS)
        ],
        epoch_gmst = rem2pi(jd_to_gmst(parameter_value(x.links[1], :epoch)), RoundDown),
    )
end

"""
The time without contact at the worst place. One value for each 30 s. The places are the ones
of the map and `worst_place`, which has the longest outage. Also the time [s] at which that
outage ends.
"""
function _region_series(c, elevations, failed_elevations, failed, epoch, worst_place)
    dt, days = 30.0, REGION_CHECK_DAYS
    (; latitudes, longitudes) = REGION_CELLS
    places = [[(la, lo) for la in latitudes for lo in longitudes]; worst_place]
    worst = [zeros(round(Int, 86400days / dt) + 1) for _ in places]
    Threads.@threads :dynamic for k in eachindex(places)
        latitude_deg, longitude_deg = places[k]
        grid(e) = _search_grid(; c.altitude_km, latitude_deg, elevations = e, dt, days)
        contacts, reduced, number = _place_contacts(
            c, grid(elevations), grid(failed_elevations), -jd_to_gmst(epoch),
            deg2rad(longitude_deg)
        )
        failed == 0 || (@views number .+= reduced[:, failed] .- contacts[:, failed])
        for j in 2:length(number)
            number[j] > 0 || (worst[k][j] = worst[k][j - 1] + dt / 60)
        end
    end
    return reduce((a, b) -> max.(a, b), worst), dt * (argmax(worst[end]) - 1)
end

"The outage of one constellation in the region, with all satellites or after one failure."
function region_answer(x::MissionExplorerServer, query)
    q = Dict(split(part, '='; limit = 2) for part in split(query, '&'; keepempty = false))
    number(key, low, high, default) =
        clamp(parse(Float64, get(q, key, string(default))), low, high)
    link = x.links[round(Int, number("link", 1, length(x.links), 1))]
    c = REGION_FLEETS[round(Int, number("fleet", 1, length(REGION_FLEETS), 1))]
    failed = round(Int, number("failed", 0, c.satellites, 0))
    design(power) = _link_elevations(link; c.altitude_km, transmit_power = power)
    (; elevations, epoch) = design(number("transmit_power", 1, 40, REGION_DESIGN.transmit_power))
    power = number("failed_power", 0, 40, 0)
    failed_elevations = failed == 0 || power == 0 ? empty(elevations) : design(power).elevations
    r = region_outage(
        c, elevations; epoch, failed_elevations, days = REGION_CHECK_DAYS,
        latitudes = first(REGION_LATITUDES):1.0:last(REGION_LATITUDES),
        satellites = failed == 0 ? (1:0) : (failed:failed)
    )
    outages = failed == 0 ? r.all : r.failed[:, :, 1]
    at = argmax(outages)
    place = (r.latitudes[at[1]], r.longitudes[at[2]])
    rates, e = _orbit_rates(c.altitude_km, c.inclination_deg), walker_elements(c)
    pairs_of(ranges) = [[a, b] for (a, b) in ranges]
    series, ends = _region_series(
        c, elevations, failed_elevations, failed, epoch, place
    )
    return (;
        longest = maximum(outages), latitude = place[1], longitude = place[2],
        limit = failed == 0 ? x.mission.max_outage_min : REGION_FAILED_LIMIT_MIN,
        days = REGION_CHECK_DAYS, usable = pairs_of(elevations),
        failed_usable = pairs_of(failed_elevations),
        series, ends,
        fleet = (;
            c.satellites, c.inclination_deg, c.altitude_km, node = [k.raan_deg for k in e],
            angle = [k.anomaly_deg for k in e], node_rate = rates.node,
            angle_rate = rates.argument, earth_rate = rates.earth,
        ),
    )
end

function _respond(io, status, type, body)
    return write(
        io,
        "HTTP/1.1 $status\r\nContent-Type: $type; charset=utf-8\r\n",
        "Content-Length: $(sizeof(body))\r\n",
        "Cache-Control: no-store\r\nConnection: close\r\n\r\n", body
    )
end

function _serve(x::MissionExplorerServer, io)
    request = split(readline(io))
    # Skip the headers
    while !isempty(readline(io))
    end
    length(request) >= 2 && request[1] == "GET" ||
        return _respond(io, "400 Bad Request", "text/plain", "")
    path, query = [split(request[2], '?'; limit = 2); ""][1:2]
    answers = Dict(
        "/setup" => (x, _) -> explorer_setup(x), "/size" => explorer_answer,
        "/range" => explorer_range, "/trade" => explorer_trade,
        "/region_setup" => (x, _) -> region_setup(x), "/region_answer" => region_answer
    )
    pages = Dict("/" => "explorer.html", "/region" => "region.html")
    return if haskey(pages, path)
        _respond(io, "200 OK", "text/html", read(joinpath(@__DIR__, pages[path])))
    elseif path == "/coastline"
        coastline = read(joinpath(@__DIR__, "coastline.json"))
        _respond(io, "200 OK", "application/json", coastline)
    elseif haskey(answers, path)
        try
            _respond(io, "200 OK", "application/json", _json(answers[path](x, query)))
        catch err
            err isa Base.IOError && rethrow()
            message = first(sprint(showerror, err), 300)
            _respond(io, "400 Bad Request", "text/plain", message)
        end
    else
        _respond(io, "404 Not Found", "text/plain", "")
    end
end

function _answer_forever(x::MissionExplorerServer)
    clients = Set{Sockets.TCPSocket}()
    return @sync begin
        while isopen(x)
            io = try
                accept(x.server)
            catch
                isopen(x) ? rethrow() : break
            end
            push!(clients, io)
            @async try
                _serve(x, io)
            catch err
                err isa Union{Base.IOError, EOFError} ||
                    @error "Mission explorer request failed" exception = err
            finally
                close(io)
                delete!(clients, io)
            end
        end
        foreach(close, collect(clients))      # browsers keep unused connections open
    end
end

"""
    serve_mission_explorer(links; max_outage_min = 10, max_planes = 6, port = 8344)

Serve the page for compiled radio links (see [`compile_link`](@ref)) in the background. Uses
the next free port if `port` is taken.
"""
function serve_mission_explorer(
        links; max_outage_min = 10.0, max_planes = 6, port = 8344,
        names = ["Link $k" for k in eachindex(links)]
    )
    port, server = listenany(ip"127.0.0.1", port)
    x = MissionExplorerServer(
        links, names,
        (; max_outage_min = Float64(max_outage_min), max_planes = Int(max_planes)),
        server, Int(port)
    )
    # Answer once first: this compiles everything, so the page opens ready.
    foreach(k -> explorer_answer(x, "link=$k"), eachindex(links))
    region_answer(x, "link=1&failed=1")
    x.task = errormonitor(Threads.@spawn _answer_forever(x))
    atexit(() -> close(x))
    return x
end

# --- The Dyad analysis ---

struct MissionExplorerSolution <: DyadInterface.AbstractAnalysisSolution
    name::Symbol
    server::MissionExplorerServer
end

# Dyad Studio loads this package again for every run, which would forget a server kept in
# here. So the running one is kept in `Main`, as `rf_mission_explorer_server`.
function _close_previous()
    invokelatest(isdefined, Main, :rf_mission_explorer_server) || return
    return invokelatest(() -> close(Main.rf_mission_explorer_server))
end

function DyadInterface.run_analysis(spec::PartialMissionExplorerAnalysisSpec)
    _close_previous()
    @info "Compiling the radio links. The first run can take a few minutes."
    links = [compile_link(m; spec.overrides) for m in (spec.model, spec.alternative)]
    server = serve_mission_explorer(
        links; spec.max_outage_min, spec.max_planes, spec.port,
        names = [spec.model_name, spec.alternative_name]
    )
    Core.eval(Main, :(global rf_mission_explorer_server = $server))
    _open_pane(server)
    return MissionExplorerSolution(spec.name, server)
end

function DyadInterface.AnalysisSolutionMetadata(::MissionExplorerSolution)
    return DyadInterface.AnalysisSolutionMetadata(
        DyadInterface.ArtifactMetadata[], Symbol[]
    )
end

function Base.show(io::IO, ::MIME"text/plain", sol::MissionExplorerSolution)
    return print(
        io, sol.name,
        isopen(sol.server) ?
            ": open at $(address(sol.server)). `close(solution.server)` stops it." :
            ": stopped"
    )
end

struct _PaneHTML
    text::String
end
function Base.show(
        io::IO, ::MIME"application/vnd.julia-vscode.custompane+html", x::_PaneHTML
    )
    return print(io, x.text)
end

"Show the page in an editor tab if Julia runs in Dyad Studio; otherwise print its address."
function _open_pane(server::MissionExplorerServer)
    tab = MIME(
        "application/vnd.julia-vscode.custompane+html;" *
            "id=rf-mission-explorer;title=\"RF mission explorer\""
    )
    # The editor does not reload a tab given the same page twice, so each run gets its own
    # address.
    page = """
    <!DOCTYPE html>
    <html><body style="margin:0;padding:0;height:100vh;overflow:hidden">
    <iframe src="$(address(server))/?run=$(time_ns())"
      style="border:0;width:100%;height:100%"></iframe>
    </body></html>"""
    return try
        display(tab, _PaneHTML(page))
    catch err
        err isa MethodError || rethrow()
        println("Open $(address(server))")
    end
end
