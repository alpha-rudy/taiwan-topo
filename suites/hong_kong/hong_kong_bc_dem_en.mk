# Suite: hong_kong_bc_dem_en - Hong-Kong basecamp style with DEM (English)
ifeq ($(SUITE),hong_kong_bc_dem_en)
REGION := Hong-Kong
DEM_NAME := AW3D30
READING_LANG := zh
MAP_LANG := en
CODE_PAGE := 1252
ELEVATION_FILE = ele_hong_kong_10_100_500.pbf
EXTRACT_FILE := hong-kong-latest
EXTRACT_URL := https://download.geofabrik.de/asia/china
POLY_FILE := hong-kong.poly
BOUNDING_BOX := true
LEFT := 113.813
RIGHT := 114.506
BOTTOM := 22.13
TOP := 22.569
STYLE_NAME := camp3D
GMAPDEM := $(ROOT_DIR)/hgt/hong_kong_hgtmix.zip
MAPID_HEX := 201b
TARGETS := gmapsupp_zip gmap nsis
endif
