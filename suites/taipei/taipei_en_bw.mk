# Suite: taipei_en_bw - Taipei black & white style (English)
ifeq ($(SUITE),taipei_en_bw)
REGION := Taipei
DEM_NAME := MOI
READING_LANG := zh
MAP_LANG := en
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taipei.poly
STYLE_NAME := bw
MAPID_HEX := 2103
TARGETS := gmap
endif
