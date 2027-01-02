# PMTiles vector tiles, DEM tiles, glyphs, sprites and the PMTiles style zip.

TILEMAKER_CMD ?= $(if $(wildcard $(TOOLS_DIR)/tilemaker/tilemaker),$(TOOLS_DIR)/tilemaker/tilemaker,tilemaker)
PMTILES_CONFIG := $(ROOT_DIR)/osm_scripts/pmtiles/config.json
PMTILES_PROCESS := $(ROOT_DIR)/osm_scripts/pmtiles/process.lua

GOPMTILES_CMD ?= $(if $(wildcard $(TOOLS_DIR)/go-pmtiles/pmtiles),$(TOOLS_DIR)/go-pmtiles/pmtiles,pmtiles)
# Glyphs for the PMTiles style's text ("Noto Sans Regular", Latin and CJK):
# openmaptiles/fonts v2.0, SIL OFL. Pinned by checksum; served next to the
# .pmtiles as glyphs/{fontstack}/{range}.pbf (see styles/pmtiles_style).
GLYPHS_URL := https://github.com/openmaptiles/fonts/releases/download/v2.0/noto-sans.zip
GLYPHS_SHA256 := d117316544b43a5dde7ee761b36e17701e9f85574e181d76a74814240fdbaf34
GLYPHS_ZIP := $(DOWNLOAD_DIR)/openmaptiles-fonts-v2.0-noto-sans.zip
GLYPHS_DIR := $(BUILD_DIR)/glyphs
# The stamp names the faces unpacked, so changing the set re-unpacks an existing build.
GLYPHS := $(GLYPHS_DIR)/.unpacked-regular-bold-italic
PMTILES_STYLE := $(ROOT_DIR)/styles/pmtiles_style/style.json
SPRITE_DIR := $(BUILD_DIR)/sprite
SPRITE := $(SPRITE_DIR)/sprite.json
# The paper style (styles/mapsforge_paper) drawn on the same tiles: paper.json is
# derived from style.json by tools/pmtiles-style-variant.py (make paper_style)
# and committed; its icons are the paper theme's own (make sprite_paper).
PMTILES_PAPER_STYLE := $(ROOT_DIR)/styles/pmtiles_style/paper.json
SPRITE_PAPER_DIR := $(BUILD_DIR)/sprite-paper
SPRITE_PAPER := $(SPRITE_PAPER_DIR)/sprite.json
DEM_MIN_ZOOM ?= 6
# Stop at z12. The HGT is 1 arc-second (~28 m); in Taiwan 512 px tiles are
# ~17.5 m/px at z12 and ~9 m/px at z13, so z12 already samples finer than the
# source and z13 adds no source detail. In side-by-side renders, z12 overzoomed
# by MapLibre looked the same as z13 tiles or slightly smoother, at under half
# the size.
DEM_MAX_ZOOM ?= 12
# Built DEMs are kept here, outside BUILD_DIR (which every build wipes), keyed by
# the content of their inputs, so a build only re-runs the DEM pipeline when
# the HGT, the DEM tools or the zoom range changed. Reusing the same file
# also keeps its dem_version, so apps don't re-download an unchanged DEM.
# Empty disables the cache.
DEM_CACHE_DIR ?= $(DOWNLOAD_DIR)/dem-cache

.PHONY: pmtiles
pmtiles: $(PMTILES)
# The archive names the region's DEM in its attribution and carries the DEM's
# content version (tools/pmtiles-build.sh), so the shared style needs neither:
# its sources carry no attribution, and a viewer shows the archive's own
# (pmtiles.Protocol({metadata: true}) in MapLibre GL JS).
# The DEM is a prerequisite: a rebuilt DEM rebuilds the archive, so an archive
# and the DEM published beside it always agree on dem_version. A build machine
# without the region's DEM builds it first.
PMTILES_DEM := $(if $(HGT),$(DEM_PMTILES))
PMTILES_ATTRIBUTION := <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors$(if $(DEM_CREDIT),; DEM: $(DEM_CREDIT))
# The schema code the archives and the shared style carry as "taiwan-topo:schema".
# An app or a page pairs an archive with a style of another week while the codes
# match, so raise it with any change after which one cannot draw the other: a
# layer or a field the styles read renamed or removed, or a value they match
# changed. Additions need no change. Raising it is not free: every region's
# archive built with the old code stops pairing with the new style until that
# region is rebuilt. tools/pmtiles-schema-check.py fails the archive's build when
# it no longer has what last release's styles read and the code is unchanged. A
# field gone only because no feature had it this time is let through by naming
# it in PMTILES_SCHEMA_ALLOW (e.g. make ... PMTILES_SCHEMA_ALLOW='poi.climbing'),
# after checking that is all it is. PMTILES_LAST_RELEASE is where last release
# is read: the balancer's root, which reaches every region's files (its /v1/
# lists Taiwan's only); empty skips that comparison (an offline build). The
# stamp makes a changed code rebuild the archive and the style zip. A failed
# check removes the archive, so the next make checks it again.
PMTILES_SCHEMA := 1
PMTILES_SCHEMA_ALLOW ?=
PMTILES_LAST_RELEASE ?= https://rudymap.tw/
PMTILES_SCHEMA_STAMP := $(call stamp,$(BUILD_DIR)/.stamps/pmtiles-schema,$(PMTILES_SCHEMA))
# The attribution is written into the archive's metadata: a changed credit (a
# suite's DEM_CREDIT) rebuilds the archive, as a changed schema code does. The
# stamp is per region, in case regions share a BUILD_DIR.
PMTILES_ATTRIBUTION_STAMP := $(call stamp,$(BUILD_DIR)/.stamps/pmtiles-attribution-$(REGION_LOWER),$(PMTILES_ATTRIBUTION))
# The check reads the styles but is not a prerequisite: a style change alone does
# not rebuild the archive.
$(PMTILES): $(MAPSFORGE_PBF) $(PMTILES_CONFIG) $(PMTILES_PROCESS) $(TAG_MAPPING) $(TOOLS_DIR)/route-labels.py $(TOOLS_DIR)/split-long-ways.py $(TOOLS_DIR)/pbf_utils.py $(TOOLS_DIR)/pmtiles-merge-buildings.py $(PMTILES_DEM) \
		$(PMTILES_SCHEMA_STAMP) $(PMTILES_ATTRIBUTION_STAMP)
	$(LOG_STEP)
	$(call require,REGION)
	mkdir -p $(BUILD_DIR)
	GOPMTILES_CMD="$(GOPMTILES_CMD)" PMTILES_DEM="$(PMTILES_DEM)" \
	PMTILES_ATTRIBUTION='$(PMTILES_ATTRIBUTION)' PMTILES_SCHEMA='$(PMTILES_SCHEMA)' \
	PMTILES_INPUT_SORTED=1 \
	PMTILES_ROUTE_LABELS_PBF="$(REGION_EXTRACT)-sed.osm.pbf" \
	$(TOOLS_DIR)/pmtiles-build.sh \
		"$(MAPSFORGE_PBF)" \
		"$@" \
		"$(TILEMAKER_CMD)" \
		"$(PMTILES_CONFIG)" \
		"$(PMTILES_PROCESS)" \
		"$(VERSION)" \
		"$(MAP_FRAME)"
	PMTILES_SCHEMA_ALLOW='$(PMTILES_SCHEMA_ALLOW)' \
	python3 $(TOOLS_DIR)/pmtiles-schema-check.py "$@" "$(PMTILES_SCHEMA)" "$(PMTILES_LAST_RELEASE)" \
		$(PMTILES_STYLE) $(PMTILES_PAPER_STYLE) || { rm -f "$@"; exit 1; }

.PHONY: glyphs
glyphs: $(GLYPHS)
$(GLYPHS): $(GLYPHS_ZIP)
	$(LOG_STEP)
	rm -rf $(GLYPHS_DIR)
	mkdir -p $(GLYPHS_DIR)
	unzip -q $< 'Noto Sans Regular/*' 'Noto Sans Bold/*' 'Noto Sans Italic/*' -d $(GLYPHS_DIR)
	touch $@

$(GLYPHS_ZIP):
	$(LOG_STEP)
	mkdir -p $(DOWNLOAD_DIR)
	curl --fail --location $(GLYPHS_URL) -o $@.tmp
	echo '$(GLYPHS_SHA256)  $@.tmp' | sha256sum -c -
	mv $@.tmp $@

# Icons for the PMTiles style: the Mapsforge theme's own symbols, rendered at
# the sizes style.json asks for and served as sprite/sprite*.{png,json} next to
# the .pmtiles (see tools/pmtiles-sprite.py).
.PHONY: sprite
sprite: $(SPRITE)
$(SPRITE): $(PMTILES_STYLE) $(wildcard $(ROOT_DIR)/styles/mapsforge_color/moiosm_res/*)
	$(LOG_STEP)
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_STYLE) $(ROOT_DIR)/styles/mapsforge_color/moiosm_res $(SPRITE_DIR)

# The legend as data for apps (tools/build_legend.py --json-dir): legend.json
# and a swatch per item, legend/<id>.svg, the picture the web legend shows. It
# is the Rudy theme's legend (MOI_OSM.xml) and says for each item whether
# style.json draws it too, so one copy goes into the Mapsforge theme zips that
# carry the PDF legend and into the PMTiles style zip (LEGEND_JSON_FILES).
# Unlike the PDF it needs no Chrome, so it is built with each release. The
# HTML pages the tool also writes stay in LEGEND_JSON_DIR. It reads no
# archive: the legend's Taiwan counts are for the web page, so --pmtiles names
# a file that is never there rather than letting the tool pick up a build's.
LEGEND_JSON_DIR := $(BUILD_DIR)/legend_json
LEGEND_JSON := $(LEGEND_JSON_DIR)/legend.json
LEGEND_JSON_FILES := $(LEGEND_JSON) $(LEGEND_JSON_DIR)/legend
$(LEGEND_JSON): $(ROOT_DIR)/docs/legend/catalog.toml $(call style_files,styles/mapsforge_color) \
		$(PMTILES_STYLE) $(PMTILES_PROCESS) \
		$(TAG_MAPPING) $(TOOLS_DIR)/build_legend.py $(TOOLS_DIR)/pmtiles_theme.py $(VERSION_STAMP)
	$(LOG_STEP)
	mkdir -p $(LEGEND_JSON_DIR)
	python3 $(TOOLS_DIR)/build_legend.py --no-pdf \
		--catalog docs/legend/catalog.toml \
		--theme styles/mapsforge_color/MOI_OSM.xml \
		--res-dir styles/mapsforge_color/moiosm_res \
		--templates-dir docs/legend \
		--samples-dir $(LEGEND_JSON_DIR)/samples \
		--pmtiles $(LEGEND_JSON_DIR)/none.pmtiles \
		--pmtiles-style $(PMTILES_STYLE) \
		--process-lua $(PMTILES_PROCESS) \
		--tag-mapping $(TAG_MAPPING) \
		--out-dir $(LEGEND_JSON_DIR) \
		--json-dir $(LEGEND_JSON_DIR) \
		--version "$(VERSION)"

# The PMTiles styles in one zip, shared by every region as the Mapsforge theme
# zip is: style.json and paper.json with their sprites. Built with Taiwan's
# archive each week, so a style and the tiles it draws match.
# Their archive, DEM, glyphs and sprite paths are names relative to the
# archive's folder, Taiwan's files by default. The viewer and the apps fill the
# "topo" and "dem" sources by id with the region's own files, and drop "dem"
# and the hillshade for a region without a DEM. What differs per region (the
# DEM's credit and content version) is in each archive's metadata instead.
# An offline app draws CJK text with the phone's own font, so the zip carries
# each fontstack's other ranges the regions' names use (Latin, Cyrillic,
# Georgian, Devanagari and the like, see PMTILES_STYLE_GLYPH_RANGES), with the
# fonts' SIL OFL license as glyphs/LICENSE.txt.
# version.txt and each style's metadata "taiwan-topo:version" hold VERSION, as
# the archive's metadata "version" does (tools/pmtiles-style-pack.py); the
# version stamp rebuilds the zip once a day, as it does the map data.
PMTILES_STYLE_ZIP := $(BUILD_DIR)/rudymap_pmtiles_style.zip
PMTILES_STYLE_GLYPH_RANGES := $(ROOT_DIR)/styles/pmtiles_style/app-glyph-ranges.txt
PMTILES_WEB_GLYPH_RANGES := $(ROOT_DIR)/styles/pmtiles_style/web-glyph-ranges.txt
.PHONY: pmtiles_style_zip
pmtiles_style_zip: $(PMTILES_STYLE_ZIP)
$(PMTILES_STYLE_ZIP): $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE) $(SPRITE) $(SPRITE_PAPER) $(GLYPHS) \
		styles/mapsforge_color/License.txt styles/pmtiles_style/glyphs-LICENSE.txt $(PMTILES_STYLE_GLYPH_RANGES) \
		$(TOOLS_DIR)/pmtiles-style-pack.py $(VERSION_STAMP) $(PMTILES_SCHEMA_STAMP) $(LEGEND_JSON)
	$(LOG_STEP)
	-rm -f $@
	rm -rf $(BUILD_DIR)/pmtiles_style
	mkdir -p $(BUILD_DIR)/pmtiles_style
	cp -a styles/mapsforge_color/License.txt $(SPRITE_DIR) $(SPRITE_PAPER_DIR) $(BUILD_DIR)/pmtiles_style/
	PMTILES_SCHEMA='$(PMTILES_SCHEMA)' python3 $(TOOLS_DIR)/pmtiles-style-pack.py $(BUILD_DIR)/pmtiles_style "$(VERSION)" $(GLYPHS_DIR) \
		$(PMTILES_STYLE_GLYPH_RANGES) $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE)
	cp styles/pmtiles_style/glyphs-LICENSE.txt $(BUILD_DIR)/pmtiles_style/glyphs/LICENSE.txt
	cp -R $(LEGEND_JSON_FILES) $(BUILD_DIR)/pmtiles_style/
	cd $(BUILD_DIR)/pmtiles_style && $(ZIP_CMD) $@ *

# Regenerate paper.json after style.json, MOI_OSM.xml or MOI_OSM_twmap.xml
# changes. The tool first derives style.json from its own theme, which must
# give style.json back unchanged, then derives the paper style. The paper
# theme already sets its labels large (20 where MOI_OSM.xml sets 10), so its
# labels and symbols keep the theme's own sizes (--scale 1) instead of the
# 1.5x that style.json draws.
.PHONY: paper_style
paper_style:
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) \
		$(ROOT_DIR)/styles/mapsforge_color/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/mapsforge_color/MOI_OSM.xml $(BUILD_DIR)/style-identity.json
	python3 -c 'import json,sys; sys.exit(json.load(open(sys.argv[1])) != json.load(open(sys.argv[2])))' \
		$(PMTILES_STYLE) $(BUILD_DIR)/style-identity.json \
		|| { echo "style.json does not derive back from MOI_OSM.xml unchanged" >&2; exit 1; }
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) --hide hillshade \
		--scale 1 --sprite sprite-paper/sprite \
		$(ROOT_DIR)/styles/mapsforge_color/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/mapsforge_paper/MOI_OSM_twmap.xml $(PMTILES_PAPER_STYLE)

.PHONY: sprite_paper
sprite_paper: $(SPRITE_PAPER)
$(SPRITE_PAPER): $(PMTILES_PAPER_STYLE) $(wildcard $(ROOT_DIR)/styles/mapsforge_paper/moiosm_twmap/*)
	$(LOG_STEP)
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_PAPER_STYLE) $(ROOT_DIR)/styles/mapsforge_paper/moiosm_twmap $(SPRITE_PAPER_DIR)

.PHONY: dem
dem: $(DEM_PMTILES)
$(DEM_PMTILES): $(HGT) $(TOOLS_DIR)/dem-build.sh $(TOOLS_DIR)/dem-terrarium.py
	$(LOG_STEP)
	$(call require,REGION HGT)
	key=$$( { sha256sum "$(HGT)" $(TOOLS_DIR)/dem-build.sh $(TOOLS_DIR)/dem-terrarium.py | cut -d' ' -f1; \
		echo "$(DEM_MIN_ZOOM) $(DEM_MAX_ZOOM)"; } | sha256sum | cut -c1-16 ) && \
	cached="$(DEM_CACHE_DIR)/$(basename $(notdir $@))-$$key.pmtiles" && \
	if [ -n "$(DEM_CACHE_DIR)" ] && [ -s "$$cached" ]; then \
		echo "DEM: reusing $$cached"; \
		mkdir -p $(dir $@) && cp "$$cached" "$@.tmp" && mv "$@.tmp" "$@"; \
	else \
		$(TOOLS_DIR)/dem-build.sh \
			"$(HGT)" \
			"$@" \
			"$(GOPMTILES_CMD)" \
			"$(DEM_MIN_ZOOM)" \
			"$(DEM_MAX_ZOOM)" && \
		if [ -n "$(DEM_CACHE_DIR)" ]; then \
			mkdir -p "$(DEM_CACHE_DIR)" && cp "$@" "$$cached.tmp" && mv "$$cached.tmp" "$$cached" && \
			for old in "$(DEM_CACHE_DIR)/$(basename $(notdir $@))-"*.pmtiles; do \
				[ "$$old" = "$$cached" ] || rm -f "$$old"; \
			done; \
		fi; \
	fi
