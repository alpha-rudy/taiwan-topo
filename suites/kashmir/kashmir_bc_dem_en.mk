# Suite: kashmir_bc_dem_en - Kashmir basecamp style with DEM (English)
ifeq ($(SUITE),kashmir_bc_dem_en)
REGION := Kashmir
DEM_NAME := AW3D30
READING_LANG := hi
MAP_LANG := en
CODE_PAGE := 1252
ELEVATION_FILE = ele_kashmir_10_100_500.pbf
EXTRACT_FILE := india-latest
BOUNDING_BOX := true
LEFT := 74.5
RIGHT := 75.5
BOTTOM := 34.0
TOP := 34.75
STYLE_NAME := camp3D
GMAPDEM := $(ROOT_DIR)/hgt/kashmir_hgtmix.zip
MAPID_HEX := 2003
TARGETS := gmapsupp_zip gmap nsis
endif
