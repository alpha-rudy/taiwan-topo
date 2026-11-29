# Suite selection. SUITE=<name> loads suites/<region>/<name>.mk, after the
# settings all the region's suites share (suites/<region>/region.mk); a suite
# of no region (exp) is suites/<name>.mk.

#==============================================================================
# Suite Build Macro
#==============================================================================
# $(eval $(call SUITE_BUILD,<region>,<SUITES variable>,<install dir>,<install suite>))
# defines <region>_suites: tools/build-suites.sh builds the suites in the order
# listed into build-<region>, overlapping light packaging with the heavy steps,
# then installs <install suite> (the region's base suite) into <install dir>.
# Set PARALLEL_GMAPSUPP=0 / PARALLEL_NSIS=0 / PARALLEL_PMTILES=0 to build that
# target in the foreground instead.
PARALLEL_GMAPSUPP ?= 1
PARALLEL_NSIS ?= 1
PARALLEL_PMTILES ?= 1

define SUITE_BUILD
.PHONY: $(1)_suites
$(1)_suites:
	MAKE="$$(MAKE)" PARALLEL_GMAPSUPP=$$(PARALLEL_GMAPSUPP) PARALLEL_NSIS=$$(PARALLEL_NSIS) \
		PARALLEL_PMTILES=$$(PARALLEL_PMTILES) \
		$$(TOOLS_DIR)/build-suites.sh $$(ROOT_DIR)/build-$(1) "$(3)" "$(4)" $$($(2))
endef

ifneq ($(SUITE),)
SUITE_FILE := $(wildcard $(ROOT_DIR)/suites/*/$(SUITE).mk $(ROOT_DIR)/suites/$(SUITE).mk)
ifneq ($(strip $(words $(SUITE_FILE)) $(filter region batches,$(SUITE))),1)
$(error SUITE=$(SUITE): no such suite (suites/<region>/$(SUITE).mk or suites/$(SUITE).mk))
endif
-include $(dir $(SUITE_FILE))region.mk
include $(SUITE_FILE)
endif

# The batches (<REGION>_SUITES, <region>_suites, WORLD_REGIONS); they
# instantiate SUITE_BUILD above.
include $(ROOT_DIR)/suites/batches.mk

# Map display language (zh or en). Every suite sets MAP_LANG, which the command
# line may override; the shell's LANG is a locale and is not consulted.
ifneq ($(SUITE),)
ifeq ($(strip $(MAP_LANG)),)
$(error MAP_LANG is not set for SUITE=$(SUITE): set it in $(SUITE_FILE:$(ROOT_DIR)/%=%) or its region.mk, or pass MAP_LANG=zh|en)
endif
endif

READING_LANG ?= $(MAP_LANG)

# Garmin styles. A Garmin suite's STYLE_NAME (the name in its map files) picks
# its TYP file and the mkgmap styles of its PC (HR) and handheld (LR) maps,
# unless the suite sets them itself. "3D" names are the variants with DEM.
#                     TYP      HR_STYLE LR_STYLE
GARMIN_STYLE_camp   := basecamp basecamp swisspopo
GARMIN_STYLE_camp3D := basecamp basecamp swisspopo
GARMIN_STYLE_bw     := bw       basecamp swisspopo
GARMIN_STYLE_bw3D   := bw       basecamp swisspopo
GARMIN_STYLE_odc    := outdoorc basecamp swisspopo
GARMIN_STYLE_odc3D  := outdoorc basecamp swisspopo
GARMIN_STYLE_jing   := jing     jing     jing
# Each of the three is taken from the preset unless the suite or the command
# line sets it. A variable of the same name in the environment is ignored, as it
# was when every suite set all three with :=.
ifeq ($(filter file command override,$(firstword $(origin TYP))),)
TYP := $(word 1,$(GARMIN_STYLE_$(STYLE_NAME)))
endif
ifeq ($(filter file command override,$(firstword $(origin HR_STYLE))),)
HR_STYLE := $(word 2,$(GARMIN_STYLE_$(STYLE_NAME)))
endif
ifeq ($(filter file command override,$(firstword $(origin LR_STYLE))),)
LR_STYLE := $(word 3,$(GARMIN_STYLE_$(STYLE_NAME)))
endif
ifneq ($(STYLE_NAME),)
ifeq ($(and $(strip $(TYP)),$(strip $(HR_STYLE)),$(strip $(LR_STYLE))),)
$(error SUITE=$(SUITE): no Garmin style $(STYLE_NAME); add GARMIN_STYLE_$(STYLE_NAME) in mk/suite.mk or set TYP, HR_STYLE and LR_STYLE)
endif
endif

# A Garmin suite gives its MAPID in hex (MAPID_HEX := 1004); see mk/garmin.mk.
# One that sets MAPID itself keeps it.
ifneq ($(MAPID_HEX),)
MAPID := $(shell printf %d 0x$(MAPID_HEX))
ifneq ($(.SHELLSTATUS),0)
$(error SUITE=$(SUITE): MAPID_HEX := $(MAPID_HEX) is not a hex number (write 101e, not 0x101e))
endif
endif
