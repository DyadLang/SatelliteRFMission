using SatelliteRFMissionDemo
using Test

const RF = SatelliteRFMissionDemo

# Run everything, or only some groups: Pkg.test(test_args = ["budgets", "passes"])
const ALL_GROUPS = ["budgets", "passes", "contacts", "mission", "region", "explorer"]
const GROUPS = isempty(ARGS) ? ALL_GROUPS : ARGS

# Published link budgets and tests of each component, written in Dyad (dyad/*Test.dyad)
"budgets" in GROUPS && include("../generated/tests.jl")

if "passes" in GROUPS
    @testset "Measured passes of three satellites" begin
        link = compile_link(JPSS1GroundLink)
        results = [compare_pass(link, p) for p in JPSS1_PASSES]
        # The orbit follows the recorded elevation of the ground antenna
        @test all(r.elevation_rms_deg < 0.2 for r in results)
        # The signal shape follows the recording, and the antenna pattern is the reason. The
        # limit of 2 dB is the difference between the two published cuts of the pattern, not
        # a statistical bound.
        @test all(r.rms_db < 2.0 for r in results)
        @test all(r.constant_gain_rms_db > 1.5r.rms_db for r in results)
        # The recorded level is not calibrated, but the offset is the same for all passes
        offsets = [r.offset_db for r in results]
        @test maximum(offsets) - minimum(offsets) < 1.0

        # Two more satellites, with the same Dyad parts and the values from their documents
        all_passes = [(p, compare_pass(link, p)) for p in MEASURED_PASSES]
        @test all(r.elevation_rms_deg < 0.25 for (_, r) in all_passes)
        high = [r for (p, r) in all_passes if p.max_elevation_deg > 15]
        @test all(r.rms_db < 2.3 && r.constant_gain_rms_db > 1.5r.rms_db for r in high)
        # The model is better than a flat line, and the passes reject the pattern of a patch
        # antenna
        @test all(r.rms_db < r.constant_level_rms_db for r in high)
        patch(off_nadir) = 20 * log10(max(cosd(off_nadir), 1.0e-3))
        @test all(
            compare_pass(link, p; antenna_gain = patch).rms_db > 5
                for p in MEASURED_PASSES if p.max_elevation_deg > 15
        )
        # Near the horizon, where the contact starts, the error is larger
        @test all(abs(e) < 5.5 for r in high for e in r.low_elevation_error_db)
        # Absolute level, for the seven passes where NASA gives Eb/N0
        levels = [r.level_error_db for (_, r) in all_passes if r.level_error_db !== nothing]
        @test length(levels) == 7
        @test all(abs(e) < 5 for pair in levels for e in pair)
        @test abs(sum(first, levels) / 7) < 2
    end
end

if "contacts" in GROUPS
    @testset "Contact times of NOAA-20 at Svalbard (NOAA)" begin
        r = compare_contacts(compile_link(JPSS1GroundLink); days = 5)
        @test length(r.rows) > 100
        # The same contacts, and no others
        @test r.extra == 0
        # The horizon: each start and stop, without a fit. The stop is always a little late.
        horizon = filter(x -> x.level_deg == 0, r.rows)
        @test all(abs(x.start_error_s) < 5 && abs(x.stop_error_s) < 8 for x in horizon)
        # The mean length of a contact at both elevations, within 1%
        for level in (0, 5)
            rows = filter(x -> x.level_deg == level, r.rows)
            @test sum(x.model_s for x in rows) ≈ sum(x.noaa_s for x in rows) rtol = 0.01
        end
    end
end

if "mission" in GROUPS
    @testset "The orbit accepts every solver" begin
        # Dyad's default solver needs the derivative with respect to time
        eph = RF.earth_fixed_ephemeris(550, 25, 10, 20, 0, 2461041.5)
        x(t) = RF.earth_fixed_coordinate(eph, 1, t)
        @test RF.ForwardDiff.derivative(x, 500.0) ≈ (x(501.0) - x(499.0)) / 2 rtol = 1.0e-4
        # One satellite for one day with the default solver
        day = SatelliteGroundLinkTransient().sol
        @test 0 < day[day.prob.f.sys.recorder.contact_time][end] < 86400 / 4
    end

    @testset "Constellation search" begin
        # Hand calculation: samples 1, 0, 0, 0, 1 at 60 s have an outage of less than 4
        # minutes
        @test longest_outage([true, false, false, false, true], 60) == 4
        @test longest_outage(fill(true, 10), 60) == 0
        @test longest_outage([false, false, true], 60) == 3

        # Hand calculation: one day in steps of 60 s, at 8 Mbit/s. The first satellite has
        # samples 1 to 100 and the second 51 to 200. The antenna needs 120 s to move.
        first_one, second_one = falses(1441), falses(1441)
        first_one[1:100] .= true
        second_one[51:200] .= true
        both = [first_one, second_one]
        @test only(daily_data(both, 60.0; data_rate_mbps = 8, switch_s = 0)) ≈ 12
        @test only(daily_data(both, 60.0; data_rate_mbps = 8, switch_s = 120)) ≈ 11.88

        # Usable elevations of a simple curve: 0 dB at 0 degrees to 9 dB at 90 degrees
        curve = (elevation_deg = collect(0.0:90.0), margin_db = collect(0.0:0.1:9.0))
        ranges(margin) =
            usable_elevations(curve; required_margin_db = margin, min_elevation_deg = 5)
        @test only(ranges(3))[1] ≈ 30
        @test only(ranges(-1))[1] ≈ 5
        @test isempty(ranges(10))

        patch, coverage = compile_link(SatelliteGroundLink),
            compile_link(SatelliteGroundLinkEarthCoverage)
        a, b = size_mission(patch), size_mission(coverage)
        @test (a.constellation.satellites, b.constellation.satellites) == (21, 18)

        # The answer does not depend on the grid: a different and finer first grid gives the
        # same number
        finer = (; inclinations = 18.25:0.5:54)
        @test size_mission(patch; search = finer).constellation.satellites == 21
        @test size_mission(coverage; search = finer).constellation.satellites == 18

        # The fast search gives the same outage as the full Dyad model of every satellite
        for (link, m) in ((patch, a), (coverage, b))
            full = fly_constellation(link, m.constellation; saveat = 5.0)
            @test full.longest_outage_min ≈ m.constellation.longest_outage_min atol = 0.2
        end

        # The main result: a higher orbit and more power, with the full Dyad check
        high = (; altitude_km = 700, transmit_power = 20)
        selected = size_mission(coverage; high...).constellation
        @test (
            selected.satellites, size_mission(patch; high...).constellation.satellites,
        ) ==
            (12, 20)
        full = fly_constellation(coverage, selected; saveat = 5.0, transmit_power = 20)
        @test full.longest_outage_min < 10

        # Data of one day: 50 Mbit/s with contact for 59% of the time is 316 GB
        data = daily_data(full.contacts, full.dt; data_rate_mbps = 50)
        @test length(data) == 3
        @test sum(data) / 3 ≈ 316 atol = 2
        # A limit of 13 minutes needs two satellites fewer
        longer = size_mission(coverage; high..., max_outage_min = 13).constellation
        @test longer.satellites == 10

        # One Dyad model with all 18 satellites gives the same outage too
        c = b.constellation
        model = RF.simplify_model(Constellation(; name = :fleet, N = 18))
        problem = RF.ODEProblem(
            model,
            [
                model.planes => c.planes, model.phasing => c.phasing,
                model.inclination_deg => c.inclination_deg,
            ],
            (0.0, 3 * 86400.0)
        )
        solution = RF.solve(problem, RF.Tsit5(); saveat = 10.0, dtmax = 30.0)
        @test longest_outage(solution[model.coverage.in_contact] .> 0.5, 10.0) ≈
            c.longest_outage_min atol = 0.4

        # A weaker or a stronger link level: the Earth-coverage antenna still needs fewer
        # satellites
        for level in (-3.0, 3.0)
            @test size_mission(coverage; level_error_db = level).constellation.satellites <
                size_mission(patch; level_error_db = level).constellation.satellites
        end

        # Energy balance of the two antenna components, from a pass over the station:
        # radiated power / input power = integral of gain x sin(angle) / 2. It must be less
        # than 1.
        for link in (patch, coverage)
            pass = fly(
                link; stop = 5700, saveat = 1.0, latitude_deg = 0,
                longitude_deg = 0, inclination_deg = 0
            )
            up = findall(>=(0), pass.elevation_deg)
            angle, gain = pass.off_nadir_deg[up], 10 .^ (pass.gain_dbi[up] ./ 10)
            order = sortperm(angle)
            x, y = angle[order], gain[order] .* sind.(angle[order])
            fraction = sum((y[1:(end - 1)] .+ y[2:end]) ./ 2 .* diff(deg2rad.(x))) / 2
            @test maximum(angle) > 66
            @test 0.3 < fraction < 1
        end
    end
end

if "region" in GROUPS
    @testset "A region and the failure of one satellite" begin
        link = compile_link(SatelliteGroundLinkEarthCoverage)
        design = RF.REGION_DESIGN
        (; elevations, epoch) = RF._link_elevations(link; design...)
        outage(c; grid...) = region_outage(c, elevations; epoch, grid...)

        # One place gives the outage of the search for one station
        station = size_mission(link; design...).constellation
        hawaii = (; latitudes = [21.3], longitudes = [-157.9], days = 30)
        r = outage(station; hawaii...)
        @test worst_outage(r) ≈ station.longest_outage_min atol = 0.2
        # Without one of its 12 satellites, the outage is almost three times longer
        @test worst_failed_outage(r) ≈ 27 atol = 0.5
        # A failed satellite that keeps all its contacts changes nothing. With a part of its
        # contacts, the outage is between the two.
        same = outage(station; hawaii..., failed_elevations = elevations)
        @test worst_failed_outage(same) == worst_outage(r)
        part = outage(station; hawaii..., failed_elevations = [(30.0, 90.0)])
        @test worst_outage(r) <= worst_failed_outage(part) <= worst_failed_outage(r)

        # The smallest fleet for the region, with and without a failure. The number is the
        # same, but the layout is not.
        start = (; min_satellites = 23)
        four = size_region(link; design..., max_failed_outage_min = Inf, search = start)
        # From one satellite, so that a smaller fleet would be found
        six = size_region(link; design...)
        @test (four.constellation.satellites, four.constellation.planes) == (24, 4)
        @test (six.constellation.satellites, six.constellation.planes) == (24, 6)
        # More places than in the search
        dense = (; latitudes = 20.0:0.5:50.0, longitudes = -180.0:24.0:156.0, days = 3)
        r4, r6 = outage(RF.REGION_FLEETS.four_planes; dense...),
            outage(RF.REGION_FLEETS.six_planes; dense...)
        @test max(worst_outage(r4), worst_outage(r6)) <= 10
        @test worst_failed_outage(r6) <= 20 < 25 < worst_failed_outage(r4)
        # With the lowest measured gain, only the fleet with 28 satellites keeps both limits
        low = RF.lowest_gain_elevations(RF.link_curve(link; design...))
        @test low[1][1] ≈ 9.83 atol = 0.05
        l6, l7 = (
            region_outage(c, low; epoch, dense...)
                for c in (RF.REGION_FLEETS.six_planes, RF.REGION_FLEETS.seven_planes)
        )
        @test worst_outage(l7) <= 10 < 15 < worst_outage(l6)
        @test worst_failed_outage(l7) <= 20 < 40 < worst_failed_outage(l6)
        # The link with the lowest-gain antenna component gives almost the same elevations.
        # The small difference comes from the shape of the Earth: `lowest_gain_elevations`
        # uses a sphere for the antenna angle, and the link uses the WGS-84 ellipsoid.
        worst_case = compile_link(SatelliteGroundLinkLowestGain)
        direct = RF._link_elevations(worst_case; design...).elevations
        @test length(direct) == length(low)
        @test all(maximum(abs.(a .- b)) < 0.05 for (a, b) in zip(direct, low))
        # The full Dyad model of the 28 satellites, at the place where a loss is worst
        c7, at = RF.REGION_FLEETS.seven_planes, argmax(l7.failed)
        full = fly_constellation(
            worst_case, c7; saveat = 10.0, days = 3, latitude_deg = l7.latitudes[at[1]],
            longitude_deg = l7.longitudes[at[2]], design...
        )
        others = reduce(+, full.contacts) .- full.contacts[at[3]] .> 0
        @test longest_outage(others, full.dt) ≈ l7.failed[at] atol = 0.4
        @test 19 < longest_outage(others, full.dt) <= 20
        # Each column of the contacts belongs to the correct satellite
        place = (; latitude_deg = 50.0, longitude_deg = 30.0)
        g = RF._search_grid(;
            design.altitude_km, place.latitude_deg, elevations, dt = 10.0, days = 1
        )
        columns, _, _ = RF._place_contacts(
            RF.REGION_FLEETS.seven_planes, g, g, -RF.jd_to_gmst(epoch),
            deg2rad(place.longitude_deg)
        )
        each = RF.geometric_contacts(
            RF.REGION_FLEETS.seven_planes, elevations; place..., epoch, days = 1
        )
        @test all(columns[:, k] == each[k] for k in 1:28)
        @test !(columns[:, 1] == each[2])

        # One Dyad model with all 24 satellites, at the place where a failure is worst
        c, at = RF.REGION_FLEETS.six_planes, argmax(r6.failed)
        place = (; latitude_deg = r6.latitudes[at[1]], longitude_deg = r6.longitudes[at[2]])
        model = RF.simplify_model(Constellation(; name = :fleet, N = 24))
        problem = RF.ODEProblem(
            model,
            [
                model.planes => c.planes, model.phasing => c.phasing,
                model.inclination_deg => c.inclination_deg, model.altitude_km => 700,
                model.transmit_power => 20, model.latitude_deg => place.latitude_deg,
                model.longitude_deg => place.longitude_deg,
            ],
            (0.0, 86400.0)
        )
        # Every satellite operates, one is lost, and one has 5 W
        for (satellite, power) in ((0, 0.001), (at[3], 0.001), (at[3], 5.0))
            changed = RF.remake(
                problem; p = [model.weak_satellite => satellite, model.weak_power => power]
            )
            solution = RF.solve(changed, RF.Tsit5(); saveat = 10.0, dtmax = 30.0)
            weak = power < 1 ? empty(elevations) :
                RF._link_elevations(link; design..., transmit_power = power).elevations
            fast = outage(
                c; latitudes = [place.latitude_deg], longitudes = [place.longitude_deg],
                days = 1, failed_elevations = weak, satellites = [max(satellite, 1)]
            )
            expected = satellite == 0 ? worst_outage(fast) : worst_failed_outage(fast)
            @test longest_outage(solution[model.coverage.in_contact] .> 0.5, 10.0) ≈
                expected atol = 0.4
        end
    end
end

if "explorer" in GROUPS
    @testset "Mission explorer analysis" begin
        solution = MissionExplorer(port = 18344)
        x = solution.server
        function get_page(path)
            io = RF.Sockets.connect("127.0.0.1", x.port)
            write(io, "GET $path HTTP/1.1\r\nHost: localhost\r\n\r\n")
            read(io, String)
        end
        @test isopen(x)
        @test occursin("<html", get_page("/"))
        @test occursin("\"antennas\":[\"Patch\",\"Earth coverage\"]", get_page("/setup"))
        @test occursin("\"satellites\":21,\"planes\":3", get_page("/size?link=1"))
        @test occursin("\"satellites\":18,\"planes\":3", get_page("/size?link=2"))
        @test occursin(
            "\"fleet\":null",
            get_page("/size?link=1&data_rate_mbps=150&transmit_power=1&gt_zenith_db=15")
        )
        # The page for the region: the limits with all satellites and after a failure
        @test occursin("<html", get_page("/region"))
        @test occursin("\"satellites\":24,\"planes\":6", get_page("/region_setup"))
        number(text) = parse(Float64, match(r"\"longest\":([\d.]+)", text)[1])
        @test 9 < number(get_page("/region_answer?link=2")) <= 10
        @test 18 < number(get_page("/region_answer?link=2&failed=5")) <= 20
        @test number(get_page("/region_answer?link=2&fleet=2&failed=5")) > 25
        # The plot below the map has the same longest outage as the title
        page = get_page("/region_answer?link=2&failed=5")
        plot = parse.(Float64, split(match(r"\"series\":\[([^\]]*)\]", page)[1], ","))
        @test maximum(plot) ≈ number(page) atol = 1
        @test startswith(get_page("/size?altitude_km=abc"), "HTTP/1.1 400")
        @test startswith(get_page("/nothing"), "HTTP/1.1 404")
        close(x)
        @test !isopen(x)
    end
end
