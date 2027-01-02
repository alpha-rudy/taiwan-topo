# Suite: minami_alps - Minami-Alps mapsforge build
REGION_NAME_ZH := 南阿爾卑斯
REGION_NAME_EN := Minami Alps
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_MIX_FILE = ele_minami_alps_10_100_500_mix-2027.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/minami_alps_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
