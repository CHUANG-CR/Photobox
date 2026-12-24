# Photobox — 個人攝影管理、EXIF 分析與網頁作品集工具

以 Bash Shell 打造的輕量個人攝影管理工具，整合自動最佳化、照片資訊管理、拍攝習慣分析與離線靜態相簿生成。

> **線上相簿**：https://chuang-cr.github.io/Photobox/Gallery/
>
> **工作流程**：`照片放入 Gallery/` → `啟動自動縮圖・清 GPS・校準時間` → `填寫資訊欄（自動編流水號並歸類）` → `一鍵更新靜態網頁相簿`

---

## 核心功能

### 啟動時自動執行
* **自動縮圖最佳化**（`Scripts/optimize-photos.sh`）：遞迴檢查長邊超過 `2560px` 的 JPG，以 Pillow（LANCZOS、品質 `92`、`4:4:4`、漸進式 JPEG）等比例縮圖，保留 EXIF 與 ICC 色彩設定檔，僅在檔案變小時覆蓋。
* **自動清除 GPS 定位**（`Scripts/strip-gps.sh`）：透過 `exiftool` 無損移除 EXIF／XMP 內的 GPS 座標與定位資訊，不重壓畫質且保留原始 `mtime`。
* **自動時間軸校準**（`Scripts/fix-time.sh`）：遇缺漏 EXIF 時間時嘗試由 `IMG_YYYYMMDD_HHMMSS*` 檔名回寫拍攝時間，並透過 `touch -t` 同步校準檔案系統修改時間。
* **自動紀錄同步與流水號補位**（`Scripts/sync-meta.sh`）：自動清理 `Data/photo-meta.db` 中實體照片已不存在的失效紀錄；若刪除了中間編號的照片，會自動將同設備後續流水號往前遞補並同步更新資料庫。

### 互動選單功能
1. **照片標籤、評分與資訊欄**（`Scripts/meta-mgr.sh`）
   * 透過 EXIF 機身型號依設備篩選照片（`Canon EOS R50`、`Insta360 Ace Pro 2`、`iPhone` 等）。
   * 支援瀏覽置中表格、關鍵字／最低星等查詢、新增／更新與刪除紀錄（不刪原圖）。
   * 儲存時**自動為新照片補齊設備流水號檔名**，並依第 1 個主標籤搬移至對應主題資料夾。
2. **拍攝習慣分析與篩選**（`Scripts/exif-analyze.sh`）
   * 輸出全部照片拍攝參數總表（時間、焦段、光圈、快門、ISO、構圖、機身）。
   * 繪製橫直圖比例與 ISO 區間／常用焦段／常用光圈 ASCII 長條圖，並支援依 ISO 下限或焦段區間篩選。
3. **靜態網頁相簿更新**（`Scripts/build-gallery.sh`）
   * 可選擇收錄範圍：**全部照片**、**喜愛程度 5 星**或 **Canon-R50**。
   * 直接更新 `Gallery/index.html` 的標題、統計摘要與作品卡片，保留既有 CSS／JS 樣式並支援燈箱放大檢視（`Esc` 關閉）。

---

## 日常使用流程

### 首次環境準備（僅第一次）

1. **（僅 Windows 使用者）安裝 WSL**：
   * 以系統管理員身分開啟 **PowerShell**，安裝 WSL（預設含 Ubuntu）：
     ```powershell
     wsl --install
     ```
   * 重新開機後，從開始選單開啟 **Ubuntu（WSL）**，依提示設定 Linux 帳號與密碼（帳號須為小寫英文，輸入密碼時畫面不會顯示字元屬正常現象）。
   > 完成後即進入 Linux 環境，以下步驟 Linux 與 Windows（於 **Ubuntu（WSL）終端機**）完全相同。

2. **安裝 Git 與必要套件**（`git`、`exiftool`、`Pillow`）：
   ```bash
   sudo apt update && sudo apt install -y git libimage-exiftool-perl python3-pil
   ```

3. **下載專案並賦予執行權限**：
   * 若為 Windows（WSL）想把專案放在桌面，先切到桌面再 clone：`cd /mnt/c/Users/<你的Windows帳號>/Desktop`（有開 OneDrive 桌面備份則為 `.../OneDrive/Desktop`）。
   ```bash
   git clone https://github.com/CHUANG-CR/Photobox.git
   cd Photobox
   chmod +x photobox.sh Scripts/*.sh
   ```

### 日常操作步驟
1. **放入照片**：將新拍的 `.JPG`／`.JPEG` 複製或拖進 `Photobox/Gallery/` 根目錄（建議原始高解析度照片另行備份）。
   > 若要清空專案內附的範例照片改用自己的作品，先刪除 `Gallery/` 內的子資料夾與 `Gallery/index.html`，並清空 `Data/photo-meta.db` 即可。
2. **開啟專案終端機**：
   * **Windows**：打開桌面 `Photobox` 資料夾，在檔案總管上方網址列輸入 `wsl` 按 Enter。
   * **Linux**：於終端機進入 `Photobox` 目錄。
3. **啟動系統**：執行 `./photobox.sh`，啟動即自動完成縮圖、去 GPS 與時間校準。
4. **整理資訊與歸類**：選 `1` → `2`，填寫標題、星等、標籤與地點，儲存時自動改名流水號並搬移至主題資料夾。
5. **更新網頁相簿**：選 `3` 並選擇收錄範圍，更新 `Gallery/index.html`。
6. **預覽相簿**：雙擊 `Gallery/index.html` 即可用瀏覽器檢視。

### 日後更新程式（不影響個人相簿）
若要取得新版腳本且不動到自己的 `Gallery/` 與 `Data/photo-meta.db`，請執行以下指令（不要直接 `git pull`）：
```bash
git fetch origin && git checkout origin/main -- photobox.sh Library Scripts && chmod +x photobox.sh Scripts/*.sh
```

---

## 分類、標籤與命名規則

### 主題標籤與資料夾對應
標籤格式採「**第 1 標籤為主分類，第 2 標籤起為副標籤**」（副標籤僅使用 `Cosplay`、`夜拍`，以逗號分隔，如 `建築,夜拍`、`人像,Cosplay`）。

| 順序 | 主分類標籤 | 對應資料夾 |
| :---: | :---: | --- |
| 1 | `人像` | `Gallery/Portrait/` |
| 2 | `載具` | `Gallery/Vehicle/` |
| 3 | `建築` | `Gallery/Architecture/` |
| 4 | `街拍` | `Gallery/Street/` |

* **新增自訂分類**：預設僅保留上述四大分類於 `Data/theme-map.conf`。日後只需直接在 `Gallery/` 內**建立新的子資料夾**（例如 `Gallery/Animal/` 或 `Gallery/Food/`），系統啟動或執行時會**自動偵測並寫入 `Data/theme-map.conf`**（常見英文分類名如 `Animal`、`Landscape`、`Food`、`Plant` 等會自動補上中文關鍵字；其他自訂名稱則以資料夾名為預設關鍵字，可再自行編輯該檔增補關鍵字或調整順序）。
* **網頁排序規則**：依 `Data/theme-map.conf` 由上而下的主題順序（預設 `人像 → 載具 → 建築 → 街拍 → … → 其他`），同主題內依**星等由高到低**、再依**拍攝時間由新到舊**排列。

### 設備自動流水號規則
設備縮寫對照集中記錄於 `Data/device-map.conf`（格式：`EXIF 機身型號|檔名縮寫`），不寫死於腳本中：
* **首次遇到新設備**：填完資訊欄時，系統會詢問一次欲使用的縮寫（例如輸入 `XT30-3`）並自動寫入 `Data/device-map.conf`（直接按 Enter 則暫不改名）。
* **後續同設備照片**：自動依對應縮寫接續目前最大編號 `+1` 改名（如 `R50-01.JPG`、`ACE-P2-01.JPG`、`15-P-01.JPG`、`XT30-3-01.JPG`）；既有已編號照片不會重編。

---

## 目錄結構

```text
Photobox/
├── photobox.sh              # 主程式與互動選單
├── README.md                # 專案說明文件
├── Data/
│   ├── photo-meta.db        # 照片標題、星等、標籤與拍攝地點資料庫
│   ├── theme-map.conf       # 主題分類對照表與網頁排序設定
│   └── device-map.conf      # 設備流水號縮寫對照表
├── Gallery/
│   ├── index.html           # 靜態網頁相簿（支援燈箱放大）
│   ├── Portrait/            # 人像作品
│   ├── Vehicle/             # 載具作品
│   ├── Architecture/        # 建築作品
│   └── Street/              # 街拍作品
├── Library/
│   └── utils.sh             # 共用驗證、內建 EXIF 解析、編碼與置中表格函式
└── Scripts/
    ├── optimize-photos.sh   # 啟動自動縮圖最佳化
    ├── strip-gps.sh         # 啟動自動清除照片 GPS 定位資訊
    ├── fix-time.sh          # 啟動自動補齊 EXIF 時間與校準檔案 mtime
    ├── sync-meta.sh         # 啟動自動清理失效紀錄與流水號缺號補位
    ├── meta-mgr.sh          # 標籤、評分、自動流水號與主題歸類管理
    ├── exif-analyze.sh      # EXIF 參數總表、統計儀表板與條件篩選
    └── build-gallery.sh     # 靜態網頁相簿更新／建立
```
