# The OSM pipeline every product starts from:
#   <extract>.o5m -> <extract>_extra.osm.pbf (cleaned, + precompiled layers)
#   -> latest-<REGION>.osm.pbf (clipped) -> _name.osm.pbf (names completed)
#   -> -sed.osm.pbf (tags processed); plus meta.osm with the version.
# Garmin reads _name.osm.pbf; Mapsforge, POI and PMTiles read -sed.osm.pbf.

# $(OSMCONVERT_CLEAN) must run BEFORE any osmium-append.sh call: the appends
# renumber their payload just above the largest id present, so any dangling ref
# left in the extract would be silently re-bound to appended data.
$(EXTRACT)_extra.osm.pbf: $(EXTRACT).o5m $(ADS_OSM)
	date +'DS: %H:%M:%S $(shell basename $@)'
ifeq ($(EXTRACT_FILE),taiwan-latest)
	set -euo pipefail; \
	clean_o5m=$(EXTRACT)_extra.$$$$.clean.o5m; \
	trap 'rm -f "$$clean_o5m"' EXIT; \
	$(OSMCONVERT_CMD) \
		$< \
		$(OSMCONVERT_CLEAN) \
		--out-o5m \
		-o="$$clean_o5m"; \
	OSMCONVERT_CMD=$(OSMCONVERT_CMD) bash $(TOOLS_DIR)/osmium-append.sh -o $@ "$$clean_o5m" \
		$(ADS_OSM) adshelter \
		$(ROOT_DIR)/precompiled/TFRI_Taiwan_GiantTree-ren.osm gianttree
else
	set -euo pipefail; \
	$(OSMCONVERT_CMD) \
		$< \
		$(OSMCONVERT_CLEAN) \
		--modify-tags="natural=peak man_made=summit_board" \
		--out-o5m \
		| osmium cat -F o5m -O -o $@ -
endif

$(REGION_EXTRACT).osm.pbf: $(EXTRACT)_extra.osm.pbf
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	set -euo pipefail; \
	region_pbf=$(REGION_EXTRACT).$$$$.osm.pbf.tmp; \
	trap 'rm -f "$$region_pbf"' EXIT; \
	rm -f "$$region_pbf" $@; \
	$(OSMCONVERT_CMD) \
		--drop-version \
		$(OSMCONVERT_BOUNDING) \
		--out-o5m \
		$< \
		| osmium cat -F o5m -O -f pbf,add_metadata=false -o "$$region_pbf" -; \
	test -s "$$region_pbf" || { echo "ERROR: osmconvert/osmium produced no output ($$region_pbf)" >&2; exit 1; }; \
	mv "$$region_pbf" $@

# Offline Wikidata label cache (per region), used by complete_name.py to enrich
# name:en/name:zh with canonical Wikidata labels. It is a build prerequisite of the
# `named` step: the cache is (re)built whenever the region extract is newer. The
# online prefetch is incremental (only new QIDs are fetched) and resilient (an empty
# cache is produced on network failure, in which case complete_name.py just falls
# back to romanization), so the dependency does not block offline builds.
#
# Kept under download/ (NOT under extracts/ or osm_elevations/) so the expensive label
# data survives `make clean`, `distclean-extracts` and `distclean-elevations`, and is
# only discarded by `make distclean` (which wipes all of download/).
WIKIDATA_DIR := $(DOWNLOAD_DIR)/wikidata
WIKIDATA_CACHE ?= $(WIKIDATA_DIR)/$(REGION)_wikidata.sqlite

.PHONY: wikidata-cache
wikidata-cache: $(WIKIDATA_CACHE)

$(WIKIDATA_CACHE): $(REGION_EXTRACT).osm.pbf osm_scripts/build_wikidata_cache.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	python3 $(ROOT_DIR)/osm_scripts/build_wikidata_cache.py $< "$@"

.PHONY: named
named: $(REGION_EXTRACT)_name.osm.pbf
$(REGION_EXTRACT)_name.osm.pbf: $(REGION_EXTRACT).osm.pbf $(WIKIDATA_CACHE) osm_scripts/complete_name.py $(TOOLS_DIR)/pbf_utils.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	set -e; \
	name_pbf=$(REGION_EXTRACT)_name.$$$$.pbf; \
	trap 'rm -f "$$name_pbf"' EXIT; \
	rm -f "$$name_pbf" $@; \
	READING_LANG=$(READING_LANG) WIKIDATA_CACHE="$(WIKIDATA_CACHE)" python3 $(ROOT_DIR)/osm_scripts/complete_name.py $< "$$name_pbf"; \
	test -s "$$name_pbf" || { echo "ERROR: complete_name.py produced no output ($$name_pbf)" >&2; exit 1; }; \
	mv "$$name_pbf" $@

.PHONY: sed
sed: $(REGION_EXTRACT)-sed.osm.pbf
$(REGION_EXTRACT)-sed.osm.pbf: $(REGION_EXTRACT)_name.osm.pbf osm_scripts/process_osm.sh osm_scripts/process_osm.py $(TOOLS_DIR)/pbf_utils.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	-rm -rf $@
	cd $(EXTRACT_DIR) && \
	  OSMCONVERT_CMD=$(OSMCONVERT_CMD) $(ROOT_DIR)/osm_scripts/process_osm.sh $< $@

# Version stamp: $(META) substitutes VERSION into meta.osm but its only real
# prerequisite (meta/meta.osm) never changes day-to-day, so without this the
# incremental build would keep baking in a stale VERSION once download/extracts
# persists past midnight. The stamp filename embeds VERSION, so it's naturally
# out-of-date exactly once per day; the rm -f prunes yesterday's stamp(s).
VERSION_STAMP := $(EXTRACT_DIR)/.version-$(VERSION)

$(VERSION_STAMP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(dir $@)
	rm -f $(EXTRACT_DIR)/.version-*
	touch $@

.PHONY: meta
meta: $(META)
$(META): meta/meta.osm $(VERSION_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(VERSION)" ]
	mkdir -p $(dir $@)
	-rm -rf $@
	cd $(EXTRACT_DIR) && cat $(ROOT_DIR)/meta/meta.osm | $(SED_CMD) -e "s/__version__/$(VERSION)/g" > $@
