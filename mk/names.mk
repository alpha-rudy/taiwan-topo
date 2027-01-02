# What a suite's build is called: the version, the map names, the region's
# bounds and the name of every file it produces. Module-private intermediates
# are named in their own module.

# Freeze VERSION at top-level make startup and export to sub-makes so a build
# crossing midnight keeps one consistent version stamp across all suites.
ifeq ($(strip $(VERSION)),)
VERSION := $(shell date +%Y.%m.%d)
endif
export VERSION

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

DEM_FIX := $(shell echo $(DEM_NAME) | tr A-Z a-z)
# "<dem>_" when a DEM source is set, else "" (see DEM_PREFIX above)
DEM_INFIX := $(if $(DEM_FIX),$(DEM_FIX)_)

# Who made the elevations, in the map file's comment and the PMTiles attribution:
# the suite's DEM_ATTRIBUTION when its elevations come from more than DEM_NAME
# (Taiwan's: MOI, and AW3D30 for Matsu, Wuqiu and the northern islets), else
# DEM_NAME, AW3D30 with its maker.
DEM_CREDIT = $(or $(DEM_ATTRIBUTION),$(if $(filter AW3D30,$(DEM_NAME)),AW3D30 (JAXA),$(DEM_NAME)))

REGION_LOWER := $(shell echo $(REGION) | tr A-Z a-z)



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

TAG_MAPPING := $(ROOT_DIR)/osm_scripts/tag-mapping.xml

ADS_OSM := $(ROOT_DIR)/precompiled/NPA_Taiwan_ADShelter-ren.pbf



# Products

GMAPSUPP := $(BUILD_DIR)/gmapsupp_$(REGION)_$(DEM_INFIX)$(MAP_LANG)_$(STYLE_NAME).img
GMAPSUPP_ZIP := $(GMAPSUPP).zip
GMAP := $(BUILD_DIR)/$(REGION)_$(DEM_INFIX)$(MAP_LANG)_$(STYLE_NAME).gmap.zip
NSIS := $(BUILD_DIR)/Install_$(NAME_WORD).exe
POI_V2 := $(BUILD_DIR)/$(NAME_MAPSFORGE)_v2.poi
POI := $(BUILD_DIR)/$(NAME_MAPSFORGE).poi
POI_ZIP := $(POI).zip
POI_V2_ZIP := $(POI_V2).zip
LOCUS_POI := $(BUILD_DIR)/$(NAME_MAPSFORGE).db
LOCUS_POI_ZIP := $(BUILD_DIR)/$(NAME_MAPSFORGE).db.zip
MAPSFORGE := $(BUILD_DIR)/$(NAME_MAPSFORGE).map
MAPSFORGE_ZIP := $(MAPSFORGE).zip
MAPSFORGE_PBF := $(BUILD_DIR)/$(NAME_MAPSFORGE)_zls.osm.pbf
PMTILES := $(BUILD_DIR)/$(NAME_MAPSFORGE).pmtiles

DEM_PMTILES := $(BUILD_DIR)/dem/$(REGION_LOWER)_dem.pmtiles

GTS_ALL := $(BUILD_DIR)/$(NAME_MAPSFORGE)
# the CartoType packages, made together by carto_all
CARTO_PKGS := $(foreach p,map style dem upgrade all,$(BUILD_DIR)/$(NAME_CARTO)_$p.cpkg)
# The Paper and Ranger themes for Cartograph, where the region has a <theme>_style.json
CARTO_THEME_PKGS := $(foreach t,paper ranger,$(if $(wildcard $(ROOT_DIR)/auto-install/carto/$(REGION)/$t_style.json),$(BUILD_DIR)/$(NAME_CARTO)_$t_style.cpkg))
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
# mapsforge writer order: minLat,minLon,maxLat,maxLon
MAP_FRAME_WORDS = $(subst $(COMMA), ,$(MAP_FRAME))
MAP_FRAME_LATLON = $(word 2,$(MAP_FRAME_WORDS)),$(word 1,$(MAP_FRAME_WORDS)),$(word 4,$(MAP_FRAME_WORDS)),$(word 3,$(MAP_FRAME_WORDS))
