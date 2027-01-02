# Suite: hong_kong - Hong-Kong mapsforge build
REGION_NAME_ZH := 香港
REGION_NAME_EN := Hong Kong
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_MIX_FILE = ele_hong_kong_10_100_500_mix-2027.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/hong_kong_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
