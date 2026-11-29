# Suite: moscow_bc_en - Moscow basecamp style, no DEM (English)
ifeq ($(SUITE),moscow_bc_en)
REGION := Moscow
READING_LANG := ru
MAP_LANG := en
CODE_PAGE := 1252
EXTRACT_FILE := central-fed-district-latest
EXTRACT_URL := https://download.geofabrik.de/russia
BOUNDING_BOX := true
LEFT := 37.24
RIGHT := 38.02
BOTTOM := 55.46
TOP := 56.01
STYLE_NAME := camp
MAPID_HEX := 200d
TARGETS := gmapsupp_zip gmap nsis
endif
