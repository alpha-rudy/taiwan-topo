# Mapsforge theme zips, shared by every region.

# The PDF legend packed into the Mapsforge/Locus style zips (as MOI_OSM.pdf and
# MOI_OSM_Lite.pdf). It is committed rather than built: printing it needs
# Chrome, which the build image does not have. After a change to the style or
# docs/legend/catalog.toml, refresh it on a machine with Chrome:
#   make SUITE=taiwan BUILD_DIR=<dir> PMTILES=<.pmtiles> DEM_PMTILES=<dem .pmtiles> legend_samples legend
#   cp <dir>/legend_detail.pdf docs/legend/legend_detail.pdf
STYLE_LEGEND_PDF := $(ROOT_DIR)/docs/legend/legend_detail.pdf


# A theme zip is rebuilt when a file it is made from changes, or the version
# it carries (VERSION_STAMP). There are two kinds:
#
# STYLE_COPY: a theme directory of its own, with the version filled in.
#   $1 target (e.g. bn_style)        $2 zip name (without .zip)
#   $3 source dir (styles/...)       $4 build subdirectory
#   $5 theme XML                     $6 / $7 name of the legend PDF / PNG it
#   $8 flat: files at the zip's root;       carries, or empty for none
#      dir: in a folder named $4
#   $9 resource folder name, for a theme that draws with the Rudy theme's icons:
#      they (and its License.txt) are copied in under that name; empty for a
#      theme with resources of its own
#
# STYLE_DERIVED: the Rudy theme (styles/mapsforge_color) changed by
# styles/<variant>/derive.sed (if there is one), with its resource folder renamed; files in
# styles/<variant>/<resource folder>/ are laid over the Rudy theme's.
#   $1 target (e.g. lite_style)       $2 zip name (without .zip)
#   $3 variant: styles/$3/derive.sed, and the build subdirectory
#   $4 resource folder name          $5 theme XML name
#   $6 / $7 name of the legend PDF / PNG it carries, or empty for none
#
# A zip that carries the PDF legend also carries legend.json and its swatches
# (LEGEND_JSON, in mk/pmtiles.mk).
STYLE_DOCS = $(if $1,$(STYLE_LEGEND_PDF) $(LEGEND_JSON)) $(if $2,docs/MOI_OSM.png)
STYLE_RUDY_RES := $(call style_files,styles/mapsforge_color/moiosm_res) styles/mapsforge_color/License.txt
STYLE_RUDY_FILES := $(STYLE_RUDY_RES) styles/mapsforge_color/MOI_OSM.xml

define STYLE_COPY
$1_VAR := $$(BUILD_DIR)/$2.zip
.PHONY: $1
$1: $$($1_VAR)
$$($1_VAR): $$(call style_files,$3) $(if $9,$$(STYLE_RUDY_RES)) $$(call STYLE_DOCS,$6,$7) $$(VERSION_STAMP)
	$$(LOG_STEP)
	$$(call require,BUILD_DIR)
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$4
	mkdir -p $$(BUILD_DIR)
	cp -a $3 $$(BUILD_DIR)/$4
	cat $3/$5 | \
		$$(SED_CMD) -e "s/__version__/$$(VERSION)/g" $(if $9,-e "s|file:\(/\?\)moiosm_res/|file:\1$9/|g") > $$(BUILD_DIR)/$4/$5
	$(if $9,cp -a styles/mapsforge_color/License.txt $$(BUILD_DIR)/$4/ && cp -a styles/mapsforge_color/moiosm_res $$(BUILD_DIR)/$4/$9)
	$(if $6,cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$4/$6 && cp -R $$(LEGEND_JSON_FILES) $$(BUILD_DIR)/$4/)
	$(if $7,cp docs/MOI_OSM.png $$(BUILD_DIR)/$4/$7)
	$(if $(filter dir,$8),cd $$(BUILD_DIR) && $$(ZIP_CMD) $$@ $4/,cd $$(BUILD_DIR)/$4 && $$(ZIP_CMD) $$@ *)
endef

define STYLE_DERIVED
$1_VAR := $$(BUILD_DIR)/$2.zip
.PHONY: $1
$1: $$($1_VAR)
$$($1_VAR): $$(STYLE_RUDY_FILES) $$(call style_files,styles/$3) $$(call STYLE_DOCS,$6,$7) $$(VERSION_STAMP)
	$$(LOG_STEP)
	$$(call require,BUILD_DIR)
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$3
	mkdir -p $$(BUILD_DIR)/$3
	cp -a styles/mapsforge_color/License.txt $$(BUILD_DIR)/$3
	cp -a styles/mapsforge_color/moiosm_res $$(BUILD_DIR)/$3/$4
	$(if $(wildcard styles/$3/$4),cp styles/$3/$4/* $$(BUILD_DIR)/$3/$4/)
	cat styles/mapsforge_color/MOI_OSM.xml | \
		$$(SED_CMD) \
			-e "s/__version__/$$(VERSION)/g" \
			-e "s/file:moiosm_res/file:$4/g" \
			-e "s,file:/moiosm_res,file:/$4,g" \
			$(if $(wildcard styles/$3/derive.sed),-f styles/$3/derive.sed) \
		> $$(BUILD_DIR)/$3/$5
	$(if $6,cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$3/$6 && cp -R $$(LEGEND_JSON_FILES) $$(BUILD_DIR)/$3/)
	$(if $7,cp docs/MOI_OSM.png $$(BUILD_DIR)/$3/$7)
	cd $$(BUILD_DIR)/$3 && $$(ZIP_CMD) $$@ *
endef

# The Rudy theme, released under its hs (hillshading) name
$(eval $(call STYLE_DERIVED,mapsforge_style,MOI_OSM_Taiwan_TOPO_Rudy_hs_style,mapsforge_color,moiosmhs_res,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))
# Its Locus packaging: the same theme, in a folder
$(eval $(call STYLE_COPY,locus_style,MOI_OSM_Taiwan_TOPO_Rudy_locus_style,styles/mapsforge_color,MOI_OSM_Taiwan_TOPO_Rudy_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png,dir))
# Variants of the Rudy theme: Lite (simplified contours); TN overlay
$(eval $(call STYLE_DERIVED,lite_style,MOI_OSM_Taiwan_TOPO_Lite_style,mapsforge_lite,moiosmlite_res,MOI_OSM_Lite.xml,MOI_OSM_Lite.pdf,))
$(eval $(call STYLE_DERIVED,tn_style,MOI_OSM_tn_style,mapsforge_tn,tn_res,MOI_OSM_TN.xml,,))
# Themes of their own: basic night, dark night, extra, the paper map (twmap)
$(eval $(call STYLE_COPY,bn_style,MOI_OSM_bn_style,styles/mapsforge_bn,mapsforge_bn,MOI_OSM_BN.xml,,,flat))
$(eval $(call STYLE_COPY,dn_style,MOI_OSM_dn_style,styles/mapsforge_dn,mapsforge_dn,MOI_OSM_DN.xml,,,flat))
$(eval $(call STYLE_COPY,extra_style,MOI_OSM_extra_style,styles/extra,extra,MOI_OSM_EXTRA.xml,,,flat))
$(eval $(call STYLE_COPY,twmap_style,MOI_OSM_twmap_style,styles/mapsforge_paper,mapsforge_paper,MOI_OSM_twmap.xml,,,flat))
# The paper map's Locus packaging: the same theme, in a folder
$(eval $(call STYLE_COPY,twmap_locus_style,MOI_OSM_twmap_locus_style,styles/mapsforge_paper,MOI_OSM_twmap_style,MOI_OSM_twmap.xml,,,dir))
# The Ranger theme (巡山員): its own colours, lines and labels, the Rudy theme's icons
$(eval $(call STYLE_COPY,ranger_style,MOI_OSM_ranger_style,styles/mapsforge_ranger,mapsforge_ranger,MOI_OSM_ranger.xml,,,flat,moiosmranger_res))
# Its Locus packaging: the same theme, in a folder
$(eval $(call STYLE_COPY,ranger_locus_style,MOI_OSM_ranger_locus_style,styles/mapsforge_ranger,MOI_OSM_ranger_style,MOI_OSM_ranger.xml,,,dir,moiosmranger_res))

# The zips other targets read (a suite's GTS_STYLE names one of these)
HS_STYLE := $(mapsforge_style_VAR)
LITE_STYLE := $(lite_style_VAR)
PAPER_STYLE := $(twmap_style_VAR)
RANGER_STYLE := $(ranger_style_VAR)

STYLE_TARGETS := mapsforge_style lite_style locus_style twmap_style twmap_locus_style ranger_style ranger_locus_style bn_style dn_style tn_style extra_style
# Every theme zip. Every region builds the same themes, and every region's page
# links the one copy Taiwan's release publishes: only Taiwan installs them
# (install in mk/install.mk), so that no region's upload replaces them (#165).
STYLE_ZIPS := $(foreach t,$(STYLE_TARGETS),$($t_VAR))

.PHONY: styles
styles: $(STYLE_TARGETS)
