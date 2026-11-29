# Suite: taiwan_odc - Taiwan outdoor classic style
ifeq ($(SUITE),taiwan_odc)
REGION := Taiwan
DEM_NAME := MOI
DEM_ATTRIBUTION := MOI, AW3D30 (JAXA)
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
EXTRACT_FILE := taiwan-latest
BOUNDING_BOX := true
LEFT := 118.0000
RIGHT := 123.0348
BOTTOM := 20.62439
TOP := 26.70665
STYLE_NAME := odc
MAPID_HEX := 1012
TARGETS := gmapsupp_zip
endif
