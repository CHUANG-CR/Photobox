# Photobox — 個人攝影管理、EXIF 分析與網頁作品集工具

以 Bash Shell 打造的輕量個人攝影管理工具：啟動時自動縮圖、清除 GPS 定位與校準快門時間、管理每張照片的評分、標籤與拍攝地點備註、分析自身拍攝習慣，並更新可部署於 GitHub Pages 的離線靜態相簿。

---

## 核心功能

### 啟動時自動執行
* **自動縮圖最佳化（`Scripts/optimize-photos.sh`）**：遞迴檢查 `Gallery/` 內長邊超過 `2560px` 的 `.JPG` / `.JPEG`，以 Pillow 高品質等比例縮小（LANCZOS、品質 `92`、`4:4:4` 無色度降採樣、漸進式 JPEG）並在體積確實縮減時覆蓋原檔（保留完整 EXIF 與 ICC 色彩設定檔，已縮過的照片不重複壓縮；未安裝 Pillow 時自動略過）。
* **自動清除 GPS 定位（`Scripts/strip-gps.sh`）**：遞迴偵測含 GPS 座標或定位資訊的照片，透過 `exiftool` 無損移除 EXIF／XMP 內的 GPS 標籤（不重新壓縮畫質，保留拍攝時間、曝光參數、機身與檔案 `mtime`；未安裝 `exiftool` 時自動略過）。
* **自動時間軸校準（`Scripts/fix-time.sh`）**：若照片缺少或含有無效的 EXIF 拍攝時間，會自動嘗試從 `IMG_YYYYMMDD_HHMMSS*` 格式檔名提取時間並透過 `exiftool` 回寫 `DateTimeOriginal` 與 `CreateDate`；接著依有效拍攝時間透過 `touch -t` 同步校準檔案系統修改時間（`mtime`）。

### 互動選單功能
1. **標籤、評分與資訊欄（`Scripts/meta-mgr.sh`）**：管理 `Data/photo-meta.db`（格式：`檔名|作品標題|星等|標籤|拍攝地點`），支援依 EXIF 設備篩選照片、置中表格瀏覽（依星等由高到低、同星等依檔名排序）、新增／更新（儲存時自動補齊設備流水號檔名並依主標籤搬移至 `Portrait`／`Vehicle`／`Architecture`／`Street`，寫入時自動依檔名排序）、關鍵字（搜尋檔名、標題、標籤與地點）或最低星等查詢，以及刪除紀錄（不刪除原照片）。
2. **拍攝習慣分析（`Scripts/exif-analyze.sh`）**：依檔名排序輸出全部照片拍攝參數總表（時間、焦段、光圈、快門、ISO、構圖、機身）、拍攝習慣統計儀表板（橫直圖比例與 ISO 區間／常用焦段／常用光圈 ASCII 長條圖），並支援依 ISO 下限或焦段區間條件篩選。
3. **靜態網頁相簿（`Scripts/build-gallery.sh`）**：整合 EXIF 參數與資訊欄（可篩選全部照片、喜愛程度 5 星或 Canon-R50），依**主題（人像 → 載具 → 建築 → 街拍 → 其他）→ 星等由高到低 → 拍攝時間由新到舊**排列作品卡片，直接更新 `Gallery/index.html` 的標題、統計摘要與照片卡片，保留既有 CSS／JS 自訂樣式；若尚無相簿則自動建立（支援燈箱放大與 `Esc` 關閉，完成後若環境支援 `xdg-open` 可直接開啟瀏覽）。

---

## 目錄結構

```text
Photobox/
├── photobox.sh              # 主程式與互動選單
├── README.md                # 專案說明文件
├── Data/
│   └── photo-meta.db        # 照片標題、星等、標籤與拍攝地點資料庫
├── Gallery/
│   ├── index.html           # 靜態網頁相簿（支援燈箱放大）
│   └── <主題分類>/          # 依拍攝主題分類的照片資料夾（Portrait / Vehicle / Architecture / Street）
├── Library/
│   └── utils.sh             # 共用驗證、內建 EXIF 解析、編碼與自動置中表格函式
└── Scripts/
    ├── optimize-photos.sh   # 啟動自動縮圖最佳化
    ├── strip-gps.sh         # 啟動自動清除照片 GPS 定位資訊
    ├── fix-time.sh          # 啟動自動補齊 EXIF 時間與校準檔案 mtime
    ├── meta-mgr.sh          # 標籤、評分與拍攝地點資料庫管理
    ├── exif-analyze.sh      # EXIF 參數總表、統計儀表板與條件篩選
    └── build-gallery.sh     # 靜態網頁相簿更新／建立
```

---

## 快速開始

### 1. 相依套件（選配）
核心功能（資訊欄、EXIF 讀取與習慣分析、檔案時間校準、網頁相簿更新）皆內建純 Shell (`dd + od + awk`) JPG/EXIF 解析器，**免安裝外部套件即可直接執行**（支援 Linux 與 FreeBSD）。

若需啟用自動縮圖最佳化（`python3-pil`），或啟用 GPS 定位自動清除、加速大量照片掃描與缺失 EXIF 時間回寫（`libimage-exiftool-perl`），可選裝：
```bash
sudo apt update && sudo apt install -y libimage-exiftool-perl python3-pil
```

### 2. 放入照片
將欲整理的 `.JPG` / `.JPEG` 照片直接複製到 `Gallery/`（新增資訊欄時會自動改名流水號並依主題搬移至子資料夾；建議原始高解析度照片另行備份）：
```bash
cp /你的照片路徑/*.JPG ./Gallery/
```

### 3. 賦予執行權限並啟動
```bash
chmod +x photobox.sh Scripts/*.sh
./photobox.sh
```

進入主選單後依數字 `1`～`3` 操作各項功能，按 `0` 安全離開。

#### 環境變數設定（選用）
| 環境變數 | 預設值 | 說明 |
| --- | --- | --- |
| `PHOTOBOX_MAX_EDGE` | `2560` | 自動縮圖的長邊像素上限 |
| `PHOTOBOX_JPEG_QUALITY` | `92` | 自動縮圖輸出的 JPEG 壓縮品質 |
| `PHOTOBOX_KEEP_GPS` | `0` | 設為 `1` 時停用啟動自動清除 GPS 定位 |
| `PHOTOBOX_FORCE_BUILTIN_EXIF` | `0` | 設為 `1` 時強制使用內建純 Shell EXIF 解析器 |

範例：
```bash
PHOTOBOX_MAX_EDGE=3840 PHOTOBOX_JPEG_QUALITY=92 ./photobox.sh
```

### 4. 部署至 GitHub Pages
將專案推送至 GitHub 後，於倉庫的 **Settings → Pages** 選擇 `main` 分支的 `/ (root)`，即可透過 `https://<你的帳號>.github.io/Photobox/Gallery/` 瀏覽線上相簿。
