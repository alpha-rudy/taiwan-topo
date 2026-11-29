# Suite: taiwan_bw_en - Taiwan black & white style (English)
ifeq ($(SUITE),taiwan_bw_en)
REGION := Taiwan
DEM_NAME := MOI
DEM_ATTRIBUTION := MOI, AW3D30 (JAXA)
READING_LANG := zh
MAP_LANG := en
CODE_PAGE := 1252
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
POLY_FILE := Taiwan.poly
BOUNDING_BOX := true
LEFT := 118.0000
RIGHT := 123.0348
BOTTOM := 20.62439
TOP := 26.70665
STYLE_NAME := bw
MAPID_HEX := 2007
TARGETS := gmapsupp_zip
endif
