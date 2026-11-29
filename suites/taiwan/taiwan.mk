# Suite: taiwan - Main Taiwan mapsforge build
REGION_NAME_ZH := 台灣
REGION_NAME_EN := Taiwan
MAP_LANG := zh
CODE_PAGE := 950
ELEVATION_FILE = ele_taiwan_10_100_500-2026.pbf
ELEVATION_MIX_FILE = ele_taiwan_10_100_500_mix-2026.pbf
NAME_MAPSFORGE := $(DEM_NAME)_OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := carto
HGT := $(ROOT_DIR)/hgt/hgtmix.zip
GTS_STYLE = $(HS_STYLE)
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip gts_all carto_all locus_map pmtiles pmtiles_style_zip dem
