#!/bin/bash

set -ex

TARGET=$1
[[ "${TARGET}" == *"suites"* ]] || [ "${TARGET}" == "daily" ] || [ "${TARGET}" == "world" ] || exit 1

export PATH=~/bin:$PATH
export JAVA8_HOME=/usr/lib/jvm/java-8-openjdk-amd64/jre
export RCLONE_OPTS="--checksum --transfers 1 --checkers 1 --tpslimit 12 --low-level-retries 10"

# A second copy of each drop on Cloudflare R2 (data.rudymap.tw), for mirrors
# that sync from there instead of Dropbox. Only when this machine's rclone
# config has a remote named rudyr2 (see docker/README.md); without it the build
# does what it did before. Dropbox stays the release: a failed R2 upload is
# reported and does not fail the build. R2 goes first, as it takes the upload
# faster; Dropbox is still copied from the same local files, so both keep the
# files' own modification times, which the mirrors compare.
upload_r2() {
    if rclone listremotes | grep -qx 'rudyr2:'; then
        copy_list_last "rudyr2:share-mapdata/$1" || echo "R2 upload to share-mapdata/$1 failed"
    fi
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
    upload_r2
    copy_list_last rudybox:Apps/share-mapdata/
    echo "Completed with weekly drop."
elif [ "${TARGET}" == "daily" ]; then
    ./tools/docker-make INSTALL_DIR=/workspace/${INSTALL_DIR} ${TARGET}
    ./tools/docker-make exps || echo make exps failed
    cd ${INSTALL_DIR}
    tree -L 1 -H . | sed -e 's,<br>.*href="\./.*/".*</a>.*<br>,<br>,' -e 's,<a .*href="\.".*>\.</a>,,' > files.html
    upload_r2 drops/
    copy_list_last rudybox:Apps/share-mapdata/drops/
    echo "Completed with daily drop."
elif [ "${TARGET}" == "world" ]; then
    for i in annapurna alps_core alps_western alps_eastern alps_fareast elbrus fujisan kashmir kumano nikko_oze; do
    	./tools/docker-make ${i}_suites
        cd install-${i}
        upload_r2
        copy_list_last rudybox:Apps/share-mapdata/
	cd ..
    done
    echo "Completed with weekly world drop."
fi
