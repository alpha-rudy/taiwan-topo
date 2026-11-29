# Suite: minami_alps - Minami-Alps mapsforge build
ifeq ($(SUITE),minami_alps)
REGION := Minami-Alps
REGION_NAME_ZH := 南阿爾卑斯
REGION_NAME_EN := Minami Alps
DEM_NAME := AW3D30
READING_LANG := ja
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_FILE = ele_minami_alps_10_100_500.pbf
ELEVATION_MIX_FILE = ele_minami_alps_10_100_500_mix.pbf
EXTRACT_FILE := japan-latest
BOUNDING_BOX := true
LEFT := 137.7
RIGHT := 138.65
BOTTOM := 35.15
TOP := 35.9
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/minami_alps_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
endif
