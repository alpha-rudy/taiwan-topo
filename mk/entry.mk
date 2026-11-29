# Entry points: all (one suite), the steps tools/build-suites.sh drives, daily,
# world_suites and cleaning.

# One suite, one target after another. A region's <region>_suites
# (tools/build-suites.sh) overlaps light packaging with the heavy steps.
.PHONY: all
all: $(TARGETS)

# Named steps of a suite, for tools/build-suites.sh: it starts gmapsupp_zip in
# the background once map_hand is built, nsis once map_pc is, and pmtiles once
# pmtiles_prereqs is (what pmtiles reads that the rest of the suite builds too).
.PHONY: map_hand map_pc pmtiles_prereqs
map_hand: $(MAP_HAND)
map_pc: $(MAP_PC)
pmtiles_prereqs: $(REGION_EXTRACT)-sed.osm.pbf $(META) $(if $(HGT),$(DEM_PMTILES)) $(if $(filter mapsforge mapsforge_zip gts_all carto_all locus_map,$(TARGETS)),$(MAPSFORGE))

clean:
	$(LOG_STEP)
	$(call require,SUITE BUILD_DIR INSTALL_DIR)
	-rm -rf $(INSTALL_DIR)-$(SUITE)
	-rm -rf $(BUILD_DIR)-$(SUITE)

.PHONY: distclean-elevations
distclean-elevations:
	$(LOG_STEP)
	$(call require,BUILD_DIR INSTALL_DIR)
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(ELEVATIONS_DIR)

.PHONY: distclean-extracts
distclean-extracts:
	$(LOG_STEP)
	$(call require,BUILD_DIR INSTALL_DIR)
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(EXTRACT_DIR)

.PHONY: distclean
distclean:
	$(LOG_STEP)
	$(call require,BUILD_DIR INSTALL_DIR)
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(DOWNLOAD_DIR)

# Alias for Taiwan suites
.PHONY: suites
suites: taiwan_suites

.PHONY: daily
daily:
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan styles
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan mapsforge_zip poi_zip poi_v2_zip locus_poi_zip
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan_bc_dem gmap nsis
	# Vector tiles (MapLibre). A failed PMTiles build must not hold back the
	# Mapsforge/Garmin release, and must not let install ship last week's
	# .pmtiles either: on failure the output is removed and install skips it.
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan SUITE=taiwan pmtiles || rm -f $(ROOT_DIR)/build-taiwan/*.pmtiles
	$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taiwan INSTALL_DIR=$(INSTALL_DIR) SUITE=taiwan install

.PHONY: world_suites
world_suites: annapurna_suites elbrus_suites fujisan_suites kashmir_suites kumano_suites nikko_oze_suites alps_core_suites alps_western_suites alps_eastern_suites alps_fareast_suites
