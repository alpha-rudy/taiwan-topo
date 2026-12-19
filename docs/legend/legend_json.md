# legend.json：給 App 讀的圖例

魯地圖的樣式 zip 裡，PDF 圖例旁邊有一份 `legend.json`，另有 `legend/` 目錄，裡面每項一張 SVG 圖示。App 可以拿它們做自己的圖例畫面。

- **在哪裡**：Mapsforge 樣式 zip（含 hs、Lite、Locus 版）與 `rudymap_pmtiles_style.zip` 都有，跟主題 XML 或 `style.json` 放在同一層。每次發版都由 `tools/build_legend.py --json-dir` 重新產生，內容跟樣式同版。
- **涵蓋哪一套樣式**：圖例描述的是魯地圖主題 `MOI_OSM.xml`。向量版的 `style.json` 是從同一份主題轉出來的，所以兩版共用這一份，每一項另外標出向量版有沒有畫。
- **語言**：文字目前只有繁體中文，語言寫在頂層的 `language`。

## 頂層

| 欄位 | 內容 |
|---|---|
| `format` | 固定是 `"rudymap-legend"` |
| `format_version` | 格式版本，目前是 `1`。只加欄位不會升版；改名、刪欄位或改變既有欄位的意思才會升版 |
| `version` | 樣式的版本，跟同一個 zip 裡的樣式相同 |
| `theme` | 圖例依據的主題檔，`"MOI_OSM.xml"` |
| `language` | 文字的語言，`"zh-Hant"` |
| `categories` | 分類，依顯示順序排列：`id`、`name`、`description` |
| `colors`、`shapes` | `items` 裡 `colors`、`shapes` 各個值的名稱：`id`、`name` |
| `items` | 圖例項目，依顯示順序排列 |

## 每一項（`items`）

| 欄位 | 內容 |
|---|---|
| `id` | 項目代號 |
| `category` | 所屬分類的 `id` |
| `name`、`description` | 名稱與說明 |
| `geometry` | `point`、`line` 或 `area` |
| `match` | 地圖檔裡被畫成這個符號的資料：`element` 是 `node` 或 `way`；`closed` 是 `yes`（面）、`no`（線）或 `any`；`tags` 是標籤，值是 `*` 表示要有這個標籤、值不拘 (例如山屋要有 `name` 才畫)。大多是 OSM 原本的標籤，有些是建置時加的（例如 `zl`、`highlight`、`survey_point`），不一定能在 OSM 上直接查到。`tags` 是畫圖示時用的一組代表性標籤，不是完整的篩選條件：有些值只是範例 (例如百岳的 `ele`、國道的 `ref`)，地圖上換成別的值也畫成同一個符號 |
| `search_terms` | 搜尋用的別名 |
| `core` | 是否列入登山常用的速查表 |
| `min_zoom` | 主題 XML 裡畫這個符號的規則最早從這一級縮放開始 (不算文字)，0 表示主題沒有限制。這是主題的下限，不是地物實際出現的縮放：地圖檔本身可能更晚才收這種地物 (Mapsforge 地圖看 `osm_scripts/tag-mapping.xml` 的 `zoom-appear`，例如溪流要到 12；向量版看 `osm_scripts/pmtiles/process.lua`)。同一種地物在不同縮放可能畫成不同樣子，所以不一定是圖示上的這個樣子 |
| `layers` | 主題選單裡控制這一項的圖層：`id` 是主題 XML 裡 `<layer id>` (預設樣式 `elmt-hiking` 底下的 overlay，例如 `elmt-surveypoint-h`)、`name`，以及預設是否開啟（`default_on`）。預設關閉的項目，使用者要先在主題選單打開該圖層才看得到 |
| `vector` | 向量版 `style.json` 有沒有畫：`drawn` 是 `yes`、`partial`（只畫了一部分）或 `no`；`note` 是 `partial`、`no` 的原因，`yes` 時為 `null`；`style_layers` 是同一包 zip 裡 `style.json` 畫這一項的圖層 `id`（照 `style.json` 的順序，含只畫文字的圖層），`drawn` 是 `no` 時為空陣列。用法見下方「點地圖看是什麼」 |
| `swatch` | 圖示的路徑，相對於 `legend.json`，例如 `legend/poi_trailhead.svg`。圖示跟網頁版圖例是同一張，136×74，帶淺色底 |
| `colors`、`shapes` | 用顏色、形狀找符號時的分類，值的名稱見頂層 |
| `example` | 實景範例位置：`place`、`lat`、`lon`、`zoom`；沒有範例時為 `null` |

## 點地圖看是什麼

向量版地圖 (MapLibre) 上點一下，`queryRenderedFeatures` 回傳的每個地物帶著畫它的圖層 `layer.id`，拿去找 `style_layers` 含這個 `id` 的項目，就知道點到的是圖例的哪一項。網頁和 App 建議用同一套挑法：

1. 先查手指正下方那一點畫到的地物。裡面有 `style_layers` 裡的點或線 (圖層不是 `fill`，也不是只畫文字) 時，就用這一點的結果。沒有的話 (只碰到面、只碰到文字或什麼都沒碰到)，改查手指旁邊的小範圍，細的步道、等高線常在這裡才碰得到；小範圍裡也沒有 `style_layers` 裡的地物 (只畫文字的不算) 時，再擴大到手指大小的範圍。範圍多大由網頁或 App 自己決定 (例如網頁 6 px 與 12 px)。
2. 照 `queryRenderedFeatures` 的順序 (上層先)，只畫文字、沒有圖示的地物 (路名、地名) 排到最後。
3. 一個圖層同時屬於好幾項時 (例如各級產業道路共用同一組線)，拿各項 `match.tags` 跟地物的屬性逐一比：地物有這個屬性時，值相同算吻合；值不同時，要另一個候選項目的這個屬性正好是地物的值，才算矛盾，這一項不留，否則只是缺 (`match.tags` 只寫代表的值，例如 `sac_scale=mountain_hiking` 的步道，候選項目裡沒有這個值，`sac_scale=hiking` 的「登山步道」就只是缺；`*` 和數字只看有沒有這個屬性)；地物沒有這個屬性時，值等於地物的 `class` 或 `subclass` 也算吻合 (例如 `highway=path` 在圖磚裡是 `class=path`)，否則只是缺，不算矛盾。沒有矛盾的項目裡，留下吻合最多的，一樣多時留缺得最少的；每一項都矛盾時全部留著。只畫文字的圖層不一樣：要有一項沒有矛盾、而且至少吻合一個屬性，才列出這個地物，否則不列 (例如人行道 `class=footway` 的路名，跟共用這個文字圖層的登山步道、困難步道、階梯都對不上；路名旁邊的線會在規則 1 的小範圍裡查到)。
4. 同一項只列一次，依序列出。

`style_layers` 只對同一版的 `style.json` 有效：`legend.json` 的 `version` 跟 `style.json` 的 `metadata["taiwan-topo:version"]` 不同時不要用它 (`style.json` 頂層的 `version` 是 MapLibre 樣式規格的版本 `8`，不是這個)。預設關閉的圖層沒畫在地圖上，點不到。

## 圖示的 SVG

圖示只用常見的 SVG 寫法，App 端的 SVG 套件也畫得出來（Flutter 的 `vector_graphics` 編譯器逐張驗證過）：沒有內嵌 SVG 的 data URI，沒有 `<textPath>`、`paint-order`、`<style>`、filter、mask、marker。文字用 `sans-serif`，字寬依各平台的系統字型而略有不同。
