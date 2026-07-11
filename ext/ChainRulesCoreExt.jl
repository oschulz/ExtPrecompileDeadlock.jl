module ChainRulesCoreExt
using ExtPrecompileDeadlock: Foo, value
using ArraysOfArrays
using Distributions: UnivariateDistribution
import Tables
import ChainRulesCore
using ChainRulesCore: NoTangent, ZeroTangent, ProjectTo, unthunk
ChainRulesCore.rrule(::typeof(value), f::Foo) = (value(f), _ -> (NoTangent(), NoTangent()))
end
