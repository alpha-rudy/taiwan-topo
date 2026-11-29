# Suite selection. SUITE=<name> picks suites/<region>/<name>.mk; every suite
# file is read, and each wraps its settings in ifeq ($(SUITE),<name>).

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

include $(sort $(wildcard $(ROOT_DIR)/suites/*/*.mk))

# The batches (<REGION>_SUITES, <region>_suites, OVERSEAS_REGIONS,
# WORLD_REGIONS); they
# instantiate SUITE_BUILD above.
include $(ROOT_DIR)/suites/batches.mk

# Map display language (zh or en). Every suite sets MAP_LANG, which the command
# line may override; the shell's LANG is a locale and is not consulted.
ifneq ($(SUITE),)
ifeq ($(strip $(MAP_LANG)),)
$(error MAP_LANG is not set for SUITE=$(SUITE): set it in suites/*/$(SUITE).mk or pass MAP_LANG=zh|en)
endif
endif

READING_LANG ?= $(MAP_LANG)
