# The Dyad analysis `MissionExplorer`: a page in Dyad Studio, from radio design to constellation.
#
# Running the analysis compiles its two radio links once and starts a small web server for this
# computer only. The page (explorer.html) asks it for a new answer each time a slider moves.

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
    MissionExplorerServer(links, names, mission, server, port) = new(links, names, mission, server, port)
end
Base.isopen(x::MissionExplorerServer) = isopen(x.server)
# Waits for the background task: Julia crashes if it exits while another thread compiles.
function Base.close(x::MissionExplorerServer)
    close(x.server)
    wait(x.task; throw = false)
end
address(x::MissionExplorerServer) = "http://localhost:$(x.port)"

# Sliders: a mission value, or a parameter of the Dyad model, label, unit, range, step
const EXPLORER_SLIDERS = (
    (field = "max_outage_min", label = "Longest outage", unit = "min", min = 2, max = 60, step = 1),
    (field = "max_planes", label = "Most orbit planes", unit = "", min = 1, max = 16, step = 1),
    (field = "transmit_power", label = "Transmitter power", unit = "W", min = 1, max = 40, step = 1),
    (field = "data_rate_mbps", label = "Data rate", unit = "Mbit/s", min = 5, max = 150, step = 5),
    (field = "gt_zenith_db", label = "Ground station G/T", unit = "dB/K", min = 15, max = 32, step = 0.5),
    (field = "altitude_km", label = "Orbit altitude", unit = "km", min = 400, max = 1200, step = 10),
)

function explorer_setup(x::MissionExplorerServer)
    value(s) = get(() -> parameter_value(x.links[1], Symbol(s.field)), x.mission, Symbol(s.field))
    link = x.links[1]
    (; antennas = x.names, sliders = [(; s..., value = value(s)) for s in EXPLORER_SLIDERS],
        latitude = parameter_value(link, :latitude_deg), longitude = parameter_value(link, :longitude_deg),
        required_margin = parameter_value(link, :required_margin_db),
        epoch_gmst = rem2pi(jd_to_gmst(parameter_value(link, :epoch)), RoundDown))
end

"Which link, the mission values and the changed parameters, from a query such as `link=2&transmit_power=5`."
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
    which, mission, (; changes...)
end

_count(m) = m.constellation === nothing ? nothing : m.constellation.satellites

"The number of satellites, the margin curve, and what the page needs to draw the satellites."
function explorer_answer(x::MissionExplorerServer, query)
    which, mission, changes = _read_query(x, query)
    m = size_mission(x.links[which]; mission..., changes...)
    c = m.constellation
    keep = unique([1:10:length(m.curve.elevation_deg); length(m.curve.elevation_deg)])
    fleet = c === nothing ? nothing : begin
        rates = _orbit_rates(c.altitude_km, c.inclination_deg)
        e = walker_elements(c)
        (; c.satellites, c.planes, c.phasing, c.inclination_deg, c.altitude_km, c.longest_outage_min,
            node = [q.raan_deg for q in e], angle = [q.anomaly_deg for q in e],
            node_rate = rates.node, angle_rate = rates.argument, earth_rate = rates.earth)
    end
    (; fleet, elevation = m.curve.elevation_deg[keep], margin = m.curve.margin_db[keep],
        usable = [[a, b] for (a, b) in m.elevations],
        near = [(; q.satellites, q.longest_outage_min) for q in m.near_misses])
end

"The number of satellites if the real link level is 3 dB lower or higher."
function explorer_range(x::MissionExplorerServer, query)
    which, mission, changes = _read_query(x, query)
    [_count(size_mission(x.links[which]; mission..., level_error_db = d, changes...)) for d in (-3.0, 3.0)]
end

const TRADE_POWERS = (2, 5, 10, 20, 40)
"The number of satellites for five transmitter powers, for both links."
function explorer_trade(x::MissionExplorerServer, query)
    _, mission, changes = _read_query(x, query)
    counts = map(x.links) do link
        least = 1       # less power never needs fewer satellites, so each search starts at the last answer
        reverse(map(reverse(TRADE_POWERS)) do p
            n = _count(size_mission(link; mission..., changes..., transmit_power = p, search = (; min_satellites = least)))
            least = something(n, 81)
            n
        end)
    end
    (; power = collect(TRADE_POWERS), counts = collect.(counts))
end

function _respond(io, status, type, body)
    write(io, "HTTP/1.1 $status\r\nContent-Type: $type; charset=utf-8\r\nContent-Length: $(sizeof(body))\r\n",
        "Cache-Control: no-store\r\nConnection: close\r\n\r\n", body)
end

function _serve(x::MissionExplorerServer, io)
    request = split(readline(io))
    while !isempty(readline(io)) end      # skip the headers
    length(request) >= 2 && request[1] == "GET" || return _respond(io, "400 Bad Request", "text/plain", "")
    path, query = [split(request[2], '?'; limit = 2); ""][1:2]
    answers = Dict("/setup" => (x, _) -> explorer_setup(x), "/size" => explorer_answer,
        "/range" => explorer_range, "/trade" => explorer_trade)
    if path == "/"
        _respond(io, "200 OK", "text/html", read(joinpath(@__DIR__, "explorer.html")))
    elseif path == "/coastline"
        _respond(io, "200 OK", "application/json", read(joinpath(@__DIR__, "coastline.json")))
    elseif haskey(answers, path)
        try
            _respond(io, "200 OK", "application/json", _json(answers[path](x, query)))
        catch err
            err isa Base.IOError && rethrow()
            _respond(io, "400 Bad Request", "text/plain", first(sprint(showerror, err), 300))
        end
    else
        _respond(io, "404 Not Found", "text/plain", "")
    end
end

function _answer_forever(x::MissionExplorerServer)
    clients = Set{Sockets.TCPSocket}()
    @sync begin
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
                err isa Union{Base.IOError, EOFError} || @error "Mission explorer request failed" exception = err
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

Serve the page for compiled radio links (see [`compile_link`](@ref)) in the background. Uses the
next free port if `port` is taken.
"""
function serve_mission_explorer(links; max_outage_min = 10.0, max_planes = 6, port = 8344, names = ["Link $k" for k in eachindex(links)])
    port, server = listenany(ip"127.0.0.1", port)
    x = MissionExplorerServer(links, names, (; max_outage_min = Float64(max_outage_min), max_planes = Int(max_planes)), server, Int(port))
    # Answer once first: this compiles everything, so the page opens ready.
    foreach(k -> explorer_answer(x, "link=$k"), eachindex(links))
    x.task = errormonitor(Threads.@spawn _answer_forever(x))
    atexit(() -> close(x))
    x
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
    invokelatest(() -> close(Main.rf_mission_explorer_server))
end

function DyadInterface.run_analysis(spec::PartialMissionExplorerAnalysisSpec)
    _close_previous()
    @info "Compiling the radio links for the mission explorer. The first run can take a few minutes."
    links = [compile_link(m; spec.overrides) for m in (spec.model, spec.alternative)]
    server = serve_mission_explorer(links; spec.max_outage_min, spec.max_planes, spec.port,
        names = [spec.model_name, spec.alternative_name])
    Core.eval(Main, :(global rf_mission_explorer_server = $server))
    _open_pane(server)
    MissionExplorerSolution(spec.name, server)
end

DyadInterface.AnalysisSolutionMetadata(::MissionExplorerSolution) =
    DyadInterface.AnalysisSolutionMetadata(DyadInterface.ArtifactMetadata[], Symbol[])

Base.show(io::IO, ::MIME"text/plain", sol::MissionExplorerSolution) = print(io, sol.name,
    isopen(sol.server) ? ": open at $(address(sol.server)). `close(solution.server)` stops it." : ": stopped")

struct _PaneHTML
    text::String
end
Base.show(io::IO, ::MIME"application/vnd.julia-vscode.custompane+html", x::_PaneHTML) = print(io, x.text)

"Show the page in an editor tab if Julia runs in Dyad Studio; otherwise print its address."
function _open_pane(server::MissionExplorerServer)
    tab = MIME("application/vnd.julia-vscode.custompane+html;id=rf-mission-explorer;title=\"RF mission explorer\"")
    # The editor does not reload a tab given the same page twice, so each run gets its own address.
    page = """<!DOCTYPE html><html><body style="margin:0;padding:0;height:100vh;overflow:hidden">
        <iframe src="$(address(server))/?run=$(time_ns())" style="border:0;width:100%;height:100%"></iframe></body></html>"""
    try
        display(tab, _PaneHTML(page))
    catch err
        err isa MethodError || rethrow()
        println("Open $(address(server))")
    end
end
