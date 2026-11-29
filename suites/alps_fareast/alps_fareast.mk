# Suite: alps_fareast - Alps-Fareast mapsforge build
ifeq ($(SUITE),alps_fareast)
REGION := Alps-Fareast
REGION_NAME_ZH := 遠東阿爾卑斯山脈
REGION_NAME_EN := Far East Alps
DESC_PREFIX := EuroPeak
DEM_NAME := AW3D30
READING_LANG := de
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_FILE = ele_alps_fareast_10_100_500.pbf
ELEVATION_MIX_FILE = ele_alps_fareast_10_100_500_mix.pbf
EXTRACT_FILE := alps-latest
EXTRACT_URL := https://download.geofabrik.de/europe
BOUNDING_BOX := true
LEFT := 13.9
RIGHT := 15.9
BOTTOM := 46.3
TOP := 47.85
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/alps_fareast_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
endif
