#!/bin/bash
#
# Build and publish taiwan-topo drops (normally run from cron).
#
#   build.sh daily                  dated drop -> share-mapdata/drops/
#   build.sh suites                 dated weekly drop -> share-mapdata/
#   build.sh world                  every region of WORLD_REGIONS -> share-mapdata/
#   build.sh <region>_suites [...]  the given regions only -> share-mapdata/
#
# Each drop goes to Dropbox and, when this machine's rclone config has a remote
# named rudyr2 (see docker/README.md), to Cloudflare R2 (data.rudymap.tw) too,
# for mirrors that sync from there instead of Dropbox.

set -e

REPO=$HOME/taiwan-topo
LOG_DIR=$HOME/log
REMOTE=rudybox:Apps/share-mapdata
REMOTE_R2=rudyr2:share-mapdata
LOCK_FILE=/tmp/taiwan-topo-build.lock

export PATH=~/bin:$PATH
export JAVA8_HOME=/usr/lib/jvm/java-8-openjdk-amd64/jre
export RCLONE_OPTS="--checksum --transfers 1 --checkers 1 --tpslimit 12 --low-level-retries 10"

usage() {
    echo "usage: build.sh daily | suites | <name>_suites | world | <region>_suites..." >&2
    [ -z "$1" ] || echo "build.sh: $1" >&2
    exit 1
}

# say <message...> : a timestamped line, as rclone itself logs nothing while it works
say() {
    echo "$(date +%H:%M:%S) $*"
}

# copy_list_last <dir> <dest> : copy <dir> with its lists last, each after what it
# names: first everything else, then each folder's files.json
# (rudymap_pmtiles_style/), then the md5sum list (md5sum.txt, <suite>_md5sum.txt),
# which names the files.json too. A mirror that sees a new list so finds every
# file it names already there; a list is not copied when what comes before it
# failed (#163).
copy_list_last() {
    rclone copy ${RCLONE_OPTS} --exclude '/*md5sum.txt' --exclude '/*/files.json' "$1" "$2" &&
        rclone copy ${RCLONE_OPTS} --include '/*/files.json' "$1" "$2" &&
        rclone copy ${RCLONE_OPTS} --include '/*md5sum.txt' "$1" "$2"
}

# copy_to <dir> <dest> : copy_list_last, logged before and after
copy_to() {
    local start=${SECONDS} rc=0
    say "upload: $1 ($(du -sh "$1" 2> /dev/null | cut -f1)) -> $2 ..."
    copy_list_last "$1" "$2" || rc=$?
    if [ ${rc} -ne 0 ]; then
        say "upload: $1 -> $2 FAILED (rc=${rc}) after $((SECONDS - start))s" >&2
        return 1
    fi
    say "upload: $1 -> $2 done in $((SECONDS - start))s"
}

has_r2() {
    rclone listremotes 2> /dev/null | grep -qx "${REMOTE_R2%%:*}:"
}

# whole_seconds <dir> : drop the fraction of a second from the modification time
# of every file in <dir>. Dropbox keeps whole seconds only and R2 keeps
# nanoseconds, so without this the two copies of a file would never show the
# same time.
whole_seconds() {
    python3 - "$1" << 'EOF'
import os, sys
for top, _, files in os.walk(sys.argv[1]):
    for name in files:
        path = os.path.join(top, name)
        st = os.stat(path)
        os.utime(path, ns=(st.st_atime_ns, st.st_mtime_ns // 10**9 * 10**9))
EOF
}

# match_r2_times <dir> <remote-dir> : give each file of <dir> on R2 the
# modification time it has on Dropbox, where the two differ. They differ when
# --checksum skipped a file on one side only (it was already there with the same
# content but another time), as for files that Dropbox once fetched from R2.
# Changing a time on R2 is done server side; on Dropbox it would mean uploading
# the file again.
match_r2_times() {
    local list rc=0
    list=$(mktemp) || return 1
    ( cd "$1" && find . -type f -printf '%P\n' ) > "${list}"
    python3 - "${list}" "${REMOTE}/$2" "${REMOTE_R2}/$2" << 'EOF' || rc=1
import datetime, json, re, subprocess, sys

listing, dropbox, r2 = sys.argv[1:4]

def parse(stamp):
    # rclone gives nanoseconds and Z, which python 3.10 can't read
    stamp = re.sub(r"(\.\d{6})\d+", r"\1", stamp).replace("Z", "+00:00")
    return datetime.datetime.fromisoformat(stamp)

def times(remote):
    out = subprocess.run(["rclone", "lsjson", "-R", "--files-only", "--files-from-raw",
                          listing, remote], check=True, capture_output=True, text=True).stdout
    return {f["Path"]: (f["Size"], parse(f["ModTime"])) for f in json.loads(out)}

db, r2t = times(dropbox), times(r2)
todo = [(p, db[p][1]) for p in sorted(db)
        if p in r2t and r2t[p][0] == db[p][0] and r2t[p][1] != db[p][1]]
failed = 0
for path, when in todo:
    stamp = when.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")
    if subprocess.run(["rclone", "touch", "--no-create", "-t", stamp,
                       "%s/%s" % (r2.rstrip("/"), path)]).returncode:
        print("upload: could not set the time of %s on R2" % path, file=sys.stderr)
        failed += 1
print("upload: %d of %d files on R2 given their Dropbox time" % (len(todo) - failed, len(todo)))
sys.exit(1 if failed else 0)
EOF
    rm -f "${list}"
    return ${rc}
}

# upload <dir> <remote-dir> : copy <dir> to Dropbox and R2 side by side, both from
# these local files: neither waits on the other, and both keep the files' own
# modification times, which the mirrors compare. Never copy one remote to the
# other, nor have one fetch from the other: the copy would get the time of
# copying (#167). Afterwards any file whose time still differs takes Dropbox's
# time on R2 too.
#
# A failed R2 upload is reported and does not fail the upload. When Dropbox
# fails, this still waits for R2 and then fails, so R2 may then hold a newer drop
# than Dropbox.
upload() {
    local start=${SECONDS} r2="" r2_ok rc=0
    if [ ! -d "$1" ]; then
        echo "upload: $1 is not a directory" >&2
        return 1
    fi
    whole_seconds "$1"
    r2_ok=$(mktemp)
    if has_r2; then
        { copy_to "$1" "${REMOTE_R2}/$2" && echo ok > "${r2_ok}"; } &
        r2=$!
    else
        say "upload: no ${REMOTE_R2%%:*} remote, Dropbox only"
    fi
    copy_to "$1" "${REMOTE}/$2" || rc=1
    [ -z "${r2}" ] || wait "${r2}" || true
    if [ -n "${r2}" ]; then
        if [ ! -s "${r2_ok}" ]; then
            say "upload: R2 upload of $1 failed, ignored" >&2
        elif [ ${rc} -eq 0 ]; then
            match_r2_times "$1" "$2" || say "upload: R2 times of $1 not all matched, ignored" >&2
        fi
    fi
    rm -f "${r2_ok}"
    [ ${rc} -eq 0 ] || return 1
    say "upload: $1 finished in $((SECONDS - start))s"
}

# world_regions : every overseas region, in the order suites/batches.mk lists
# them. A region's suites install into install-<region>/ (SUITE_BUILD in
# batches.mk) whatever INSTALL_DIR says; only taiwan honours INSTALL_DIR.
world_regions() {
    ./tools/docker-make -s print-WORLD_REGIONS | sed -n 's/^WORLD_REGIONS=//p'
}

# build_regions <region>... : for each region in turn, remove the previous
# build*/ and install*/ (not the downloaded extracts) to keep the disk from
# filling up, then build it and upload install-<region>/. Stops at the first
# failure and keeps that region's build*/ and install*/, to be looked into or
# uploaded by hand (the next run's tree reset deletes them).
build_regions() {
    local r
    while [ $# -gt 0 ]; do
        r=$1
        say "region ${r}: start"
        rm -rf build*/ install*/
        if ! { ./tools/docker-make "${r}_suites" && upload "install-${r}" ""; }; then
            say "Regional drop FAILED at: ${r}" >&2
            echo "To redo it and the rest: build.sh $(printf '%s_suites ' "$@")" >&2
            exit 1
        fi
        say "region ${r}: done"
        shift
    done
    echo "Completed with regional drop."
}

# dated_drop <target> <remote-dir> : build into install/vYYYY.MM.DD and upload with an index
dated_drop() {
    local dir
    dir=install/v$(date +%Y.%m.%d)
    rm -rf "${dir}"
    mkdir -p "${dir}"
    ./tools/docker-make INSTALL_DIR="/workspace/${dir}" "$1"
    ( cd "${dir}" && tree -L 1 -H . \
        | sed -e 's,<br>.*href="\./.*/".*</a>.*<br>,<br>,' -e 's,<a .*href="\.".*>\.</a>,,' > files.html )
    upload "${dir}" "$2"
    echo "Completed with $1 drop."
}

# start_mem_logger : log memory and disk use every 10 seconds until build.sh exits,
# for whatever reason (the build machine is not shut down after a build)
start_mem_logger() {
    local log
    mkdir -p "${LOG_DIR}"
    log=${LOG_DIR}/mem_$(date +%d).log
    date > "${log}"
    while sleep 10; do { date +'DS: %H:%M:%S'; free -h; df -h /; } >> "${log}"; done > /dev/null 2>&1 9>&- &
    MEM_LOGGER=$!
    trap 'kill "${MEM_LOGGER}" 2> /dev/null || true' EXIT
}

reset_tree() {
    ./tools/docker-make distclean-extracts
    git clean -fd
    git checkout master -- .
    git pull --rebase
}

# --- main ---
# Everything runs inside main(), called on the last line: bash then has the whole
# script parsed before anything runs, so the tree reset's git pull, or an edit
# during a (long) build, can't make the running copy execute half-old/half-new code.

main() {
    local mode="" regions t

    cd "${REPO}"

    # Only one build at a time: they all share this working tree, and a second
    # run's tree reset deletes build*/ install*/ under the first one.
    exec 9> "${LOCK_FILE}"
    if ! flock -n 9; then
        echo "build.sh: another build is running (${LOCK_FILE}), giving up" >&2
        exit 1
    fi

    # Check the targets before the destructive tree reset.
    [ $# -ge 1 ] || usage
    case "$1" in
        daily|world)
            [ $# -eq 1 ] || usage "$1 must be the only target"
            mode=$1
            ;;
        world_suites)
            # make's world_suites installs into install-<region>/, never into the
            # dated drop, which would upload an empty index over the weekly one.
            usage "world_suites is not supported, use: build.sh world"
            ;;
        *suites)
            regions=" $(world_regions) "
            for t in "$@"; do
                if [[ "${t}" == *_suites && "${regions}" == *" ${t%_suites} "* ]]; then
                    mode=${mode:-regions}
                    [ "${mode}" == regions ] || usage "a region can't be built with $1"
                else
                    [ $# -eq 1 ] || usage "only regions (<region>_suites) can be built together"
                    mode=dated
                fi
            done
            ;;
        *)
            usage "unknown target: $1"
            ;;
    esac

    start_mem_logger
    reset_tree

    case "${mode}" in
        daily)   dated_drop daily "drops/" ;;
        dated)   dated_drop "$1" "" ;;
        regions) build_regions "${@%_suites}" ;;
        world)
            regions=$(world_regions)
            [ -n "${regions// /}" ] || { echo "build.sh: no WORLD_REGIONS from make" >&2; exit 1; }
            # shellcheck disable=SC2086
            build_regions ${regions}
            ;;
    esac
}

main "$@"; exit
