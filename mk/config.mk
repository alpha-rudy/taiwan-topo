# Tool paths, JVM and thread settings, and the top-level directories.

# suggestion: no more than CPU*2
MAPWRITER_THREADS ?= $(shell nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 8)
# suggestion: doesn't matter
SPLITTER_THREADS ?= 8
# suggestion: 8 balances CPU vs ~21 GiB JVM memory (with -Xmx24G below)
MKGMAP_JOBS ?= 8
# finetune options: stay under the 32 GiB HotSpot Compressed OOPs threshold
# (~21 GiB peak RSS on mkgmap instead of ~53 GiB, and ~5% faster).
# -XX:+UseCompactObjectHeaders (JDK 25): 8-byte object headers instead of 12,
# so the same data takes less heap. Only the image's JDK 25 gets these options;
# the Java 8 osmosis 0.48.3 (POI_BUILD) sets its own and would reject the flag.
JAVACMD_OPTIONS ?= -Xmx24G -server -Dfile.encoding=UTF-8 -XX:+UseCompactObjectHeaders
# gmapsupp only builds the MDR index and packs precompiled .img tiles
# (~1.4 GiB peak RSS on full Taiwan); cap heap at 4G so background gmapsupp
# jobs do not contend with a foreground mkgmap MAP_BUILD (-Xmx24G).
GMAPSUPP_JAVACMD_OPTIONS ?= -Xmx4G -server -Dfile.encoding=UTF-8 -XX:+UseCompactObjectHeaders

# directory variables
ROOT_DIR := $(shell pwd)
TOOLS_DIR := $(ROOT_DIR)/tools
OSMOSIS_POI_V2_CMD := $(TOOLS_DIR)/osmosis-0.48.3-poiv2/bin/osmosis
OSMOSIS_CMD := $(TOOLS_DIR)/osmosis-0.49.2/bin/osmosis
ifeq ($(shell uname),Darwin)
OSMCONVERT_CMD := $(TOOLS_DIR)/osmconvert-0.8.11/osx/osmconvert
else
OSMCONVERT_CMD := $(TOOLS_DIR)/osmconvert-0.8.11/linux/osmconvert64
endif
MKGMAP_JAR := $(TOOLS_DIR)/mkgmap-r4924-perf/mkgmap.jar
SPLITTER_JAR := $(TOOLS_DIR)/splitter-r654/splitter.jar
LOCUS_POI_CONVERTER := python3 $(TOOLS_DIR)/poi_converter-0.6.1/poiconverter.py
POLIES_DIR := $(ROOT_DIR)/polies
BUILD_DIR ?= $(ROOT_DIR)/build
INSTALL_DIR ?= $(ROOT_DIR)/install
DOWNLOAD_DIR ?= $(ROOT_DIR)/download
SEA_ZIP := $(DOWNLOAD_DIR)/sea-latest.zip
BOUNDS_ZIP := $(DOWNLOAD_DIR)/bounds-latest.zip
ELEVATIONS_DIR := $(DOWNLOAD_DIR)/osm_elevations
EXTRACT_DIR := $(DOWNLOAD_DIR)/extracts
META := $(EXTRACT_DIR)/meta.osm
# Authoritative OSM land polygons (for LANDSEA, see below) - shared across all
# regions, downloaded once (~880MB). Same dataset/source as the sibling
# taiwan-contour project's tools/sealand-creator.sh.
LAND_POLYGONS_DIR := $(DOWNLOAD_DIR)/land-polygons
LAND_POLYGONS_URL := https://osmdata.openstreetmap.de/download/land-polygons-split-4326.zip
LAND_POLYGONS_SHP := $(LAND_POLYGONS_DIR)/land-polygons-split-4326/land_polygons.shp

ZIP_CMD := 7z a -tzip -mx=6
UNZIP_CMD := unzip -o

ifeq ($(shell uname),Darwin)
JMC_CMD := jmc-0.8/macos/jmc_cli
SED_CMD := gsed
else
JMC_CMD := jmc-0.8/linux/jmc_cli
SED_CMD := sed
endif
