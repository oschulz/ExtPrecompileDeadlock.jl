# Julia 1.10 parallel-precompilation deadlock with package extensions

Minimal reproducer for a **deadlock in parallel package precompilation on
Julia 1.10** that is triggered by a package carrying several **extensions**
whose triggers are common, widely-shared packages. The precompilation hangs
forever with the worker processes **idle** (not compiling), each holding an
extension's `.ji.pidfile` lock. It never completes and must be killed with
`SIGKILL` (`SIGTERM` / Ctrl-C are ignored by the wedged workers).

* **Affected:** Julia 1.10.x (reproduced on 1.10.11).
* **Not affected:** Julia 1.11+ (the package-loading/precompile machinery was
  reworked), and Julia 1.10 with **serial** precompilation
  (`JULIA_NUM_PRECOMPILE_TASKS=1`).
* **Not the same as** [#55557](https://github.com/JuliaLang/julia/issues/55557)
  (extension *cycles* → slow, high-CPU loading): here there is **no cycle**
  (the trigger packages don't depend on this package), and the symptom is a
  **silent, zero-CPU deadlock**, not slowness.

## The package

`ExtPrecompileDeadlock` is a trivial package with a small statistics-style
dependency tree (ArraysOfArrays, Distributions, StatsBase, TypedTables, …) and
**four trivial extensions** on common trigger packages:

| extension | trigger | body |
| --- | --- | --- |
| `AdaptExt` | Adapt | one `adapt_structure` method |
| `ChainRulesCoreExt` | ChainRulesCore | one `rrule` method |
| `InverseFunctionsExt` | InverseFunctions | one `inverse` method |
| `ZygoteRulesExt` | ZygoteRules | one `@adjoint` |

The extension bodies are one line each; the bug is about the *precompilation
graph shape*, not the code in them. The dependency tree matters: a package
with the same four extensions but **no** dependency tree precompiles fine —
the deadlock needs enough concurrent precompile jobs for the worker
scheduling to wedge.

## Reproduce

Needs a Julia 1.10.x and more than one CPU (parallel precompilation on by
default). Uses a throwaway depot, so it can't touch your `~/.julia`:

```bash
JULIA=julia-1.10 ./repro.sh          # hangs: workers go idle, never completes
JULIA=julia-1.10 ./repro_serial.sh   # passes: JULIA_NUM_PRECOMPILE_TASKS=1
```

`repro.sh` samples the precompile workers every 30 s. A genuine deadlock shows
`precompile_workers>0` with `total_cpu%≈0` that never changes; a merely-slow
compile would keep the workers busy.

## Observed

Parallel run wedges in `Precompiling packages...` (Julia 1.10.11, 6 CPU
threads, fresh depot). Workers start busy, then all go idle and stay idle
forever:

```text
[sample 30s]   precompile_workers=14 total_cpu%=837.8
[sample 60s]   precompile_workers=6  total_cpu%=511
[sample 90s]   precompile_workers=6  total_cpu%=170.8
[sample 120s]  precompile_workers=5  total_cpu%=12.5
[sample 150s]  precompile_workers=5  total_cpu%=0.4
   ... unchanged ...
[sample 1470s] precompile_workers=5  total_cpu%=0.4   (killed at 25 min)
```

with the four extension pidfiles held under
`<depot>/compiled/v1.10/{AdaptExt,ChainRulesCoreExt,InverseFunctionsExt,ZygoteRulesExt}/`
and every worker idle. The serial run compiles the identical set and finishes.

## Diagnosis (what we think happens)

Parallel precompilation runs N worker tasks over the precompile DAG, with
per-cache-file `FileWatching.Pidfile` locks serializing any given cache file
across processes. Extensions add nodes to that DAG, each depending on its
parent package **and** its trigger package(s). With several extensions over
shared triggers and enough parallelism, the scheduler's ready-ordering and the
pidfile lock-acquisition ordering can disagree, and workers end up each blocked
on a lock another worker holds — a hold-and-wait cycle that never breaks. The
"idle workers + held extension pidfiles + no timeout" signature is consistent
with that. Serial precompilation removes the concurrent lock contention and so
never wedges.

In the case this reducer was distilled from, a subset bisection (with
distinct, non-colliding extension names) pinned the trigger to the
**Adapt + InverseFunctions extension pair** specifically — removing either
from the extension set made precompilation succeed. Both are tiny,
near-ubiquitous trigger packages, so in a real environment they are being
precompiled concurrently for many unrelated reasons, which appears to be
what supplies the contention.

## Notes

* The bug is **load/timing-dependent**: it reproduces deterministically here on
  a cold depot with default parallelism, but will not show from warm caches or
  under `-t 1` scheduling of the driver.
* `sleep`/`yield` inserted into the extension module bodies does **not** help —
  the wedged workers never reach the extension body; the lock is taken around
  the compile, not inside it. (Verified.)
* Workaround for affected 1.10 environments: `JULIA_NUM_PRECOMPILE_TASKS=1`, or
  reduce the number of simultaneously-triggered extensions.
