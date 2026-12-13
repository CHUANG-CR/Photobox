#!/usr/bin/env bash
# 子程式：啟動時自動依 EXIF 拍攝時間校準檔案系統修改時間 (mtime)
[ -n "$LIBRARY_DIR" ] && [ -f "$LIBRARY_DIR/utils.sh" ] && source "$LIBRARY_DIR/utils.sh"

[ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] || { echo "目錄無法讀取"; exit 0; }
if ! command -v exiftool >/dev/null 2>&1; then
    echo "略過（未安裝 exiftool）"
    exit 0
fi

updated=0
matched=0
total=0

while IFS=$'\t' read -r dir fn exif_ts; do
    [ -z "$dir" ] && continue
    filepath="${dir}/${fn}"
    total=$((total + 1))

    if [ "$exif_ts" = "-" ] || [ -z "$exif_ts" ]; then
        continue
    fi

    cur_ts="$(file_mtime_fmt "$filepath" '%Y%m%d%H%M.%S')"

    if [ "$cur_ts" = "$exif_ts" ]; then
        matched=$((matched + 1))
        continue
    fi

    if touch -t "$exif_ts" -- "$filepath" 2>/dev/null; then
        updated=$((updated + 1))
    fi
done < <(exiftool -q -q -r -f -T -ext jpg -ext jpeg \
    -d "%Y%m%d%H%M.%S" -Directory -FileName -DateTimeOriginal "$WORK_DIR" 2>/dev/null)

if [ "$total" -eq 0 ]; then
    echo "無照片"
elif [ "$updated" -gt 0 ]; then
    echo "已自動校準 ${updated} 張"
else
    echo "全部已同步（${matched} 張）"
fi
