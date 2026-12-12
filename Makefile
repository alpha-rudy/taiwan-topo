# taiwan-topo build entry point. Run ./tools/docker-make (make inside the
# build image) with no target for the list of entry points.
#
# The rules live in mk/, included below in dependency order: a module may use
# in its prerequisites only what an earlier one defined.
#   config.mk     tool paths, JVM options, top-level directories
#   helpers.mk    small make functions shared by the modules
#   suite.mk      loads the suite (SUITE=...) after its region, and the batches
#   names.mk      version, map names, region bounds, every output file name
#   download.mk   extracts, contours, sea/bounds, land polygons
#   osm.mk        extract -> region clip -> names -> sed (shared OSM pipeline)
#   garmin.mk     splitter + mkgmap: gmap, gmapsupp, NSIS installer
#   mapsforge.mk  Mapsforge .map (with or without mftool)
#   poi.mk        Mapsforge POI v3/v2, Locus POI
#   pmtiles.mk    vector tiles, DEM tiles, glyphs, sprites, PMTiles style zip
#   styles.mk     Mapsforge theme zips
#   package.mk    the zips and app packages built from the above
#   docs.mk       region pages and the legend
#   install.mk    install: collect a release into INSTALL_DIR
#   gpx.mk        GPX overlay maps (manual use)
#   entry.mk      all, the steps tools/build-suites.sh runs, daily, cleaning

SHELL := /usr/bin/env bash

# Delete a target whose recipe fails part way, so the next make rebuilds it
# instead of trusting a truncated file. This applies to every target: GNU make
# ignores any prerequisites listed after .DELETE_ON_ERROR.
.DELETE_ON_ERROR:

include mk/config.mk
include mk/helpers.mk
include mk/suite.mk
include mk/names.mk
include mk/download.mk
include mk/osm.mk
include mk/garmin.mk
include mk/mapsforge.mk
include mk/poi.mk
include mk/pmtiles.mk
include mk/styles.mk
include mk/package.mk
include mk/docs.mk
include mk/install.mk
include mk/gpx.mk
include mk/entry.mk

# Plain `make` (and ./tools/docker-make with no target) prints this help.
# Without it the default goal would be the first rule make reads: the first
# region's <region>_suites from suites/, a full build of that region + install.
.DEFAULT_GOAL := help

# The regions that have a <region>_suites target, from their *_SUITES lists
SUITE_REGIONS = $(sort $(shell echo $(patsubst %_SUITES,%,$(filter %_SUITES,$(.VARIABLES))) | tr A-Z a-z))

.PHONY: help
help:
	@echo 'Usage: ./tools/docker-make [VAR=value ...] <target> ...'
	@echo ''
	@echo 'One suite (SUITE=<name>, defined in suites/<region>/<name>.mk):'
	@echo '  all                    every target listed in the suite TARGETS'
	@echo '  install                copy the built files and pages into INSTALL_DIR'
	@echo '  mapsforge_zip pmtiles gmap gmapsupp_zip nsis ...'
	@echo '                         a single product'
	@echo ''
	@echo 'Batches:'
	@echo '  <region>_suites        every suite of a region, then install; regions:'
	@echo '$(SUITE_REGIONS)' | fmt -w 50 | sed 's/^/                           /'
	@echo '  world_suites           every overseas region (WORLD_REGIONS in suites/batches.mk)'
	@echo '  daily                  the Taiwan daily drop'
	@echo '  styles                 all Mapsforge theme zips'
	@echo '  taginfo                docs/taginfo.json, the OSM tags we read (also run by daily)'
	@echo ''
	@echo 'Cleaning (each distclean* also removes <BUILD_DIR>* and <INSTALL_DIR>*):'
	@echo '  clean                  remove <BUILD_DIR>-<SUITE> and <INSTALL_DIR>-<SUITE>'
	@echo '  distclean-extracts     ... and download/extracts'
	@echo '  distclean-elevations   ... and download/osm_elevations'
	@echo '  distclean              ... and all of download/'
	@echo ''
	@echo 'Debugging:'
	@echo '  print-VAR              print a variable, e.g. SUITE=taiwan print-MAPSFORGE'
	@echo '  make -n ...            show the commands without running them'
	@echo ''
	@echo 'Common variables: SUITE BUILD_DIR INSTALL_DIR VERSION (default: today)'

# make SUITE=taiwan print-MAPSFORGE -> MAPSFORGE=<path of the .map>
print-%:
	@:$(info $*=$($*))
