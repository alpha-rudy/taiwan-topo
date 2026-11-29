# Entry points: all (one suite), the helpers SUITE_BUILD drives, daily,
# world_suites and cleaning.

# Set PARALLEL_PMTILES=0 to disable running pmtiles in parallel with the rest
# of the suite's low-memory targets (poi, locus_poi, styles, packaging).
PARALLEL_PMTILES ?= 1
HAS_PMTILES := $(if $(filter pmtiles,$(TARGETS)),1,)

.PHONY: all all_pmtiles_prereqs all_no_pmtiles
all_pmtiles_prereqs: $(REGION_EXTRACT)-sed.osm.pbf $(META) $(if $(HGT),$(DEM_PMTILES)) $(if $(filter mapsforge mapsforge_zip gts_all carto_all locus_map,$(TARGETS)),$(MAPSFORGE))
all_no_pmtiles: $(filter-out pmtiles,$(TARGETS))

ifeq ($(and $(filter 1,$(PARALLEL_PMTILES)),$(HAS_PMTILES)),1)
all: all_pmtiles_prereqs
	@set -e; \
	kill_tree() { local pid="$$1" children child; children="$$(pgrep -P "$$pid" 2>/dev/null || true)"; kill "$$pid" 2>/dev/null || true; for child in $$children; do kill_tree "$$child"; done; }; \
	pm_pid=""; \
	trap '[ -n "$$pm_pid" ] && { kill_tree "$$pm_pid"; wait "$$pm_pid" 2>/dev/null || true; }' EXIT; \
	$(MAKE) --no-print-directory pmtiles & \
	pm_pid=$$!; \
	$(MAKE) --no-print-directory all_no_pmtiles; \
	wait "$$pm_pid"; \
	trap - EXIT
else
all: $(TARGETS)
endif

# Helper targets used by SUITE_BUILD (mk/suite.mk) to overlap single-threaded,
# low-memory packaging (gmapsupp + zip ~1.4 GiB, NSIS ~750 MiB) with subsequent
# MAP_BUILD targets while keeping heavy mkgmap tile compilations serialized.
.PHONY: map_hand all_no_nsis all_no_gmapsupp all_no_bg print_has_nsis print_has_gmapsupp_zip
map_hand: $(MAP_HAND)
all_no_nsis: $(filter-out nsis,$(TARGETS)) $(if $(filter nsis,$(TARGETS)),$(MAP_PC))
all_no_gmapsupp: $(filter-out gmapsupp_zip,$(TARGETS))
all_no_bg: $(filter-out nsis gmapsupp_zip,$(TARGETS)) $(if $(filter nsis,$(TARGETS)),$(MAP_PC))
print_has_nsis:
	@echo $(if $(filter nsis,$(TARGETS)),yes,no)
print_has_gmapsupp_zip:
	@echo $(if $(filter gmapsupp_zip,$(TARGETS)),yes,no)

clean:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(SUITE)" ]
	[ -n "$(BUILD_DIR)" ]
	[ -n "$(INSTALL_DIR)" ]
	-rm -rf $(INSTALL_DIR)-$(SUITE)
	-rm -rf $(BUILD_DIR)-$(SUITE)

.PHONY: distclean-elevations
distclean-elevations:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(ELEVATIONS_DIR)

.PHONY: distclean-extracts
distclean-extracts:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -rf $(INSTALL_DIR)*
	-rm -rf $(BUILD_DIR)*
	-rm -rf $(EXTRACT_DIR)

.PHONY: distclean
distclean:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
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
