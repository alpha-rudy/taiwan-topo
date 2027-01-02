# Suite: elbrus - Elbrus (Russia Caucasus) mapsforge build
REGION_NAME_ZH := 厄爾布魯士
REGION_NAME_EN := Elbrus
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_MIX_FILE = ele_elbrus_10_100_500_mix-2027.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/elbrus_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
