#!/usr/bin/env bash
# 子程式：啟動時自動補齊缺失的 EXIF 拍攝時間，並同步檔案系統修改時間 (mtime)
[ -n "$LIBRARY_DIR" ] && [ -f "$LIBRARY_DIR/utils.sh" ] && source "$LIBRARY_DIR/utils.sh"

# 檢查目標目錄是否可讀取
[ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] || { echo "目錄無法讀取"; exit 0; }

# 逐張讀取 EXIF 拍攝時間（touch 格式：YYYYMMDDhhmm.ss）
updated=0
matched=0
total=0

while IFS=$'\t' read -r dir fn exif_ts _rest; do
    [ -z "$dir" ] && continue
    filepath="${dir}/${fn}"
    total=$((total + 1))
exif_ts=$(echo "$exif_ts" | tr -d '[:space:]')

    # 1. 若 EXIF 時間非標準格式（含 "-"、空值或殘缺字串），嘗試從 Insta360 檔名提取並寫入 EXIF
    case "$exif_ts" in
        [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9][0-9])
            ;;
        *)
            case "$fn" in
                IMG_[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]_[0-9][0-9][0-9][0-9][0-9][0-9]*)
                    formatted_exif=$(echo "$fn" | sed -E 's/^IMG_([0-9]{4})([0-9]{2})([0-9]{2})_([0-9]{2})([0-9]{2})([0-9]{2}).*/\1:\2:\3 \4:\5:\6/')
                    exif_ts=$(echo "$fn" | sed -E 's/^IMG_([0-9]{8})_([0-9]{4})([0-9]{2}).*/\1\2.\3/')
                    exiftool -overwrite_original -DateTimeOriginal="$formatted_exif" -CreateDate="$formatted_exif" -- "$filepath" >/dev/null 2>&1
                    ;;
            esac
            ;;
    esac

    # 2. 若仍無有效時間格式則跳過
    case "$exif_ts" in
        [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9][0-9])
            ;;
        *)
            continue
            ;;
    esac

    # 3. 同步檔案系統修改時間 (mtime)
    cur_ts="$(file_mtime_fmt "$filepath" '%Y%m%d%H%M.%S')"

    if [ "$cur_ts" = "$exif_ts" ]; then
        matched=$((matched + 1))
        continue
    fi

    if touch -t "$exif_ts" -- "$filepath" 2>/dev/null; then
        updated=$((updated + 1))
    fi
done < <(read_exif_records "$WORK_DIR" "touch")

# 輸出校準結果摘要供主選單顯示
if [ "$total" -eq 0 ]; then
    echo "無照片"
elif [ "$updated" -gt 0 ]; then
    echo "已自動校準 ${updated} 張"
else
    echo "全部已同步（${matched} 張）"
fi
