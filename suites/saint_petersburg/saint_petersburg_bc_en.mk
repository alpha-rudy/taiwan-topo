# Suite: saint_petersburg_bc_en - Saint-Petersburg basecamp style, no DEM (English)
ifeq ($(SUITE),saint_petersburg_bc_en)
REGION := Saint-Petersburg
READING_LANG := ru
MAP_LANG := en
CODE_PAGE := 1252
EXTRACT_FILE := northwestern-fed-district-latest
EXTRACT_URL := https://download.geofabrik.de/russia
BOUNDING_BOX := true
LEFT := 29.99
RIGHT := 30.62
BOTTOM := 59.69
TOP := 60.15
STYLE_NAME := camp
MAPID_HEX := 200e
TARGETS := gmapsupp_zip gmap nsis
endif
