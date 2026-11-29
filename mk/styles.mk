# Mapsforge theme zips, shared by every region.

# The PDF legend packed into the Mapsforge/Locus style zips (as MOI_OSM.pdf and
# MOI_OSM_Lite.pdf). It is committed rather than built: printing it needs
# Chrome, which the build image does not have. After a change to the style or
# docs/legend/catalog.toml, refresh it on a machine with Chrome:
#   make SUITE=taiwan BUILD_DIR=<dir> PMTILES=<.pmtiles> DEM_PMTILES=<dem .pmtiles> legend_samples legend
#   cp <dir>/legend_detail.pdf docs/legend/legend_detail.pdf
STYLE_LEGEND_PDF := $(ROOT_DIR)/docs/legend/legend_detail.pdf

#==============================================================================
# Style Build Macros
#==============================================================================

# These macros define reusable patterns for building style ZIP files.
# Usage: $(eval $(call STYLE_SIMPLE,target_name,zip_file,src_dir,build_subdir,xml_name))
# Usage: $(eval $(call STYLE_WITH_DOCS,target_name,zip_file,src_dir,build_subdir,xml_name,pdf_name,png_name))
# Usage: $(eval $(call STYLE_LOCUS,target_name,zip_file,src_dir,build_subdir,xml_name,pdf_name,png_name))

# STYLE_SIMPLE: Basic style without documentation files
# $1 = target name (e.g., bn_style)
# $2 = zip file variable (e.g., BN_STYLE)
# $3 = source directory (e.g., styles/mapsforge_bn)
# $4 = build subdirectory name (e.g., mapsforge_bn)
# $5 = XML file name (e.g., MOI_OSM_BN.xml)
define STYLE_SIMPLE
$1_VAR := $$(BUILD_DIR)/$2.zip

.PHONY: $1 $$($1_VAR)
$1: $$($1_VAR)
$$($1_VAR):
	date +'DS: %H:%M:%S $$(shell basename $$@)'
	[ -n "$$(BUILD_DIR)" ]
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$4
	mkdir -p $$(BUILD_DIR)
	cp -a $3 $$(BUILD_DIR)/$4
	cat $3/$5 | \
		$$(SED_CMD) -e "s/__version__/$$(VERSION)/g" > $$(BUILD_DIR)/$4/$5
	cd $$(BUILD_DIR)/$4 && $$(ZIP_CMD) $$@ *
endef

# STYLE_WITH_DOCS: Style with PDF and PNG documentation
# $1 = target name (e.g., mapsforge_style)
# $2 = zip file variable (e.g., MOI_OSM_Taiwan_TOPO_Rudy_style)
# $3 = source directory (e.g., styles/mapsforge_style)
# $4 = build subdirectory name (e.g., mapsforge_style)
# $5 = XML file name (e.g., MOI_OSM.xml)
# $6 = PDF output name (e.g., MOI_OSM.pdf)
# $7 = PNG output name (e.g., MOI_OSM.png)
define STYLE_WITH_DOCS
$1_VAR := $$(BUILD_DIR)/$2.zip

.PHONY: $1 $$($1_VAR)
$1: $$($1_VAR)
$$($1_VAR):
	date +'DS: %H:%M:%S $$(shell basename $$@)'
	[ -n "$$(BUILD_DIR)" ]
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$4
	mkdir -p $$(BUILD_DIR)
	cp -a $3 $$(BUILD_DIR)/$4
	cat $3/$5 | \
		$$(SED_CMD) -e "s/__version__/$$(VERSION)/g" > $$(BUILD_DIR)/$4/$5
	cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$4/$6
	cp docs/MOI_OSM.png $$(BUILD_DIR)/$4/$7
	cd $$(BUILD_DIR)/$4 && $$(ZIP_CMD) $$@ *
endef

# STYLE_LOCUS: Locus-style packaging (zip contains folder/)
# $1 = target name (e.g., locus_style)
# $2 = zip file variable (e.g., MOI_OSM_Taiwan_TOPO_Rudy_locus_style)
# $3 = source directory (e.g., styles/locus_style)
# $4 = build subdirectory name / install name (e.g., MOI_OSM_Taiwan_TOPO_Rudy_style)
# $5 = XML file name (e.g., MOI_OSM.xml)
# $6 = PDF output name (e.g., MOI_OSM.pdf)
# $7 = PNG output name (e.g., MOI_OSM.png)
define STYLE_LOCUS
$1_VAR := $$(BUILD_DIR)/$2.zip

.PHONY: $1 $$($1_VAR)
$1: $$($1_VAR)
$$($1_VAR):
	date +'DS: %H:%M:%S $$(shell basename $$@)'
	[ -n "$$(BUILD_DIR)" ]
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$4
	mkdir -p $$(BUILD_DIR)
	cp -a $3 $$(BUILD_DIR)/$4
	cat $3/$5 | \
		$$(SED_CMD) -e "s/__version__/$$(VERSION)/g" > $$(BUILD_DIR)/$4/$5
	cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$4/$6
	cp docs/MOI_OSM.png $$(BUILD_DIR)/$4/$7
	cd $$(BUILD_DIR) && $$(ZIP_CMD) $$@ $4/
endef

# STYLE_TRANSFORM: Style with custom sed transformations and resource renaming
# $1 = target name (e.g., hs_style)
# $2 = zip file variable (e.g., MOI_OSM_Taiwan_TOPO_Rudy_hs_style)
# $3 = build subdirectory name (e.g., mapsforge_hs)
# $4 = resource rename suffix (e.g., moiosmhs_res)
# $5 = output XML name (e.g., MOI_OSM.xml)
# $6 = additional sed commands (e.g., empty or -e "s,<!-- hillshading -->,<hillshading />,g")
# $7 = PDF output name (optional, e.g., MOI_OSM.pdf)
# $8 = PNG output name (optional, e.g., MOI_OSM.png)
define STYLE_TRANSFORM
$1_VAR := $$(BUILD_DIR)/$2.zip

.PHONY: $1 $$($1_VAR)
$1: $$($1_VAR)
$$($1_VAR):
	date +'DS: %H:%M:%S $$(shell basename $$@)'
	[ -n "$$(BUILD_DIR)" ]
	-rm -f $$@
	-rm -rf $$(BUILD_DIR)/$3
	mkdir -p $$(BUILD_DIR)/$3
	cp -a styles/mapsforge_style/License.txt $$(BUILD_DIR)/$3
	cp -a styles/mapsforge_style/moiosm_res $$(BUILD_DIR)/$3/$4
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$$(SED_CMD) \
			-e "s/__version__/$$(VERSION)/g" \
			-e "s/file:moiosm_res/file:$4/g" \
			-e "s,file:/moiosm_res,file:/$4,g" \
			$6 \
		> $$(BUILD_DIR)/$3/$5
	$(if $7,cp $$(STYLE_LEGEND_PDF) $$(BUILD_DIR)/$3/$7)
	$(if $8,cp docs/MOI_OSM.png $$(BUILD_DIR)/$3/$8)
	cd $$(BUILD_DIR)/$3 && $$(ZIP_CMD) $$@ *
endef

.PHONY: styles
styles:
	$(MAKE) mapsforge_style lite_style hs_style locus_style twmap_style bn_style dn_style tn_style extra_style

#==============================================================================
# Style Target Instantiations
#==============================================================================
# Using the style macros defined above to create style build targets.
# Each $(eval $(call ...)) instantiates a style target with the given parameters.

# mapsforge_style: Main mapsforge style with documentation
$(eval $(call STYLE_WITH_DOCS,mapsforge_style,MOI_OSM_Taiwan_TOPO_Rudy_style,styles/mapsforge_style,mapsforge_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))
MAPSFORGE_STYLE := $(mapsforge_style_VAR)

# locus_style: Locus-specific style packaging
$(eval $(call STYLE_LOCUS,locus_style,MOI_OSM_Taiwan_TOPO_Rudy_locus_style,styles/locus_style,MOI_OSM_Taiwan_TOPO_Rudy_style,MOI_OSM.xml,MOI_OSM.pdf,MOI_OSM.png))

# lite_style: Lite version with hillshading enabled and simplified contours
# This has custom sed transformations that don't fit the standard macro
LITE_STYLE := $(BUILD_DIR)/MOI_OSM_Taiwan_TOPO_Lite_style.zip

.PHONY: lite_style $(LITE_STYLE)
lite_style: $(LITE_STYLE)
$(LITE_STYLE):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -f $@
	-rm -rf $(BUILD_DIR)/mapsforge_lite
	mkdir -p $(BUILD_DIR)/mapsforge_lite
	cp -a styles/mapsforge_style/License.txt $(BUILD_DIR)/mapsforge_lite
	cp -a styles/mapsforge_style/moiosm_res $(BUILD_DIR)/mapsforge_lite/moiosmlite_res
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$(SED_CMD) \
			-e "s/__version__/$(VERSION)/g" \
			-e "s/file:moiosm_res/file:moiosmlite_res/g" \
			-e "s,file:/moiosm_res,file:/moiosmlite_res,g" \
			-e "s,<!-- hillshading -->,<hillshading />,g" \
			-e "/-- contours-begin --/,/-- contours-end --/d" \
			-e "/-- contours-body --/ r styles/mapsforge_lite/Lite_contours.part" \
		> $(BUILD_DIR)/mapsforge_lite/MOI_OSM_Lite.xml
	cp $(STYLE_LEGEND_PDF) $(BUILD_DIR)/mapsforge_lite/MOI_OSM_Lite.pdf
	cd $(BUILD_DIR)/mapsforge_lite && \
		$(ZIP_CMD) $@ *

# hs_style: Hillshading-enabled style variant
$(eval $(call STYLE_TRANSFORM,hs_style,MOI_OSM_Taiwan_TOPO_Rudy_hs_style,mapsforge_hs,moiosmhs_res,MOI_OSM.xml,-e "s$$(COMMA)<!-- hillshading -->$$(COMMA)<hillshading />$$(COMMA)g",MOI_OSM.pdf,MOI_OSM.png))
HS_STYLE := $(hs_style_VAR)

# bn_style: Basic night style
$(eval $(call STYLE_SIMPLE,bn_style,MOI_OSM_bn_style,styles/mapsforge_bn,mapsforge_bn,MOI_OSM_BN.xml))

# dn_style: Dark night style
$(eval $(call STYLE_SIMPLE,dn_style,MOI_OSM_dn_style,styles/mapsforge_dn,mapsforge_dn,MOI_OSM_DN.xml))

# extra_style: Extra style variant
$(eval $(call STYLE_SIMPLE,extra_style,MOI_OSM_extra_style,styles/extra,extra,MOI_OSM_EXTRA.xml))

# twmap_style: Taiwan map style
$(eval $(call STYLE_SIMPLE,twmap_style,MOI_OSM_twmap_style,styles/twmap_style,twmap_style,MOI_OSM_twmap.xml))

# tn_style: TN style with custom transformations
# This has custom sed transformations and extra resource copying that don't fit the standard macro
TN_STYLE := $(BUILD_DIR)/MOI_OSM_tn_style.zip

.PHONY: tn_style $(TN_STYLE)
tn_style: $(TN_STYLE)
$(TN_STYLE):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(BUILD_DIR)" ]
	-rm -f $@
	-rm -rf $(BUILD_DIR)/mapsforge_tn
	mkdir -p $(BUILD_DIR)/mapsforge_tn
	cp -a styles/mapsforge_style/License.txt $(BUILD_DIR)/mapsforge_tn
	cp -a styles/mapsforge_style/moiosm_res $(BUILD_DIR)/mapsforge_tn/tn_res
	cp styles/mapsforge_tn/tn_res/* $(BUILD_DIR)/mapsforge_tn/tn_res/
	cat styles/mapsforge_style/MOI_OSM.xml | \
		$(SED_CMD) \
			-e "s/__version__/$(VERSION)/g" \
			-e "s/file:moiosm_res/file:tn_res/g" \
			-e "s,file:/moiosm_res,file:/tn_res,g" \
			-e 's/outside="#FFFFFF"/outside="#00FFFFFF"/g' \
			-e "s,<!-- hillshading -->,<hillshading />,g" \
			-e "/TN-REMOVED-FROM/,/TN-REMOVED-TO/d" \
			-e "/-- coastlines-body --/ r styles/mapsforge_tn/coastlines.part" \
			-e 's/id="elmt-landcover" enabled="true"/id="elmt-landcover" enabled="false"/g' \
		> $(BUILD_DIR)/mapsforge_tn/MOI_OSM_TN.xml
	cd $(BUILD_DIR)/mapsforge_tn && \
		$(ZIP_CMD) $@ *
