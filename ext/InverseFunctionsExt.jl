module InverseFunctionsExt
using ExtPrecompileDeadlock: Foo
import InverseFunctions
InverseFunctions.inverse(f::Foo) = Foo(f.x)
end
