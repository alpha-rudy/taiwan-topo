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
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	-rm -rf $@
	$(TOOLS_DIR)/gmap-input-build.sh "$(REGION_EXTRACT)_name" "$(if $(ELEVATION_FILE),$(ELEVATION))" "$(OSMCONVERT_CMD)" "$(OSMCONVERT_BOUNDING)" "$(BUILD_DIR)" "$@"

# Generate polygon file from bounding box for splitter
# Only created when BOUNDING_BOX is set (not POLY_FILE)
ifneq (,$(strip $(BOUNDING_BOX)))
$(BBOX_POLY_FILE):
	date +'DS: %H:%M:%S $(shell basename $@)'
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
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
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
	date +'DS: %H:%M:%S $(shell basename $@)'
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
# MAP_BUILD: Parameterized macro for Garmin map generation
# This macro consolidates the near-identical map_hidem, map_lodem, map_nodem_hr,
# map_nodem_lr targets into a single reusable template.
#
# Parameters:
# $1 = target name (e.g., map_hidem)
# $2 = done file variable (e.g., MAP_HIDEM)
# $3 = output directory variable (e.g., MAP_HIDEM_DIR)
# $4 = style directory variable (e.g., HR_STYLE_DIR)
# $5 = style name variable (e.g., HR_STYLE)
# $6 = DEM config file (e.g., gmapdem_camp.cfg, gmapdem.cfg, or empty for no DEM)
# $7 = extra dependencies (e.g., $(GMAPDEM) or empty)
# $8 = optional "handheld" mode (skips global index/TDB/overview rebuilt by gmapsupp)
#
# Set USE_GMAP_TILE_CACHE=0 to disable reusing compiled Garmin .img tiles across
# sibling variants that differ only in TYP / MAPID.
USE_GMAP_TILE_CACHE ?= 1

define MAP_BUILD
.PHONY: $1
$1: $2
$2: $$(TILES) $$(TYP_FILE) $4 $7 $$(BOUNDS_ZIP) $$(SEA_ZIP)
	date +'DS: %H:%M:%S $$(shell basename $$@)'
	[ -n "$$(MAPID)" ]
	rm -rf $3
	mkdir -p $3
	cd $3 && \
		cat $$(TYP_FILE) | $$(SED_CMD) \
			-e "s|ä|a|g" \
			-e "s|é|e|g" \
			-e "s|ß|b|g" \
			-e "s|ü|u|g" \
			-e "s|ö|o|g" \
			-e "s|FID=.*|FID=$$(MAPID)|g" \
			-e "s|CodePage=.*|CodePage=$$(CODE_PAGE)|g" > $$(TYP).txt && \
		java $$(JAVACMD_OPTIONS) -jar $$(MKGMAP_JAR) \
			--code-page=$$(CODE_PAGE) \
			--product-id=1 \
			--family-id=$$(MAPID) \
			$$(TYP).txt && \
		rm -f osmmap.img osmmap.tdb && \
		cp $$(TYP).typ $$(MAPID).TYP
	@set -e; \
	cache_dir="$$(BUILD_DIR)/$$(REGION)/gmap_tile_cache"; \
	cache_key="$$$$(printf '%s\n' "$$(ELEVATION_FILE)" "$$(GMAPDEM)" "$5" "$6" "$$(CODE_PAGE)" "$$(NTL)" "$$(BOUNDING_BOX)" "$$(POLY_FILE)" "$$(LEFT)" "$$(BOTTOM)" "$$(RIGHT)" "$$(TOP)" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-16)"; \
	nodem_key="$$$$(printf '%s\n' "$$(ELEVATION_FILE)" "$5" "$$(CODE_PAGE)" "$$(NTL)" "$$(BOUNDING_BOX)" "$$(POLY_FILE)" "$$(LEFT)" "$$(BOTTOM)" "$$(RIGHT)" "$$(TOP)" | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-16)"; \
	cache_meta="$$$$cache_dir/$$$$cache_key.env"; \
	nodem_meta="$$$$cache_dir/nodem_$$$$nodem_key.env"; \
	cloned=0; \
	if [ "$$(USE_GMAP_TILE_CACHE)" = "1" ] && [ "$8" = "handheld" ] && [ -f "$$$$cache_meta" ]; then \
		src_dir=""; src_mapid=""; src_done=""; src_ovm=""; \
		. "$$$$cache_meta"; \
		if [ -n "$$$$src_dir" ] && [ -d "$$$$src_dir" ] && [ -f "$$$$src_done" ] && [ ! "$$(COMMON_TILES)" -nt "$$$$src_done" ]; then \
			echo "MAP_BUILD ($1): cloning compiled tiles from $$$$src_mapid -> $$(MAPID)"; \
			python3 $$(TOOLS_DIR)/gmap-clone-tiles.py "$$$$src_dir" "$$$$src_mapid" "$3" "$$(MAPID)"; \
			cloned=1; \
		fi; \
	fi; \
	if [ "$$$$cloned" -eq 0 ] && [ "$$(USE_GMAP_TILE_CACHE)" = "1" ] && [ -z "$6" ] && [ -f "$$$$nodem_meta" ]; then \
		src_dir=""; src_mapid=""; src_done=""; src_ovm=""; \
		. "$$$$nodem_meta"; \
		if [ -n "$$$$src_dir" ] && [ -d "$$$$src_dir" ] && [ -f "$$$$src_done" ] && [ ! "$$(COMMON_TILES)" -nt "$$$$src_done" ]; then \
			if [ "$8" = "handheld" ]; then \
				echo "MAP_BUILD ($1): cloning compiled tiles (strip-dem) from $$$$src_mapid -> $$(MAPID)"; \
				python3 $$(TOOLS_DIR)/gmap-clone-tiles.py --strip-dem "$$$$src_dir" "$$$$src_mapid" "$3" "$$(MAPID)"; \
				cloned=1; \
			elif [ "$8" = "pc" ] && [ -n "$$$$src_ovm" ] && [ -d "$$$$src_ovm" ]; then \
				echo "MAP_BUILD ($1): cloning PC tiles (strip-dem + ovm) from $$$$src_mapid -> $$(MAPID)"; \
				python3 $$(TOOLS_DIR)/gmap-clone-tiles.py --strip-dem --ovm-dir "$$$$src_ovm" "$$$$src_dir" "$$$$src_mapid" "$3" "$$(MAPID)"; \
				cd $3 && \
				java $$(JAVACMD_OPTIONS) -jar $$(MKGMAP_JAR) \
					--code-page=$$(CODE_PAGE) \
					--license-file="$$(ROOT_DIR)/docs/license.txt" \
					--index \
					--tdbfile \
					--improve-overview \
					--remove-ovm-work-files \
					--show-profiles=1 \
					--product-id=1 \
					--family-id=$$(MAPID) \
					--family-name="$$(NAME_SHORT)" \
					--series-name="$$(NAME_SHORT)" \
					--description="$$(NAME_LONG)" \
					--overview-mapname="$$(NAME_WORD)" \
					--overview-mapnumber=$$(MAPID)0000 \
					--product-version="$$(VERSION)" \
					$$(MAPID)*.img; \
				cloned=1; \
			fi; \
		fi; \
	fi; \
	if [ "$$$$cloned" -eq 0 ]; then \
		cd $3 && \
			mkdir -p $3/style && \
			cp -a $4 $3/style/$5 && \
			cp $$(ROOT_DIR)/styles/style-translations $3/ && \
			cat $$(ROOT_DIR)/mkgmaps/mkgmap.cfg | $$(SED_CMD) \
				-e "s|__root_dir__|$$(ROOT_DIR)|g" \
				-e "s|__map_dir__|$3|g" \
				-e "s|__version__|$$(VERSION)|g" \
				-e "s|__style__|$5|g" \
				-e "s|__name_tag_list__|$$(NTL)|g" \
				-e "s|__code_page__|$$(CODE_PAGE)|g" \
				-e "s|__name_long__|$$(NAME_LONG)|g" \
				-e "s|__name_short__|$$(NAME_SHORT)|g" \
				-e "s|__name_word__|$$(NAME_WORD)|g" \
				-e "s|__mapid__|$$(MAPID)|g" > mkgmap.cfg && \
			$(if $(filter handheld,$8),$$(SED_CMD) -e '/^index$$$$/d' -e '/^tdbfile$$$$/d' -e '/^improve-overview$$$$/d' -e '/^overview-mapname=/d' -e '/^overview-mapnumber=/d' -e '/^remove-ovm-work-files$$$$/d' -i mkgmap.cfg &&) \
			$(if $(and $(filter pc,$8),$6),if [ "$$(USE_GMAP_TILE_CACHE)" = "1" ]; then $$(SED_CMD) -e '/^remove-ovm-work-files$$$$/d' -i mkgmap.cfg; fi &&) \
			cat $$(TILES_DIR)/template.args | $$(SED_CMD) \
				-e "s|input-file: \(.*\)|input-file: $$(TILES_DIR)/\\1|g" >> mkgmap.cfg && \
			$(if $6,ln -s $$(GMAPDEM) ./moi-hgt.zip && $$(SED_CMD) "/__dem_section__/ r $$(ROOT_DIR)/mkgmaps/$6" -i mkgmap.cfg &&) \
			java $$(JAVACMD_OPTIONS) -jar $$(MKGMAP_JAR) \
				--code-page=$$(CODE_PAGE) \
				--max-jobs=$$(MKGMAP_JOBS) \
				-c mkgmap.cfg \
				--check-styles; \
		if [ "$$(USE_GMAP_TILE_CACHE)" = "1" ]; then \
			mkdir -p "$$$$cache_dir"; \
			ovm_store=""; \
			if [ "$8" = "pc" ] && [ -n "$6" ]; then \
				ovm_store="$$$$cache_dir/ovm_$$$$nodem_key"; \
				rm -rf "$$$$ovm_store" && mkdir -p "$$$$ovm_store"; \
				mv $3/ovm_$$(MAPID)*.img "$$$$ovm_store/" 2>/dev/null || true; \
			fi; \
			printf 'src_dir=%q\nsrc_mapid=%q\nsrc_done=%q\nsrc_ovm=%q\n' "$3" "$$(MAPID)" "$2" "$$$$ovm_store" > "$$$$cache_meta.tmp"; \
			mv "$$$$cache_meta.tmp" "$$$$cache_meta"; \
			if [ -n "$6" ]; then \
				cp "$$$$cache_meta" "$$$$nodem_meta.tmp"; \
				mv "$$$$nodem_meta.tmp" "$$$$nodem_meta"; \
			fi; \
		fi; \
	fi
	touch $2
endef

#==============================================================================
# Map Build Target Instantiations
#==============================================================================
# Using the MAP_BUILD macro to create map generation targets.
# Parameters: target_name, done_file, output_dir, style_dir, style_name, dem_config, extra_deps

# map_hidem: High-resolution map with DEM (camping config)
$(eval $(call MAP_BUILD,map_hidem,$(MAP_HIDEM),$(MAP_HIDEM_DIR),$(HR_STYLE_DIR),$(HR_STYLE),gmapdem_camp.cfg,$(GMAPDEM),pc))

# map_lodem: Low-resolution map with DEM (standard config)
$(eval $(call MAP_BUILD,map_lodem,$(MAP_LODEM),$(MAP_LODEM_DIR),$(LR_STYLE_DIR),$(LR_STYLE),gmapdem.cfg,$(GMAPDEM),handheld))

# map_nodem_hr: High-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_hr,$(MAP_NODEM_HR),$(MAP_NODEM_HR_DIR),$(HR_STYLE_DIR),$(HR_STYLE),,,pc))

# map_nodem_lr: Low-resolution map without DEM
$(eval $(call MAP_BUILD,map_nodem_lr,$(MAP_NODEM_LR),$(MAP_NODEM_LR_DIR),$(LR_STYLE_DIR),$(LR_STYLE),,,handheld))

.PHONY: gmap
gmap: $(GMAP)
$(GMAP): $(MAP_PC)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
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
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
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
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(MAPID)" ]
	-rm -rf $@
	mkdir -p $(BUILD_DIR)
	$(TOOLS_DIR)/nsis-build.sh "$(MAP_PC_DIR)" "$(MAPID)" "$(NAME_WORD)" "$(VERSION)" "$(MAPID_LO_HEX)" "$(MAPID_HI_HEX)" "$(ROOT_DIR)" "$@"
