# POI databases: Mapsforge POI v3 (shared by sibling suites) and v2, Locus.

POI_V2_MAPPING := $(ROOT_DIR)/osm_scripts/poi-mapping-v2.xml
POI_MAPPING := $(ROOT_DIR)/osm_scripts/poi-mapping-v2.xml
ADDR_MAPPING := $(ROOT_DIR)/osm_scripts/poi-addr-mapping.xml

.PHONY: poi_extract
poi_extract: $(POI_EXTRACT).osm.pbf
$(POI_EXTRACT).osm.pbf: $(REGION_EXTRACT)-sed.osm.pbf
	$(LOG_STEP)
	$(call require,REGION OSMIUM_BOUNDING)
	mkdir -p $(dir $@)
	-rm -rf $@
	osmium extract $(OSMIUM_BOUNDING) --strategy=smart \
		$< -o $@ --overwrite

#==============================================================================
# POI Build Macros
#==============================================================================
# POI_BUILD: Parameterized macro for POI database generation using osmosis poi-writer
#
# Parameters:
# $1 = target name (e.g., poi)
# $2 = output file (e.g., $(POI))
# $3 = input file (e.g., $(POI_EXTRACT).osm.pbf)
# $4 = dependencies (e.g., $(POI_EXTRACT).osm.pbf $(POI_MAPPING))
# $5 = mapping file (e.g., $(POI_MAPPING))
# $6 = osmosis command (e.g., $(OSMOSIS_CMD) or $(OSMOSIS_POI_V2_CMD)); the heap
#      goes in JAVACMD_OPTIONS for the 0.48 launcher and in JAVA_OPTS for the
#      0.49.2 one
# $7 = extra read options (e.g., $(OSMOSIS_BOUNDING) or empty)
# $8 = java environment prefix (e.g., empty or JAVA_HOME=... PATH=...)
# $9 = geo-tags mode ("true" or "false"; default "true")
# $(10) = with geo-tags "false", the file poi-geotag.py reads the boundaries
#      from (default: $3); an error with geo-tags "true", where the writer
#      reads them from $3
#
define POI_BUILD
$(if $(10),$(if $(filter false,$9),,$(error POI_BUILD $1: a geotag input needs geo-tags "false")))
.PHONY: $1
$1: $2
$2: $4
	$$(LOG_STEP)
	mkdir -p $$(BUILD_DIR)
	@set -e; \
	poi_tmp="$$@.$$$$$$$$.tmp"; \
	trap 'rm -f "$$$$poi_tmp"' EXIT; \
	rm -rf "$$@" "$$$$poi_tmp"; \
	export JAVACMD_OPTIONS="-server -Xmx8G"; \
	export JAVA_OPTS="$$$$JAVACMD_OPTIONS $$$${JAVA_OPTS:-}"; \
	$8 sh $6 \
		--read-pbf-fast workers=$$(MAPWRITER_THREADS) file="$3" \
		$7 \
		--poi-writer \
			all-tags=true \
			geo-tags=$(if $9,$9,true) \
			names=false \
			ways=true \
			tag-conf-file="$5" \
			comment="$$(VERSION)  /  (c) Map data: OSM contributors" \
			file="$$$$poi_tmp"; \
	$(if $(filter false,$9),python3 $$(TOOLS_DIR)/poi-geotag.py "$(if $(10),$(10),$3)" "$$$$poi_tmp" && )mv "$$$$poi_tmp" "$$@"; \
	trap - EXIT
endef

#==============================================================================
# POI Build Target Instantiations
#==============================================================================
# Using the POI_BUILD macro to create POI database targets.
# Parameters: target, output, input, deps, mapping, osmosis_cmd, extra_opts, java_env,
# geo_tags, geotag_input (see POI_BUILD above)

# poi: Standard POI v3 database (fast parallel geo-tagging via poi-geotag.py).
# Built under a region+mapping+bounding shared filename so sibling suites in the
# same BUILD_DIR (e.g. taiwan and taiwan_lite) reuse the identical .poi file.
POI_SHARED_HASH := $(call hash,"$(POI_MAPPING)" "$(OSMIUM_BOUNDING)")
POI_SHARED := $(BUILD_DIR)/$(REGION)_poi_$(POI_SHARED_HASH).poi
# The writer's input: only the nodes and ways with a mapping tag, and the nodes
# of those ways. The writer makes POIs of nothing else (with geo-tags=false it
# skips relations), but stores every node it reads in a temporary SQLite table
# to place the ways. On Taiwan: 4.1M of 25.4M nodes, the same .poi but for its
# date, and 144 s -> 90 s for the .poi, this filter included. poi-geotag.py
# still reads the whole extract, for the boundaries.
POI_WRITER_INPUT := $(basename $(POI_SHARED)).osm.pbf
$(POI_WRITER_INPUT): $(POI_EXTRACT).osm.pbf $(POI_MAPPING) $(TOOLS_DIR)/poi-filter-expressions.py
	$(LOG_STEP)
	set -euo pipefail; \
	tmp=$@.$$$$.tmp; \
	trap 'rm -f "$$tmp" "$$tmp.expressions"' EXIT; \
	rm -f "$$tmp" "$$tmp.expressions" $@; \
	python3 $(TOOLS_DIR)/poi-filter-expressions.py $(POI_MAPPING) $< > "$$tmp.expressions"; \
	osmium tags-filter --expressions="$$tmp.expressions" -f pbf -o "$$tmp" $<; \
	mv "$$tmp" $@
$(eval $(call POI_BUILD,poi_shared,$(POI_SHARED),$(POI_WRITER_INPUT),$(POI_WRITER_INPUT) $(POI_EXTRACT).osm.pbf $(POI_MAPPING) $(TOOLS_DIR)/poi-geotag.py $(TOOLS_DIR)/pbf_utils.py,$(POI_MAPPING),$(OSMOSIS_CMD),,,false,$(POI_EXTRACT).osm.pbf))
.PHONY: poi
poi: $(POI)
$(POI): $(POI_SHARED)
	$(LOG_STEP)
	mkdir -p $(BUILD_DIR)
	ln -f $< $@ 2>/dev/null || cp -f $< $@

# poi_v2: POI v2 database converted losslessly from POI v3 (keeps identical
# data and avoids running legacy Java 8 osmosis-0.48.3 a second time)
ifeq ($(POI_V2_MAPPING),$(POI_MAPPING))
.PHONY: poi_v2
poi_v2: $(POI_V2)
$(POI_V2): $(POI) $(TOOLS_DIR)/poi-v3-to-v2.py
	$(LOG_STEP)
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/poi-v3-to-v2.py "$<" "$@"
else
$(eval $(call POI_BUILD,poi_v2,$(POI_V2),$(POI_EXTRACT).osm.pbf,$(POI_EXTRACT).osm.pbf $(POI_V2_MAPPING),$(POI_V2_MAPPING),$(OSMOSIS_POI_V2_CMD),,JAVA_HOME=$(JAVA8_HOME) PATH=$(JAVA8_HOME)/bin:$$$$PATH))
endif

# addr: Address POI database from sed-processed extract using Java 8 osmosis
$(eval $(call POI_BUILD,addr,$(ADDR),$(REGION_EXTRACT)-sed.osm.pbf,$(REGION_EXTRACT)-sed.osm.pbf $(ADDR_MAPPING),$(ADDR_MAPPING),$(OSMOSIS_POI_V2_CMD),,JAVA_HOME=$(JAVA8_HOME) PATH=$(JAVA8_HOME)/bin:$$$$PATH))

.PHONY: locus_poi
locus_poi: $(LOCUS_POI)
$(LOCUS_POI): $(POI)
	$(LOG_STEP)
	mkdir -p $(BUILD_DIR)
	-rm -rf $@
	$(LOCUS_POI_CONVERTER) -if poi -om create '$<' '$@'
