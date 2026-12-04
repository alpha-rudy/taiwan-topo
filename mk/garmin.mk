# Garmin maps: splitter tiles, mkgmap (MAP_BUILD), gmap, gmapsupp, NSIS.
#
# MAPID scheme:
# base (0x2000) + region x lang x style
# where, ...
# - 1st hex, dem -> moi(1), srtm(2)
# - 2nd hex, region -> taiwan(0), taipei(1), kyushu(2), Beibeiji(3), Yushan(4), bbox(f)
# - 3rd hex, lang -> en(0), zh(1),
# - 4th hex, style -> jing(0), outdoor(1), odc(2), bw(3), odc_dem(4), bw_dem(5), bc(6), bc_dem(7), exp(8)

# for foreign region:
# - 1st hex, fix -> 0 
# - 1st/2nd hex, dem/lang/style -> aw3d30_na_bc_dem(10), aw3d30_en_bc_dem(20)
# - 3rd/4th hex, region -> kumano(1), annapurna(2), kashmir(3), fujisan(4) 

MAPID_LO_HEX := $(shell printf '%x' $(MAPID) | cut -c3-4)
MAPID_HI_HEX := $(shell printf '%x' $(MAPID) | cut -c1-2)
DUMMYID = 9999

COMMON_TILES_DIR := $(BUILD_DIR)/$(REGION)/tiles
TILES_DIR := $(BUILD_DIR)/$(REGION)/tiles-$(MAPID)
MAP_DIR := $(BUILD_DIR)/$(REGION)/$(NAME_WORD)
MAP_HIDEM_DIR := $(MAP_DIR)_hidem
MAP_LODEM_DIR := $(MAP_DIR)_lodem
MAP_NODEM_HR_DIR := $(MAP_DIR)_nodemhr
MAP_NODEM_LR_DIR := $(MAP_DIR)_nodemlr
MAP_HIDEM := $(MAP_HIDEM_DIR)/.MAP_HIDEM.done
MAP_LODEM := $(MAP_LODEM_DIR)/.MAP_LOWDEM.done
MAP_NODEM_HR := $(MAP_NODEM_HR_DIR)/.MAP_NODEM_HR.done
MAP_NODEM_LR := $(MAP_NODEM_LR_DIR)/.MAP_NODEM_LR.done
ifeq ($(GMAPDEM),)
MAP_PC_DIR := $(MAP_NODEM_HR_DIR)
MAP_HAND_DIR := $(MAP_NODEM_LR_DIR)
MAP_PC := $(MAP_NODEM_HR)
MAP_HAND := $(MAP_NODEM_LR)
else
MAP_PC_DIR := $(MAP_HIDEM_DIR)
MAP_HAND_DIR := $(MAP_LODEM_DIR)
MAP_PC := $(MAP_HIDEM)
MAP_HAND := $(MAP_LODEM)
endif

# The HGT files of GMAPDEM, unzipped: mkgmap memory-maps the .hgt files of a
# directory, but reads those in a zip into its heap.
ifneq ($(GMAPDEM),)
GMAPDEM_DIR := $(BUILD_DIR)/$(REGION)/$(basename $(notdir $(GMAPDEM)))
GMAPDEM_UNZIPPED := $(GMAPDEM_DIR)/.unzipped
$(GMAPDEM_UNZIPPED): $(GMAPDEM)
	$(LOG_STEP)
	rm -rf $(GMAPDEM_DIR)
	mkdir -p $(GMAPDEM_DIR)
	unzip -q $< -d $(GMAPDEM_DIR)
	touch $@
endif

COMMON_TILES := $(COMMON_TILES_DIR)/.COMMON_TILES.done
TILES := $(TILES_DIR)/.TILES.done
GMAP_INPUT := $(BUILD_DIR)/$(REGION).o5m
TYP_FILE := $(ROOT_DIR)/TYPs/$(TYP).txt
HR_STYLE_DIR := $(ROOT_DIR)/styles/$(HR_STYLE)
LR_STYLE_DIR := $(ROOT_DIR)/styles/$(LR_STYLE)

ifeq ($(MAP_LANG),en)
NTL := name:en,name:zh,name:zh_pinyin,name
else
NTL := name:zh,name:en,name
endif

$(GMAP_INPUT): $(REGION_EXTRACT)_name.osm.pbf $(if $(ELEVATION_FILE),$(ELEVATION))
	$(LOG_STEP)
	$(call require,REGION)
	-rm -rf $@
	$(TOOLS_DIR)/gmap-input-build.sh "$(REGION_EXTRACT)_name" "$(if $(ELEVATION_FILE),$(ELEVATION))" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$(BUILD_DIR)" "$@"

# Generate polygon file from bounding box for splitter
# Only created when BOUNDING_BOX is set (not POLY_FILE)
ifneq (,$(strip $(BOUNDING_BOX)))
$(BBOX_POLY_FILE):
	$(LOG_STEP)
	mkdir -p $(dir $@)
	@echo "$(REGION)_bbox" > $@
	@echo "1" >> $@
	@echo "   $(LEFT)   $(BOTTOM)" >> $@
	@echo "   $(RIGHT)   $(BOTTOM)" >> $@
	@echo "   $(RIGHT)   $(TOP)" >> $@
	@echo "   $(LEFT)   $(TOP)" >> $@
	@echo "   $(LEFT)   $(BOTTOM)" >> $@
	@echo "END" >> $@
	@echo "END" >> $@
endif

# splitter's default --search-limit is 200000; 500000 (2.5x) reliably finds a
# "nice" tile layout across Taiwan and overseas regions in ~1-1.5s, whereas
# 1000000000 spends ~98s backtracking on Taiwan without improving the split.
SPLITTER_SEARCH_LIMIT ?= 500000

$(COMMON_TILES): $(GMAP_INPUT) $(SEA_ZIP) $(if $(BOUNDING_BOX),$(BBOX_POLY_FILE))
	$(LOG_STEP)
	$(call require,MAPID)
	rm -rf $(COMMON_TILES_DIR)
	mkdir -p $(COMMON_TILES_DIR)
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && cd $(COMMON_TILES_DIR) && \
		java $(JAVACMD_OPTIONS) -jar $(SPLITTER_JAR) \
			--max-threads=$(SPLITTER_THREADS) \
			--no-trim \
			--precomp-sea=$(SEA_ZIP) \
			--keep-complete=true \
			$(SPLITTER_BOUNDING) \
			--mapid=$(DUMMYID)0001 \
			--max-areas=4096 \
			--max-nodes=800000 \
			--search-limit=$(SPLITTER_SEARCH_LIMIT) \
			--output=o5m \
			--output-dir=$(COMMON_TILES_DIR) \
			$(GMAP_INPUT)
	touch $@

$(TILES): $(COMMON_TILES)
	$(LOG_STEP)
	rm -rf $(TILES_DIR)
	mkdir -p $(TILES_DIR)
	cd $(TILES_DIR) && \
		for p in $(COMMON_TILES_DIR)/*.o5m; do \
			ln -s $$p $$(basename $$p | $(SED_CMD) -e 's/^$(DUMMYID)/$(MAPID)/'); \
		done && \
		cat $(COMMON_TILES_DIR)/template.args | $(SED_CMD) \
			-e 's/mapname: $(DUMMYID)/mapname: $(MAPID)/' \
			-e 's/input-file: $(DUMMYID)/input-file: $(MAPID)/' \
			> template.args
	touch $@

#==============================================================================
# Map Build Macros
#==============================================================================
# MAP_BUILD: one Garmin map directory, compiled by tools/gmap-build.sh (which
# also reuses a sibling suite's compiled tiles; see the script).
#
# Parameters:
# $1 = target name (e.g., map_hidem)
# $2 = done file (e.g., $(MAP_HIDEM))
# $3 = output directory (e.g., $(MAP_HIDEM_DIR))
# $4 = style directory (e.g., $(HR_STYLE_DIR)); the map depends on every file
#      in it (style_files in mk/helpers.mk)
# $5 = style name (e.g., $(HR_STYLE))
# $6 = DEM config file (gmapdem_camp.cfg, gmapdem.cfg, or empty for no DEM)
# $7 = extra dependencies (e.g., $(GMAPDEM_UNZIPPED) or empty)
# $8 = pc (index, TDB and overview, for gmap / NSIS) or handheld (tiles only,
#      for gmapsupp)
#
# Set USE_GMAP_TILE_CACHE=0 to disable reusing compiled Garmin .img tiles across
# sibling variants that differ only in TYP / MAPID.
USE_GMAP_TILE_CACHE ?= 1

# What tools/gmap-build.sh reads from the environment
GMAP_BUILD_ENV = \
	ROOT_DIR="$(ROOT_DIR)" TOOLS_DIR="$(TOOLS_DIR)" SED_CMD="$(SED_CMD)" \
	JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" MKGMAP_JAR="$(MKGMAP_JAR)" MKGMAP_JOBS="$(MKGMAP_JOBS)" \
	TYP="$(TYP)" TYP_FILE="$(TYP_FILE)" MAPID="$(MAPID)" CODE_PAGE="$(CODE_PAGE)" NTL="$(NTL)" \
	NAME_SHORT="$(NAME_SHORT)" NAME_LONG="$(NAME_LONG)" NAME_WORD="$(NAME_WORD)" VERSION="$(VERSION)" \
	TILES_DIR="$(TILES_DIR)" COMMON_TILES="$(COMMON_TILES)" GMAPDEM_DIR="$(GMAPDEM_DIR)" \
	USE_GMAP_TILE_CACHE="$(USE_GMAP_TILE_CACHE)" GMAP_TILE_CACHE_DIR="$(BUILD_DIR)/$(REGION)/gmap_tile_cache" \
	ELEVATION_FILE="$(ELEVATION_FILE)" BOUNDING_BOX="$(BOUNDING_BOX)" POLY_FILE="$(POLY_FILE)" \
	LEFT="$(LEFT)" BOTTOM="$(BOTTOM)" RIGHT="$(RIGHT)" TOP="$(TOP)"

define MAP_BUILD
.PHONY: $1
$1: $2
$2: $$(TILES) $$(TYP_FILE) $4 $(call style_files,$(patsubst $(ROOT_DIR)/%,%,$4)) $7 $$(BOUNDS_ZIP) $$(SEA_ZIP) $$(TOOLS_DIR)/gmap-build.sh
	$$(LOG_STEP)
	$$(call require,MAPID)
	$$(GMAP_BUILD_ENV) $$(TOOLS_DIR)/gmap-build.sh $1 $8 "$3" "$2" "$4" "$5" "$6"
	touch $2
endef

#==============================================================================
# Map Build Target Instantiations
#==============================================================================
# Using the MAP_BUILD macro to create map generation targets.
# Parameters: target_name, done_file, output_dir, style_dir, style_name, dem_config, extra_deps

# map_hidem: High-resolution map with DEM (camping config)
$(eval $(call MAP_BUILD,map_hidem,$(MAP_HIDEM),$(MAP_HIDEM_DIR),$(HR_STYLE_DIR),$(HR_STYLE),gmapdem_camp.cfg,$(GMAPDEM_UNZIPPED),pc))

# map_lodem: Low-resolution map with DEM (standard config)
$(eval $(call MAP_BUILD,map_lodem,$(MAP_LODEM),$(MAP_LODEM_DIR),$(LR_STYLE_DIR),$(LR_STYLE),gmapdem.cfg,$(GMAPDEM_UNZIPPED),handheld))

# map_nodem_hr: High-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_hr,$(MAP_NODEM_HR),$(MAP_NODEM_HR_DIR),$(HR_STYLE_DIR),$(HR_STYLE),,,pc))

# map_nodem_lr: Low-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_lr,$(MAP_NODEM_LR),$(MAP_NODEM_LR_DIR),$(LR_STYLE_DIR),$(LR_STYLE),,,handheld))

.PHONY: gmap
gmap: $(GMAP)
$(GMAP): $(MAP_PC)
	$(LOG_STEP)
	$(call require,MAPID)
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	cd $(MAP_PC_DIR) && \
		rm -rf $@ "OSM map.gmap" && \
		rm -f osmmap.img osmmap.tdb && \
		cat $(ROOT_DIR)/mkgmaps/jmc_cli.cfg | $(SED_CMD) \
			-e "s|__map_dir__|$(MAP_PC_DIR)|g" \
			-e "s|__name_word__|$(NAME_WORD)|g" \
			-e "s|__mapid__|$(MAPID)|g" > jmc_cli.cfg && \
		$(TOOLS_DIR)/$(JMC_CMD) -v -config="$(MAP_PC_DIR)/jmc_cli.cfg"
	-cd $(MAP_PC_DIR) && [ -d "$(NAME_SHORT).gmap" ] && mv "$(NAME_SHORT).gmap" "$(NAME_WORD).gmap"
	cd $(MAP_PC_DIR) && \
		$(ZIP_CMD) $@ "$(NAME_WORD).gmap"

.PHONY: gmapsupp
gmapsupp: $(GMAPSUPP)
$(GMAPSUPP): $(MAP_HAND)
	$(LOG_STEP)
	$(call require,MAPID)
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	cd $(MAP_HAND_DIR) && \
		java $(GMAPSUPP_JAVACMD_OPTIONS) -jar $(MKGMAP_JAR) \
			--code-page=$(CODE_PAGE) \
			--license-file=$(ROOT_DIR)/docs/license.txt \
			--index \
			--gmapsupp \
			--product-id=1 \
			--family-id=$(MAPID) \
			--series-name="$(NAME_WORD)" \
			--family-name="$(NAME_SHORT)" \
			--description="$(NAME_LONG)" \
			--overview-mapnumber=$(MAPID)0000 \
			--product-version=$(VERSION) \
			$(MAPID)*.img $(MAPID).TYP
	mv $(MAP_HAND_DIR)/gmapsupp.img $@

.PHONY: nsis
nsis: $(NSIS)
$(NSIS): $(MAP_PC)
	$(LOG_STEP)
	$(call require,MAPID)
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	$(TOOLS_DIR)/nsis-build.sh "$(MAP_PC_DIR)" "$(MAPID)" "$(NAME_WORD)" "$(VERSION)" "$(MAPID_LO_HEX)" "$(MAPID_HI_HEX)" "$(ROOT_DIR)" "$@"
