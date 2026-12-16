#!/usr/bin/env bash
# 子程式：啟動時自動清除 JPG 照片內的 GPS 定位資訊（不重編碼，保留其餘 EXIF 與 mtime）

if [ "${PHOTOBOX_KEEP_GPS:-0}" = "1" ]; then
    echo "已停用（PHOTOBOX_KEEP_GPS=1）"
    exit 0
fi

[ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] && [ -w "$WORK_DIR" ] || { echo "目錄無法讀寫"; exit 0; }

if ! command -v exiftool >/dev/null 2>&1; then
    echo "略過（環境無 exiftool，不影響其他功能）"
    exit 0
fi

total=0
targets=()

while IFS=$'\t' read -r dir fn lat lon pos alt ts ds imgdir xlat xlon; do
    [ -z "$dir" ] && continue
    total=$((total + 1))
    if [ "$lat" != "-" ] || [ "$lon" != "-" ] || [ "$pos" != "-" ] || \
       [ "$alt" != "-" ] || [ "$ts" != "-" ] || [ "$ds" != "-" ] || \
       [ "$imgdir" != "-" ] || [ "$xlat" != "-" ] || [ "$xlon" != "-" ]; then
        targets+=("${dir}/${fn}")
    fi
done < <(
    exiftool -q -q -r -f -T -ext jpg -ext jpeg \
        -Directory -FileName \
        -GPSLatitude -GPSLongitude -GPSPosition -GPSAltitude \
        -GPSTimeStamp -GPSDateStamp -GPSImgDirection \
        -XMP:GPSLatitude -XMP:GPSLongitude \
        "$WORK_DIR" 2>/dev/null
)

if [ "$total" -eq 0 ]; then
    echo "無照片"
elif [ "${#targets[@]}" -eq 0 ]; then
    echo "全部已清除（${total} 張無 GPS）"
else
    cleaned="$(
        LC_ALL=C exiftool -P -overwrite_original -gps:all= -xmp:gps*= -- "${targets[@]}" 2>/dev/null \
            | awk '/image files? updated/ { sum += $1 } END { print sum + 0 }'
    )"
    if [ "$cleaned" -eq "${#targets[@]}" ]; then
        echo "已自動清除 ${cleaned} 張"
    elif [ "$cleaned" -gt 0 ]; then
        echo "已自動清除 ${cleaned} 張（另有 $((${#targets[@]} - cleaned)) 張失敗）"
    else
        echo "清除失敗（${#targets[@]} 張含 GPS）"
    fi
fi
