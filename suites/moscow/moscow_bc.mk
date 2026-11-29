# Suite: moscow_bc - Moscow basecamp style, no DEM
ifeq ($(SUITE),moscow_bc)
REGION := Moscow
READING_LANG := ru
MAP_LANG := zh
CODE_PAGE := 65001
EXTRACT_FILE := central-fed-district-latest
EXTRACT_URL := https://download.geofabrik.de/russia
BOUNDING_BOX := true
LEFT := 37.24
RIGHT := 38.02
BOTTOM := 55.46
TOP := 56.01
STYLE_NAME := camp
MAPID_HEX := 100d
TARGETS := gmapsupp_zip gmap nsis
endif
