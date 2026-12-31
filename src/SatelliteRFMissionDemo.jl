"""
A satellite radio link in Dyad, checked against public NASA data, and the constellation that
a mission needs with it.
"""
module SatelliteRFMissionDemo

# The type of the mission explorer analysis; the generated code refers to it.
include("explorer/spec.jl")

# Dyad components, and the Julia code of `SatelliteOrbit` (dyad/module.jl)
include("../generated/module.jl")

using DyadInterface: DyadInterface, simplify_model
using ModelingToolkit: ODEProblem
using OrdinaryDiffEqTsit5: Tsit5
using SciMLBase: SciMLBase, remake, solve

include("mission/link.jl")
include("mission/constellation.jl")
include("mission/region.jl")
include("mission/validation.jl")
include("explorer/explorer.jl")

export CompiledLink, compile_link, parameter_value, fly, link_curve, usable_elevations,
    WalkerConstellation, walker_elements, smallest_constellation, size_mission,
    fly_constellation, daily_data, longest_outage, size_region, region_outage,
    smallest_region_constellation, worst_outage, worst_failed_outage, JPSS1_PASSES, MEASURED_PASSES,
    measured_pass, compare_pass, compare_contacts, antenna_table

end # module SatelliteRFMissionDemo
