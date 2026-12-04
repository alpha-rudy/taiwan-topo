# How the build is organized

## Running it

Builds run inside the build image (`docker/Dockerfile`, built by
`tools/docker-build`); `tools/docker-make` runs `make` there with the repository
mounted at `/workspace`:

    ./tools/docker-make                          # the list of entry points
    ./tools/docker-make SUITE=taiwan mapsforge   # one product of one suite
    ./tools/docker-make SUITE=taiwan all         # everything the suite ships
    ./tools/docker-make fujisan_suites           # every suite of a region + install
    ./tools/docker-make SUITE=taiwan print-MAPSFORGE   # where a file is written
    ./tools/docker-make -n SUITE=taiwan all      # the commands, without running them

Outside the image the build needs GNU make 4.3 or newer (the image has 4.4.1):
`mk/package.mk` writes the five CartoType packages with one grouped target
(`&:`), which older versions take as five separate targets, so that with `-j`
the recipe may run several times at once.

A **suite** is one build configuration, `suites/<region>/<suite>.mk`: what sets
it apart from the region's other suites, such as the map language, the Garmin
style and MAPID, and `TARGETS` (what `all` builds). A **region** is a directory
`suites/<region>/`: its suites share the area and data sources, written once in
`suites/<region>/region.mk`, and build into one directory, `build-<region>`.
`SUITE=<suite>` loads the region's `region.mk`, then the suite's own file. A
**batch** is the suites built together for a release: `suites/batches.mk` lists
each region's (`<REGION>_SUITES`, built by `<region>_suites`) and the overseas
regions `world_suites` builds (`WORLD_REGIONS`). See
[ADDING_NEW_REGION.md](ADDING_NEW_REGION.md).

`SUITE=<suite> all` builds a suite's targets one after another.
`<region>_suites` runs `tools/build-suites.sh`, which builds the region's suites
in order and overlaps the light work with the heavy steps: a suite's
`gmapsupp_zip` and `nsis` run in the background once its handheld / PC map is
built, and `pmtiles` beside the rest of its suite when the suite puts neither in
the background (`PARALLEL_GMAPSUPP`, `PARALLEL_NSIS`, `PARALLEL_PMTILES` set to
0 turn each off).

## Where the rules are

`Makefile` holds only the global settings, the include list and `help`. The
rules are in `mk/`, included in this order; a module may use in its
prerequisites only what an earlier one defined (make expands a prerequisite
list as it reads it).

| File | What it holds |
|---|---|
| `mk/config.mk` | tool paths, JVM and thread settings, top-level directories |
| `mk/helpers.mk` | `LOG_STEP`, `hash`, `stamp`, `require`, `style_files`, `UPPER`, `COMMA` |
| `mk/suite.mk` | `SUITE_BUILD`, loading the suite and its `region.mk`, `suites/batches.mk`, Garmin style presets, `MAP_LANG` / `READING_LANG` |
| `mk/names.mk` | `VERSION`, map names, region bounds, every output file name |
| `mk/download.mk` | extracts, contours, sea / bounds, land polygons |
| `mk/osm.mk` | the shared OSM pipeline (below) and `meta.osm` |
| `mk/garmin.mk` | MAPID scheme, splitter, `MAP_BUILD` (mkgmap via `tools/gmap-build.sh`), gmap, gmapsupp, NSIS |
| `mk/mapsforge.mk` | Mapsforge `.map`, with or without mftool; land/sea layer |
| `mk/poi.mk` | Mapsforge POI v3 and v2, Locus POI |
| `mk/pmtiles.mk` | PMTiles archive, DEM tiles, glyphs, sprites, PMTiles style zip |
| `mk/styles.mk` | Mapsforge theme zips: copied (`STYLE_COPY`) or made from the Rudy theme by `styles/<variant>/derive.sed` (`STYLE_DERIVED`) |
| `mk/package.mk` | the zips and app packages (GTS, CartoType, Locus) |
| `mk/docs.mk` | region pages (`<suite>_topo.html`) and the legend |
| `mk/install.mk` | `install`: collect a release into `INSTALL_DIR` |
| `mk/gpx.mk` | GPX overlay maps, built by hand ([GPXOverlay.md](../GPXOverlay.md)) |
| `mk/entry.mk` | `all`, the steps `tools/build-suites.sh` runs, `daily`, `world_suites`, cleaning |

## Data flow

The OSM pipeline every product starts from (`mk/osm.mk`). The extract and its
cleaned copy are in `download/extracts/`, kept until `distclean-extracts`; the
rest is in `BUILD_DIR`:

    download/extracts/<extract>.o5m
      -> <extract>_extra.osm.pbf        cleaned (Taiwan's also gets precompiled/ layers)
      -> latest-<REGION>.osm.pbf        clipped to the suite's bbox / polygon
      -> latest-<REGION>_name.osm.pbf   names completed (download/wikidata/ cache)
      -> latest-<REGION>-sed.osm.pbf    tags processed (osm_scripts/process_osm.*)

The products:

- **Garmin** (`mk/garmin.mk`), from `_name.osm.pbf` and the contours:
  `<REGION>.o5m` -> `tiles/` (splitter) -> `tiles-<MAPID>/` -> mkgmap
  (`MAP_BUILD`) into a PC map directory (`*_hidem`, or `*_nodemhr` without
  DEM: gmap, NSIS) and a handheld one (`*_lodem` / `*_nodemlr`: gmapsupp).
- **Mapsforge** (`mk/mapsforge.mk`), from `-sed.osm.pbf`, `meta.osm` and the
  contour / sea layer. With mftool (the build image has it) the OSM layer and
  the contour / sea layer are written separately and merged into the `.map`,
  the second cached; without it `*_zls.osm.pbf` holds both and is written once.
- **PMTiles** (`mk/pmtiles.mk`): `*_zls.osm.pbf`, route labels from
  `-sed.osm.pbf`, and `dem/<region>_dem.pmtiles` (from `hgt/*.zip`).
- **POI** (`mk/poi.mk`): `-sed.osm.pbf` -> `-poi.osm.pbf` -> `.poi` (v3,
  shared by sibling suites) -> `_v2.poi` and the Locus `.db`.

`mk/package.mk` zips these into the published files (`*.map.zip`,
`*.poi.zip`, the GTS `*.zip`, CartoType `*.cpkg`, Locus `*_locus.zip`), and
`install` copies them with the pages, the style zips and the HGT.

## Caches that outlive a build

Some results are kept so that an unchanged input is not rebuilt: the DEM, the
contour / sea layer and the Garmin tiles are keyed by their inputs, and the
Wikidata cache only fetches what it does not have yet. All but the Garmin tile
cache live outside `BUILD_DIR`, which every weekly build wipes
(`distclean-extracts`):

| Cache | Location | Removed by |
|---|---|---|
| DEM tiles | `download/dem-cache/` | `distclean` |
| Mapsforge contour / sea layer | `download/osm_elevations/mapsforge_cache/` | `distclean-elevations`, `distclean` |
| Wikidata labels | `download/wikidata/` | `distclean` |
| Garmin tiles of sibling suites | `<BUILD_DIR>/<REGION>/gmap_tile_cache/` | with `BUILD_DIR` |

## Helpers (mk/helpers.mk)

- `$(LOG_STEP)`: the first line of a recipe, `DS: 12:34:56 <target file>`.
- `$(call require,VAR ...)`: a recipe line that stops with
  `<target>: VAR is not set` before the recipe runs, when a variable is empty.
- `$(call hash,"$(A)" "$(B)")`: a 12-digit SHA-256 of the values, for file
  names that change with their inputs.
- `$(call stamp,<dir>,<value>)`: a prerequisite that changes with a value no
  input file carries (`VERSION`, the PMTiles schema code, the attribution), so
  the target is rebuilt when it does.
- `$(call style_files,styles/<dir>)`: the directory and every file in it, as
  prerequisites of the theme zips and Garmin maps built from that style.
- `print-VAR` (a target, in `Makefile`): print a variable's final value.

## Checking a change to the build rules

`tools/dump-build-rules.sh` prints, for every suite, the final value of each
variable, the rule database (targets and prerequisites) and the commands
`make -n all` / `install` would run, without building anything. Take one
before and one after a change, in the build image, and compare them:

    docker run --rm -v "$PWD:/workspace" -u builder taiwan-topo:latest \
        tools/dump-build-rules.sh > before.txt
    (change Makefile, mk/ or suites/)
    docker run --rm -v "$PWD:/workspace" -u builder taiwan-topo:latest \
        tools/dump-build-rules.sh > after.txt
    tools/diff-build-rules.py before.txt after.txt

A pure refactor leaves nothing; differences a change should make are let
through with `--allow REGEX`.
