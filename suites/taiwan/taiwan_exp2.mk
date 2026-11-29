# Suite: taiwan_exp2 - Taiwan experimental build 2
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_20_100_500-2025.o5m
ELEVATION_MIX_FILE = ele_taiwan_20_100_500_mix-2026.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
HGT := $(ROOT_DIR)/hgt/hgt90.zip
TARGETS := mapsforge_zip mapsforge_style gts_all
