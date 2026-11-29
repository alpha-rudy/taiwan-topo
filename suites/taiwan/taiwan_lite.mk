# Suite: taiwan_lite - Taiwan lite version with lower resolution elevation
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_20_100_500-2025.o5m
ELEVATION_MIX_FILE = ele_taiwan_20_100_500_mix-2026.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Lite
HGT := $(ROOT_DIR)/hgt/hgt90.zip
GTS_STYLE = $(LITE_STYLE)
TARGETS := mapsforge_zip gts_all
