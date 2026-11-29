# Suite: taipei_bc - Taipei basecamp style
ifeq ($(SUITE),taipei_bc)
REGION := Taipei
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taipei.poly
STYLE_NAME := camp
MAPID_HEX := 1116
TARGETS := gmap
endif
