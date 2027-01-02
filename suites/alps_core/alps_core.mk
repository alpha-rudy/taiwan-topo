# Suite: alps_core - Alps-Core mapsforge build
REGION_NAME_ZH := 阿爾卑斯核心
REGION_NAME_EN := Alps Core
MAP_LANG := zh
CODE_PAGE := 65001
ELEVATION_MIX_FILE = ele_alps_core_10_100_500_mix-2027.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
HGT := $(ROOT_DIR)/hgt/alps_core_hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles dem
