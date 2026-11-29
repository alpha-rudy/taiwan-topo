# Suite: yushan_bc - Yushan basecamp style
ifeq ($(SUITE),yushan_bc)
REGION := Yushan
DEM_NAME := MOI
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := YushanNationalPark.poly
STYLE_NAME := camp
MAPID_HEX := 1416
TARGETS := gmap
endif
