# *Taiwan TOPO* Taiwan Hiking/Geocaching Maps

## Usage

    $ make SUITE=taiwan_bw gmapsupp   ### make a Garmin handheld map
    
    $ make SUITE=taiwan mapsforge   ### make a mapsforge map
    
    $ make SUITE=bbox REGION=陽明山 \
        TOP=25.24917 BOTTOM=25.11332 \
        LEFT=121.48012 RIGHT=121.63218 \ 
        mapsforge

    $ make SUITE=bbox REGION=kumano_kodo \
        DEM_NAME=AW3D30 READING_LANG=ja CODE_PAGE=65001 \
        ELEVATION_FILE=ele_kumano_kodo_10_100_500.pbf \
        ELEVATION_MIX_FILE=ele_kumano_kodo_10_100_500_mix.pbf \
        EXTRACT_FILE=japan-latest \
        TOP=35.0 BOTTOM=33.0 \
        LEFT=135.0 RIGHT=137.0 \
        mapsforge_zip poi_v2

    $ make SUITE=bbox_bc_dem REGION=kumano \
        DEM_NAME=AW3D READING_LANG=ja CODE_PAGE=65001 \
        ELEVATION_FILE=ele_kumano_kodo_10_100_500.pbf \
        EXTRACT_FILE=japan-latest \
        GMAPDEM=/home/rudychung/Works/taiwan-topo/hgt/kumano_hgtmix.zip \
        TOP=35.0 BOTTOM=33.0 \
        LEFT=135.0 RIGHT=137.0 \
        gmap nsis

    $ make SUITE=bbox_odc_dem REGION=kumano \
        DEM_NAME=AW3D READING_LANG=ja CODE_PAGE=65001 \
        ELEVATION_FILE=ele_kumano_kodo_10_100_500.pbf \
        EXTRACT_FILE=japan-latest \
        GMAPDEM=/home/rudychung/Works/taiwan-topo/hgt/kumano_hgtmix.zip \
        TOP=35.0 BOTTOM=33.0 \
        LEFT=135.0 RIGHT=137.0 \
        gmapsupp_zip

## Docker Usage

Build the Docker image with your user ID to avoid permission issues:

```bash
./tools/docker-build
```

Using the Wrapper Script:

```bash
./tools/docker-make SUITE=taiwan mapsforge
./tools/docker-make            # list the entry points
```

How the build is organized (`mk/*.mk`, the data flow, the caches):
[docs/BUILD.md](docs/BUILD.md).

Running Make Commands Directly:

```bash
docker run --rm \
  -v "$(pwd):/workspace" \
  -u builder \
  taiwan-topo:latest \
  make SUITE=taiwan mapsforge
```

## SUITE list

* Garmin GMAP Maps
  * `taiwan_bw`: Taiwan region, bw style
  * `taiwan_odc`: Taiwan region, odc style
  * `bbox_bw`: Bonding Box, bw style (TOP/BOTTOM/LEFT/RIGHT)
  * `bbox_odc`: Bonding Box, odc style (TOP/BOTTOM/LEFT/RIGHT)
* Mapsforge Maps
  * `taiwan`: Taiwan
  * `bbox`: Bonding Box with coords (TOP/BOTTOM/LEFT/RIGHT)

## target list

* `all`
  * for Garmin GMAP, it is `gmap`, `gmapsupp`, `nsis`
  * for Mapsforge, it is `mapsforge`, `mapsforge_style`
* `distclean`
  * clean every thing, include downloaded maps
* `clean`
  * clean compilation stuff
* `install`
  * develping use, copy GMAP .img file to $INSTALL_DIR
* `drop`
  * daily build use, copy `all` targets to $INSTALL_DIR
* `gmap`
  * macOS installer
* `gmapsupp`
  * Garmin handheld gmapsupp.img
* `nsis`
  * Windows installer
* `mapsforge`
  * Mapsforge map
* `mapsforge_style`
  * Mapsforge style
* `taginfo`
  * regenerate `docs/taginfo.json`, see [Taginfo](#taginfo)

## Taginfo

魯地圖登記在 [Taginfo Projects](https://taginfo.openstreetmap.org/projects)（#65），讓 OSM 社群查得到地圖讀了哪些 tag。taginfo 每天從 GitHub 抓 `docs/taginfo.json`：

    https://raw.githubusercontent.com/alpha-rudy/taiwan-topo/master/docs/taginfo.json

所以**更新 taginfo 只要 commit 並 push 到 master**，不用再去 taginfo-projects 開 PR。只有這個網址變了（repo 或分支改名、改由別的網站提供）才要去改 [taginfo-projects](https://github.com/taginfo/taginfo-projects) 的 `project_list.txt`。

`docs/taginfo.json` 由 `tools/generate_taginfo.py` 從 `osm_scripts/tag-mapping.xml` 產生：

* **自動：** `make taginfo` 在 tag-mapping.xml 或產生器變動時重新產生，`make daily` 每天會先跑它。看到 `git status` 裡 `docs/taginfo.json` 有修改，檢查內容後 commit、push 即可。daily build 開始前會重置工作目錄，所以這個修改只留到下一次 daily build；沒 commit 的話，之後每次 daily 都會再產生一次。
* **手動：** 產生器不讀 `osm_scripts/process_osm.py` 和 precompiled 圖層，下列情況要自己改 `tools/generate_taginfo.py`，再跑 `make taginfo`：
  * process_osm.py 開始讀新的 OSM tag → 加進 `EXTRA_TAGS`
  * process_osm.py 或 precompiled 圖層造出新的 tag，又寫進了 tag-mapping.xml → 加進 `SYNTHETIC_KEYS` 或 `SYNTHETIC_TAGS`，免得把不是 OSM 的 tag 報給 taginfo

The maps are listed on [Taginfo Projects](https://taginfo.openstreetmap.org/projects) (#65), which fetches `docs/taginfo.json` from the raw GitHub URL above every day: **committing and pushing it to master updates taginfo**. Only a new URL needs a change to `project_list.txt` in [taginfo-projects](https://github.com/taginfo/taginfo-projects).

`make taginfo` (also run by `make daily`) regenerates the file from `osm_scripts/tag-mapping.xml` when the mapping or `tools/generate_taginfo.py` changes; review the diff, then commit and push. The generator does not read `osm_scripts/process_osm.py` or the precompiled layers: when process_osm.py starts reading an OSM tag, add it to `EXTRA_TAGS`; when the build makes up a tag that the mapping lists, add it to `SYNTHETIC_KEYS` / `SYNTHETIC_TAGS`.

## 給 App 開發者 / For app developers

魯地圖歡迎 App 使用，免費或收費、有沒有廣告都可以，只要遵守以下幾點：

1. **不透過下載魯地圖收費。** 地圖檔、DEM 與樣式（theme）都可以讓使用者在 App 內直接下載，但不能對下載本身收費。
2. **標明出處。** 在 App 中標示魯地圖，並附上說明網頁 https://rudymap.tw 。
3. **下載一律連 https://rudymap.tw 。** 不要直接連鏡像站；rudymap.tw 會依各站狀況分流。
4. **User-Agent 帶上 App 名稱。** 格式是 `AppName/版本 (+聯絡網址)`，例如 `MyHikingApp/2.1.0 (+https://example.com/contact)`。查詢更新與實際下載的請求都要帶。查有沒有新版用 HEAD，每個檔案只 GET 一次，續傳直接連轉址後的鏡像站網址。細節見 https://oslab.tw/rudymap/developers 。

樣式 zip 裡另有給 App 讀的圖例 `legend.json`，以及每項一張的 SVG 圖示，格式見 [docs/legend/legend_json.md](docs/legend/legend_json.md)。

其他問題請開 issue。

Apps are welcome to use Rudy Map, free or paid, with or without ads, as long as they:

1. **Do not charge for downloading Rudy Map.** Users may download the maps, DEM and themes from inside the app, but the download itself must not be sold.
2. **Credit Rudy Map** in the app, with a link to https://rudymap.tw .
3. **Download through https://rudymap.tw**, never from a mirror directly; rudymap.tw spreads downloads across the mirrors.
4. **Name the app in the User-Agent**, as `AppName/version (+contact URL)`, e.g. `MyHikingApp/2.1.0 (+https://example.com/contact)`, on both update checks and downloads. Check for updates with HEAD, GET each file once, and resume against the mirror URL you were redirected to. Details: https://oslab.tw/rudymap/developers .

The style zips also carry the legend as data for apps, `legend.json` with an SVG swatch per item; its format is in [docs/legend/legend_json.md](docs/legend/legend_json.md) (in Chinese).

For anything else, please open an issue.
