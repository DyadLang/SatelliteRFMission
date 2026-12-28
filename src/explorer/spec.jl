# What the Dyad analysis `PartialMissionExplorerAnalysis` takes. The generated code refers
# to these types, so this file is included before it.

using DyadInterface: DyadInterface
using ModelingToolkit: System
using Symbolics: Symbolics

abstract type AbstractPartialMissionExplorerAnalysisSpec <:
DyadInterface.AbstractAnalysisSpec end

Base.@kwdef struct PartialMissionExplorerAnalysisSpec{M, A} <:
    AbstractPartialMissionExplorerAnalysisSpec
    name::Symbol
    model::M
    alternative::A
    model_name::String = "Patch"
    alternative_name::String = "Earth coverage"
    max_outage_min::Float64 = 10.0
    max_planes::Int = 6
    port::Int = 8344
    overrides::Dict{Symbolics.SymbolicT, Symbolics.SymbolicT} = Dict{
        Symbolics.SymbolicT, Symbolics.SymbolicT,
    }()
    __system::Union{Nothing, System} = nothing
end
