# Suite: taiwan - Main Taiwan mapsforge build
ifeq ($(SUITE),taiwan)
REGION := Taiwan
REGION_NAME_ZH := 台灣
REGION_NAME_EN := Taiwan
DEM_NAME := MOI
DEM_ATTRIBUTION := MOI, AW3D30 (JAXA)
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
ELEVATION_MIX_FILE = ele_taiwan_10_100_500_mix-2026.pbf
EXTRACT_FILE := taiwan-latest
BOUNDING_BOX := true
LEFT := 118.0000
RIGHT := 123.0348
BOTTOM := 20.62439
TOP := 26.70665
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := carto
HGT := $(ROOT_DIR)/hgt/hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles pmtiles_style_zip dem
endif
