#!/usr/bin/env bash
#
# dump-build-rules.sh - print what the build rules do for every suite, without
# building anything, so that a change to Makefile, mk/ or suites/ can be
# compared before and after (tools/diff-build-rules.py).
#
# For each suite, and for no SUITE at all, it prints:
#   vars     the final value of every variable the makefiles set
#   rules    make's file database: each target and its prerequisites
#   all      the commands make -n all prints (styles when there is no SUITE)
#   install  the commands make -n install prints
# The variables and the rules come from a goal that does not exist, and make -n
# runs no command but sub-makes (themselves with -n), so nothing is built or
# downloaded. The build, download and install directories point to a path that
# does not exist, so every target is out of date and its commands are listed;
# VERSION is fixed. PARALLEL_PMTILES=0 is for trees from before
# tools/build-suites.sh, where all ran pmtiles in the background: it keeps their
# output in a fixed order.
# The suites are taken JOBS at a time (default: nproc), each into a file of its
# own, and printed in order, so the output does not depend on JOBS.
#
# Run it in the build image, from the repository root:
#   docker run --rm -v "$PWD:/workspace" -u builder taiwan-topo:latest \
#       tools/dump-build-rules.sh > before.txt
#   (change the build rules, then the same > after.txt)
#   tools/diff-build-rules.py before.txt after.txt

set -u
cd "$(dirname "$0")/.."

D=$PWD/.dump-build-rules-nonexistent
if [ -e "$D" ]; then
    echo "dump-build-rules.sh: $D must not exist" >&2
    exit 1
fi
COMMON="VERSION=2000.01.01 PARALLEL_PMTILES=0 BUILD_DIR=$D/build DOWNLOAD_DIR=$D/download INSTALL_DIR=$D/install"

dumpvars=$(mktemp)
out=$(mktemp -d)
trap 'rm -rf "$dumpvars" "$out"' EXIT
cat > "$dumpvars" <<'MK'
$(foreach v,$(sort $(.VARIABLES)),$(if $(filter file override command,$(firstword $(origin $v))),$(info VAR $v=$($v))))
MK

suites=$(ls suites/*/*.mk suites/*.mk 2>/dev/null | xargs -n1 basename | sed 's/\.mk$//' \
    | grep -vx 'region\|batches' | sort)
# snapshot <suite> : the four sections of one suite ("" for no SUITE)
snapshot() {
    local s=$1 extra=""
    case "$s" in
        bbox*) extra="REGION=Snapshot LEFT=121.5 RIGHT=121.6 BOTTOM=25.1 TOP=25.2" ;;
        exp) extra="REGION=Snapshot LEFT=121.5 RIGHT=121.6 BOTTOM=25.1 TOP=25.2 MAP_LANG=zh" ;;
    esac
    echo "##### SUITE=$s vars"
    # shellcheck disable=SC2086
    make -f Makefile -f "$dumpvars" SUITE=$s $COMMON $extra zzz_no_such_goal 2>&1 \
        | grep -v "No rule to make target 'zzz_no_such_goal'"
    echo "##### SUITE=$s rules"
    # shellcheck disable=SC2086
    make -qp SUITE=$s $COMMON $extra zzz_no_such_goal 2>/dev/null \
        | awk '/^# Files/{f=1;next} /^# files hash-table stats/{f=0} f && /^[^#\t ].*:/' | sort
    if [ -z "$s" ]; then
        echo "##### SUITE= all"
        # shellcheck disable=SC2086
        make -n -k $COMMON styles 2>&1
    else
        echo "##### SUITE=$s all"
        # shellcheck disable=SC2086
        make -n -k SUITE=$s $COMMON $extra all 2>&1
        echo "##### SUITE=$s install"
        # shellcheck disable=SC2086
        make -n -k SUITE=$s $COMMON $extra install 2>&1
    fi
}

JOBS=${JOBS:-$(nproc 2>/dev/null || echo 4)}
n=0
for s in "" $suites; do
    n=$((n + 1))
    snapshot "$s" > "$out/$n" &
    while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do
        wait -n
    done
done
wait
for i in $(seq "$n"); do
    cat "$out/$i"
done
