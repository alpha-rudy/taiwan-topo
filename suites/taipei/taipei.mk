# Suite: taipei - Taipei mapsforge build
ifeq ($(SUITE),taipei)
REGION := Taipei
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
ELEVATION_MIX_FILE = ele_taiwan_10_100_500_mix-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taipei.poly
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
TARGETS := mapsforge_zip
endif
