module ExtPrecompileDeadlock
using ArgCheck, ArraysOfArrays, Distributions, ElasticArrays
using FillArrays, IntervalSets, Random, Statistics, StatsBase
import Tables, TypedTables
struct Foo{T}
    x::T
end
value(f::Foo) = f.x
end # module
