#!/bin/bash

set -ex

TARGET=$1
[[ "${TARGET}" == *"suites"* ]] || [ "${TARGET}" == "daily" ] || [ "${TARGET}" == "world" ] || exit 1

export PATH=~/bin:$PATH
export JAVA8_HOME=/usr/lib/jvm/java-8-openjdk-amd64/jre
export RCLONE_OPTS="--checksum --transfers 1 --checkers 1 --tpslimit 12 --low-level-retries 10"

# Each drop goes to Dropbox and, when this machine's rclone config has a remote
# named rudyr2 (see docker/README.md), to Cloudflare R2 (data.rudymap.tw) too,
# for mirrors that sync from there instead of Dropbox. Without rudyr2 the
# build does what it did before. A failed R2 upload is reported and does not
# fail the build.
upload_r2() {
    if rclone listremotes | grep -qx 'rudyr2:'; then
        copy_list_last "rudyr2:share-mapdata/$1" || echo "R2 upload to share-mapdata/$1 failed"
    fi
}

# Upload the current directory to both, side by side and both from these local
# files: neither waits on the other, and both keep the files' own modification
# times, which the mirrors compare. Never copy one remote to the other; the copy
# would take the time of copying. When Dropbox fails, this still waits for R2
# and then fails the build, so R2 may be newer than Dropbox. It waits for the R2
# upload only, as the memory log below runs in the background until shutdown.
publish() {
    upload_r2 "$1" &
    local r2=$!
    copy_list_last "rudybox:Apps/share-mapdata/$1" || { wait "$r2"; return 1; }
    wait "$r2"
}

# Copy the current directory with its lists last, each after what it names: first
# everything else, then each folder's files.json (rudymap_pmtiles_style/), then the
# md5sum list (md5sum.txt, <suite>_md5sum.txt), which names the files.json too. A
# mirror that sees a new list so finds every file it names already there; a list
# is not copied when what comes before it failed (#163).
copy_list_last() {
    rclone copy ${RCLONE_OPTS} --exclude '/*md5sum.txt' --exclude '/*/files.json' . "$1" &&
        rclone copy ${RCLONE_OPTS} --include '/*/files.json' . "$1" &&
        rclone copy ${RCLONE_OPTS} --include '/*md5sum.txt' . "$1"
}

date > log/mem_$(date +%d).log
while sleep 10; do { date +'DS: %H:%M:%S'; free -h; df -h /; } >> log/mem_$(date +%d).log; done > /dev/null 2> /dev/null &
# background logging is fine, as build machine would be shutdown after building

cd ~/taiwan-topo
./tools/docker-make distclean-extracts
git clean -fd
git checkout master -- .
git pull --rebase

INSTALL_DIR=install/v$(date +%Y.%m.%d)
rm -rf ${INSTALL_DIR}
mkdir -p ${INSTALL_DIR}

if [[ "${TARGET}" == *"suites"* ]]; then
    ./tools/docker-make INSTALL_DIR=/workspace/${INSTALL_DIR} ${TARGET}
    ./tools/docker-make exps || echo make exps failed
    cd ${INSTALL_DIR}
    tree -L 1 -H . | sed -e 's,<br>.*href="\./.*/".*</a>.*<br>,<br>,' -e 's,<a .*href="\.".*>\.</a>,,' > files.html
    publish
    echo "Completed with weekly drop."
elif [ "${TARGET}" == "daily" ]; then
    ./tools/docker-make INSTALL_DIR=/workspace/${INSTALL_DIR} ${TARGET}
    ./tools/docker-make exps || echo make exps failed
    cd ${INSTALL_DIR}
    tree -L 1 -H . | sed -e 's,<br>.*href="\./.*/".*</a>.*<br>,<br>,' -e 's,<a .*href="\.".*>\.</a>,,' > files.html
    publish drops/
    echo "Completed with daily drop."
elif [ "${TARGET}" == "world" ]; then
    for i in annapurna alps_core alps_western alps_eastern alps_fareast elbrus fujisan kashmir kumano nikko_oze; do
    	./tools/docker-make ${i}_suites
        cd install-${i}
        publish
	cd ..
    done
    echo "Completed with weekly world drop."
fi
