# GPX overlay maps, built by hand (see GPXOverlay.md).

GPX_OSM ?= $(BUILD_DIR)/Happyman-gpx.osm
GPX_BASE = $(basename $(GPX_OSM))
GPX_BASE_EXT = $(notdir $(GPX_OSM))

.PHONY: gpx
gpx: $(GPX_BASE).map
$(GPX_BASE).map: $(GPX_BASE_EXT)
	[ -f $(GPX_BASE_EXT) ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	rm -f $(GPX_BASE)-sed.pbf $(GPX_BASE)-ren.pbf
	python3 osm_scripts/gpx_handler.py $(GPX_BASE_EXT) $(GPX_BASE)-sed.pbf
	osmium renumber \
		-s 1,1,0 \
		$(GPX_BASE)-sed.pbf \
		-Oo $(GPX_BASE)-ren.pbf
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(GPX_BASE)-ren.pbf" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(OSMOSIS_BOUNDING)" \
			"$(MAPWRITER_THREADS)" \
			"zh,en" \
			"osm_scripts/gpx-mapping.xml" \
			"$(VERSION) / (c) GPX: $(notdir $(GPX_BASE))" \
			""


WITH_GPX = $(dir $(GPX_OSM))MOI_OSM_$(basename $(notdir $(GPX_OSM)))

.PHONY: with_gpx
with_gpx: $(WITH_GPX).map
$(WITH_GPX).map: $(MAPSFORGE_PBF) $(TAG_MAPPING) $(GPX_BASE_EXT)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -f $(GPX_BASE_EXT) ]
	[ -n "$(OSMOSIS_BOUNDING)" ]
	mkdir -p $(BUILD_DIR)
	rm -rf $(GPX_BASE)-sed.pbf $(WITH_GPX)-add.pbf
	python3 osm_scripts/gpx_handler.py $(GPX_BASE_EXT) $(GPX_BASE)-sed.pbf
	cp -a $(MAPSFORGE_PBF) $(WITH_GPX)-add.pbf
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh $(WITH_GPX)-add.pbf $(GPX_BASE)-sed.pbf gpx
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(WITH_GPX)-add.pbf" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(if $(MAP_FRAME),,$(OSMOSIS_BOUNDING))" \
			"$(MAPWRITER_THREADS)" \
			"$(MAPSFORGE_NTL)" \
			"$(TAG_MAPPING)" \
			"$(VERSION)  /  (c) Map: Rudy; GPX: $(notdir $(WITH_GPX))" \
			"$(if $(MAP_FRAME),bbox=$(MAP_FRAME_LATLON))" \
		> /dev/null 2> /dev/null


GPX_MAPSFORGE ?= $(BUILD_DIR)/Happyman-wptgpx.map

.PHONY: gpx-2
gpx-2: $(GPX_MAPSFORGE)
$(GPX_MAPSFORGE): $(BUILD_DIR)/track.pbf $(BUILD_DIR)/waypoint.pbf
	[ -n "$(OSMOSIS_BOUNDING)" ]
	rm -f $(BUILD_DIR)/track-sed.pbf $(BUILD_DIR)/waypoint-sed.pbf
	python3 osm_scripts/gpx_handler.py $(BUILD_DIR)/track.pbf $(BUILD_DIR)/track-sed.pbf
	python3 osm_scripts/gpx_handler.py $(BUILD_DIR)/waypoint.pbf $(BUILD_DIR)/waypoint-sed.pbf
	osmium renumber \
		-s 1,1,0 \
		$(BUILD_DIR)/track-sed.pbf \
		-Oo $(@:.map=.pbf)
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh $(@:.map=.pbf) $(BUILD_DIR)/waypoint-sed.pbf gpx
	export JAVACMD_OPTIONS="$(JAVACMD_OPTIONS)" && \
		$(TOOLS_DIR)/mapsforge-build.sh \
			"$(@:.map=.pbf)" \
			"$@" \
			"$(OSMOSIS_CMD)" \
			"$(OSMOSIS_BOUNDING)" \
			"$(MAPWRITER_THREADS)" \
			"zh,en" \
			"osm_scripts/gpx-mapping.xml" \
			"$(VERSION) / (c) Map: Happyman" \
			""
