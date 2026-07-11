#!/bin/bash
# Standalone reproducer for the Julia 1.10 parallel-precompilation deadlock
# with package extensions. Uses a FRESH, TEMPORARY depot so nothing depends on
# your existing ~/.julia state and there are no cache collisions.
#
# Usage:   JULIA=julia-1.10 ./repro.sh
#          (JULIA defaults to `julia` on PATH; must be a 1.10.x with >1 CPU)
#
# Expected on affected Julia 1.10.x: hangs in "Precompiling packages..." with
# the worker processes idle at ~0% CPU (see the [sample] lines). Kill with
# SIGKILL (Ctrl-C / SIGTERM are ignored by the wedged workers).
# See repro_serial.sh for the JULIA_NUM_PRECOMPILE_TASKS=1 case, which passes.
set -u
JULIA=${JULIA:-julia}
HERE=$(cd "$(dirname "$0")" && pwd)

DEPOT=$(mktemp -d); PROJ=$(mktemp -d)
echo "fresh depot: $DEPOT"
echo "julia:       $($JULIA --version)"
echo "cpu threads: $(nproc)"
# NOTE: do NOT export JULIA_NUM_PRECOMPILE_TASTS as an empty string — Pkg does
# parse(Int, ENV[...]) and an empty value errors. Only pass it through if the
# caller set a non-empty value (repro_serial.sh does).
NTASKS_ENV=()
if [ -n "${JULIA_NUM_PRECOMPILE_TASKS:-}" ]; then
  NTASKS_ENV=(JULIA_NUM_PRECOMPILE_TASKS="$JULIA_NUM_PRECOMPILE_TASKS")
  echo "precompile tasks: $JULIA_NUM_PRECOMPILE_TASKS (serial-ish)"
else
  echo "precompile tasks: default (parallel)"
fi

env MWE_PATH="$HERE" JULIA_DEPOT_PATH="$DEPOT" "${NTASKS_ENV[@]}" \
  "$JULIA" --startup-file=no --project="$PROJ" -e '
    import Pkg
    Pkg.develop(path=ENV["MWE_PATH"])
    Pkg.add(["Adapt","ChainRulesCore","InverseFunctions","ZygoteRules","Zygote"])
    println("PRECOMPILE COMPLETED")
  ' &
JPID=$!

# Sample the precompile workers so a genuine deadlock (idle workers) is
# distinguishable from a slow-but-progressing compile (busy workers):
( for i in $(seq 1 60); do
    sleep 30
    kill -0 $JPID 2>/dev/null || { echo "[sample] julia process exited"; break; }
    NW=$(pgrep -f "$JULIA.*-C native" | wc -l)
    CPU=$(for p in $(pgrep -f "$JULIA.*-C native"); do ps -o pcpu= -p $p 2>/dev/null; done | awk '{s+=$1} END{print s+0}')
    echo "[sample $((i*30))s] precompile_workers=$NW total_cpu%=$CPU  (workers>0 & cpu~0 => deadlock)"
  done ) &
SPID=$!

wait $JPID; RC=$?
kill $SPID 2>/dev/null
echo "julia exit code: $RC"
echo "cleanup: rm -rf $DEPOT $PROJ"
rm -rf "$DEPOT" "$PROJ"
