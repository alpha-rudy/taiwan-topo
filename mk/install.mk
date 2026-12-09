# install: collect one region's release into INSTALL_DIR.

# Every region is published into the same remote directory, so only Taiwan's list
# is plain md5sum.txt; the others carry the region, as <region>_topo.html does.
# It lists every file install puts in INSTALL_DIR, subfolders included (one line
# per file, path relative to INSTALL_DIR), so a mirror can tell from it what a
# release holds and check what it copied with md5sum -c (#163).
MD5SUM_FILE = $(if $(filter taiwan,$(SUITE)),md5sum.txt,$(SUITE)_md5sum.txt)

.PHONY: install
# rudymap_pmtiles_style/ is the PMTiles style zip's files, unpacked, for web
# pages: a browser cannot read a zip, so a page loads style.json and its
# sprites from there through the balancer, the way it reads the archives,
# instead of hosting them. Its glyphs/ also gets the ranges a browser does not
# draw with its own font (PMTILES_WEB_GLYPH_RANGES), more than the zip needs.
# Its files.json lists every file in it with size and MD5 (tools/folder-files.py),
# for mirrors, which cannot list a directory on the sites they copy from. A folder
# that could not be finished (glyphs, files.json) is left out of the release, as a
# failed PMTiles build is: the copy already published stays whole, rather than new
# files beside the old files.json (#163).
# The theme zips (STYLE_ZIPS) are Taiwan's only: every region builds them for its
# own packages, but all regions upload into one directory, where each region's
# copy, stamped with the day it was built, would replace the last one and no
# longer match the other regions' md5sum lists (#165).
# rudymap_regions.json lists every region's files and the shared themes and
# styles (tools/generate_regions.py, read from the suites), published with
# Taiwan's release, the one that builds the PMTiles style (only its build has
# the style zip); there a list that cannot be written fails the release.
install:
	$(LOG_STEP)
	$(call require,INSTALL_DIR REGION SUITE VERSION)
	[ -d "$(BUILD_DIR)" ]
	rm -rf $(INSTALL_DIR)
	mkdir -p $(INSTALL_DIR)
	cp -r docs/images auto-install/locus/$(REGION)/*.xml $(INSTALL_DIR)
	$(call RENDER_TOPO_PAGES,$(INSTALL_DIR))
	if [ -f docs/$(REGION)/index.json ]; then \
		cat docs/$(REGION)/index.json | $(SED_CMD) -e "s|__version__|$(VERSION)|g" > $(INSTALL_DIR)/index.json; \
	fi
	if [ -f docs/$(REGION)/beta.md ]; then \
		python3 $(TOOLS_DIR)/render_topo_html.py \
			--input docs/$(REGION)/beta.md \
			--template docs/template.html \
			--output $(INSTALL_DIR)/beta.html \
			--version "$(VERSION)" \
			--lang zh-Hant \
			$(RENDER_SIZE_ARGS); \
	fi
	if [ -d docs/$(REGION)/gts ]; then \
		cp -r docs/$(REGION)/gts $(INSTALL_DIR) && \
		cat docs/$(REGION)/gts/index.html | $(SED_CMD) -e "s|__version__|$(VERSION)|g" > $(INSTALL_DIR)/gts/index.html; \
	fi
	cp -r $(BUILD_DIR)/{*.zip,*.exe} $(INSTALL_DIR)
	$(if $(filter-out taiwan,$(SUITE)),rm -f $(addprefix $(INSTALL_DIR)/,$(notdir $(STYLE_ZIPS))))
	-cp hgt/$(SUITE)_hgt*.zip $(INSTALL_DIR)
	-cp -r $(BUILD_DIR)/*.cpkg $(INSTALL_DIR)
	-cp $(BUILD_DIR)/*.pmtiles $(INSTALL_DIR)
	-cp $(BUILD_DIR)/dem/*.pmtiles $(INSTALL_DIR)
	if [ -f $(PMTILES_STYLE_ZIP) ]; then \
		{ cp -r $(BUILD_DIR)/pmtiles_style $(INSTALL_DIR)/rudymap_pmtiles_style && \
		python3 $(TOOLS_DIR)/pmtiles-web-glyphs.py $(INSTALL_DIR)/rudymap_pmtiles_style/glyphs $(GLYPHS_DIR) $(PMTILES_WEB_GLYPH_RANGES) && \
		python3 $(TOOLS_DIR)/folder-files.py $(INSTALL_DIR)/rudymap_pmtiles_style; } || \
		{ echo "rudymap_pmtiles_style/ left out of this release"; rm -rf $(INSTALL_DIR)/rudymap_pmtiles_style; }; \
	fi
	if [ -f $(PMTILES_STYLE_ZIP) ]; then python3 $(TOOLS_DIR)/generate_regions.py -o $(INSTALL_DIR)/rudymap_regions.json; fi
	-cp $(BUILD_DIR)/legend.html $(BUILD_DIR)/legend_detail.pdf $(BUILD_DIR)/legend_compact.pdf $(BUILD_DIR)/legend_onepage.pdf $(INSTALL_DIR)
	-cp -r $(BUILD_DIR)/legend_samples $(INSTALL_DIR)
	set -o pipefail; cd $(INSTALL_DIR) && find . -type f ! -path ./$(MD5SUM_FILE) ! -path ./$(MD5SUM_FILE).tmp -print0 | \
		LC_ALL=C sort -z | xargs -0r md5sum | $(SED_CMD) 's|  \./|  |' > $(MD5SUM_FILE).tmp && \
		mv $(MD5SUM_FILE).tmp $(MD5SUM_FILE)
