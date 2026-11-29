#!/usr/bin/env bash
#
# build-suites.sh - build a region's suites one after another into one build
# directory, then install the region: the <region>_suites targets (SUITE_BUILD
# in mk/suite.mk).
#
# Usage: build-suites.sh <build_dir> <install_dir> <install_suite> <suite>...
#   install_dir ""   skips the install
#
# Each suite builds the targets its TARGETS lists. The heavy steps (mkgmap
# tile compiles, the Mapsforge writer) run one at a time; what can share the
# machine with them runs in the background:
#   gmapsupp_zip  (~1.4 GiB, one thread) once the suite's handheld map
#                 (map_hand) is built, alongside the rest of the suite and the
#                 next suites
#   nsis          (~750 MiB) once its PC map (map_pc) is built, likewise
#   pmtiles       once what it shares with the rest of its suite
#                 (pmtiles_prereqs) is built, alongside that rest, unless the
#                 suite puts gmapsupp_zip or nsis in the background (that rest
#                 then holds mkgmap builds); the next suite waits for it
# A failure in the foreground stops the run and kills the background jobs still
# running. A background job's failure shows when it is waited for (pmtiles at
# the end of its suite, the others before install), and stops the run then.
#
# Environment: MAKE (default make); PARALLEL_GMAPSUPP, PARALLEL_NSIS and
# PARALLEL_PMTILES (1 when unset; any other value, 0 or empty, builds that
# target in the foreground).
#
# bash 3.2 (macOS) runs it too: under set -u, bash before 4.4 calls an empty
# array unbound, so an array that may be empty is expanded as
# ${a[@]+"${a[@]}"}.

set -euo pipefail

if [ $# -lt 3 ]; then
    sed -n '7,8p' "$0" >&2
    exit 2
fi
build_dir=$1 install_dir=$2 install_suite=$3
shift 3
MAKE=${MAKE:-make}
PARALLEL_GMAPSUPP=${PARALLEL_GMAPSUPP-1}
PARALLEL_NSIS=${PARALLEL_NSIS-1}
PARALLEL_PMTILES=${PARALLEL_PMTILES-1}

bg_pids=()
kill_tree() {
    local pid=$1 children child
    children=$(pgrep -P "$pid" 2>/dev/null || true)
    kill "$pid" 2>/dev/null || true
    for child in $children; do kill_tree "$child"; done
}
cleanup() {
    local p
    for p in ${bg_pids[@]+"${bg_pids[@]}"}; do kill_tree "$p"; done
    wait 2>/dev/null || true
}
trap cleanup EXIT

# make for the current suite
m() { "$MAKE" BUILD_DIR="$build_dir" SUITE="$suite" "$@"; }

# The suite's foreground targets, with pmtiles alongside the rest when
# bg_pmtiles is yes
build_fg() {
    local t rest=() kept=() pm p
    if [ $bg_pmtiles = yes ] && [[ " $* " == *" pmtiles "* ]]; then
        for t in "$@"; do [ "$t" = pmtiles ] || rest+=("$t"); done
        m pmtiles_prereqs
        m pmtiles &
        pm=$!
        bg_pids+=("$pm")
        if [ ${#rest[@]} -gt 0 ]; then m "${rest[@]}"; fi
        wait "$pm"
        for p in "${bg_pids[@]}"; do [ "$p" = "$pm" ] || kept+=("$p"); done
        bg_pids=(${kept[@]+"${kept[@]}"})
    elif [ $# -gt 0 ]; then
        m "$@"
    fi
}

for suite in "$@"; do
    targets=$("$MAKE" -s --no-print-directory BUILD_DIR="$build_dir" SUITE="$suite" print-TARGETS \
        | sed -n 's/^TARGETS=//p')
    bg_gmapsupp=no bg_nsis=no bg_pmtiles=no
    if [ "$PARALLEL_GMAPSUPP" = 1 ] && [[ " $targets " == *" gmapsupp_zip "* ]]; then bg_gmapsupp=yes; fi
    if [ "$PARALLEL_NSIS" = 1 ] && [[ " $targets " == *" nsis "* ]]; then bg_nsis=yes; fi
    if [ "$PARALLEL_PMTILES" = 1 ] && [ $bg_gmapsupp = no ] && [ $bg_nsis = no ]; then bg_pmtiles=yes; fi
    fg=()
    for t in $targets; do
        if [ "$t" = gmapsupp_zip ] && [ $bg_gmapsupp = yes ]; then continue; fi
        if [ "$t" = nsis ] && [ $bg_nsis = yes ]; then continue; fi
        fg+=("$t")
    done
    if [ $bg_nsis = yes ]; then fg+=(map_pc); fi

    if [ $bg_gmapsupp = yes ]; then
        m map_hand
        m gmapsupp_zip &
        bg_pids+=("$!")
    fi
    build_fg ${fg[@]+"${fg[@]}"}
    if [ $bg_nsis = yes ]; then
        m nsis &
        bg_pids+=("$!")
    fi
done

for p in ${bg_pids[@]+"${bg_pids[@]}"}; do wait "$p"; done
bg_pids=()
trap - EXIT

if [ -n "$install_dir" ]; then
    "$MAKE" BUILD_DIR="$build_dir" INSTALL_DIR="$install_dir" SUITE="$install_suite" install
else
    echo "build-suites.sh: no install dir, so nothing is installed" >&2
fi
