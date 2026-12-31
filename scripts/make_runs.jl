# Save the results that the deck and the documents use. Run it from the package folder:
#   julia +dyad-3.6.0 --project -t 8 scripts/make_runs.jl OUTPUT_FOLDER
using SatelliteRFMissionDemo
const RFM = SatelliteRFMissionDemo

function write_csv(file, header, columns...)
    return open(file, "w") do io
        println(io, join(header, ","))
        foreach(
            row -> println(
                io, join(
                    (
                        v isa AbstractFloat ? round(v; digits = 4) : v
                            for v in row
                    ), ","
                )
            ),
            zip(columns...)
        )
    end
end
write_json(file, x) = write(file, RFM._json(x))

"The published link budgets, calculated with the Dyad `LinkBudget`."
function run_budgets(out)
    s = RFM.simplify_model(LinkBudget(; name = :budget))
    prob = RFM.ODEProblem(s, [], (0.0, 1.0))
    get(p, v) = RFM.solve(p, RFM.Tsit5())[v][end]
    items = [
        ("path loss (dB)", s.free_space.loss_db, 179.4),
        ("G/T (dB/K)", s.receiver.gt_db, 22.7),
        ("C/N0 (dB-Hz)", s.receiver.cn0, 79.26), (
            "margin (dB)", s.demodulator.margin, 1.18,
        ),
    ]
    values = [get(prob, v) for (_, v, _) in items]
    write_csv(
        joinpath(out, "jpss1_budget.csv"), ["item", "model", "published"],
        first.(items), values, last.(items)
    )
    aqua = (;
        transmit_power = 25.12, circuit_loss_db = 3, frequency_ghz = 8.16, gt_slope_db = 0,
        data_rate_mbps = 15, required_ebn0_db = 6.8, implementation_loss_db = 3.3,
    )
    points = [
        ("JPSS-1 at 5 deg", (;), 1.18),
        (
            "Aqua at 5 deg",
            (;
                aqua..., elevation_deg = 5, range_km = 2574.5, antenna_gain_dbi = 6.8,
                zenith_loss_db = 0.043578, fixed_loss_db = 0.4, gt_zenith_db = 21.0,
            ),
            5.7,
        ),
        (
            "Aqua at 71 deg",
            (;
                aqua..., elevation_deg = 71, range_km = 741.3, antenna_gain_dbi = -7.2,
                zenith_loss_db = 0, fixed_loss_db = 0.5, gt_zenith_db = 22.7,
            ),
            4.6,
        ),
        (
            "Aqua at 90 deg",
            (;
                aqua..., elevation_deg = 90, range_km = 705.0, antenna_gain_dbi = -4.1,
                zenith_loss_db = 0, fixed_loss_db = 0.6, gt_zenith_db = 23.4,
            ),
            8.8,
        ),
    ]
    # The weakest signal that NASA measured in each pass: Eb/N0 [dB] at one elevation (Table
    # 3)
    lowest = [
        ("2018-09-13", 47.54, 8.0), ("2018-09-18", 68.37, 11.5),
        ("2018-09-23", 34.32, 8.0), ("2018-09-28", 48.53, 6.6),
    ]
    levels = map(lowest) do (_, el, _)
        h, R = 830.0, 6378.137
        range = sqrt((R + h)^2 - (R * cosd(el))^2) - R * sind(el)
        p = RFM.remake(
            prob;
            p = [
                s.elevation_deg => el,
                s.range_km => range,
                s.gt_zenith_db => 24.784,
                s.antenna_gain_dbi => RFM.jpss1_antenna_gain(asind(R / (R + h) * cosd(el))),
            ]
        )
        get(p, s.demodulator.margin) + 4.4      # Eb/N0 after the implementation loss
    end
    write_csv(
        joinpath(out, "jpss1_lowest_signal.csv"),
        ["pass", "elevation_deg", "ebn0_measured_db", "ebn0_model_db"],
        first.(lowest), getindex.(lowest, 2), last.(lowest), levels
    )
    margins = [
        get(
            RFM.remake(
                prob; p = [
                    getproperty(s, k) => Float64(v)
                        for (k, v) in pairs(c)
                ]
            ),
            s.demodulator.margin
        ) for (_, c, _) in points
    ]
    write_csv(
        joinpath(out, "budgets.csv"),
        ["case", "elevation_deg", "model_margin_db", "published_margin_db"],
        first.(points), [5, 5, 71, 90], margins, last.(points)
    )
    return (;
        lowest_signal_gap = collect(extrema(levels .- last.(lowest))),
        margin = values[4], margin_error_db = abs(values[4] - 1.18),
        worst_error_db = maximum(abs.(margins .- last.(points))),
    )
end

"The four JPSS-1 passes of September 2018."
function run_passes(out, link = compile_link(JPSS1GroundLink))
    r = [compare_pass(link, p) for p in JPSS1_PASSES]
    for x in r
        write_csv(
            joinpath(out, "jpss1_pass_$(x.date).csv"),
            [
                "seconds", "elevation_measured_deg", "elevation_model_deg",
                "signal_measured_db", "signal_model_db",
            ],
            x.t, x.elevation_deg, x.model_elevation_deg, x.signal_db, x.model_db
        )
    end
    write_csv(
        joinpath(out, "jpss1_passes.csv"),
        ["pass", "rms_db", "constant_gain_rms_db", "offset_db", "elevation_rms_deg"],
        [x.date for x in r], [x.rms_db for x in r], [x.constant_gain_rms_db for x in r],
        [x.offset_db for x in r], [x.elevation_rms_deg for x in r]
    )
    o = [x.offset_db for x in r]
    return (;
        worst_rms_db = maximum(x.rms_db for x in r),
        best_rms_db = minimum(x.rms_db for x in r),
        constant_worst_rms_db = maximum(x.constant_gain_rms_db for x in r),
        constant_best_rms_db = minimum(x.constant_gain_rms_db for x in r),
        offset_spread_db = maximum(o) - minimum(o),
        worst_elevation_rms_deg = maximum(x.elevation_rms_deg for x in r),
    )
end

"All twelve measured passes of three satellites, and the absolute level where NASA gives it."
function run_all_passes(out, link = compile_link(JPSS1GroundLink))
    r = [(p, compare_pass(link, p)) for p in MEASURED_PASSES]
    write_csv(
        joinpath(out, "all_passes.csv"),
        [
            "satellite", "pass", "max_elevation_deg", "rms_db",
            "constant_gain_rms_db", "elevation_rms_deg", "level_error_weakest_db",
            "level_error_strongest_db", "constant_level_rms_db", "patch_pattern_rms_db",
            "low_elevation_rising_db", "low_elevation_setting_db",
        ],
        [p.satellite for (p, _) in r], [p.date for (p, _) in r], [
            p.max_elevation_deg
                for (p, _) in r
        ],
        [x.rms_db for (_, x) in r], [x.constant_gain_rms_db for (_, x) in r],
        [x.elevation_rms_deg for (_, x) in r],
        [x.level_error_db === nothing ? "" : x.level_error_db[1] for (_, x) in r], [
            x.level_error_db ===
                nothing ?
                "" :
                x.level_error_db[2]
                for (_, x) in r
        ],
        [x.constant_level_rms_db for (_, x) in r], [
            compare_pass(
                link,
                p;
                antenna_gain = a -> 20 *
                    log10(max(cosd(a), 1.0e-3))
            ).rms_db
                for (p, _) in r
        ],
        [x.low_elevation_error_db[1] for (_, x) in r],
        [x.low_elevation_error_db[2] for (_, x) in r]
    )
    levels = [(p, x.level_error_db) for (p, x) in r if x.level_error_db !== nothing]
    write_csv(
        joinpath(out, "level_check.csv"),
        ["number", "satellite", "pass", "from_weakest_db", "from_strongest_db"],
        1:length(levels), [p.satellite for (p, _) in levels], [p.date for (p, _) in levels],
        [first(l) for (_, l) in levels], [last(l) for (_, l) in levels]
    )
    for (p, x) in r
        write_csv(
            joinpath(out, "measured_$(p.date).csv"),
            ["seconds", "elevation_deg", "signal_measured_db", "signal_model_db"],
            x.t, x.elevation_deg, x.signal_db, x.model_db
        )
    end
    # The same passes with other antenna patterns: is the pattern of the satellite the best
    # one?
    low, high, aqua = antenna_table("jpss1_antenna_min_gain.csv"),
        antenna_table("jpss1_antenna_max_gain.csv"), antenna_table("aqua_antenna_gain.csv")
    rms(p, g) = compare_pass(link, p; antenna_gain = g).rms_db
    return write_csv(
        joinpath(out, "pass_patterns.csv"),
        [
            "satellite", "pass", "model_pattern_rms_db",
            "jpss1_icd_middle_rms_db", "aqua_pattern_rms_db",
        ],
        [p.satellite for p in MEASURED_PASSES], [p.date for p in MEASURED_PASSES],
        [rms(p, RFM.jpss1_antenna_gain) for p in MEASURED_PASSES],
        [rms(p, a -> (low(a) + high(a)) / 2) for p in MEASURED_PASSES],
        [rms(p, aqua) for p in MEASURED_PASSES]
    )
end

"The contact times that NOAA predicts for NOAA-20 (JPSS-1) at Svalbard, against the model."
function run_contacts(out, link = compile_link(JPSS1GroundLink))
    r = compare_contacts(link)
    names = keys(first(r.rows))
    return write_csv(
        joinpath(out, "contact_times.csv"), string.(names), (getindex.(r.rows, k) for k in names)...
    )
end

_n(m) = m.constellation === nothing ? "" : m.constellation.satellites

"The number of satellites for both antennas, and the full Dyad check of the two answers."
function run_fleet(
        out, patch = compile_link(SatelliteGroundLink),
        coverage = compile_link(SatelliteGroundLinkEarthCoverage)
    )
    links = (patch = patch, coverage = coverage)
    size_mission(patch)
    size_mission(coverage)
    time = @elapsed (a = size_mission(patch); b = size_mission(coverage))
    cases = [
        (name, limit, level) for name in keys(links)
            for limit in (5, 8, 10, 12, 15, 20) for level in (-3, 0, 3)
    ]
    answers = [
        size_mission(links[n]; max_outage_min = l, level_error_db = d)
            for (n, l, d) in cases
    ]
    write_csv(
        joinpath(out, "fleet_outage.csv"),
        ["antenna", "max_outage_min", "level_error_db", "satellites"],
        first.(cases), getindex.(cases, 2), last.(cases), _n.(answers)
    )
    powers = [(name, p) for name in keys(links) for p in (2, 5, 10, 20, 40)]
    write_csv(
        joinpath(out, "fleet_power.csv"),
        ["antenna", "transmit_power_w", "satellites"], first.(powers), last.(powers),
        [_n(size_mission(links[n]; transmit_power = p)) for (n, p) in powers]
    )
    at = 0.0:1.0:90.0
    pick(m) = RFM.table_value.(Ref(m.curve.elevation_deg), Ref(m.curve.margin_db), at)
    write_csv(
        joinpath(out, "margin_curves.csv"),
        ["elevation_deg", "patch_margin_db", "coverage_margin_db"], at, pick(a), pick(b)
    )
    full = map(((patch, a, "patch"), (coverage, b, "coverage"))) do (link, m, name)
        f = fly_constellation(link, m.constellation; saveat = 5.0)
        rows = Tuple{Int, Float64, Float64}[]
        for (k, c) in enumerate(f.contacts)
            edges = findall(!=(0), diff(Int.(c)))
            start = c[1] ? 0.0 : NaN
            for e in edges
                c[e + 1] ? (start = 5.0e) : push!(rows, (k, start, 5.0 * (e - 1)))
            end
        end
        rows = filter(r -> r[2] > 0, rows)
        write_csv(
            joinpath(out, "contacts_$name.csv"), ["satellite", "start_s", "end_s"],
            (getindex.(rows, i) for i in 1:3)...
        )
        c = m.constellation
        write_json(
            joinpath(out, "contacts_$name.json"),
            (;
                c.altitude_km, c.inclination_deg, m.values.latitude_deg,
                m.values.longitude_deg, m.values.epoch, days = 3,
                elevations = [[l, h] for (l, h) in m.elevations], satellites = [
                    [
                        e.raan_deg,
                        e.anomaly_deg,
                    ]
                        for e in walker_elements(c)
                ],
                f.longest_outage_min,
            )
        )
        f.longest_outage_min
    end
    n(ant, limit, d) = _n(answers[findfirst(==((ant, limit, d)), cases)])
    return (;
        patch = _n(a), coverage = _n(b),
        patch_range = [n(:patch, 10, 3), n(:patch, 10, -3)],
        coverage_range = [n(:coverage, 10, 3), n(:coverage, 10, -3)],
        satellites_changed = _n(a) - _n(b), planes = [
            a.constellation.planes, b.constellation.planes,
        ],
        inclination = [a.constellation.inclination_deg, b.constellation.inclination_deg],
        usable_from = [a.elevations[1][1], b.elevations[1][1]], search_outage = [
            a.constellation.longest_outage_min, b.constellation.longest_outage_min,
        ],
        full_outage = collect(full), answer_time_s = time,
    )
end

"The number of satellites in rain. The links must have the top-level parameter `rain_rate`."
function run_rain(out, patch, coverage)
    links = (; patch, coverage)
    cases = [(n, r, l) for n in keys(links) for r in (0, 5, 10, 15, 25) for l in (-3, 0, 3)]
    answers = [
        size_mission(links[n]; rain_rate = r, level_error_db = l)
            for (n, r, l) in cases
    ]
    write_csv(
        joinpath(out, "rain.csv"),
        ["antenna", "rain_rate_mm_h", "level_error_db", "satellites"],
        first.(cases), getindex.(cases, 2), last.(cases), _n.(answers)
    )
    n(a, r, l = 0) = _n(answers[findfirst(==((a, r, l)), cases)])
    return (;
        patch = n(:patch, 10), coverage = n(:coverage, 10), patch_heavy = n(:patch, 25),
        coverage_heavy = n(:coverage, 25), coverage_heavy_weak = n(:coverage, 25, -3),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    out = mkpath(ARGS[1])
    run_all_passes(out)
    run_contacts(out)
    write_json(
        joinpath(out, "metrics.json"),
        (; budgets = run_budgets(out), passes = run_passes(out), fleet = run_fleet(out))
    )
    println(read(joinpath(out, "metrics.json"), String))
end
