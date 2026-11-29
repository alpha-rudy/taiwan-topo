# Suite: saint_petersburg - Saint-Petersburg mapsforge build, no contours / no DEM
REGION_NAME_ZH := 聖彼得堡核心區
REGION_NAME_EN := St Petersburg Core
MAP_LANG := zh
CODE_PAGE := 65001
NAME_MAPSFORGE := OSM_$(REGION)_TOPO_Rudy
NAME_CARTO := $(REGION)_carto
# Coastal region without contours: generate the mapsforge sea/nosea overlay
# locally (normally carried by the kcwu ele_*_mix.pbf, which this suite omits)
LANDSEA := true
TARGETS := styles mapsforge_zip poi_zip poi_v2_zip locus_poi_zip locus_map pmtiles
