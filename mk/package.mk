# The zips and app packages built from the maps, POIs, styles and HGT.

#==============================================================================
# ZIP Package Macros
#==============================================================================
# ZIP_PACKAGE: Generic macro for creating ZIP archives from build artifacts
#
# Parameters:
# $1 = target name (e.g., poi_zip)
# $2 = zip file path (e.g., $(POI_ZIP))
# $3 = dependencies (e.g., $(POI))
# $4 = files to zip - space-separated basenames (e.g., $(POI) or $(MAPSFORGE) $(POI))
#
define ZIP_PACKAGE
.PHONY: $1
$1: $2
$2: $3
	$$(LOG_STEP)
	[ -d "$$(BUILD_DIR)" ]
	-rm -rf $$@
	set -e; cd $$(BUILD_DIR) && $$(ZIP_CMD) $$@ $(foreach f,$4,$$(shell basename $f))
endef

#==============================================================================
# ZIP Package Target Instantiations
#==============================================================================
# Using the ZIP_PACKAGE macro to create ZIP archive targets.
# Parameters: target_name, zip_file, dependencies, files_to_zip

# gmapsupp_zip: ZIP archive of gmapsupp.img for handheld devices
$(eval $(call ZIP_PACKAGE,gmapsupp_zip,$(GMAPSUPP_ZIP),$(GMAPSUPP),$(GMAPSUPP)))

# mapsforge_zip: ZIP of mapsforge map and POI database
$(eval $(call ZIP_PACKAGE,mapsforge_zip,$(MAPSFORGE_ZIP),$(MAPSFORGE) $(POI),$(MAPSFORGE) $(POI)))

# poi_zip: ZIP of POI database only (reuses pre-compressed stream from mapsforge_zip when fresh)
.PHONY: poi_zip
poi_zip: $(POI_ZIP)
$(POI_ZIP): $(POI) $(TOOLS_DIR)/zip-pack.py
	$(LOG_STEP)
	[ -d "$(BUILD_DIR)" ]
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--reuse-file "$(POI)" "$(notdir $(POI))" "$(MAPSFORGE_ZIP)" "$(notdir $(POI))"

# locus_poi_zip: ZIP of Locus-format POI database
$(eval $(call ZIP_PACKAGE,locus_poi_zip,$(LOCUS_POI_ZIP),$(LOCUS_POI),$(LOCUS_POI)))

# poi_v2_zip: Special handling - swaps POI_V2 into POI filename before zipping
# This target has unique logic that doesn't fit the standard macro
.PHONY: poi_v2_zip
poi_v2_zip: $(POI_V2_ZIP)
$(POI_V2_ZIP): $(POI_V2) $(POI)
	$(LOG_STEP)
	[ -d "$(BUILD_DIR)" ]
	[ -f "$(POI)" ]
	[ -f "$(POI_V2)" ]
	-rm -rf $@
	set -e; \
	stage=$(BUILD_DIR)/.poi_v2_zip_stage.$$$$; \
	trap 'rm -rf "$$stage"' EXIT; \
	mkdir -p "$$stage"; \
	ln -f $(POI_V2) "$$stage/$(notdir $(POI))" 2>/dev/null || cp $(POI_V2) "$$stage/$(notdir $(POI))"; \
	cd "$$stage" && $(ZIP_CMD) $@ $(notdir $(POI))

# gts_all and locus_map are named after NAME_MAPSFORGE, which Garmin-only suites
# do not set, so both require it. zip-pack.py writes the zip itself, with no
# staging directory: remove only the zip, never $(GTS_ALL), which is
# $(BUILD_DIR)/ itself when NAME_MAPSFORGE is empty.
.PHONY: gts_all
gts_all: $(GTS_ALL).zip
$(GTS_ALL).zip: $(MAPSFORGE) $(POI) $(GTS_STYLE) $(HGT) $(TOOLS_DIR)/zip-pack.py
	$(LOG_STEP)
	$(call require,NAME_MAPSFORGE)
	rm -f $@
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--copy-zip "$(HGT)" "hgt/" "*" \
		--dir "map/" \
		--reuse-file "$(MAPSFORGE)" "map/$(notdir $(MAPSFORGE))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI)" "map/$(notdir $(POI))" "$(MAPSFORGE_ZIP)" "$(notdir $(POI))" \
		--copy-zip "$(GTS_STYLE)" "mapthemes/" "*"

.PHONY: carto_all
carto_all: $(CARTO_PKGS) $(CARTO_THEME_PKGS)
$(CARTO_PKGS) &: $(MAPSFORGE) $(POI_V2) $(POI) $(HS_STYLE) $(HGT) $(TOOLS_DIR)/zip-pack.py \
		$(wildcard $(ROOT_DIR)/auto-install/carto/$(REGION)/*.json)
	$(LOG_STEP)
	$(call require,NAME_CARTO REGION)
	set -e; \
	carto_dir="$(ROOT_DIR)/auto-install/carto/$(REGION)"; \
	c_map="$(BUILD_DIR)/$(NAME_CARTO)_map.cpkg"; \
	c_style="$(BUILD_DIR)/$(NAME_CARTO)_style.cpkg"; \
	c_dem="$(BUILD_DIR)/$(NAME_CARTO)_dem.cpkg"; \
	c_upgrade="$(BUILD_DIR)/$(NAME_CARTO)_upgrade.cpkg"; \
	c_all="$(BUILD_DIR)/$(NAME_CARTO)_all.cpkg"; \
	rm -f "$$c_map" "$$c_style" "$$c_dem" "$$c_upgrade" "$$c_all"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_map" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$(POI_V2_ZIP)" "$(notdir $(POI))" \
		--file "$$carto_dir/map.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_style" \
		--file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" \
		--file "$$carto_dir/style.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_dem" \
		--copy-zip "$(HGT)" "" "*.hgt" \
		--file "$$carto_dir/dem.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_upgrade" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$$c_map" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$$c_map" "$(notdir $(POI))" \
		--reuse-file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" "$$c_style" "$(notdir $(HS_STYLE))" \
		--file "$$carto_dir/upgrade.json" "mapdetails.json"; \
	python3 $(TOOLS_DIR)/zip-pack.py "$$c_all" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE))" "$$c_upgrade" "$(notdir $(MAPSFORGE))" \
		--reuse-file "$(POI_V2)" "$(notdir $(POI))" "$$c_upgrade" "$(notdir $(POI))" \
		--reuse-file "$(HS_STYLE)" "$(notdir $(HS_STYLE))" "$$c_upgrade" "$(notdir $(HS_STYLE))" \
		--copy-zip "$$c_dem" "" "*.hgt" \
		--file "$$carto_dir/all.json" "mapdetails.json"

# $(call CARTO_THEME,<theme>,<its style zip>): the theme's own Cartograph package
define CARTO_THEME
$$(BUILD_DIR)/$$(NAME_CARTO)_$1_style.cpkg: $2 $$(ROOT_DIR)/auto-install/carto/$$(REGION)/$1_style.json $$(TOOLS_DIR)/zip-pack.py
	$$(LOG_STEP)
	$$(call require,NAME_CARTO REGION)
	python3 $$(TOOLS_DIR)/zip-pack.py $$@ \
		--file "$2" "$(notdir $2)" \
		--file "$$(ROOT_DIR)/auto-install/carto/$$(REGION)/$1_style.json" "mapdetails.json"
endef
$(eval $(call CARTO_THEME,paper,$(PAPER_STYLE)))
$(eval $(call CARTO_THEME,ranger,$(RANGER_STYLE)))

.PHONY: locus_map
locus_map: $(LOCUS_MAP).zip
$(LOCUS_MAP).zip: $(MAPSFORGE) $(LOCUS_POI) $(TOOLS_DIR)/zip-pack.py
	$(LOG_STEP)
	$(call require,NAME_MAPSFORGE)
	@rm -f $@
	python3 $(TOOLS_DIR)/zip-pack.py $@ \
		--reuse-file "$(LOCUS_POI)" "$(notdir $(LOCUS_POI:%.db=%.osm.db))" "$(LOCUS_POI_ZIP)" "$(notdir $(LOCUS_POI))" \
		--reuse-file "$(MAPSFORGE)" "$(notdir $(MAPSFORGE:%.map=%.osm.map))" "$(MAPSFORGE_ZIP)" "$(notdir $(MAPSFORGE))"
