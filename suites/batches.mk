# The batches: the suites each <region>_suites builds, in this order, into
# build-<region>, before installing the region (SUITE_BUILD in mk/suite.mk, run
# by tools/build-suites.sh). A region's DEM suites come before its no-DEM
# siblings, which then clone the compiled Garmin tiles (tools/gmap-build.sh).

# Taiwan: the weekly release (docker/build.sh suites), installed into
# INSTALL_DIR. taiwan_bw_en runs last to keep taiwan_bc's background NSIS build
# overlapped.
TAIWAN_SUITES := taiwan taiwan_lite taiwan_bc_dem taiwan_odc_dem \
                 taiwan_bc_dem_en taiwan_bc taiwan_bw_dem taiwan_bw \
                 taiwan_odc taiwan_bw_en
$(eval $(call SUITE_BUILD,taiwan,TAIWAN_SUITES,$(INSTALL_DIR),taiwan))

# Taipei: taipei (mapsforge) + taipei_bc (gmap) cover both build paths; built
# without an install.
TAIPEI_SUITES := taipei taipei_bc
.PHONY: taipei_suites
taipei_suites:
	set -e; $(foreach suite,$(TAIPEI_SUITES),$(MAKE) BUILD_DIR=$(ROOT_DIR)/build-taipei SUITE=$(suite) all;)

# The overseas regions, each installed into install-<region>
OVERSEAS_REGIONS := annapurna alps_core alps_western alps_eastern alps_fareast \
                    elbrus fujisan kashmir kumano nikko_oze yakushima shikoku \
                    kita_alps chuo_alps minami_alps moscow saint_petersburg \
                    hong_kong jeju
# The ones world_suites (docker/build.sh world) builds, in this order
WORLD_REGIONS := annapurna alps_core alps_western alps_eastern alps_fareast \
                 elbrus fujisan kashmir kumano nikko_oze

ANNAPURNA_SUITES := annapurna annapurna_bc_dem annapurna_bc_dem_en
ALPS_CORE_SUITES := alps_core alps_core_bc_dem alps_core_bc_dem_en
ALPS_WESTERN_SUITES := alps_western alps_western_bc_dem alps_western_bc_dem_en
ALPS_EASTERN_SUITES := alps_eastern alps_eastern_bc_dem alps_eastern_bc_dem_en
ALPS_FAREAST_SUITES := alps_fareast alps_fareast_bc_dem alps_fareast_bc_dem_en
ELBRUS_SUITES := elbrus elbrus_bc_dem elbrus_bc_dem_en
FUJISAN_SUITES := fujisan fujisan_bc_dem fujisan_bc_dem_en
KASHMIR_SUITES := kashmir kashmir_bc_dem kashmir_bc_dem_en
KUMANO_SUITES := kumano kumano_bc_dem kumano_bc_dem_en
NIKKO_OZE_SUITES := nikko_oze nikko_oze_bc_dem nikko_oze_bc_dem_en
YAKUSHIMA_SUITES := yakushima yakushima_bc_dem yakushima_bc_dem_en
SHIKOKU_SUITES := shikoku shikoku_bc_dem shikoku_bc_dem_en
KITA_ALPS_SUITES := kita_alps kita_alps_bc_dem kita_alps_bc_dem_en
CHUO_ALPS_SUITES := chuo_alps chuo_alps_bc_dem chuo_alps_bc_dem_en
MINAMI_ALPS_SUITES := minami_alps minami_alps_bc_dem minami_alps_bc_dem_en
MOSCOW_SUITES := moscow moscow_bc moscow_bc_en
SAINT_PETERSBURG_SUITES := saint_petersburg saint_petersburg_bc saint_petersburg_bc_en
HONG_KONG_SUITES := hong_kong hong_kong_bc_dem hong_kong_bc_dem_en
JEJU_SUITES := jeju jeju_bc_dem jeju_bc_dem_en

$(foreach r,$(OVERSEAS_REGIONS),$(eval $(call SUITE_BUILD,$r,$(call UPPER,$r)_SUITES,$(ROOT_DIR)/install-$r,$r)))
