# base (0x2000) + region x lang x style
# where, ...
# - 1st hex, dem -> moi(1), srtm(2)
# - 2nd hex, region -> taiwan(0), taipei(1), kyushu(2), Beibeiji(3), Yushan(4), bbox(f)
# - 3rd hex, lang -> en(0), zh(1),
# - 4th hex, style -> jing(0), outdoor(1), odc(2), bw(3), odc_dem(4), bw_dem(5), bc(6), bc_dem(7), exp(8)

# for foreign region:
# - 1st hex, fix -> 0 
# - 1st/2nd hex, dem/lang/style -> aw3d30_na_bc_dem(10), aw3d30_en_bc_dem(20)
# - 3rd/4th hex, region -> kumano(1), annapurna(2), kashmir(3), fujisan(4) 

SHELL := /usr/bin/env bash

# suggestion: no more than CPU*2
MAPWRITER_THREADS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 8)
# suggestion: doesn't matter
SPLITTER_THREADS ?= 8
# suggestion: 8 balances CPU vs ~21 GiB JVM memory (with -Xmx24G below)
MKGMAP_JOBS ?= 8
# finetune options: stay under the 32 GiB HotSpot Compressed OOPs threshold
# (~21 GiB peak RSS on mkgmap instead of ~53 GiB, and ~5% faster)
JAVACMD_OPTIONS ?= -Xmx24G -server -Dfile.encoding=UTF-8
# gmapsupp only builds the MDR index and packs precompiled .img tiles
# (~1.4 GiB peak RSS on full Taiwan); cap heap at 4G so background gmapsupp
# jobs do not contend with a foreground mkgmap MAP_BUILD (-Xmx24G).
GMAPSUPP_JAVACMD_OPTIONS ?= -Xmx4G -server -Dfile.encoding=UTF-8

# directory variables
ROOT_DIR := $(shell pwd)
TOOLS_DIR := $(ROOT_DIR)/tools
OSMOSIS_POI_V2_CMD := $(TOOLS_DIR)/osmosis-0.48.3-poiv2/bin/osmosis
OSMOSIS_CMD := $(TOOLS_DIR)/osmosis-0.49.2/bin/osmosis
ifeq ($(shell uname),Darwin)
OSMCONVERT_CMD := $(TOOLS_DIR)/osmconvert-0.8.11/osx/osmconvert
else
OSMCONVERT_CMD := $(TOOLS_DIR)/osmconvert-0.8.11/linux/osmconvert64
endif
MKGMAP_JAR := $(TOOLS_DIR)/mkgmap-r4924/mkgmap.jar
SPLITTER_JAR := $(TOOLS_DIR)/splitter-r654/splitter.jar
LOCUS_POI_CONVERTER := python3 $(TOOLS_DIR)/poi_converter-0.6.1/poiconverter.py
POLIES_DIR := $(ROOT_DIR)/polies
BUILD_DIR ?= $(ROOT_DIR)/build
INSTALL_DIR ?= $(ROOT_DIR)/install
DOWNLOAD_DIR ?= $(ROOT_DIR)/download
SEA_ZIP := $(DOWNLOAD_DIR)/sea-latest.zip
BOUNDS_ZIP := $(DOWNLOAD_DIR)/bounds-latest.zip
ELEVATIONS_DIR := $(DOWNLOAD_DIR)/osm_elevations
EXTRACT_DIR := $(DOWNLOAD_DIR)/extracts
META := $(EXTRACT_DIR)/meta.osm
# Authoritative OSM land polygons (for LANDSEA, see below) - shared across all
# regions, downloaded once (~880MB). Same dataset/source as the sibling
# taiwan-contour project's tools/sealand-creator.sh.
LAND_POLYGONS_DIR := $(DOWNLOAD_DIR)/land-polygons
LAND_POLYGONS_URL := https://osmdata.openstreetmap.de/download/land-polygons-split-4326.zip
LAND_POLYGONS_SHP := $(LAND_POLYGONS_DIR)/land-polygons-split-4326/land_polygons.shp

ZIP_CMD := 7z a -tzip -mx=6
UNZIP_CMD := unzip -o

ifeq ($(shell uname),Darwin)
JMC_CMD := jmc-0.8/macos/jmc_cli
SED_CMD := gsed
else
JMC_CMD := jmc-0.8/linux/jmc_cli
SED_CMD := sed
endif

# Include reusable build macros
include $(ROOT_DIR)/macros.mk

# Include suite definitions from external files
# Each suite is defined in its own .mk file under suites/<region>/
include $(wildcard $(ROOT_DIR)/suites/taiwan/*.mk)
include $(wildcard $(ROOT_DIR)/suites/taipei/*.mk)
include $(wildcard $(ROOT_DIR)/suites/yushan/*.mk)
include $(wildcard $(ROOT_DIR)/suites/beibeiji/*.mk)
include $(wildcard $(ROOT_DIR)/suites/sheipa/*.mk)
include $(wildcard $(ROOT_DIR)/suites/fujisan/*.mk)
include $(wildcard $(ROOT_DIR)/suites/nikko_oze/*.mk)
include $(wildcard $(ROOT_DIR)/suites/elbrus/*.mk)
include $(wildcard $(ROOT_DIR)/suites/kumano/*.mk)
include $(wildcard $(ROOT_DIR)/suites/annapurna/*.mk)
include $(wildcard $(ROOT_DIR)/suites/kashmir/*.mk)
include $(wildcard $(ROOT_DIR)/suites/alps_core/*.mk)
include $(wildcard $(ROOT_DIR)/suites/alps_eastern/*.mk)
include $(wildcard $(ROOT_DIR)/suites/alps_western/*.mk)
include $(wildcard $(ROOT_DIR)/suites/alps_fareast/*.mk)
include $(wildcard $(ROOT_DIR)/suites/kyushu/*.mk)
include $(wildcard $(ROOT_DIR)/suites/yakushima/*.mk)
include $(wildcard $(ROOT_DIR)/suites/moscow/*.mk)
include $(wildcard $(ROOT_DIR)/suites/saint_petersburg/*.mk)
include $(wildcard $(ROOT_DIR)/suites/shikoku/*.mk)
include $(wildcard $(ROOT_DIR)/suites/kita_alps/*.mk)
include $(wildcard $(ROOT_DIR)/suites/chuo_alps/*.mk)
include $(wildcard $(ROOT_DIR)/suites/minami_alps/*.mk)
include $(wildcard $(ROOT_DIR)/suites/hong_kong/*.mk)
include $(wildcard $(ROOT_DIR)/suites/jeju/*.mk)
include $(wildcard $(ROOT_DIR)/suites/bbox/*.mk)

# Plain `make` (and ./tools/docker-make with no target) prints this help.
# Without it the default goal would be the first rule make reads, which is
# taiwan_suites from suites/taiwan/taiwan.mk: a full weekly build + install.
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
	@echo '  world_suites           the overseas regions listed in world_suites'
	@echo '  daily                  the Taiwan daily drop'
	@echo '  styles                 all Mapsforge theme zips'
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

# Map display language. New suites set MAP_LANG; legacy suites still set LANG,
# whose file assignment shadows the shell locale. Consume only $(MAP_LANG).
MAP_LANG ?= $(LANG)

# auto variables
# Freeze VERSION at top-level make startup and export to sub-makes so a build
# crossing midnight keeps one consistent version stamp across all suites.
ifeq ($(strip $(VERSION)),)
VERSION := $(shell date +%Y.%m.%d)
endif
export VERSION
MAPID_LO_HEX := $(shell printf '%x' $(MAPID) | cut -c3-4)
MAPID_HI_HEX := $(shell printf '%x' $(MAPID) | cut -c1-2)
DUMMYID = 9999

# Map description prefix; suites override (e.g. EuroPeak) in suites/*/*.mk
DESC_PREFIX ?= RudyMap

# Optional filename segments derived from DEM_NAME. They expand to "<token>_" /
# "<token>." when a DEM source is set, or to "" for regions that ship without
# contours/DEM (e.g. moscow) so the DEM token disappears from names instead of
# leaving a stray separator.
DEM_PREFIX := $(if $(DEM_NAME),$(DEM_NAME)_)
DEM_DOT := $(if $(DEM_NAME),$(DEM_NAME).)

# NAME_LONG feeds the Garmin map "description" (IMG header, max 50 chars)
NAME_LONG ?= $(DESC_PREFIX) $(REGION) $(STYLE_NAME) v$(VERSION)

ifeq ($(MAP_LANG),zh)
NAME_SHORT ?= $(DEM_DOT)OSM.$(STYLE_NAME) - $(REGION) TOPO v$(VERSION)
NAME_WORD ?= $(DEM_PREFIX)$(REGION)_TOPO_$(STYLE_NAME)
else
NAME_SHORT ?= $(DEM_DOT)OSM.$(STYLE_NAME).$(MAP_LANG) - $(REGION) v$(VERSION)
NAME_WORD ?= $(DEM_PREFIX)$(REGION)_TOPO_$(STYLE_NAME)_$(MAP_LANG)
endif

COMMON_TILES_DIR := $(BUILD_DIR)/$(REGION)/tiles
TILES_DIR := $(BUILD_DIR)/$(REGION)/tiles-$(MAPID)
MAP_DIR := $(BUILD_DIR)/$(REGION)/$(NAME_WORD)
MAP_HIDEM_DIR := $(MAP_DIR)_hidem
MAP_LODEM_DIR := $(MAP_DIR)_lodem
MAP_NODEM_HR_DIR := $(MAP_DIR)_nodemhr
MAP_NODEM_LR_DIR := $(MAP_DIR)_nodemlr
MAP_HIDEM := $(MAP_HIDEM_DIR)/.MAP_HIDEM.done
MAP_LODEM := $(MAP_LODEM_DIR)/.MAP_LOWDEM.done
MAP_NODEM_HR := $(MAP_NODEM_HR_DIR)/.MAP_NODEM_HR.done
MAP_NODEM_LR := $(MAP_NODEM_LR_DIR)/.MAP_NODEM_LR.done
ifeq ($(GMAPDEM),)
MAP_PC_DIR := $(MAP_NODEM_HR_DIR)
MAP_HAND_DIR := $(MAP_NODEM_LR_DIR)
MAP_PC := $(MAP_NODEM_HR)
MAP_HAND := $(MAP_NODEM_LR)
else
MAP_PC_DIR := $(MAP_HIDEM_DIR)
MAP_HAND_DIR := $(MAP_LODEM_DIR)
MAP_PC := $(MAP_HIDEM)
MAP_HAND := $(MAP_LODEM)
endif

# kcwu contour extracts; fetched from $(ELEVATIONS_URL) when not present locally
ELEVATION := $(ELEVATIONS_DIR)/$(ELEVATION_FILE)
ELEVATION_MIX := $(ELEVATIONS_DIR)/marker/$(ELEVATION_MIX_FILE)
# Mapsforge land/sea source: the kcwu elevation-mix files already contain the
# natural=sea/nosea polygons, so regions with contours get sea from there.
# Coastal regions built WITHOUT contours set LANDSEA := true in the suite to
# generate the same scheme locally from the OSM land-polygons dataset instead
# (see tools/sealand-creator.sh, ported in from the sibling taiwan-contour
# project); landlocked ones leave both unset.
LANDSEA_FILE = $(BUILD_DIR)/landsea_$(REGION).osm.pbf
MAPSFORGE_MIX = $(if $(ELEVATION_MIX_FILE),$(ELEVATION_MIX),$(if $(LANDSEA),$(LANDSEA_FILE)))
EXTRACT := $(EXTRACT_DIR)/$(EXTRACT_FILE)
REGION_EXTRACT := $(BUILD_DIR)/latest-$(REGION)
POI_EXTRACT := $(REGION_EXTRACT)-poi
COMMON_TILES := $(COMMON_TILES_DIR)/.COMMON_TILES.done
TILES := $(TILES_DIR)/.TILES.done
GMAP_INPUT := $(BUILD_DIR)/$(REGION).o5m
TYP_FILE := $(ROOT_DIR)/TYPs/$(TYP).txt
HR_STYLE_DIR := $(ROOT_DIR)/styles/$(HR_STYLE)
LR_STYLE_DIR := $(ROOT_DIR)/styles/$(LR_STYLE)
TAG_MAPPING := $(ROOT_DIR)/osm_scripts/tag-mapping.xml
POI_V2_MAPPING := $(ROOT_DIR)/osm_scripts/poi-mapping-v2.xml
POI_MAPPING := $(ROOT_DIR)/osm_scripts/poi-mapping-v2.xml
ADDR_MAPPING := $(ROOT_DIR)/osm_scripts/poi-addr-mapping.xml

DEM_FIX := $(shell echo $(DEM_NAME) | tr A-Z a-z)
# "<dem>_" when a DEM source is set, else "" (see DEM_PREFIX above)
DEM_INFIX := $(if $(DEM_FIX),$(DEM_FIX)_)

GMAPSUPP := $(BUILD_DIR)/gmapsupp_$(REGION)_$(DEM_INFIX)$(MAP_LANG)_$(STYLE_NAME).img
GMAPSUPP_ZIP := $(GMAPSUPP).zip
GMAP := $(BUILD_DIR)/$(REGION)_$(DEM_INFIX)$(MAP_LANG)_$(STYLE_NAME).gmap.zip
NSIS := $(BUILD_DIR)/Install_$(NAME_WORD).exe
POI_V2 := $(BUILD_DIR)/$(NAME_MAPSFORGE)_v2.poi
POI := $(BUILD_DIR)/$(NAME_MAPSFORGE).poi
ADDR := $(BUILD_DIR)/$(NAME_MAPSFORGE)-addr.poi
POI_ZIP := $(POI).zip
POI_V2_ZIP := $(POI_V2).zip
ADDR_ZIP := $(ADDR).zip
LOCUS_POI := $(BUILD_DIR)/$(NAME_MAPSFORGE).db
LOCUS_POI_ZIP := $(BUILD_DIR)/$(NAME_MAPSFORGE).db.zip
MAPSFORGE := $(BUILD_DIR)/$(NAME_MAPSFORGE).map
MAPSFORGE_ZIP := $(MAPSFORGE).zip
MAPSFORGE_PBF := $(BUILD_DIR)/$(NAME_MAPSFORGE)_zls.osm.pbf
PMTILES := $(BUILD_DIR)/$(NAME_MAPSFORGE).pmtiles
TILEMAKER_CMD ?= $(if $(wildcard $(TOOLS_DIR)/tilemaker/tilemaker),$(TOOLS_DIR)/tilemaker/tilemaker,tilemaker)
PMTILES_CONFIG := $(ROOT_DIR)/osm_scripts/pmtiles/config.json
PMTILES_PROCESS := $(ROOT_DIR)/osm_scripts/pmtiles/process.lua
REGION_LOWER := $(shell echo $(REGION) | tr A-Z a-z)
DEM_PMTILES := $(BUILD_DIR)/dem/$(REGION_LOWER)_dem.pmtiles
GOPMTILES_CMD ?= $(if $(wildcard $(TOOLS_DIR)/go-pmtiles/pmtiles),$(TOOLS_DIR)/go-pmtiles/pmtiles,pmtiles)
# Glyphs for the PMTiles style's text ("Noto Sans Regular", Latin and CJK):
# openmaptiles/fonts v2.0, SIL OFL. Pinned by checksum; served next to the
# .pmtiles as glyphs/{fontstack}/{range}.pbf (see styles/pmtiles_style).
GLYPHS_URL := https://github.com/openmaptiles/fonts/releases/download/v2.0/noto-sans.zip
GLYPHS_SHA256 := d117316544b43a5dde7ee761b36e17701e9f85574e181d76a74814240fdbaf34
GLYPHS_ZIP := $(DOWNLOAD_DIR)/openmaptiles-fonts-v2.0-noto-sans.zip
GLYPHS_DIR := $(BUILD_DIR)/glyphs
# The stamp names the faces unpacked, so changing the set re-unpacks an existing build.
GLYPHS := $(GLYPHS_DIR)/.unpacked-regular-bold-italic
PMTILES_STYLE := $(ROOT_DIR)/styles/pmtiles_style/style.json
SPRITE_DIR := $(BUILD_DIR)/sprite
SPRITE := $(SPRITE_DIR)/sprite.json
# The paper style (styles/twmap_style) drawn on the same tiles: paper.json is
# derived from style.json by tools/pmtiles-style-variant.py (make paper_style)
# and committed; its icons are the paper theme's own (make sprite_paper).
PMTILES_PAPER_STYLE := $(ROOT_DIR)/styles/pmtiles_style/paper.json
SPRITE_PAPER_DIR := $(BUILD_DIR)/sprite-paper
SPRITE_PAPER := $(SPRITE_PAPER_DIR)/sprite.json
DEM_MIN_ZOOM ?= 6
# Stop at z12. The HGT is 1 arc-second (~28 m); in Taiwan 512 px tiles are
# ~17.5 m/px at z12 and ~9 m/px at z13, so z12 already samples finer than the
# source and z13 adds no source detail. In side-by-side renders, z12 overzoomed
# by MapLibre looked the same as z13 tiles or slightly smoother, at under half
# the size.
DEM_MAX_ZOOM ?= 12
# Built DEMs are kept here, outside BUILD_DIR (which every build wipes), keyed by
# the content of their inputs, so a build only re-runs the DEM pipeline when
# the HGT, the DEM tools or the zoom range changed. Reusing the same file
# also keeps its dem_version, so apps don't re-download an unchanged DEM.
# Empty disables the cache.
DEM_CACHE_DIR ?= $(DOWNLOAD_DIR)/dem-cache
ADS_OSM := $(ROOT_DIR)/precompiled/NPA_Taiwan_ADShelter-ren.pbf
LICENSE := $(BUILD_DIR)/taiwan_topo.html

GTS_ALL := $(BUILD_DIR)/$(NAME_MAPSFORGE)
CARTO_ALL := $(BUILD_DIR)/carto_all
LOCUS_MAP := $(BUILD_DIR)/$(NAME_MAPSFORGE)_locus

# 3600 MiB node bitmap (~30.2e9 bits) covers the whole OSM node id space (~14.2e9),
# so --drop-broken-refs becomes exact instead of probabilistic. 4000 is osmconvert's
# maximum accepted total.
OSMCONVERT_HASH := --hash-memory=4000

# Whole-world clip used only to make --drop-broken-refs effective. osmconvert
# populates its node hash only while a border filter is active, so
# --drop-broken-refs on its own would delete EVERY way and relation. The world
# bbox keeps all data and drops nothing but references to nodes that are not in
# the file. Upstream extracts (notably the kcwu tw-extract) carry hundreds of
# thousands of orphan ways whose nodes were clipped away; their dangling refs sit
# ABOVE the largest node id actually present, which is exactly where appended data
# used to be renumbered to - see tools/osmium-append.sh.
OSMCONVERT_CLEAN := -b=-180,-90,180,90 --drop-broken-refs $(OSMCONVERT_HASH)

# BOUNDING settings
# --drop-broken-refs needs a big enough node hash to be exact; with the osmconvert
# default it silently keeps some broken refs, which is how foreign objects used to
# survive the clip (see OSMCONVERT_CLEAN above).
ifneq (,$(strip $(POLY_FILE)))
OSMCONVERT_BOUNDING := -B=$(POLIES_DIR)/$(POLY_FILE) --complete-ways --complete-multipolygons --complete-boundaries --drop-broken-refs $(OSMCONVERT_HASH)
SPLITTER_BOUNDING := --polygon-file=$(POLIES_DIR)/$(POLY_FILE)
OSMIUM_BOUNDING := --polygon $(POLIES_DIR)/$(POLY_FILE)
OSMOSIS_BOUNDING := --bounding-polygon file=$(POLIES_DIR)/$(POLY_FILE) completeWays=yes completeRelations=yes clipIncompleteEntities=false
else ifneq (,$(strip $(BOUNDING_BOX)))
OSMCONVERT_BOUNDING := -b=$(LEFT),$(BOTTOM),$(RIGHT),$(TOP) --complete-ways --complete-multipolygons --complete-boundaries --drop-broken-refs $(OSMCONVERT_HASH)
# Auto-generated polygon file from bounding box for splitter
BBOX_POLY_FILE := $(BUILD_DIR)/$(REGION)_bbox.poly
SPLITTER_BOUNDING := --polygon-file=$(BBOX_POLY_FILE)
OSMIUM_BOUNDING := --bbox $(LEFT),$(BOTTOM),$(RIGHT),$(TOP)
OSMOSIS_BOUNDING := --bounding-box left=$(LEFT) bottom=$(BOTTOM) right=$(RIGHT) top=$(TOP) completeWays=yes completeRelations=yes clipIncompleteEntities=false
endif

# Map frame (left,bottom,right,top) for mapsforge / PMTiles: the suite bbox, else
# the extent of POLY_FILE. The land-sea layer is drawn to the frame instead of
# being clipped by the bbox / polygon (see tools/mapsforge-input-build.sh), and
# the mapsforge writer and tilemaker use it as the map bounds.
ifneq (,$(and $(strip $(LEFT)),$(strip $(RIGHT)),$(strip $(BOTTOM)),$(strip $(TOP))))
MAP_FRAME := $(strip $(LEFT)),$(strip $(BOTTOM)),$(strip $(RIGHT)),$(strip $(TOP))
else ifneq (,$(strip $(POLY_FILE)))
MAP_FRAME := $(shell awk 'NF == 2 && $$1 + 0 == $$1 { x = $$1 + 0; y = $$2 + 0; \
	if (!n++) { l = r = x; b = t = y } \
	if (x < l) l = x; if (x > r) r = x; if (y < b) b = y; if (y > t) t = y } \
	END { if (n) printf "%.6f,%.6f,%.6f,%.6f", l, b, r, t }' $(POLIES_DIR)/$(POLY_FILE))
endif
comma := ,
# mapsforge writer order: minLat,minLon,maxLat,maxLon
MAP_FRAME_WORDS = $(subst $(comma), ,$(MAP_FRAME))
MAP_FRAME_LATLON = $(word 2,$(MAP_FRAME_WORDS)),$(word 1,$(MAP_FRAME_WORDS)),$(word 4,$(MAP_FRAME_WORDS)),$(word 3,$(MAP_FRAME_WORDS))

# Set PARALLEL_PMTILES=0 to disable running pmtiles in parallel with the rest
# of the suite's low-memory targets (poi, locus_poi, styles, packaging).
PARALLEL_PMTILES ?= 1
HAS_PMTILES := $(if $(filter pmtiles,$(TARGETS)),1,)

.PHONY: all all_pmtiles_prereqs all_no_pmtiles
all_pmtiles_prereqs: $(REGION_EXTRACT)-sed.osm.pbf $(META) $(if $(HGT),$(DEM_PMTILES)) $(if $(filter mapsforge mapsforge_zip gts_all carto_all locus_map,$(TARGETS)),$(MAPSFORGE))
all_no_pmtiles: $(filter-out pmtiles,$(TARGETS))

ifeq ($(and $(filter 1,$(PARALLEL_PMTILES)),$(HAS_PMTILES)),1)
all: all_pmtiles_prereqs
	@set -e; \
	kill_tree() { local pid="$$1" children child; children="$$(pgrep -P "$$pid" 2>/dev/null || true)"; kill "$$pid" 2>/dev/null || true; for child in $$children; do kill_tree "$$child"; done; }; \
	pm_pid=""; \
	trap '[ -n "$$pm_pid" ] && { kill_tree "$$pm_pid"; wait "$$pm_pid" 2>/dev/null || true; }' EXIT; \
	$(MAKE) --no-print-directory pmtiles & \
	pm_pid=$$!; \
	$(MAKE) --no-print-directory all_no_pmtiles; \
	wait "$$pm_pid"; \
	trap - EXIT
else
all: $(TARGETS)
endif

# Helper targets used by SUITE_BUILD (macros.mk) to overlap single-threaded,
# low-memory packaging (gmapsupp + zip ~1.4 GiB, NSIS ~750 MiB) with subsequent
# MAP_BUILD targets while keeping heavy mkgmap tile compilations serialized.
.PHONY: map_hand all_no_nsis all_no_gmapsupp all_no_bg print_has_nsis print_has_gmapsupp_zip
map_hand: $(MAP_HAND)
all_no_nsis: $(filter-out nsis,$(TARGETS)) $(if $(filter nsis,$(TARGETS)),$(MAP_PC))
all_no_gmapsupp: $(filter-out gmapsupp_zip,$(TARGETS))
all_no_bg: $(filter-out nsis gmapsupp_zip,$(TARGETS)) $(if $(filter nsis,$(TARGETS)),$(MAP_PC))
print_has_nsis:
	@echo $(if $(filter nsis,$(TARGETS)),yes,no)
print_has_gmapsupp_zip:
	@echo $(if $(filter gmapsupp_zip,$(TARGETS)),yes,no)

clean:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(SUITE)" ]
	[ -n "$(BUILD_DIR)" ]
	[ -n "$(INSTALL_DIR)" ]
	-rm -rf $(INSTALL_DIR)-$(SUITE)
	-rm -rf $(BUILD_DIR)-$(SUITE)

.PHONY: distclean-elevations
distclean-elevations:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(ELEVATIONS_DIR)

.PHONY: distclean-extracts
distclean-extracts:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(EXTRACT_DIR)

.PHONY: distclean
distclean:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(DOWNLOAD_DIR)

RENDER_SIZE_ARGS := --size-dir $(BUILD_DIR) --size-dir $(BUILD_DIR)/dem --size-dir $(ROOT_DIR)/hgt --size-dir $(ROOT_DIR)/build-taiwan

define RENDER_TOPO_PAGES
	if [ -f docs/$(REGION)/region.toml ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--region-config docs/$(REGION)/region.toml \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			--alt-lang-href "$(SUITE)_topo-en.html" \
			--alt-lang-label "English" \
			$(RENDER_SIZE_ARGS); \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--region-config docs/$(REGION)/region.toml \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo-en.html \
			--version "$(VERSION)" \
			--lang en \
			--alt-lang-href "$(SUITE)_topo.html" \
			--alt-lang-label "繁體中文" \
			$(RENDER_SIZE_ARGS); \
	elif [ -f docs/$(REGION)/$(SUITE)_topo.md ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--input docs/$(REGION)/$(SUITE)_topo.md \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			$$( [ -f docs/$(REGION)/$(SUITE)_topo-en.md ] && echo "--alt-lang-href $(SUITE)_topo-en.html --alt-lang-label English" ) \
			$(RENDER_SIZE_ARGS); \
		if [ -f docs/$(REGION)/$(SUITE)_topo-en.md ]; then \
			python3 $(TOOLS_DIR)/render_topo_html.py \
				--input docs/$(REGION)/$(SUITE)_topo-en.md \
				--template docs/template.html \
				--output $(1)/$(SUITE)_topo-en.html \
				--version "$(VERSION)" \
				--lang en \
				--alt-lang-href "$(SUITE)_topo.html" \
				--alt-lang-label "繁體中文" \
				$(RENDER_SIZE_ARGS); \
		fi; \
	fi
endef

.PHONY: topo.md
topo.md:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ] && [ -n "$(REGION)" ] && [ -n "$(SUITE)" ] && [ -n "$(VERSION)" ]
	mkdir -p $(BUILD_DIR)
	$(call RENDER_TOPO_PAGES,$(BUILD_DIR))
	cp -a docs/images $(BUILD_DIR)/

# The PDF legend packed into the Mapsforge/Locus style zips (as MOI_OSM.pdf and
# MOI_OSM_Lite.pdf). It is committed rather than built: printing it needs
# Chrome, which the build image does not have. After a change to the style or
# docs/legend/catalog.toml, refresh it on a machine with Chrome:
#   make SUITE=taiwan BUILD_DIR=<dir> PMTILES=<.pmtiles> DEM_PMTILES=<dem .pmtiles> legend_samples legend
#   cp <dir>/legend_detail.pdf docs/legend/legend_detail.pdf
STYLE_LEGEND_PDF := $(ROOT_DIR)/docs/legend/legend_detail.pdf

.PHONY: legend_samples legend legend_check
legend_samples:
	date +'DS: %H:%M:%S $(shell basename $@)'
	python3 $(TOOLS_DIR)/capture_legend_samples.py \
		--catalog docs/legend/catalog.toml \
		--style $(PMTILES_STYLE) \
		--res-dir styles/mapsforge_style/moiosm_res \
		--out-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		$(if $(wildcard $(DEM_PMTILES)),--dem $(DEM_PMTILES))

legend:
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/build_legend.py \
		--catalog docs/legend/catalog.toml \
		--theme styles/mapsforge_style/MOI_OSM.xml \
		--res-dir styles/mapsforge_style/moiosm_res \
		--templates-dir docs/legend \
		--samples-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		--out-dir $(BUILD_DIR) \
		--version "$(VERSION)"

legend_check:
	python3 $(TOOLS_DIR)/build_legend.py \
		--catalog docs/legend/catalog.toml \
		--theme styles/mapsforge_style/MOI_OSM.xml \
		--res-dir styles/mapsforge_style/moiosm_res \
		--templates-dir docs/legend \
		--samples-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		--out-dir $(BUILD_DIR) \
		--version "$(VERSION)" \
		--no-pdf --check-coverage

# Every region is published into the same remote directory, so only Taiwan's list
# is plain md5sum.txt; the others carry the region, as <region>_topo.html does.
# It lists every file install puts in INSTALL_DIR, subfolders included (one line
# per file, path relative to INSTALL_DIR), so a mirror can tell from it what a
# release holds and check what it copied with md5sum -c (#163).
MD5SUM_FILE = $(if $(filter taiwan,$(SUITE)),md5sum.txt,$(SUITE)_md5sum.txt)

.PHONY: install
# rudymap_pmtiles_style/ is the PMTiles style zip's files, unpacked, for web
# pages: a browser cannot read a zip, so a page loads style.json and its
# sprites from there through the balancer, the way it reads the archives,
# instead of hosting them. Its glyphs/ also gets the ranges a browser does not
# draw with its own font (PMTILES_WEB_GLYPH_RANGES); the zip keeps Latin only.
# Its files.json lists every file in it with size and MD5 (tools/folder-files.py),
# for mirrors, which cannot list a directory on the sites they copy from. A folder
# that could not be finished (glyphs, files.json) is left out of the release, as a
# failed PMTiles build is: the copy already published stays whole, rather than new
# files beside the old files.json (#163).
# rudymap_regions.json lists every region's files and the shared themes and
# styles (tools/generate_regions.py, read from the suites), published with
# Taiwan's release, the one that builds the PMTiles style (only its build has
# the style zip); there a list that cannot be written fails the release.
install:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(INSTALL_DIR)" ] && [ -d "$(BUILD_DIR)" ] && [ -n "$(REGION)" ] && [ -n "$(SUITE)" ] && [ -n "$(VERSION)" ]
	rm -rf $(INSTALL_DIR)
	mkdir -p $(INSTALL_DIR)
	cp -r docs/images auto-install/locus/$(REGION)/*.xml $(INSTALL_DIR)
	$(call RENDER_TOPO_PAGES,$(INSTALL_DIR))
	if [ -f docs/$(REGION)/index.json ]; then \
		cat docs/$(REGION)/index.json | $(SED_CMD) -e "s|__version__|$(VERSION)|g" > $(INSTALL_DIR)/index.json; \
	fi
	if [ -f docs/$(REGION)/beta.md ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--input docs/$(REGION)/beta.md \
			--template docs/template.html \
			--output $(INSTALL_DIR)/beta.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			$(RENDER_SIZE_ARGS); \
	fi
	if [ -d docs/$(REGION)/gts ]; then \
		cp -r docs/$(REGION)/gts $(INSTALL_DIR) && \
		cat docs/$(REGION)/gts/index.html | $(SED_CMD) -e "s|__version__|$(VERSION)|g" > $(INSTALL_DIR)/gts/index.html; \
	fi
	cp -r $(BUILD_DIR)/{*.zip,*.exe} $(INSTALL_DIR)
	-cp hgt/$(SUITE)_hgt*.zip $(INSTALL_DIR)
	-cp -r $(BUILD_DIR)/*.cpkg $(INSTALL_DIR)
	-cp $(BUILD_DIR)/*.pmtiles $(INSTALL_DIR)
	-cp $(BUILD_DIR)/dem/*.pmtiles $(INSTALL_DIR)
	if [ -f $(PMTILES_STYLE_ZIP) ]; then \
		{ cp -r $(BUILD_DIR)/pmtiles_style $(INSTALL_DIR)/rudymap_pmtiles_style && \
		python3 $(TOOLS_DIR)/pmtiles-web-glyphs.py $(INSTALL_DIR)/rudymap_pmtiles_style/glyphs $(GLYPHS_DIR) $(PMTILES_WEB_GLYPH_RANGES) && \
		python3 $(TOOLS_DIR)/folder-files.py $(INSTALL_DIR)/rudymap_pmtiles_style; } || \
		{ echo "rudymap_pmtiles_style/ left out of this release"; rm -rf $(INSTALL_DIR)/rudymap_pmtiles_style; }; \
	fi
	if [ -f $(PMTILES_STYLE_ZIP) ]; then python3 $(TOOLS_DIR)/generate_regions.py -o $(INSTALL_DIR)/rudymap_regions.json; fi
	-cp $(BUILD_DIR)/legend.html $(BUILD_DIR)/legend_detail.pdf $(BUILD_DIR)/legend_compact.pdf $(BUILD_DIR)/legend_onepage.pdf $(INSTALL_DIR)
	-cp -r $(BUILD_DIR)/legend_samples $(INSTALL_DIR)
	set -o pipefail; cd $(INSTALL_DIR) && find . -type f ! -path ./$(MD5SUM_FILE) ! -path ./$(MD5SUM_FILE).tmp -print0 | \
		LC_ALL=C sort -z | xargs -0r md5sum | $(SED_CMD) 's|  \./|  |' > $(MD5SUM_FILE).tmp && \
		mv $(MD5SUM_FILE).tmp $(MD5SUM_FILE)

.PHONY: exps
exps:
	date +'DS: %H:%M:%S $(shell basename $@)'
	#-make SUITE=taiwan_exp all
	echo No exps target needed

# Alias for Taiwan suites
.PHONY: suites
suites: taiwan_suites

.PHONY: daily
daily:
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan styles
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan mapsforge_zip poi_zip poi_v2_zip locus_poi_zip
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan_bc_dem gmap nsis
	# Vector tiles (MapLibre). A failed PMTiles build must not hold back the
	# Mapsforge/Garmin release, and must not let install ship last week's
	# .pmtiles either: on failure the output is removed and install skips it.
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan pmtiles || rm -f $(ROOT_DIR)/build-taiwan/*.pmtiles
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan INSTALL_DIR=$(INSTALL_DIR) SUITE=taiwan install

.PHONY: world_suites
world_suites: annapurna_suites elbrus_suites fujisan_suites kashmir_suites kumano_suites nikko_oze_suites alps_core_suites alps_western_suites alps_eastern_suites alps_fareast_suites

.PHONY: styles
styles:
	$(MAKE) mapsforge_style lite_style hs_style locus_style twmap_style bn_style dn_style tn_style extra_style

#==============================================================================
# Style Target Instantiations
#==============================================================================
# Using the style macros defined above to create style build targets.
# Each $(eval $(call ...)) instantiates a style target with the given parameters.

# mapsforge_style: Main mapsforge style with documentation
$(eval $(call STYLE_WITH_DOCS,mapsforge_style,MOI_OSM_Taiwan_TOPO_Rudy_style,styles/mapsforge_style,mapsforge_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))
MAPSFORGE_STYLE := $(mapsforge_style_VAR)

# locus_style: Locus-specific style packaging
$(eval $(call STYLE_LOCUS,locus_style,MOI_OSM_Taiwan_TOPO_Rudy_locus_style,styles/locus_style,MOI_OSM_Taiwan_TOPO_Rudy_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))
LOCUS_STYLE := $(locus_style_VAR)
LOCUS_STYLE_INST := MOI_OSM_Taiwan_TOPO_Rudy_style

# lite_style: Lite version with hillshading enabled and simplified contours
# This has custom sed transformations that don't fit the standard macro
LITE_STYLE := $(BUILD_DIR)/MOI_OSM_Taiwan_TOPO_Lite_style.zip

.PHONY: lite_style $(LITE_STYLE)
lite_style: $(LITE_STYLE)
$(LITE_STYLE):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -f $@
	-rm -rf $(BUILD_DIR)/mapsforge_lite
	mkdir -p $(BUILD_DIR)/mapsforge_lite
	cp -a styles/mapsforge_style/License.txt $(BUILD_DIR)/mapsforge_lite
	cp -a styles/mapsforge_style/moiosm_res $(BUILD_DIR)/mapsforge_lite/moiosmlite_res
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$(SED_CMD) \
			-e "s/__version__/$(VERSION)/g" \
			-e "s/file:moiosm_res/file:moiosmlite_res/g" \
			-e "s,file:/moiosm_res,file:/moiosmlite_res,g" \
			-e "s,<!-- hillshading -->,<hillshading />,g" \
			-e "/-- contours-begin --/,/-- contours-end --/d" \
			-e "/-- contours-body --/ r styles/mapsforge_lite/Lite_contours.part" \
		> $(BUILD_DIR)/mapsforge_lite/MOI_OSM_Lite.xml
	cp $(STYLE_LEGEND_PDF) $(BUILD_DIR)/mapsforge_lite/MOI_OSM_Lite.pdf
	cd $(BUILD_DIR)/mapsforge_lite && \
		$(ZIP_CMD) $@ *

# hs_style: Hillshading-enabled style variant
$(eval $(call STYLE_TRANSFORM,hs_style,MOI_OSM_Taiwan_TOPO_Rudy_hs_style,mapsforge_hs,moiosmhs_res,MOI_OSM.xml,-e "s$$(COMMA)<!-- hillshading -->$$(COMMA)<hillshading />$$(COMMA)g",MOI_OSM.pdf,MOI_OSM.png))
HS_STYLE := $(hs_style_VAR)

# bn_style: Basic night style
$(eval $(call STYLE_SIMPLE,bn_style,MOI_OSM_bn_style,styles/mapsforge_bn,mapsforge_bn,MOI_OSM_BN.xml))
BN_STYLE := $(bn_style_VAR)

# dn_style: Dark night style
$(eval $(call STYLE_SIMPLE,dn_style,MOI_OSM_dn_style,styles/mapsforge_dn,mapsforge_dn,MOI_OSM_DN.xml))
DN_STYLE := $(dn_style_VAR)

# extra_style: Extra style variant
$(eval $(call STYLE_SIMPLE,extra_style,MOI_OSM_extra_style,styles/extra,extra,MOI_OSM_EXTRA.xml))
EXTRA_STYLE := $(extra_style_VAR)

# twmap_style: Taiwan map style
$(eval $(call STYLE_SIMPLE,twmap_style,MOI_OSM_twmap_style,styles/twmap_style,twmap_style,MOI_OSM_twmap.xml))
TWMAP_STYLE := $(twmap_style_VAR)

# tn_style: TN style with custom transformations
# This has custom sed transformations and extra resource copying that don't fit the standard macro
TN_STYLE := $(BUILD_DIR)/MOI_OSM_tn_style.zip

.PHONY: tn_style $(TN_STYLE)
tn_style: $(TN_STYLE)
$(TN_STYLE):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -f $@
	-rm -rf $(BUILD_DIR)/mapsforge_tn
	mkdir -p $(BUILD_DIR)/mapsforge_tn
	cp -a styles/mapsforge_style/License.txt $(BUILD_DIR)/mapsforge_tn
	cp -a styles/mapsforge_style/moiosm_res $(BUILD_DIR)/mapsforge_tn/tn_res
	cp styles/mapsforge_tn/tn_res/* $(BUILD_DIR)/mapsforge_tn/tn_res/
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$(SED_CMD) \
			-e "s/__version__/$(VERSION)/g" \
			-e "s/file:moiosm_res/file:tn_res/g" \
			-e "s,file:/moiosm_res,file:/tn_res,g" \
			-e 's/outside="#FFFFFF"/outside="#00FFFFFF"/g' \
			-e "s,<!-- hillshading -->,<hillshading />,g" \
			-e "/TN-REMOVED-FROM/,/TN-REMOVED-TO/d" \
			-e "/-- coastlines-body --/ r styles/mapsforge_tn/coastlines.part" \
			-e 's/id="elmt-landcover" enabled="true"/id="elmt-landcover" enabled="false"/g' \
		> $(BUILD_DIR)/mapsforge_tn/MOI_OSM_TN.xml
	cd $(BUILD_DIR)/mapsforge_tn && \
		$(ZIP_CMD) $@ *


# gts_all and locus_map are named after NAME_MAPSFORGE, which Garmin-only suites
# do not set, so both require it. zip-pack.py writes the zip itself, with no
# staging directory: remove only the zip, never $(GTS_ALL), which is
# $(BUILD_DIR)/ itself when NAME_MAPSFORGE is empty.
.PHONY: gts_all
gts_all: $(GTS_ALL).zip
$(GTS_ALL).zip: $(MAPSFORGE) $(POI) $(GTS_STYLE) $(HGT) $(TOOLS_DIR)/zip-pack.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(NAME_MAPSFORGE)" ]
	rm -f $@
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--copy-zip "$(HGT)" "hgt/" "*" \
		--dir "map/" \
		--reuse-file "$(MAPSFORGE)" "map/$(notdir $(MAPSFORGE))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI)" "map/$(notdir $(POI))" "$(MAPSFORGE_ZIP)" "$(notdir $(POI))" \
		--copy-zip "$(GTS_STYLE)" "mapthemes/" "*"

.PHONY: carto_all
carto_all: $(CARTO_ALL).zip
$(CARTO_ALL).zip: $(MAPSFORGE) $(POI_V2) $(POI) $(HS_STYLE) $(HGT) $(TOOLS_DIR)/zip-pack.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(CARTO_ALL)" ]
	set -e; \
	carto_dir="$(ROOT_DIR)/auto-install/carto/$(REGION)"; \
	c_map="$(BUILD_DIR)/$(NAME_CARTO)_map.cpkg"; \
	c_style="$(BUILD_DIR)/$(NAME_CARTO)_style.cpkg"; \
	c_dem="$(BUILD_DIR)/$(NAME_CARTO)_dem.cpkg"; \
	c_upgrade="$(BUILD_DIR)/$(NAME_CARTO)_upgrade.cpkg"; \
	c_all="$(BUILD_DIR)/$(NAME_CARTO)_all.cpkg"; \
	rm -f "$$c_map" "$$c_style" "$$c_dem" "$$c_upgrade" "$$c_all"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_map" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$(POI_V2_ZIP)" "$(notdir $(POI))" \
		--file "$$carto_dir/map.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_style" \
		--file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" \
		--file "$$carto_dir/style.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_dem" \
		--copy-zip "$(HGT)" "" "*.hgt" \
		--file "$$carto_dir/dem.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_upgrade" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$$c_map" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$$c_map" "$(notdir $(POI))" \
		--reuse-file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" "$$c_style" "$(notdir $(HS_STYLE))" \
		--file "$$carto_dir/upgrade.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_all" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$$c_upgrade" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$$c_upgrade" "$(notdir $(POI))" \
		--reuse-file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" "$$c_upgrade" "$(notdir $(HS_STYLE))" \
		--copy-zip "$$c_dem" "" "*.hgt" \
		--file "$$carto_dir/all.json" "mapdetails.json"

.PHONY: locus_map
locus_map: $(LOCUS_MAP).zip
$(LOCUS_MAP).zip: $(MAPSFORGE) $(LOCUS_POI) $(TOOLS_DIR)/zip-pack.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(NAME_MAPSFORGE)" ]
	@rm -f $@
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--reuse-file "$(LOCUS_POI)" "$(notdir $(LOCUS_POI:%.db=%.osm.db))" "$(LOCUS_POI_ZIP)" "$(notdir $(LOCUS_POI))" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE:%.map=%.osm.map))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))"

.PHONY: nsis
nsis: $(NSIS)
$(NSIS): $(MAP_PC)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	$(TOOLS_DIR)/nsis-build.sh "$(MAP_PC_DIR)" "$(MAPID)" "$(NAME_WORD)" "$(VERSION)" "$(MAPID_LO_HEX)" "$(MAPID_HI_HEX)" "$(ROOT_DIR)" "$@"

.PHONY: poi_extract
poi_extract: $(POI_EXTRACT).osm.pbf
$(POI_EXTRACT).osm.pbf: $(REGION_EXTRACT)-sed.osm.pbf
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(OSMIUM_BOUNDING)" ]
	mkdir -p $(dir $@)
	-rm -rf $@
	osmium extract $(OSMIUM_BOUNDING) --strategy=smart \
		$< -o $@ --overwrite

#==============================================================================
# POI Build Target Instantiations
#==============================================================================
# Using the POI_BUILD macro to create POI database targets.
# Parameters: target, output, input, deps, mapping, osmosis_cmd, extra_opts, java_env

# poi: Standard POI v3 database (fast parallel geo-tagging via poi-geotag.py).
# Built under a region+mapping+bounding shared filename so sibling suites in the
# same BUILD_DIR (e.g. taiwan and taiwan_lite) reuse the identical .poi file.
POI_SHARED_HASH := $(shell printf '%s\n' "$(POI_MAPPING)" "$(OSMIUM_BOUNDING)" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
POI_SHARED := $(BUILD_DIR)/$(REGION)_poi_$(POI_SHARED_HASH).poi
$(eval $(call POI_BUILD,poi_shared,$(POI_SHARED),$(POI_EXTRACT).osm.pbf,$(POI_EXTRACT).osm.pbf $(POI_MAPPING) $(TOOLS_DIR)/poi-geotag.py $(TOOLS_DIR)/pbf_utils.py,$(POI_MAPPING),$(OSMOSIS_CMD),,,false))
.PHONY: poi
poi: $(POI)
$(POI): $(POI_SHARED)
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(BUILD_DIR)
	ln -f $< $@ 2>/dev/null || cp -f $< $@

# poi_v2: POI v2 database converted losslessly from POI v3 (keeps identical
# data and avoids running legacy Java 8 osmosis-0.48.3 a second time)
ifeq ($(POI_V2_MAPPING),$(POI_MAPPING))
.PHONY: poi_v2
poi_v2: $(POI_V2)
$(POI_V2): $(POI) $(TOOLS_DIR)/poi-v3-to-v2.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/poi-v3-to-v2.py "$<" "$@"
else
$(eval $(call POI_BUILD,poi_v2,$(POI_V2),$(POI_EXTRACT).osm.pbf,$(POI_EXTRACT).osm.pbf $(POI_V2_MAPPING),$(POI_V2_MAPPING),$(OSMOSIS_POI_V2_CMD),,JAVA_HOME=$(JAVA8_HOME) PATH=$(JAVA8_HOME)/bin:$$$$PATH))
endif

# addr: Address POI database from sed-processed extract using Java 8 osmosis
$(eval $(call POI_BUILD,addr,$(ADDR),$(REGION_EXTRACT)-sed.osm.pbf,$(REGION_EXTRACT)-sed.osm.pbf $(ADDR_MAPPING),$(ADDR_MAPPING),$(OSMOSIS_POI_V2_CMD),,JAVA_HOME=$(JAVA8_HOME) PATH=$(JAVA8_HOME)/bin:$$$$PATH))

.PHONY: locus_poi
locus_poi: $(LOCUS_POI)
$(LOCUS_POI): $(POI)
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(BUILD_DIR)
	-rm -rf $@
	$(LOCUS_POI_CONVERTER) -if poi -om create '$<' '$@'

.PHONY: gmap
gmap: $(GMAP)
$(GMAP): $(MAP_PC)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	cd $(MAP_PC_DIR) && \
		rm -rf $@ "OSM map.gmap" && \
		rm -f osmmap.img osmmap.tdb && \
		cat $(ROOT_DIR)/mkgmaps/jmc_cli.cfg | $(SED_CMD) \
			-e "s|__map_dir__|$(MAP_PC_DIR)|g" \
			-e "s|__name_word__|$(NAME_WORD)|g" \
			-e "s|__mapid__|$(MAPID)|g" > jmc_cli.cfg && \
		$(TOOLS_DIR)/$(JMC_CMD) -v -config="$(MAP_PC_DIR)/jmc_cli.cfg"
	-cd $(MAP_PC_DIR) && [ -d "$(NAME_SHORT).gmap" ] && mv "$(NAME_SHORT).gmap" "$(NAME_WORD).gmap"
	cd $(MAP_PC_DIR) && \
		$(ZIP_CMD) $@ "$(NAME_WORD).gmap"

.PHONY: gmapsupp
gmapsupp: $(GMAPSUPP)
$(GMAPSUPP): $(MAP_HAND)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	cd $(MAP_HAND_DIR) && \
		java $(GMAPSUPP_JAVACMD_OPTIONS) -jar $(MKGMAP_JAR) \
			--code-page=$(CODE_PAGE) \
			--license-file=$(ROOT_DIR)/docs/license.txt \
			--index \
			--gmapsupp \
			--product-id=1 \
			--family-id=$(MAPID) \
			--series-name="$(NAME_WORD)" \
			--family-name="$(NAME_SHORT)" \
			--description="$(NAME_LONG)" \
			--overview-mapnumber=$(MAPID)0000 \
			--product-version=$(VERSION) \
			$(MAPID)*.img $(MAPID).TYP
	mv $(MAP_HAND_DIR)/gmapsupp.img $@

MAPSFORGE_NTL := zh,en
ifeq ($(MAP_LANG),en)
NTL := name:en,name:zh,name:zh_pinyin,name
else
NTL := name:zh,name:en,name
endif

#==============================================================================
# Map Build Target Instantiations
#==============================================================================
# Using the MAP_BUILD macro to create map generation targets.
# Parameters: target_name, done_file, output_dir, style_dir, style_name, dem_config, extra_deps

# map_hidem: High-resolution map with DEM (camping config)
$(eval $(call MAP_BUILD,map_hidem,$(MAP_HIDEM),$(MAP_HIDEM_DIR),$(HR_STYLE_DIR),$(HR_STYLE),gmapdem_camp.cfg,$(GMAPDEM),pc))

# map_lodem: Low-resolution map with DEM (standard config)
$(eval $(call MAP_BUILD,map_lodem,$(MAP_LODEM),$(MAP_LODEM_DIR),$(LR_STYLE_DIR),$(LR_STYLE),gmapdem.cfg,$(GMAPDEM),handheld))

# map_nodem_hr: High-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_hr,$(MAP_NODEM_HR),$(MAP_NODEM_HR_DIR),$(HR_STYLE_DIR),$(HR_STYLE),,,pc))

# map_nodem_lr: Low-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_lr,$(MAP_NODEM_LR),$(MAP_NODEM_LR_DIR),$(LR_STYLE_DIR),$(LR_STYLE),,,handheld))

.DELETE_ON_ERROR: $(BOUNDS_ZIP)
$(BOUNDS_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	wget -O $@ https://www.thkukuk.de/osm/data/bounds-latest.zip

.DELETE_ON_ERROR: $(SEA_ZIP)
$(SEA_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	wget -O $@ https://www.thkukuk.de/osm/data/sea-latest.zip

.DELETE_ON_ERROR: $(ELEVATION)
ELEVATIONS_URL := http://moi.kcwu.csie.org/osm_elevations
$(ELEVATION):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(ELEVATIONS_DIR)
	cd $(ELEVATIONS_DIR) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_FILE) -o $(ELEVATION_FILE) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_FILE).md5 -o $(ELEVATION_FILE).md5 && \
		md5sum -c $(ELEVATION_FILE).md5

.DELETE_ON_ERROR: $(ELEVATION_MIX)
$(ELEVATION_MIX):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(ELEVATIONS_DIR)/marker
	cd $(ELEVATIONS_DIR)/marker && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_MIX_FILE) -o $(ELEVATION_MIX_FILE) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_MIX_FILE).md5 -o $(ELEVATION_MIX_FILE).md5 && \
		md5sum -c $(ELEVATION_MIX_FILE).md5

.DELETE_ON_ERROR: $(EXTRACT).o5m $(EXTRACT)_extra.osm.pbf $(REGION_EXTRACT).osm.pbf
# Determine EXTRACT_URL and download method based on the EXTRACT_FILE
ifeq ($(EXTRACT_FILE),taiwan-latest)
EXTRACT_URL := http://osm.kcwu.csie.org/download/tw-extract/recent
$(EXTRACT).o5m:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	cd $(EXTRACT_DIR) && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file $(EXTRACT_URL)/$(EXTRACT_FILE).o5m.zst && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file $(EXTRACT_URL)/$(EXTRACT_FILE).o5m.zst.md5 && \
		md5sum -c $(EXTRACT_FILE).o5m.zst.md5 && \
		zstd --decompress --rm $(EXTRACT_FILE).o5m.zst
else
EXTRACT_URL ?= https://download.geofabrik.de/asia
$(EXTRACT).o5m:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	cd $(EXTRACT_DIR) && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file -o $(EXTRACT_FILE).osm.pbf $(EXTRACT_URL)/$(EXTRACT_FILE).osm.pbf && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file -o $(EXTRACT_FILE).osm.pbf.md5 $(EXTRACT_URL)/$(EXTRACT_FILE).osm.pbf.md5 && \
		md5sum -c $(EXTRACT_FILE).osm.pbf.md5 && \
		$(OSMCONVERT_CMD) $(EXTRACT_FILE).osm.pbf -o=$(EXTRACT_FILE).o5m
endif

# $(OSMCONVERT_CLEAN) must run BEFORE any osmium-append.sh call: the appends
# renumber their payload just above the largest id present, so any dangling ref
# left in the extract would be silently re-bound to appended data.
$(EXTRACT)_extra.osm.pbf: $(EXTRACT).o5m $(ADS_OSM)
	date +'DS: %H:%M:%S $(shell basename $@)'
ifeq ($(EXTRACT_FILE),taiwan-latest)
	set -euo pipefail; \
	clean_o5m=$(EXTRACT)_extra.$$$$.clean.o5m; \
	trap 'rm -f "$$clean_o5m"' EXIT; \
	$(OSMCONVERT_CMD) \
		$< \
		$(OSMCONVERT_CLEAN) \
		--out-o5m \
		-o="$$clean_o5m"; \
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh -o $@ "$$clean_o5m" \
		$(ADS_OSM) adshelter \
		$(ROOT_DIR)/precompiled/TFRI_Taiwan_GiantTree-ren.osm gianttree
else
	set -euo pipefail; \
	$(OSMCONVERT_CMD) \
		$< \
		$(OSMCONVERT_CLEAN) \
		--modify-tags="natural=peak man_made=summit_board" \
		--out-o5m \
		| osmium cat -F o5m -O -o $@ -
endif

$(REGION_EXTRACT).osm.pbf: $(EXTRACT)_extra.osm.pbf
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	set -euo pipefail; \
	region_pbf=$(REGION_EXTRACT).$$$$.osm.pbf.tmp; \
	trap 'rm -f "$$region_pbf"' EXIT; \
	rm -f "$$region_pbf" $@; \
	$(OSMCONVERT_CMD) \
		--drop-version \
		$(OSMCONVERT_BOUNDING) \
		--out-o5m \
		$< \
		| osmium cat -F o5m -O -f pbf,add_metadata=false -o "$$region_pbf" -; \
	test -s "$$region_pbf" || { echo "ERROR: osmconvert/osmium produced no output ($$region_pbf)" >&2; exit 1; }; \
	mv "$$region_pbf" $@

READING_LANG ?= $(MAP_LANG)

# Offline Wikidata label cache (per region), used by complete_name.py to enrich
# name:en/name:zh with canonical Wikidata labels. It is a build prerequisite of the
# `named` step: the cache is (re)built whenever the region extract is newer. The
# online prefetch is incremental (only new QIDs are fetched) and resilient (an empty
# cache is produced on network failure, in which case complete_name.py just falls
# back to romanization), so the dependency does not block offline builds.
#
# Kept under download/ (NOT under extracts/ or osm_elevations/) so the expensive label
# data survives `make clean`, `distclean-extracts` and `distclean-elevations`, and is
# only discarded by `make distclean` (which wipes all of download/).
WIKIDATA_DIR := $(DOWNLOAD_DIR)/wikidata
WIKIDATA_CACHE ?= $(WIKIDATA_DIR)/$(REGION)_wikidata.sqlite

.PHONY: wikidata-cache
wikidata-cache: $(WIKIDATA_CACHE)

$(WIKIDATA_CACHE): $(REGION_EXTRACT).osm.pbf osm_scripts/build_wikidata_cache.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	python3 $(ROOT_DIR)/osm_scripts/build_wikidata_cache.py $< "$@"

.PHONY: named
named: $(REGION_EXTRACT)_name.osm.pbf
$(REGION_EXTRACT)_name.osm.pbf: $(REGION_EXTRACT).osm.pbf $(WIKIDATA_CACHE) osm_scripts/complete_name.py $(TOOLS_DIR)/pbf_utils.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	set -e; \
	name_pbf=$(REGION_EXTRACT)_name.$$$$.pbf; \
	trap 'rm -f "$$name_pbf"' EXIT; \
	rm -f "$$name_pbf" $@; \
	READING_LANG=$(READING_LANG) WIKIDATA_CACHE="$(WIKIDATA_CACHE)" python3 $(ROOT_DIR)/osm_scripts/complete_name.py $< "$$name_pbf"; \
	test -s "$$name_pbf" || { echo "ERROR: complete_name.py produced no output ($$name_pbf)" >&2; exit 1; }; \
	mv "$$name_pbf" $@

.PHONY: sed
sed: $(REGION_EXTRACT)-sed.osm.pbf
$(REGION_EXTRACT)-sed.osm.pbf: $(REGION_EXTRACT)_name.osm.pbf osm_scripts/process_osm.sh osm_scripts/process_osm.py $(TOOLS_DIR)/pbf_utils.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	-rm -rf $@
	cd $(EXTRACT_DIR) && \
	  OSMCONVERT_CMD=$(OSMCONVERT_CMD) $(ROOT_DIR)/osm_scripts/process_osm.sh $< $@

# Version stamp: $(META) substitutes VERSION into meta.osm but its only real
# prerequisite (meta/meta.osm) never changes day-to-day, so without this the
# incremental build would keep baking in a stale VERSION once download/extracts
# persists past midnight. The stamp filename embeds VERSION, so it's naturally
# out-of-date exactly once per day; the rm -f prunes yesterday's stamp(s).
VERSION_STAMP := $(EXTRACT_DIR)/.version-$(VERSION)

$(VERSION_STAMP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(dir $@)
	rm -f $(EXTRACT_DIR)/.version-*
	touch $@

.PHONY: meta
meta: $(META)
$(META): meta/meta.osm $(VERSION_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(VERSION)" ]
	mkdir -p $(dir $@)
	-rm -rf $@
	cd $(EXTRACT_DIR) && cat $(ROOT_DIR)/meta/meta.osm | $(SED_CMD) -e "s/__version__/$(VERSION)/g" > $@

$(GMAP_INPUT): $(REGION_EXTRACT)_name.osm.pbf $(if $(ELEVATION_FILE),$(ELEVATION))
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	-rm -rf $@
	$(TOOLS_DIR)/gmap-input-build.sh "$(REGION_EXTRACT)_name" "$(if $(ELEVATION_FILE),$(ELEVATION))" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$(BUILD_DIR)" "$@"

.DELETE_ON_ERROR: $(LAND_POLYGONS_DIR)/land-polygons-split-4326.zip
$(LAND_POLYGONS_DIR)/land-polygons-split-4326.zip:
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(LAND_POLYGONS_DIR)
	wget -O $@ $(LAND_POLYGONS_URL)

$(LAND_POLYGONS_SHP): $(LAND_POLYGONS_DIR)/land-polygons-split-4326.zip
	cd $(LAND_POLYGONS_DIR) && $(UNZIP_CMD) land-polygons-split-4326.zip
	touch $@

.PHONY: landsea
landsea: $(LANDSEA_FILE)
$(LANDSEA_FILE): $(LAND_POLYGONS_SHP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(LANDSEA)" ]
	-rm -f $@
	DATA_PATH="$(LAND_POLYGONS_DIR)" OSMOSIS_HOME="$(TOOLS_DIR)/osmosis-0.49.2" \
		$(TOOLS_DIR)/sealand-creator.sh \
			-l $(LEFT) -r $(RIGHT) -b $(BOTTOM) -t $(TOP) \
			-n landsea_$(REGION) -o $(BUILD_DIR)
	mv $(BUILD_DIR)/landsea_$(REGION)-sealand.pbf $@

$(MAPSFORGE_PBF): $(REGION_EXTRACT)-sed.osm.pbf $(META) $(MAPSFORGE_MIX) $(ADS_OSM)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	-rm -rf $@
	$(TOOLS_DIR)/mapsforge-input-build.sh "$<" "$(META)" "$(MAPSFORGE_MIX)" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$(BUILD_DIR)" "$@" "$(MAP_FRAME)"


#==============================================================================
# ZIP Package Target Instantiations
#==============================================================================
# Using the ZIP_PACKAGE macro to create ZIP archive targets.
# Parameters: target_name, zip_file, dependencies, files_to_zip

# gmapsupp_zip: ZIP archive of gmapsupp.img for handheld devices
$(eval $(call ZIP_PACKAGE,gmapsupp_zip,$(GMAPSUPP_ZIP),$(GMAPSUPP),$(GMAPSUPP)))

# mapsforge_zip: ZIP of mapsforge map and POI database
$(eval $(call ZIP_PACKAGE,mapsforge_zip,$(MAPSFORGE_ZIP),$(MAPSFORGE) $(POI),$(MAPSFORGE) $(POI)))

# poi_zip: ZIP of POI database only (reuses pre-compressed stream from mapsforge_zip when fresh)
.PHONY: poi_zip
poi_zip: $(POI_ZIP)
$(POI_ZIP): $(POI) $(TOOLS_DIR)/zip-pack.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -d "$(BUILD_DIR)" ]
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--reuse-file "$(POI)" "$(notdir $(POI))" "$(MAPSFORGE_ZIP)" "$(notdir $(POI))"

# locus_poi_zip: ZIP of Locus-format POI database
$(eval $(call ZIP_PACKAGE,locus_poi_zip,$(LOCUS_POI_ZIP),$(LOCUS_POI),$(LOCUS_POI)))

# addr_zip: ZIP of address database
$(eval $(call ZIP_PACKAGE,addr_zip,$(ADDR_ZIP),$(ADDR),$(ADDR)))

# poi_v2_zip: Special handling - swaps POI_V2 into POI filename before zipping
# This target has unique logic that doesn't fit the standard macro
.PHONY: poi_v2_zip
poi_v2_zip: $(POI_V2_ZIP)
$(POI_V2_ZIP): $(POI_V2) $(POI)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -d "$(BUILD_DIR)" ]
	[ -f "$(POI)" ]
	[ -f "$(POI_V2)" ]
	-rm -rf $@
	set -e; \
	stage=$(BUILD_DIR)/.poi_v2_zip_stage.$$$$; \
	trap 'rm -rf "$$stage"' EXIT; \
	mkdir -p "$$stage"; \
	ln -f $(POI_V2) "$$stage/$(notdir $(POI))" 2>/dev/null || cp $(POI_V2) "$$stage/$(notdir $(POI))"; \
	cd "$$stage" && $(ZIP_CMD) $@ $(notdir $(POI))


GPX_OSM ?= $(BUILD_DIR)/Happyman-gpx.osm
GPX_BASE = $(basename $(GPX_OSM))
GPX_BASE_EXT = $(notdir $(GPX_OSM))

.PHONY: gpx
gpx: $(GPX_BASE).map
$(GPX_BASE).map: $(GPX_BASE_EXT)
	[ -f $(GPX_BASE_EXT) ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	rm -f $(GPX_BASE)-sed.pbf $(GPX_BASE)-ren.pbf
	python3 osm_scripts/gpx_handler.py $(GPX_BASE_EXT) $(GPX_BASE)-sed.pbf
	osmium renumber \
		-s 1,1,0 \
		$(GPX_BASE)-sed.pbf \
		-Oo $(GPX_BASE)-ren.pbf
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(GPX_BASE)-ren.pbf" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(OSMOSIS_BOUNDING)" \
			"$(MAPWRITER_THREADS)" \
			"zh,en" \
			"osm_scripts/gpx-mapping.xml" \
			"$(VERSION) / (c) GPX: $(notdir $(GPX_BASE))" \
			""


WITH_GPX = $(dir $(GPX_OSM))MOI_OSM_$(basename $(notdir $(GPX_OSM)))

.PHONY: with_gpx
with_gpx: $(WITH_GPX).map
$(WITH_GPX).map: $(MAPSFORGE_PBF) $(TAG_MAPPING) $(GPX_BASE_EXT)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -f $(GPX_BASE_EXT) ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	mkdir -p $(BUILD_DIR)
	rm -rf $(GPX_BASE)-sed.pbf $(WITH_GPX)-add.pbf
	python3 osm_scripts/gpx_handler.py $(GPX_BASE_EXT) $(GPX_BASE)-sed.pbf
	cp -a $(MAPSFORGE_PBF) $(WITH_GPX)-add.pbf
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh $(WITH_GPX)-add.pbf $(GPX_BASE)-sed.pbf gpx
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(WITH_GPX)-add.pbf" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(if $(MAP_FRAME),,$(OSMOSIS_BOUNDING))" \
			"$(MAPWRITER_THREADS)" \
			"$(MAPSFORGE_NTL)" \
			"$(TAG_MAPPING)" \
			"$(VERSION)  /  (c) Map: Rudy; GPX: $(notdir $(WITH_GPX))" \
			"$(if $(MAP_FRAME),bbox=$(MAP_FRAME_LATLON))" \
		> /dev/null 2> /dev/null


GPX_MAPSFORGE ?= $(BUILD_DIR)/Happyman-wptgpx.map

.PHONY: gpx-2
gpx-2: $(GPX_MAPSFORGE)
$(GPX_MAPSFORGE): $(BUILD_DIR)/track.pbf $(BUILD_DIR)/waypoint.pbf
	[ -n "$(OSMOSIS_BOUNDING)" ]
	rm -f $(BUILD_DIR)/track-sed.pbf $(BUILD_DIR)/waypoint-sed.pbf
	python3 osm_scripts/gpx_handler.py $(BUILD_DIR)/track.pbf $(BUILD_DIR)/track-sed.pbf
	python3 osm_scripts/gpx_handler.py $(BUILD_DIR)/waypoint.pbf $(BUILD_DIR)/waypoint-sed.pbf
	osmium renumber \
		-s 1,1,0 \
		$(BUILD_DIR)/track-sed.pbf \
		-Oo $(@:.map=.pbf)
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh $(@:.map=.pbf) $(BUILD_DIR)/waypoint-sed.pbf gpx
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(@:.map=.pbf)" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(OSMOSIS_BOUNDING)" \
			"$(MAPWRITER_THREADS)" \
			"zh,en" \
			"osm_scripts/gpx-mapping.xml" \
			"$(VERSION) / (c) Map: Happyman" \
			""

MFTOOL_CMD ?= $(shell command -v mftool 2>/dev/null)
USE_MFTOOL ?= 1
MAPSFORGE_USE_MFTOOL := $(if $(and $(filter 1,$(USE_MFTOOL)),$(MFTOOL_CMD),$(MAPSFORGE_MIX)),1,)
# Who made the elevations, in the map file's comment and the PMTiles attribution:
# the suite's DEM_ATTRIBUTION when its elevations come from more than DEM_NAME
# (Taiwan's: MOI, and AW3D30 for Matsu, Wuqiu and the northern islets), else
# DEM_NAME, AW3D30 with its maker.
DEM_CREDIT = $(or $(DEM_ATTRIBUTION),$(if $(filter AW3D30,$(DEM_NAME)),AW3D30 (JAXA),$(DEM_NAME)))
MAPSFORGE_COMMENT = $(VERSION)  /  (c) Map: Rudy; Map data: OSM contributors$(if $(DEM_CREDIT),; DEM data: $(DEM_CREDIT))
MAPSFORGE_EXTRA_OPTS = polylabel=false simplification-factor=2.5 simplification-max-zoom=12$(if $(MAP_FRAME), bbox=$(MAP_FRAME_LATLON))

.PHONY: mapsforge
mapsforge: $(MAPSFORGE)
ifeq ($(MAPSFORGE_USE_MFTOOL),1)
# Static elevation/landsea/frame layer cached under $(ELEVATIONS_DIR)/mapsforge_cache/
# so it survives `make clean` and `distclean-extracts` (discarded by
# `distclean-elevations` and `distclean`). The filename hashes bounding, frame,
# languages and tag-mapping path so config changes invalidate cleanly, while
# $(MAPSFORGE_MIX) and $(TAG_MAPPING) prerequisites catch file updates.
MAPSFORGE_MIX_CACHE_DIR := $(ELEVATIONS_DIR)/mapsforge_cache
MAPSFORGE_MIX_HASH := $(shell printf '%s\n' "$(MAPSFORGE_MIX)" "$(MAP_FRAME)" "$(OSMCONVERT_BOUNDING)" "$(OSMOSIS_BOUNDING)" "$(MAPSFORGE_NTL)" "$(TAG_MAPPING)" "$(MAPSFORGE_EXTRA_OPTS)" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
MAPSFORGE_MIX_MAP := $(MAPSFORGE_MIX_CACHE_DIR)/$(REGION)_$(basename $(notdir $(MAPSFORGE_MIX)))_$(MAPSFORGE_MIX_HASH).map
MAPSFORGE_OSM_HASH := $(shell printf '%s\n' "$(MAP_FRAME)" "$(OSMCONVERT_BOUNDING)" "$(OSMOSIS_BOUNDING)" "$(MAPSFORGE_NTL)" "$(TAG_MAPPING)" "$(MAPSFORGE_EXTRA_OPTS)" "$(MAPSFORGE_COMMENT)" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
MAPSFORGE_OSM_PBF := $(BUILD_DIR)/$(REGION)_osm_$(MAPSFORGE_OSM_HASH).osm.pbf
MAPSFORGE_OSM_MAP := $(BUILD_DIR)/$(REGION)_osm_$(MAPSFORGE_OSM_HASH).map

$(MAPSFORGE_MIX_MAP): $(MAPSFORGE_MIX) $(TAG_MAPPING) $(TOOLS_DIR)/mapsforge-layer-pbf.sh $(TOOLS_DIR)/mapsforge-build.sh $(TOOLS_DIR)/frame-landsea.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	mkdir -p $(MAPSFORGE_MIX_CACHE_DIR) $(BUILD_DIR)
	set -e; \
	mix_pbf=$(BUILD_DIR)/$(REGION)_mix.$$$$.osm.pbf; \
	mix_map=$@.$$$$.tmp; \
	trap 'rm -f "$$mix_pbf" "$$mix_map"' EXIT; \
	$(TOOLS_DIR)/mapsforge-layer-pbf.sh mix \
		"$(MAPSFORGE_MIX)" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$$mix_pbf" "$(MAP_FRAME)"; \
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$$mix_pbf" \
			"$$mix_map" \
			"$(OSMOSIS_CMD)" \
			"$(if $(MAP_FRAME),,$(OSMOSIS_BOUNDING))" \
			"$(MAPWRITER_THREADS)" \
			"$(MAPSFORGE_NTL)" \
			"$(TAG_MAPPING)" \
			"$(MAPSFORGE_COMMENT)" \
			"$(MAPSFORGE_EXTRA_OPTS)"; \
	mv "$$mix_map" "$@"; \
	for old in $(MAPSFORGE_MIX_CACHE_DIR)/$(REGION)_$(basename $(notdir $(MAPSFORGE_MIX)))_*.map; do \
		[ "$$old" = "$@" ] || rm -f "$$old"; \
	done

$(MAPSFORGE_OSM_PBF): $(REGION_EXTRACT)-sed.osm.pbf $(META) $(TOOLS_DIR)/mapsforge-layer-pbf.sh $(TOOLS_DIR)/pbf-insert-nodes.py $(TOOLS_DIR)/pbf_utils.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(BUILD_DIR)
	$(TOOLS_DIR)/mapsforge-layer-pbf.sh osm \
		"$<" "$(META)" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$@" "$(MAP_FRAME)"

$(MAPSFORGE_OSM_MAP): $(MAPSFORGE_OSM_PBF) $(TAG_MAPPING) $(TOOLS_DIR)/mapsforge-build.sh
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	mkdir -p $(BUILD_DIR)
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$<" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(if $(MAP_FRAME),,$(OSMOSIS_BOUNDING))" \
			"$(MAPWRITER_THREADS)" \
			"$(MAPSFORGE_NTL)" \
			"$(TAG_MAPPING)" \
			"$(MAPSFORGE_COMMENT)" \
			"$(MAPSFORGE_EXTRA_OPTS)"

$(MAPSFORGE): $(MAPSFORGE_OSM_MAP) $(MAPSFORGE_MIX_MAP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(BUILD_DIR)
	set -e; \
	merged=$@.$$$$.tmp; \
	trap 'rm -f "$$merged"' EXIT; \
	$(MFTOOL_CMD) merge -f -o "$$merged" "$(MAPSFORGE_OSM_MAP)" "$(MAPSFORGE_MIX_MAP)"; \
	mv "$$merged" "$@"
else
$(MAPSFORGE): $(MAPSFORGE_PBF) $(TAG_MAPPING)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	mkdir -p $(BUILD_DIR)
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(MAPSFORGE_PBF)" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(if $(MAP_FRAME),,$(OSMOSIS_BOUNDING))" \
			"$(MAPWRITER_THREADS)" \
			"$(MAPSFORGE_NTL)" \
			"$(TAG_MAPPING)" \
			"$(MAPSFORGE_COMMENT)" \
			"$(MAPSFORGE_EXTRA_OPTS)"
endif

.PHONY: pmtiles
pmtiles: $(PMTILES)
# The archive names the region's DEM in its attribution and carries the DEM's
# content version (tools/pmtiles-build.sh), so the shared style needs neither:
# its sources carry no attribution, and a viewer shows the archive's own
# (pmtiles.Protocol({metadata: true}) in MapLibre GL JS).
# The DEM is a prerequisite: a rebuilt DEM rebuilds the archive, so an archive
# and the DEM published beside it always agree on dem_version. A build machine
# without the region's DEM builds it first.
PMTILES_DEM := $(if $(HGT),$(DEM_PMTILES))
PMTILES_ATTRIBUTION := <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors$(if $(DEM_CREDIT),; DEM: $(DEM_CREDIT))
# The schema code the archives and the shared style carry as "taiwan-topo:schema".
# An app or a page pairs an archive with a style of another week while the codes
# match, so raise it with any change after which one cannot draw the other: a
# layer or a field the styles read renamed or removed, or a value they match
# changed. Additions need no change. Raising it is not free: every region's
# archive built with the old code stops pairing with the new style until that
# region is rebuilt. tools/pmtiles-schema-check.py fails the archive's build when
# it no longer has what last release's styles read and the code is unchanged. A
# field gone only because no feature had it this time is let through by naming
# it in PMTILES_SCHEMA_ALLOW (e.g. make ... PMTILES_SCHEMA_ALLOW='poi.climbing'),
# after checking that is all it is. PMTILES_LAST_RELEASE is where last release
# is read: the balancer's root, which reaches every region's files (its /v1/
# lists Taiwan's only); empty skips that comparison (an offline build). The
# stamp makes a changed code rebuild the archive and the style zip. A failed
# check removes the archive, so the next make checks it again.
PMTILES_SCHEMA := 1
PMTILES_SCHEMA_ALLOW ?=
PMTILES_LAST_RELEASE ?= https://rudymap.tw/
PMTILES_SCHEMA_STAMP := $(BUILD_DIR)/.pmtiles-schema-$(PMTILES_SCHEMA)
$(PMTILES_SCHEMA_STAMP):
	mkdir -p $(BUILD_DIR)
	rm -f $(BUILD_DIR)/.pmtiles-schema-*
	touch $@
# The attribution is written into the archive's metadata: a changed credit (a
# suite's DEM_CREDIT) rebuilds the archive, as a changed schema code does. The
# stamp is per region, in case regions share a BUILD_DIR.
PMTILES_ATTRIBUTION_HASH := $(shell printf '%s' '$(PMTILES_ATTRIBUTION)' | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
PMTILES_ATTRIBUTION_STAMP := $(BUILD_DIR)/.pmtiles-attribution-$(REGION_LOWER)-$(PMTILES_ATTRIBUTION_HASH)
$(PMTILES_ATTRIBUTION_STAMP):
	mkdir -p $(BUILD_DIR)
	rm -f $(BUILD_DIR)/.pmtiles-attribution-$(REGION_LOWER)-*
	touch $@
# The check reads the styles but is not a prerequisite: a style change alone does
# not rebuild the archive.
$(PMTILES): $(MAPSFORGE_PBF) $(PMTILES_CONFIG) $(PMTILES_PROCESS) $(TAG_MAPPING) $(TOOLS_DIR)/route-labels.py $(TOOLS_DIR)/split-long-ways.py $(TOOLS_DIR)/pbf_utils.py $(TOOLS_DIR)/pmtiles-merge-buildings.py $(PMTILES_DEM) \
		$(PMTILES_SCHEMA_STAMP) $(PMTILES_ATTRIBUTION_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(BUILD_DIR)
	GOPMTILES_CMD="$(GOPMTILES_CMD)" PMTILES_DEM="$(PMTILES_DEM)" \
	PMTILES_ATTRIBUTION='$(PMTILES_ATTRIBUTION)' PMTILES_SCHEMA='$(PMTILES_SCHEMA)' \
	PMTILES_INPUT_SORTED=1 \
	PMTILES_ROUTE_LABELS_PBF="$(REGION_EXTRACT)-sed.osm.pbf" \
	$(TOOLS_DIR)/pmtiles-build.sh \
		"$(MAPSFORGE_PBF)" \
		"$@" \
		"$(TILEMAKER_CMD)" \
		"$(PMTILES_CONFIG)" \
		"$(PMTILES_PROCESS)" \
		"$(VERSION)" \
		"$(MAP_FRAME)"
	PMTILES_SCHEMA_ALLOW='$(PMTILES_SCHEMA_ALLOW)' \
	python3 $(TOOLS_DIR)/pmtiles-schema-check.py "$@" "$(PMTILES_SCHEMA)" "$(PMTILES_LAST_RELEASE)" \
		$(PMTILES_STYLE) $(PMTILES_PAPER_STYLE) || { rm -f "$@"; exit 1; }

.PHONY: glyphs
glyphs: $(GLYPHS)
$(GLYPHS): $(GLYPHS_ZIP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	rm -rf $(GLYPHS_DIR)
	mkdir -p $(GLYPHS_DIR)
	unzip -q $< 'Noto Sans Regular/*' 'Noto Sans Bold/*' 'Noto Sans Italic/*' -d $(GLYPHS_DIR)
	touch $@

$(GLYPHS_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	curl --fail --location $(GLYPHS_URL) -o $@.tmp
	echo '$(GLYPHS_SHA256)  $@.tmp' | sha256sum -c -
	mv $@.tmp $@

# Icons for the PMTiles style: the Mapsforge theme's own symbols, rendered at
# the sizes style.json asks for and served as sprite/sprite*.{png,json} next to
# the .pmtiles (see tools/pmtiles-sprite.py).
.PHONY: sprite
sprite: $(SPRITE)
$(SPRITE): $(PMTILES_STYLE) $(wildcard $(ROOT_DIR)/styles/mapsforge_style/moiosm_res/*)
	date +'DS: %H:%M:%S $(shell basename $@)'
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_STYLE) $(ROOT_DIR)/styles/mapsforge_style/moiosm_res $(SPRITE_DIR)

# The PMTiles styles in one zip, shared by every region as the Mapsforge theme
# zip is: style.json and paper.json with their sprites. Built with Taiwan's
# archive each week, so a style and the tiles it draws match.
# Their archive, DEM, glyphs and sprite paths are names relative to the
# archive's folder, Taiwan's files by default. The viewer and the apps fill the
# "topo" and "dem" sources by id with the region's own files, and drop "dem"
# and the hillshade for a region without a DEM. What differs per region (the
# DEM's credit and content version) is in each archive's metadata instead.
# An offline app draws CJK text with the phone's own font, so the zip carries
# only the Latin glyphs (0-255: digits, ASCII, Latin-1) of each fontstack,
# with the fonts' SIL OFL license as glyphs/LICENSE.txt.
# version.txt and each style's metadata "taiwan-topo:version" hold VERSION, as
# the archive's metadata "version" does (tools/pmtiles-style-pack.py); the
# version stamp rebuilds the zip once a day, as it does the map data.
PMTILES_STYLE_ZIP := $(BUILD_DIR)/rudymap_pmtiles_style.zip
PMTILES_STYLE_GLYPH_RANGES := 0-255
PMTILES_WEB_GLYPH_RANGES := $(ROOT_DIR)/styles/pmtiles_style/web-glyph-ranges.txt
.PHONY: pmtiles_style_zip
pmtiles_style_zip: $(PMTILES_STYLE_ZIP)
$(PMTILES_STYLE_ZIP): $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE) $(SPRITE) $(SPRITE_PAPER) $(GLYPHS) \
		styles/mapsforge_style/License.txt styles/pmtiles_style/glyphs-LICENSE.txt \
		$(TOOLS_DIR)/pmtiles-style-pack.py $(VERSION_STAMP) $(PMTILES_SCHEMA_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	-rm -f $@
	rm -rf $(BUILD_DIR)/pmtiles_style
	mkdir -p $(BUILD_DIR)/pmtiles_style
	cp -a styles/mapsforge_style/License.txt $(SPRITE_DIR) $(SPRITE_PAPER_DIR) $(BUILD_DIR)/pmtiles_style/
	PMTILES_SCHEMA='$(PMTILES_SCHEMA)' python3 $(TOOLS_DIR)/pmtiles-style-pack.py $(BUILD_DIR)/pmtiles_style "$(VERSION)" $(GLYPHS_DIR) \
		$(PMTILES_STYLE_GLYPH_RANGES) $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE)
	cp styles/pmtiles_style/glyphs-LICENSE.txt $(BUILD_DIR)/pmtiles_style/glyphs/LICENSE.txt
	cd $(BUILD_DIR)/pmtiles_style && $(ZIP_CMD) $@ *

# Regenerate paper.json after style.json, MOI_OSM.xml or MOI_OSM_twmap.xml
# changes. The tool first derives style.json from its own theme, which must
# give style.json back unchanged, then derives the paper style.
.PHONY: paper_style
paper_style:
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(BUILD_DIR)/style-identity.json
	python3 -c 'import json,sys; sys.exit(json.load(open(sys.argv[1])) != json.load(open(sys.argv[2])))' \
		$(PMTILES_STYLE) $(BUILD_DIR)/style-identity.json \
		|| { echo "style.json does not derive back from MOI_OSM.xml unchanged" >&2; exit 1; }
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) --hide hillshade \
		--sprite sprite-paper/sprite \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/twmap_style/MOI_OSM_twmap.xml $(PMTILES_PAPER_STYLE)

.PHONY: sprite_paper
sprite_paper: $(SPRITE_PAPER)
$(SPRITE_PAPER): $(PMTILES_PAPER_STYLE) $(wildcard $(ROOT_DIR)/styles/twmap_style/moiosm_twmap/*)
	date +'DS: %H:%M:%S $(shell basename $@)'
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_PAPER_STYLE) $(ROOT_DIR)/styles/twmap_style/moiosm_twmap $(SPRITE_PAPER_DIR)

.PHONY: dem
dem: $(DEM_PMTILES)
$(DEM_PMTILES): $(HGT) $(TOOLS_DIR)/dem-build.sh $(TOOLS_DIR)/dem-terrarium.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(HGT)" ]
	key=$$( { sha256sum "$(HGT)" $(TOOLS_DIR)/dem-build.sh $(TOOLS_DIR)/dem-terrarium.py | cut -d' ' -f1; \
		echo "$(DEM_MIN_ZOOM) $(DEM_MAX_ZOOM)"; } | sha256sum | cut -c1-16 ) && \
	cached="$(DEM_CACHE_DIR)/$(basename $(notdir $@))-$$key.pmtiles" && \
	if [ -n "$(DEM_CACHE_DIR)" ] && [ -s "$$cached" ]; then \
		echo "DEM: reusing $$cached"; \
		mkdir -p $(dir $@) && cp "$$cached" "$@.tmp" && mv "$@.tmp" "$@"; \
	else \
		$(TOOLS_DIR)/dem-build.sh \
			"$(HGT)" \
			"$@" \
			"$(GOPMTILES_CMD)" \
			"$(DEM_MIN_ZOOM)" \
			"$(DEM_MAX_ZOOM)" && \
		if [ -n "$(DEM_CACHE_DIR)" ]; then \
			mkdir -p "$(DEM_CACHE_DIR)" && cp "$@" "$$cached.tmp" && mv "$$cached.tmp" "$$cached" && \
			for old in "$(DEM_CACHE_DIR)/$(basename $(notdir $@))-"*.pmtiles; do \
				[ "$$old" = "$$cached" ] || rm -f "$$old"; \
			done; \
		fi; \
	fi

# Generate polygon file from bounding box for splitter
# Only created when BOUNDING_BOX is set (not POLY_FILE)
ifneq (,$(strip $(BOUNDING_BOX)))
$(BBOX_POLY_FILE):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(dir $@)
	@echo "$(REGION)_bbox" > $@
	@echo "1" >> $@
	@echo "   $(LEFT)   $(BOTTOM)" >> $@
	@echo "   $(RIGHT)   $(BOTTOM)" >> $@
	@echo "   $(RIGHT)   $(TOP)" >> $@
	@echo "   $(LEFT)   $(TOP)" >> $@
	@echo "   $(LEFT)   $(BOTTOM)" >> $@
	@echo "END" >> $@
	@echo "END" >> $@
endif

# splitter's default --search-limit is 200000; 500000 (2.5x) reliably finds a
# "nice" tile layout across Taiwan and overseas regions in ~1-1.5s, whereas
# 1000000000 spends ~98s backtracking on Taiwan without improving the split.
SPLITTER_SEARCH_LIMIT ?= 500000

$(COMMON_TILES): $(GMAP_INPUT) $(SEA_ZIP) $(if $(BOUNDING_BOX),$(BBOX_POLY_FILE))
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
	rm -rf $(COMMON_TILES_DIR)
	mkdir -p $(COMMON_TILES_DIR)
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && cd $(COMMON_TILES_DIR) && \
		java $(JAVACMD_OPTIONS) -jar $(SPLITTER_JAR) \
			--max-threads=$(SPLITTER_THREADS) \
			--no-trim \
			--precomp-sea=$(SEA_ZIP) \
			--keep-complete=true \
			$(SPLITTER_BOUNDING) \
			--mapid=$(DUMMYID)0001 \
			--max-areas=4096 \
			--max-nodes=800000 \
			--search-limit=$(SPLITTER_SEARCH_LIMIT) \
			--output=o5m \
			--output-dir=$(COMMON_TILES_DIR) \
			$(GMAP_INPUT)
	touch $@

$(TILES): $(COMMON_TILES)
	date +'DS: %H:%M:%S $(shell basename $@)'
	rm -rf $(TILES_DIR)
	mkdir -p $(TILES_DIR)
	cd $(TILES_DIR) && \
		for p in $(COMMON_TILES_DIR)/*.o5m; do \
			ln -s $$p $$(basename $$p | $(SED_CMD) -e 's/^$(DUMMYID)/$(MAPID)/'); \
		done && \
		cat $(COMMON_TILES_DIR)/template.args | $(SED_CMD) \
			-e 's/mapname: $(DUMMYID)/mapname: $(MAPID)/' \
			-e 's/input-file: $(DUMMYID)/input-file: $(MAPID)/' \
			> template.args
	touch $@
