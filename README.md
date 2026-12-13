# photobox — 個人攝影整理與 EXIF 分析系統

Linux Programming 期末專題（目錄：`~/final-proj`），參考課本 *Unix Shell Programming* 第 10 章 `rolo` 的互動選單架構實作。

---

## 一、核心功能

* **自動縮圖最佳化（`scripts/optimize-photos.sh`）**：啟動主程式時自動檢查 `gallery/` 內長邊超過 1920px 的 JPG，以高品質等比例縮小並覆蓋舊原檔（保留完整 EXIF 與色彩設定檔，已縮過的照片不會重複壓縮）。
* **自動時間軸校準（`scripts/fix-time.sh`）**：啟動主程式時自動讀取 JPG 的 EXIF 原始快門時間，透過 `touch -t` 校準檔案系統修改時間。

選單功能：
1. **標籤、評分與心得庫（`scripts/meta-mgr.sh`）**：操作純文字資料庫（`data/photo-meta.db`），可對照片新增、瀏覽、查詢、修改與刪除標題、1～5 星評分、標籤與心得。
2. **拍攝習慣分析（`scripts/exif-analyze.sh`）**：批次解析 EXIF 輸出參數總表、ISO／焦段／光圈 ASCII 長條圖（自動判斷直拍方向），並支援高 ISO 與焦段區間篩選。
3. **靜態網頁相簿（`scripts/build-gallery.sh`）**：整合 EXIF 參數與心得庫（可依星等或標籤篩選），直接更新 `gallery/index.html`（若尚無相簿則自動建立）。

---

## 二、設計邏輯

* **模組化架構**：由主程式 `photobox.sh` 控制選單流程並 `export` 共用路徑變數，啟動時自動執行縮圖最佳化與時間校準，各項互動功能各自獨立為 `scripts/` 下的子腳本；重複使用的檢查、表格置中排版與字元處理函式則抽離至 `library/utils.sh` 以 `source` 共用。
* **安全與防呆機制**：
  * 透過 `trap` 攔截 `Ctrl+C` 避免作業中斷；修改資料庫採「先寫 `.tmp` 暫存檔再 `mv` 覆蓋」的原子更新。
  * 全面以雙引號保護變數、`find -print0` 處理空白檔名，並驗證使用者輸入防止非法字元破壞檔案結構。
* **批次效能與連動**：使用單次 `exiftool -r -T` 搭配 `awk` 處理整個圖庫，避免在迴圈內重複啟動外部指令；心得庫以檔名作為關聯鍵，更新相簿時能自動配對對應照片。

---

## 三、如何執行

### 1. 安裝 EXIF 讀取套件
```bash
sudo apt update && sudo apt install -y libimage-exiftool-perl
```

### 2. 放入測試照片
將數張實拍 `.JPG` 複製到預設測試目錄（不影響原始照片）：
```bash
cp /你的照片路徑/*.JPG ~/final-proj/gallery/
```

### 3. 賦予權限並啟動
```bash
cd ~/final-proj
chmod +x photobox.sh scripts/*.sh
./photobox.sh
```

進入選單後依數字 `1`～`3` 操作各項功能，按 `0` 安全離開。

