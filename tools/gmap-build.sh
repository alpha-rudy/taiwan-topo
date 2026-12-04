#!/usr/bin/env bash
#
# gmap-build.sh - compile one Garmin map directory with mkgmap (MAP_BUILD in
# mk/garmin.mk), reusing the compiled tiles of a sibling suite when it can.
#
# Usage: gmap-build.sh <name> <pc|handheld> <map_dir> <done_file> <style_dir> <style_name> <dem_cfg>
#   name        the make target, for messages (map_hidem, map_lodem, ...)
#   pc          the PC map: global index, TDB and overview map (gmap, NSIS)
#   handheld    tiles only; gmapsupp builds its own index (gmapsupp)
#   map_dir     output directory, recreated
#   done_file   the target make touches afterwards; recorded in the tile cache
#   style_dir   the mkgmap style, copied to <map_dir>/style/<style_name>
#   dem_cfg     mkgmaps/<dem_cfg> holds the DEM options; "" for a map without DEM
#
# The rest comes from the environment, set by GMAP_BUILD_ENV in mk/garmin.mk:
#   ROOT_DIR TOOLS_DIR SED_CMD JAVACMD_OPTIONS MKGMAP_JAR MKGMAP_JOBS
#   TYP TYP_FILE MAPID CODE_PAGE NTL NAME_SHORT NAME_LONG NAME_WORD VERSION
#   TILES_DIR COMMON_TILES GMAPDEM_DIR (the region's HGT files, unzipped)
#   USE_GMAP_TILE_CACHE GMAP_TILE_CACHE_DIR, and the tile cache key inputs
#   ELEVATION_FILE BOUNDING_BOX POLY_FILE LEFT BOTTOM RIGHT TOP
#
# Tile cache (USE_GMAP_TILE_CACHE=1). A region's sibling suites often differ
# only in TYP and MAPID, which do not change the compiled tiles. After a full
# build, GMAP_TILE_CACHE_DIR/<key>.env records where the tiles are (and, for a
# map with DEM, nodem_<key>.env too); a later map with the same key clones them
# with tools/gmap-clone-tiles.py instead of running mkgmap on the tiles again:
#   handheld, same key            clone the tiles
#   no DEM, a DEM sibling built   clone with --strip-dem; a PC map also takes
#                                 the sibling's overview tiles (ovm_*, stored
#                                 at its build) and runs only the index/TDB step
#   otherwise                     full mkgmap build, recorded for the next ones

set -euo pipefail

if [ $# -ne 7 ]; then
    sed -n '6,13p' "$0" >&2
    exit 2
fi
name=$1 mode=$2 map_dir=$3 done_file=$4 style_dir=$5 style_name=$6 dem_cfg=$7
case "$mode" in pc|handheld) ;; *) echo "gmap-build.sh: mode must be pc or handheld, not $mode" >&2; exit 2;; esac

# Expanded as ${java_opts[@]+"${java_opts[@]}"}: under set -u, bash before 4.4
# (macOS ships 3.2) calls an empty array unbound.
read -r -a java_opts <<< "$JAVACMD_OPTIONS"

rm -rf "$map_dir"
mkdir -p "$map_dir"
cd "$map_dir"

# The TYP file, with this map's family id and code page
"$SED_CMD" \
    -e "s|ä|a|g" \
    -e "s|é|e|g" \
    -e "s|ß|b|g" \
    -e "s|ü|u|g" \
    -e "s|ö|o|g" \
    -e "s|FID=.*|FID=$MAPID|g" \
    -e "s|CodePage=.*|CodePage=$CODE_PAGE|g" < "$TYP_FILE" > "$TYP.txt"
java ${java_opts[@]+"${java_opts[@]}"} -jar "$MKGMAP_JAR" \
    --code-page="$CODE_PAGE" \
    --product-id=1 \
    --family-id="$MAPID" \
    "$TYP.txt"
rm -f osmmap.img osmmap.tdb
cp "$TYP.typ" "$MAPID.TYP"

key() {
    printf '%s\n' "$@" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-16
}
cache_dir=$GMAP_TILE_CACHE_DIR
cache_key=$(key "$ELEVATION_FILE" "$GMAPDEM_DIR" "$style_name" "$dem_cfg" "$CODE_PAGE" "$NTL" \
    "$BOUNDING_BOX" "$POLY_FILE" "$LEFT" "$BOTTOM" "$RIGHT" "$TOP")
nodem_key=$(key "$ELEVATION_FILE" "$style_name" "$CODE_PAGE" "$NTL" \
    "$BOUNDING_BOX" "$POLY_FILE" "$LEFT" "$BOTTOM" "$RIGHT" "$TOP")
cache_meta=$cache_dir/$cache_key.env
nodem_meta=$cache_dir/nodem_$nodem_key.env

# Loads a cache record into src_*; true when its tiles are still usable: still
# there, and built after the region's tiles and the style last changed (the key
# has only the style's name; a file edited in it makes the tiles stale).
load_cached() {
    src_dir="" src_mapid="" src_done="" src_ovm=""
    # shellcheck disable=SC1090
    . "$1"
    [ -n "$src_dir" ] && [ -d "$src_dir" ] && [ -f "$src_done" ] && [ ! "$COMMON_TILES" -nt "$src_done" ] \
        && [ -z "$(find "$style_dir" -newer "$src_done" -print -quit)" ]
}

if [ "$USE_GMAP_TILE_CACHE" = "1" ] && [ "$mode" = handheld ] && [ -f "$cache_meta" ] \
        && load_cached "$cache_meta"; then
    echo "MAP_BUILD ($name): cloning compiled tiles from $src_mapid -> $MAPID"
    python3 "$TOOLS_DIR/gmap-clone-tiles.py" "$src_dir" "$src_mapid" "$map_dir" "$MAPID"
    exit 0
fi

if [ "$USE_GMAP_TILE_CACHE" = "1" ] && [ -z "$dem_cfg" ] && [ -f "$nodem_meta" ] \
        && load_cached "$nodem_meta"; then
    if [ "$mode" = handheld ]; then
        echo "MAP_BUILD ($name): cloning compiled tiles (strip-dem) from $src_mapid -> $MAPID"
        python3 "$TOOLS_DIR/gmap-clone-tiles.py" --strip-dem "$src_dir" "$src_mapid" "$map_dir" "$MAPID"
        exit 0
    elif [ -n "$src_ovm" ] && [ -d "$src_ovm" ]; then
        echo "MAP_BUILD ($name): cloning PC tiles (strip-dem + ovm) from $src_mapid -> $MAPID"
        python3 "$TOOLS_DIR/gmap-clone-tiles.py" --strip-dem --ovm-dir "$src_ovm" "$src_dir" "$src_mapid" "$map_dir" "$MAPID"
        java ${java_opts[@]+"${java_opts[@]}"} -jar "$MKGMAP_JAR" \
            --code-page="$CODE_PAGE" \
            --license-file="$ROOT_DIR/docs/license.txt" \
            --index \
            --tdbfile \
            --improve-overview \
            --remove-ovm-work-files \
            --show-profiles=1 \
            --product-id=1 \
            --family-id="$MAPID" \
            --family-name="$NAME_SHORT" \
            --series-name="$NAME_SHORT" \
            --description="$NAME_LONG" \
            --overview-mapname="$NAME_WORD" \
            --overview-mapnumber="${MAPID}0000" \
            --product-version="$VERSION" \
            "$MAPID"*.img
        exit 0
    fi
fi

# Full build
mkdir -p "$map_dir/style"
cp -a "$style_dir" "$map_dir/style/$style_name"
cp "$ROOT_DIR/styles/style-translations" "$map_dir/"
"$SED_CMD" \
    -e "s|__root_dir__|$ROOT_DIR|g" \
    -e "s|__map_dir__|$map_dir|g" \
    -e "s|__version__|$VERSION|g" \
    -e "s|__style__|$style_name|g" \
    -e "s|__name_tag_list__|$NTL|g" \
    -e "s|__code_page__|$CODE_PAGE|g" \
    -e "s|__name_long__|$NAME_LONG|g" \
    -e "s|__name_short__|$NAME_SHORT|g" \
    -e "s|__name_word__|$NAME_WORD|g" \
    -e "s|__mapid__|$MAPID|g" < "$ROOT_DIR/mkgmaps/mkgmap.cfg" > mkgmap.cfg
if [ "$mode" = handheld ]; then
    # gmapsupp builds the index and overview of a handheld map itself
    "$SED_CMD" -e '/^index$/d' -e '/^tdbfile$/d' -e '/^improve-overview$/d' \
        -e '/^overview-mapname=/d' -e '/^overview-mapnumber=/d' -e '/^remove-ovm-work-files$/d' -i mkgmap.cfg
elif [ -n "$dem_cfg" ] && [ "$USE_GMAP_TILE_CACHE" = "1" ]; then
    # keep the overview tiles for the no-DEM PC sibling (moved to the cache below)
    "$SED_CMD" -e '/^remove-ovm-work-files$/d' -i mkgmap.cfg
fi
"$SED_CMD" -e "s|input-file: \(.*\)|input-file: $TILES_DIR/\1|g" < "$TILES_DIR/template.args" >> mkgmap.cfg
if [ -n "$dem_cfg" ]; then
    ln -s "$GMAPDEM_DIR" ./moi-hgt
    "$SED_CMD" "/__dem_section__/ r $ROOT_DIR/mkgmaps/$dem_cfg" -i mkgmap.cfg
fi
java ${java_opts[@]+"${java_opts[@]}"} -jar "$MKGMAP_JAR" \
    --code-page="$CODE_PAGE" \
    --max-jobs="$MKGMAP_JOBS" \
    -c mkgmap.cfg \
    --check-styles

if [ "$USE_GMAP_TILE_CACHE" = "1" ]; then
    mkdir -p "$cache_dir"
    ovm_store=""
    if [ "$mode" = pc ] && [ -n "$dem_cfg" ]; then
        ovm_store=$cache_dir/ovm_$nodem_key
        rm -rf "$ovm_store"
        mkdir -p "$ovm_store"
        mv "$map_dir"/ovm_"$MAPID"*.img "$ovm_store/" 2>/dev/null || true
    fi
    printf 'src_dir=%q\nsrc_mapid=%q\nsrc_done=%q\nsrc_ovm=%q\n' \
        "$map_dir" "$MAPID" "$done_file" "$ovm_store" > "$cache_meta.tmp"
    mv "$cache_meta.tmp" "$cache_meta"
    if [ -n "$dem_cfg" ]; then
        cp "$cache_meta" "$nodem_meta.tmp"
        mv "$nodem_meta.tmp" "$nodem_meta"
    fi
fi
