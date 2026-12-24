#!/usr/bin/env bash
# 主程式：個人攝影整理、EXIF 分析與作品集系統 (photobox)

export BASE_DIR="$(cd "$(dirname "$0")" && pwd)"
export LIBRARY_DIR="$BASE_DIR/Library"
export SCRIPT_DIR="$BASE_DIR/Scripts"
export DATA_DIR="$BASE_DIR/Data"
export META_DB="$DATA_DIR/photo-meta.db"
export THEME_MAP="$DATA_DIR/theme-map.conf"
export DEVICE_MAP="$DATA_DIR/device-map.conf"
export WORK_DIR="$BASE_DIR/Gallery"

mkdir -p "$DATA_DIR" "$WORK_DIR"
touch "$META_DB"

source "$LIBRARY_DIR/utils.sh"
sync_gallery_themes

trap 'echo ""; echo "[提示] 偵測到中斷訊號，請輸入 0 安全離開系統。"' INT

OPTIMIZE_STATUS="$("$SCRIPT_DIR/optimize-photos.sh")"
GPS_STATUS="$("$SCRIPT_DIR/strip-gps.sh")"
SYNC_STATUS="$("$SCRIPT_DIR/fix-time.sh")"
META_SYNC_STATUS="$("$SCRIPT_DIR/sync-meta.sh")"

show_menu() {
    clear
    local exif_status="exiftool"
    command -v exiftool >/dev/null 2>&1 || exif_status="內建純 Shell 解析器（免安裝）"

    local jpg_cnt
    jpg_cnt="$(find "$WORK_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) 2>/dev/null | wc -l | tr -d ' ')"

    echo "=========================================================="
    echo "       個人攝影整理、EXIF 分析與作品集系統 (photobox)"
    echo "=========================================================="
    echo "  目標目錄：$WORK_DIR"
    echo "  JPG 數量：$jpg_cnt 張 | EXIF 引擎：$exif_status"
    echo "  自動壓縮：$OPTIMIZE_STATUS"
    echo "  定位清除：$GPS_STATUS"
    echo "  時間校準：$SYNC_STATUS"
    echo "  紀錄同步：$META_SYNC_STATUS"
    echo "----------------------------------------------------------"
    echo "  1. 照片標籤、評分與資訊欄（新增 / 查詢 / 修改 / 刪除）"
    echo "  2. 拍攝習慣分析與篩選（參數表 / ASCII 長條圖 / 條件篩選）"
    echo "  3. 更新靜態網頁相簿（整合 EXIF 參數、收錄範圍篩選與資訊欄）"
    echo "  0. 離開系統"
    echo "=========================================================="
}

while true; do
    show_menu
    read -r -p "請選擇功能 [0-3]: " choice
    case "$choice" in
        1) "$SCRIPT_DIR/meta-mgr.sh" ;;
        2) "$SCRIPT_DIR/exif-analyze.sh" ;;
        3) "$SCRIPT_DIR/build-gallery.sh" ;;
        0)
            echo "已安全離開 photobox，感謝使用。"
            exit 0
            ;;
        *)
            echo "[錯誤] 無效選項 '$choice'，請輸入 0 到 3 之間的數字。"
            sleep 1.5
            ;;
    esac
done
