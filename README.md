# Photobox — 個人攝影管理、EXIF 分析與網頁作品集工具

以 Bash Shell 打造的輕量個人攝影管理工具：自動縮圖與校準快門時間、記錄每張照片的評分與心得、分析自身拍攝習慣，並更新可部署於 GitHub Pages 的離線靜態相簿。

> 課程專題繳交與評分規格說明請見 [README.txt](./README.txt)。

---

## 核心功能

### 啟動時自動執行
* **自動縮圖最佳化（`Scripts/optimize-photos.sh`）**：檢查 `Gallery/` 內長邊超過 `1920px` 的 JPG，以高品質等比例縮小並覆蓋原檔（保留完整 EXIF 與 ICC 色彩設定檔，已縮過的照片不重複壓縮）。
* **自動時間軸校準（`Scripts/fix-time.sh`）**：依 EXIF 原始快門時間（`DateTimeOriginal`），透過 `touch -t` 校準檔案系統修改時間。

### 互動選單功能
1. **標籤、評分與心得庫（`Scripts/meta-mgr.sh`）**：管理 `Data/photo-meta.db`，支援瀏覽、新增／更新、關鍵字與星等查詢及刪除紀錄。
2. **拍攝習慣分析（`Scripts/exif-analyze.sh`）**：輸出全部照片拍攝參數總表、橫直圖比例、ISO／焦段／光圈統計與 ASCII 長條圖，並支援依 ISO 下限或焦段區間篩選。
3. **靜態網頁相簿（`Scripts/build-gallery.sh`）**：整合 EXIF 參數與心得庫（可依星等或標籤篩選），直接更新 `Gallery/index.html` 的標題與照片卡片，保留既有 CSS／JS 自訂樣式；若尚無相簿則自動建立。

---

## 目錄結構

```text
Photobox/
├── photobox.sh              # 主程式與互動選單
├── Data/
│   └── photo-meta.db        # 照片標題、評分、標籤與心得資料庫
├── Gallery/
│   ├── index.html           # 靜態網頁相簿（支援燈箱放大）
│   └── YYYY-MM-DD/          # 照片檔案
├── Library/
│   └── utils.sh             # 共用驗證、編碼與自動置中表格函式
└── Scripts/
    ├── optimize-photos.sh   # 啟動自動縮圖最佳化
    ├── fix-time.sh          # 啟動自動時間軸校準
    ├── meta-mgr.sh          # 心得庫管理
    ├── exif-analyze.sh      # EXIF 統計與篩選
    └── build-gallery.sh     # 靜態相簿更新／建立
```

---

## 快速開始

### 1. 相依套件（選配）
核心功能（心得庫、EXIF 讀取與習慣分析、自動時間校準、網頁相簿更新）皆內建純 Shell (`dd + od + awk`) JPG/EXIF 解析器，**免安裝外部套件即可直接執行**（支援 Linux 與 FreeBSD）。

若需在個人主機啟用自動縮圖或加速大量照片掃描，可選裝：
```bash
sudo apt update && sudo apt install -y libimage-exiftool-perl python3-pil
```

### 2. 放入照片
將欲整理的 `.JPG` / `.JPEG` 照片複製到 `Gallery/`（建議原始高解析度照片另行備份）：
```bash
cp /你的照片路徑/*.JPG ./Gallery/
```

### 3. 賦予執行權限並啟動
```bash
chmod +x photobox.sh Scripts/*.sh
./photobox.sh
```

進入主選單後依數字 `1`～`3` 操作各項功能，按 `0` 安全離開；可透過環境變數調整縮圖參數（例如 `PHOTOBOX_MAX_EDGE=2560 ./photobox.sh`）。

### 4. 部署至 GitHub Pages
將專案推送至 GitHub 後，於倉庫的 **Settings → Pages** 選擇 `main` 分支的 `/ (root)`，即可透過 `https://<你的帳號>.github.io/Photobox/Gallery/` 瀏覽線上相簿。
