#!/bin/bash
# Control case: the SAME reproduction but with serial precompilation
# (JULIA_NUM_PRECOMPILE_TASKS=1). On affected Julia 1.10.x this COMPLETES,
# demonstrating that the deadlock is specific to parallel precompilation.
set -u
export JULIA_NUM_PRECOMPILE_TASKS=1
exec "$(dirname "$0")/repro.sh"
