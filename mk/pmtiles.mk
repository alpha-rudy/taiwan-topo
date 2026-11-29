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
# The paper style (styles/twmap_style) drawn on the same tiles: paper.json is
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
PMTILES_SCHEMA_STAMP := $(BUILD_DIR)/.pmtiles-schema-$(PMTILES_SCHEMA)
$(PMTILES_SCHEMA_STAMP):
	mkdir -p $(BUILD_DIR)
	rm -f $(BUILD_DIR)/.pmtiles-schema-*
	touch $@
# The attribution is written into the archive's metadata: a changed credit (a
# suite's DEM_CREDIT) rebuilds the archive, as a changed schema code does. The
# stamp is per region, in case regions share a BUILD_DIR.
PMTILES_ATTRIBUTION_HASH := $(shell printf '%s' '$(PMTILES_ATTRIBUTION)' | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
PMTILES_ATTRIBUTION_STAMP := $(BUILD_DIR)/.pmtiles-attribution-$(REGION_LOWER)-$(PMTILES_ATTRIBUTION_HASH)
$(PMTILES_ATTRIBUTION_STAMP):
	mkdir -p $(BUILD_DIR)
	rm -f $(BUILD_DIR)/.pmtiles-attribution-$(REGION_LOWER)-*
	touch $@
# The check reads the styles but is not a prerequisite: a style change alone does
# not rebuild the archive.
$(PMTILES): $(MAPSFORGE_PBF) $(PMTILES_CONFIG) $(PMTILES_PROCESS) $(TAG_MAPPING) $(TOOLS_DIR)/route-labels.py $(TOOLS_DIR)/split-long-ways.py $(TOOLS_DIR)/pbf_utils.py $(TOOLS_DIR)/pmtiles-merge-buildings.py $(PMTILES_DEM) \
		$(PMTILES_SCHEMA_STAMP) $(PMTILES_ATTRIBUTION_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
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
	date +'DS: %H:%M:%S $(shell basename $@)'
	rm -rf $(GLYPHS_DIR)
	mkdir -p $(GLYPHS_DIR)
	unzip -q $< 'Noto Sans Regular/*' 'Noto Sans Bold/*' 'Noto Sans Italic/*' -d $(GLYPHS_DIR)
	touch $@

$(GLYPHS_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	curl --fail --location $(GLYPHS_URL) -o $@.tmp
	echo '$(GLYPHS_SHA256)  $@.tmp' | sha256sum -c -
	mv $@.tmp $@

# Icons for the PMTiles style: the Mapsforge theme's own symbols, rendered at
# the sizes style.json asks for and served as sprite/sprite*.{png,json} next to
# the .pmtiles (see tools/pmtiles-sprite.py).
.PHONY: sprite
sprite: $(SPRITE)
$(SPRITE): $(PMTILES_STYLE) $(wildcard $(ROOT_DIR)/styles/mapsforge_style/moiosm_res/*)
	date +'DS: %H:%M:%S $(shell basename $@)'
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_STYLE) $(ROOT_DIR)/styles/mapsforge_style/moiosm_res $(SPRITE_DIR)

# The PMTiles styles in one zip, shared by every region as the Mapsforge theme
# zip is: style.json and paper.json with their sprites. Built with Taiwan's
# archive each week, so a style and the tiles it draws match.
# Their archive, DEM, glyphs and sprite paths are names relative to the
# archive's folder, Taiwan's files by default. The viewer and the apps fill the
# "topo" and "dem" sources by id with the region's own files, and drop "dem"
# and the hillshade for a region without a DEM. What differs per region (the
# DEM's credit and content version) is in each archive's metadata instead.
# An offline app draws CJK text with the phone's own font, so the zip carries
# only the Latin glyphs (0-255: digits, ASCII, Latin-1) of each fontstack,
# with the fonts' SIL OFL license as glyphs/LICENSE.txt.
# version.txt and each style's metadata "taiwan-topo:version" hold VERSION, as
# the archive's metadata "version" does (tools/pmtiles-style-pack.py); the
# version stamp rebuilds the zip once a day, as it does the map data.
PMTILES_STYLE_ZIP := $(BUILD_DIR)/rudymap_pmtiles_style.zip
PMTILES_STYLE_GLYPH_RANGES := 0-255
PMTILES_WEB_GLYPH_RANGES := $(ROOT_DIR)/styles/pmtiles_style/web-glyph-ranges.txt
.PHONY: pmtiles_style_zip
pmtiles_style_zip: $(PMTILES_STYLE_ZIP)
$(PMTILES_STYLE_ZIP): $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE) $(SPRITE) $(SPRITE_PAPER) $(GLYPHS) \
		styles/mapsforge_style/License.txt styles/pmtiles_style/glyphs-LICENSE.txt \
		$(TOOLS_DIR)/pmtiles-style-pack.py $(VERSION_STAMP) $(PMTILES_SCHEMA_STAMP)
	date +'DS: %H:%M:%S $(shell basename $@)'
	-rm -f $@
	rm -rf $(BUILD_DIR)/pmtiles_style
	mkdir -p $(BUILD_DIR)/pmtiles_style
	cp -a styles/mapsforge_style/License.txt $(SPRITE_DIR) $(SPRITE_PAPER_DIR) $(BUILD_DIR)/pmtiles_style/
	PMTILES_SCHEMA='$(PMTILES_SCHEMA)' python3 $(TOOLS_DIR)/pmtiles-style-pack.py $(BUILD_DIR)/pmtiles_style "$(VERSION)" $(GLYPHS_DIR) \
		$(PMTILES_STYLE_GLYPH_RANGES) $(PMTILES_STYLE) $(PMTILES_PAPER_STYLE)
	cp styles/pmtiles_style/glyphs-LICENSE.txt $(BUILD_DIR)/pmtiles_style/glyphs/LICENSE.txt
	cd $(BUILD_DIR)/pmtiles_style && $(ZIP_CMD) $@ *

# Regenerate paper.json after style.json, MOI_OSM.xml or MOI_OSM_twmap.xml
# changes. The tool first derives style.json from its own theme, which must
# give style.json back unchanged, then derives the paper style.
.PHONY: paper_style
paper_style:
	mkdir -p $(BUILD_DIR)
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(BUILD_DIR)/style-identity.json
	python3 -c 'import json,sys; sys.exit(json.load(open(sys.argv[1])) != json.load(open(sys.argv[2])))' \
		$(PMTILES_STYLE) $(BUILD_DIR)/style-identity.json \
		|| { echo "style.json does not derive back from MOI_OSM.xml unchanged" >&2; exit 1; }
	python3 $(TOOLS_DIR)/pmtiles-style-variant.py --mapping $(TAG_MAPPING) --hide hillshade \
		--sprite sprite-paper/sprite \
		$(ROOT_DIR)/styles/mapsforge_style/MOI_OSM.xml $(PMTILES_STYLE) \
		$(ROOT_DIR)/styles/twmap_style/MOI_OSM_twmap.xml $(PMTILES_PAPER_STYLE)

.PHONY: sprite_paper
sprite_paper: $(SPRITE_PAPER)
$(SPRITE_PAPER): $(PMTILES_PAPER_STYLE) $(wildcard $(ROOT_DIR)/styles/twmap_style/moiosm_twmap/*)
	date +'DS: %H:%M:%S $(shell basename $@)'
	python3 $(TOOLS_DIR)/pmtiles-sprite.py $(PMTILES_PAPER_STYLE) $(ROOT_DIR)/styles/twmap_style/moiosm_twmap $(SPRITE_PAPER_DIR)

.PHONY: dem
dem: $(DEM_PMTILES)
$(DEM_PMTILES): $(HGT) $(TOOLS_DIR)/dem-build.sh $(TOOLS_DIR)/dem-terrarium.py
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	[ -n "$(HGT)" ]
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
