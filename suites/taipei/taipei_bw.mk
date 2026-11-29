# Suite: taipei_bw - Taipei black & white style
ifeq ($(SUITE),taipei_bw)
REGION := Taipei
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taipei.poly
STYLE_NAME := bw
MAPID_HEX := 2113
TARGETS := gmap
endif
