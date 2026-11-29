# Inputs fetched from the network into DOWNLOAD_DIR.

$(BOUNDS_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	wget -O $@ https://www.thkukuk.de/osm/data/bounds-latest.zip

$(SEA_ZIP):
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(DOWNLOAD_DIR)
	wget -O $@ https://www.thkukuk.de/osm/data/sea-latest.zip

ELEVATIONS_URL := http://moi.kcwu.csie.org/osm_elevations
$(ELEVATION):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(ELEVATIONS_DIR)
	cd $(ELEVATIONS_DIR) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_FILE) -o $(ELEVATION_FILE) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_FILE).md5 -o $(ELEVATION_FILE).md5 && \
		md5sum -c $(ELEVATION_FILE).md5

$(ELEVATION_MIX):
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(ELEVATIONS_DIR)/marker
	cd $(ELEVATIONS_DIR)/marker && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_MIX_FILE) -o $(ELEVATION_MIX_FILE) && \
		curl --fail --location $(ELEVATIONS_URL)/$(ELEVATION_MIX_FILE).md5 -o $(ELEVATION_MIX_FILE).md5 && \
		md5sum -c $(ELEVATION_MIX_FILE).md5

# Determine EXTRACT_URL and download method based on the EXTRACT_FILE
ifeq ($(EXTRACT_FILE),taiwan-latest)
EXTRACT_URL := http://osm.kcwu.csie.org/download/tw-extract/recent
$(EXTRACT).o5m:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	cd $(EXTRACT_DIR) && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file $(EXTRACT_URL)/$(EXTRACT_FILE).o5m.zst && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file $(EXTRACT_URL)/$(EXTRACT_FILE).o5m.zst.md5 && \
		md5sum -c $(EXTRACT_FILE).o5m.zst.md5 && \
		zstd --decompress --rm $(EXTRACT_FILE).o5m.zst
else
EXTRACT_URL ?= https://download.geofabrik.de/asia
$(EXTRACT).o5m:
	date +'DS: %H:%M:%S $(shell basename $@)'
	[ -n "$(REGION)" ]
	mkdir -p $(dir $@)
	cd $(EXTRACT_DIR) && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file -o $(EXTRACT_FILE).osm.pbf $(EXTRACT_URL)/$(EXTRACT_FILE).osm.pbf && \
		aria2c -x 5 --allow-overwrite=true --auto-file-renaming=false --remove-control-file -o $(EXTRACT_FILE).osm.pbf.md5 $(EXTRACT_URL)/$(EXTRACT_FILE).osm.pbf.md5 && \
		md5sum -c $(EXTRACT_FILE).osm.pbf.md5 && \
		$(OSMCONVERT_CMD) $(EXTRACT_FILE).osm.pbf -o=$(EXTRACT_FILE).o5m
endif

$(LAND_POLYGONS_DIR)/land-polygons-split-4326.zip:
	date +'DS: %H:%M:%S $(shell basename $@)'
	mkdir -p $(LAND_POLYGONS_DIR)
	wget -O $@ $(LAND_POLYGONS_URL)

$(LAND_POLYGONS_SHP): $(LAND_POLYGONS_DIR)/land-polygons-split-4326.zip
	cd $(LAND_POLYGONS_DIR) && $(UNZIP_CMD) land-polygons-split-4326.zip
	touch $@
