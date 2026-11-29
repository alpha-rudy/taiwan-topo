# Suite: beibeiji_bw_en - Beibeiji black & white style (English)
ifeq ($(SUITE),beibeiji_bw_en)
REGION := Beibeiji
DEM_NAME := MOI
READING_LANG := zh
MAP_LANG := en
CODE_PAGE := 1252
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Beibeiji.poly
STYLE_NAME := bw
MAPID_HEX := 1303
TARGETS := gmapsupp_zip
endif
