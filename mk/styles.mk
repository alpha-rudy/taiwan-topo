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
#
# STYLE_DERIVED: the Rudy theme (styles/mapsforge_style) changed by
# styles/<variant>/derive.sed, with its resource folder renamed; files in
# styles/<variant>/<resource folder>/ are laid over the Rudy theme's.
#   $1 target (e.g. hs_style)        $2 zip name (without .zip)
#   $3 variant: styles/$3/derive.sed, and the build subdirectory
#   $4 resource folder name          $5 theme XML name
#   $6 / $7 name of the legend PDF / PNG it carries, or empty for none
STYLE_DOCS = $(if $1,$(STYLE_LEGEND_PDF)) $(if $2,docs/MOI_OSM.png)
# Every file and directory under styles/, listed by one find and sorted, so
# that the order does not follow the file system's; $(call style_files,<dir>)
# is <dir> and everything in it. Left out: hidden files (editor swap files and
# locks among them), editor backups (*~) and symlinks, which come and go while
# one edits; the hidden files tracked in the theme directories are empty
# .nomedia markers, which the recipes copy anyway. The empty rule below makes a
# listed file that is gone by the time make checks it (renamed away by an
# editor's save, a branch switch, or a name with a space, which make splits in
# two) rebuild the zips that list it, instead of stopping make. (No # in the
# find: make before 4.3 would read it as the start of a comment.)
STYLE_TREE := $(sort $(shell find styles \( -name '.*' -o -name '*~' \) -prune -o \( -type f -o -type d \) -print))
$(STYLE_TREE):
style_files = $(filter $1 $1/%,$(STYLE_TREE))
STYLE_RUDY_FILES := $(call style_files,styles/mapsforge_style/moiosm_res) \
	styles/mapsforge_style/MOI_OSM.xml styles/mapsforge_style/License.txt

define STYLE_COPY
$1_VAR := $$(BUILD_DIR)/$2.zip
.PHONY: $1
$1: $$($1_VAR)
$$($1_VAR): $$(call style_files,$3) $$(call STYLE_DOCS,$6,$7) $$(VERSION_STAMP)
	$$(LOG_STEP)
	$$(call require,BUILD_DIR)
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$4
	mkdir -p $$(BUILD_DIR)
	cp -a $3 $$(BUILD_DIR)/$4
	cat $3/$5 | \
		$$(SED_CMD) -e "s/__version__/$$(VERSION)/g" > $$(BUILD_DIR)/$4/$5
	$(if $6,cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$4/$6)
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
	cp -a styles/mapsforge_style/License.txt $$(BUILD_DIR)/$3
	cp -a styles/mapsforge_style/moiosm_res $$(BUILD_DIR)/$3/$4
	$(if $(wildcard styles/$3/$4),cp styles/$3/$4/* $$(BUILD_DIR)/$3/$4/)
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$$(SED_CMD) \
			-e "s/__version__/$$(VERSION)/g" \
			-e "s/file:moiosm_res/file:$4/g" \
			-e "s,file:/moiosm_res,file:/$4,g" \
			-f styles/$3/derive.sed \
		> $$(BUILD_DIR)/$3/$5
	$(if $6,cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$3/$6)
	$(if $7,cp docs/MOI_OSM.png $$(BUILD_DIR)/$3/$7)
	cd $$(BUILD_DIR)/$3 && $$(ZIP_CMD) $$@ *
endef

# The Rudy theme, and its Locus packaging
$(eval $(call STYLE_COPY,mapsforge_style,MOI_OSM_Taiwan_TOPO_Rudy_style,styles/mapsforge_style,mapsforge_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png,flat))
$(eval $(call STYLE_COPY,locus_style,MOI_OSM_Taiwan_TOPO_Rudy_locus_style,styles/locus_style,MOI_OSM_Taiwan_TOPO_Rudy_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png,dir))
# Variants of the Rudy theme: hillshading; Lite (simplified contours); TN overlay
$(eval $(call STYLE_DERIVED,hs_style,MOI_OSM_Taiwan_TOPO_Rudy_hs_style,mapsforge_hs,moiosmhs_res,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))
$(eval $(call STYLE_DERIVED,lite_style,MOI_OSM_Taiwan_TOPO_Lite_style,mapsforge_lite,moiosmlite_res,MOI_OSM_Lite.xml,MOI_OSM_Lite.pdf,))
$(eval $(call STYLE_DERIVED,tn_style,MOI_OSM_tn_style,mapsforge_tn,tn_res,MOI_OSM_TN.xml,,))
# Themes of their own: basic night, dark night, extra, the paper map (twmap)
$(eval $(call STYLE_COPY,bn_style,MOI_OSM_bn_style,styles/mapsforge_bn,mapsforge_bn,MOI_OSM_BN.xml,,,flat))
$(eval $(call STYLE_COPY,dn_style,MOI_OSM_dn_style,styles/mapsforge_dn,mapsforge_dn,MOI_OSM_DN.xml,,,flat))
$(eval $(call STYLE_COPY,extra_style,MOI_OSM_extra_style,styles/extra,extra,MOI_OSM_EXTRA.xml,,,flat))
$(eval $(call STYLE_COPY,twmap_style,MOI_OSM_twmap_style,styles/twmap_style,twmap_style,MOI_OSM_twmap.xml,,,flat))

# The zips other targets read (a suite's GTS_STYLE names one of these)
MAPSFORGE_STYLE := $(mapsforge_style_VAR)
HS_STYLE := $(hs_style_VAR)
LITE_STYLE := $(lite_style_VAR)

.PHONY: styles
styles: mapsforge_style lite_style hs_style locus_style twmap_style bn_style dn_style tn_style extra_style
