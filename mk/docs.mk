# Region pages (<suite>_topo.html) and the legend.

RENDER_SIZE_ARGS := --size-dir $(BUILD_DIR) --size-dir $(BUILD_DIR)/dem --size-dir $(ROOT_DIR)/hgt --size-dir $(ROOT_DIR)/build-taiwan

define RENDER_TOPO_PAGES
	if [ -f docs/$(REGION)/region.toml ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--region-config docs/$(REGION)/region.toml \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			--alt-lang-href "$(SUITE)_topo-en.html" \
			--alt-lang-label "English" \
			$(RENDER_SIZE_ARGS); \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--region-config docs/$(REGION)/region.toml \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo-en.html \
			--version "$(VERSION)" \
			--lang en \
			--alt-lang-href "$(SUITE)_topo.html" \
			--alt-lang-label "繁體中文" \
			$(RENDER_SIZE_ARGS); \
	elif [ -f docs/$(REGION)/$(SUITE)_topo.md ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--input docs/$(REGION)/$(SUITE)_topo.md \
			--template docs/template.html \
			--output $(1)/$(SUITE)_topo.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			$$( [ -f docs/$(REGION)/$(SUITE)_topo-en.md ] && echo "--alt-lang-href $(SUITE)_topo-en.html --alt-lang-label English" ) \
			$(RENDER_SIZE_ARGS); \
		if [ -f docs/$(REGION)/$(SUITE)_topo-en.md ]; then \
			python3 $(TOOLS_DIR)/render_topo_html.py \
				--input docs/$(REGION)/$(SUITE)_topo-en.md \
				--template docs/template.html \
				--output $(1)/$(SUITE)_topo-en.html \
				--version "$(VERSION)" \
				--lang en \
				--alt-lang-href "$(SUITE)_topo.html" \
				--alt-lang-label "繁體中文" \
				$(RENDER_SIZE_ARGS); \
		fi; \
	fi
endef

.PHONY: topo.md
topo.md:
	$(LOG_STEP)
	$(call require,BUILD_DIR REGION SUITE VERSION)
	mkdir -p $(BUILD_DIR)
	$(call RENDER_TOPO_PAGES,$(BUILD_DIR))
	cp -a docs/images $(BUILD_DIR)/

.PHONY: legend_samples legend legend_check
legend_samples:
	$(LOG_STEP)
	python3 $(TOOLS_DIR)/capture_legend_samples.py \
		--catalog docs/legend/catalog.toml \
		--style $(PMTILES_STYLE) \
		--res-dir styles/mapsforge_style/moiosm_res \
		--out-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		$(if $(wildcard $(DEM_PMTILES)),--dem $(DEM_PMTILES))

legend:
	$(LOG_STEP)
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/build_legend.py \
		--catalog docs/legend/catalog.toml \
		--theme styles/mapsforge_style/MOI_OSM.xml \
		--res-dir styles/mapsforge_style/moiosm_res \
		--templates-dir docs/legend \
		--samples-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		--out-dir $(BUILD_DIR) \
		--version "$(VERSION)"

legend_check:
	python3 $(TOOLS_DIR)/build_legend.py \
		--catalog docs/legend/catalog.toml \
		--theme styles/mapsforge_style/MOI_OSM.xml \
		--res-dir styles/mapsforge_style/moiosm_res \
		--templates-dir docs/legend \
		--samples-dir $(DOWNLOAD_DIR)/legend_samples \
		$(if $(wildcard $(PMTILES)),--pmtiles $(PMTILES)) \
		--out-dir $(BUILD_DIR) \
		--version "$(VERSION)" \
		--no-pdf --check-coverage

# Taginfo project file: the OSM tags the maps read, listed on
# https://taginfo.openstreetmap.org/projects (taginfo fetches it from GitHub
# daily). Regenerated whenever the tag mapping or the generator changes; it
# lands in the work tree, and the change reaches taginfo once committed and
# pushed. See "Taginfo" in README.md.
TAGINFO_JSON := $(ROOT_DIR)/docs/taginfo.json

.PHONY: taginfo
taginfo: $(TAGINFO_JSON)
$(TAGINFO_JSON): $(TAG_MAPPING) $(TOOLS_DIR)/generate_taginfo.py
	$(LOG_STEP)
	python3 $(TOOLS_DIR)/generate_taginfo.py -o $@
