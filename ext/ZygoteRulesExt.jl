module ZygoteRulesExt
using ExtPrecompileDeadlock: Foo, value
import ZygoteRules
ZygoteRules.@adjoint value(f::Foo) = value(f), _ -> (nothing,)
end
