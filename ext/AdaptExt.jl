module AdaptExt
using ExtPrecompileDeadlock: Foo
import Adapt
Adapt.adapt_structure(to, f::Foo) = Foo(Adapt.adapt(to, f.x))
end
