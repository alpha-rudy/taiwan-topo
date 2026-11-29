# Suite: taipei_odc - Taipei outdoor classic style
ifeq ($(SUITE),taipei_odc)
REGION := Taipei
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taipei.poly
STYLE_NAME := odc
MAPID_HEX := 2112
TARGETS := gmap
endif
