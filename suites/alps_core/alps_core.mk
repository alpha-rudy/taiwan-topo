# Suite: alps_core - Alps-Core mapsforge build
ifeq ($(SUITE),alps_core)
REGION := Alps-Core
REGION_NAME_ZH := 阿爾卑斯核心
REGION_NAME_EN := Alps Core
DESC_PREFIX := EuroPeak
DEM_NAME := AW3D30
READING_LANG := de
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_FILE = ele_alps_core_10_100_500.pbf
ELEVATION_MIX_FILE = ele_alps_core_10_100_500_mix.pbf
EXTRACT_FILE := alps-latest
EXTRACT_URL := https://download.geofabrik.de/europe
BOUNDING_BOX := true
LEFT := 7.15
RIGHT := 10.75
BOTTOM := 45.8
TOP := 47.3
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/alps_core_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
endif
