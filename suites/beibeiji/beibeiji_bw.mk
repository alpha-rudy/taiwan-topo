# Suite: beibeiji_bw - Beibeiji black & white style
ifeq ($(SUITE),beibeiji_bw)
REGION := Beibeiji
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Beibeiji.poly
STYLE_NAME := bw
MAPID_HEX := 1313
TARGETS := gmap
endif
