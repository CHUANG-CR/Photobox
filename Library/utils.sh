#!/usr/bin/env bash
# 共用驗證與文字處理函式庫

# 檢查工作目錄（Gallery/）是否存在且可讀
check_workdir() {
    if [ ! -d "$WORK_DIR" ] || [ ! -r "$WORK_DIR" ]; then
        echo "[錯誤] 目標目錄不存在或無法讀取：$WORK_DIR"
        pause_screen
        return 1
    fi
    return 0
}

# 檢查系統是否已安裝 exiftool（需要寫入 EXIF 時使用）
require_exiftool() {
    if ! command -v exiftool >/dev/null 2>&1; then
        echo "[錯誤] 此功能需要 exiftool 才能讀取照片 EXIF 資訊。"
        echo "       請先安裝：sudo apt update && sudo apt install -y libimage-exiftool-perl"
        pause_screen
        return 1
    fi
    return 0
}

# 驗證欄位不含 '|'（避免破壞 photo-meta.db 分隔格式）
is_safe_field() {
    [[ "$1" != *"|"* ]]
}

# HTML 特殊字元跳脫，防止網頁相簿版面破版或 XSS
html_escape() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    s="${s//\"/&quot;}"
    s="${s//\'/&#39;}"
    printf '%s' "$s"
}

# 對圖片相對路徑做基本 URL 編碼（空白、#、?、%）
url_encode_path() {
    local s="$1"
    s="${s//%/%25}"
    s="${s// /%20}"
    s="${s//#/%23}"
    s="${s//\?/%3F}"
    printf '%s' "$s"
}

# 共用置中對齊表格輸出（依 UTF-8 終端顯示寬度自動調整欄寬）
# 用法：... | print_centered_table [分隔符號，預設 Tab] [需靠左對齊的資料欄編號，逗號分隔]
print_centered_table() {
    local sep="${1:-$'\t'}"
    local left_cols="${2:-}"
    [ "$sep" = "|" ] && sep='\|'

    LC_ALL=C awk -F"$sep" -v left_cols="$left_cols" '
    function disp_width(s,    t, n1, n2, n34) {
        t = s
        n1  = gsub(/[\001-\177]/, "", t)
        n2  = gsub(/[\300-\337]/, "", t)
        n34 = gsub(/[\340-\367]/, "", t)
        return n1 + n2 + 2 * n34
    }
    function repeat_char(ch, cnt,    out, i) {
        out = ""
        for (i = 0; i < cnt; i++) out = out ch
        return out
    }
    function pad_center(s, w,    d, left, right) {
        d = w - disp_width(s)
        if (d <= 0) return s
        left = int(d / 2)
        right = d - left
        return repeat_char(" ", left) s repeat_char(" ", right)
    }
    function pad_left(s, w,    d) {
        d = w - disp_width(s)
        if (d <= 0) return s
        return s repeat_char(" ", d)
    }
    function print_border(    c, line) {
        line = "+"
        for (c = 1; c <= max_cols; c++) {
            line = line repeat_char("-", col_w[c] + 2) "+"
        }
        print line
    }
    BEGIN {
        n = 0
        max_cols = 0
        if (left_cols != "") {
            m = split(left_cols, lc_arr, ",")
            for (i = 1; i <= m; i++) {
                is_left[lc_arr[i] + 0] = 1
            }
        }
    }
    NF == 0 { next }
    {
        n++
        if (NF > max_cols) max_cols = NF
        for (c = 1; c <= NF; c++) {
            cell[n, c] = $c
            cw = disp_width($c)
            if (cw > col_w[c]) col_w[c] = cw
        }
    }
    END {
        if (n == 0 || max_cols == 0) exit
        print_border()
        for (r = 1; r <= n; r++) {
            line = "|"
            for (c = 1; c <= max_cols; c++) {
                val = cell[r, c]
                if (r > 1 && is_left[c]) {
                    padded = pad_left(val, col_w[c])
                } else {
                    padded = pad_center(val, col_w[c])
                }
                line = line " " padded " |"
            }
            print line
            if (r == 1) print_border()
        }
        print_border()
    }'
}

# 內建純 Shell (dd + od + awk) JPG/EXIF 二進位解析器（免安裝 exiftool）
_read_exif_builtin() {
    local target_dir="$1"
    local dt_mode="${2:-hm}"
    local f dir fn

    while IFS= read -r -d '' f; do
        dir="$(dirname -- "$f")"
        fn="$(basename -- "$f")"
        # 讀取 JPEG 前 128KB 位元組並解析 APP1 (EXIF) 與 SOF (圖片長寬)
        dd if="$f" bs=4096 count=32 2>/dev/null | od -A n -t u1 -v | \
        DIR="$dir" FN="$fn" DT_MODE="$dt_mode" LC_ALL=C awk '
        function u16(o) {
            return le ? (b[o] + b[o+1]*256) : (b[o]*256 + b[o+1])
        }
        function u32(o) {
            return le ? (b[o] + b[o+1]*256 + b[o+2]*65536 + b[o+3]*16777216) \
                      : (b[o]*16777216 + b[o+1]*65536 + b[o+2]*256 + b[o+3])
        }
        function read_str(o, cnt,    i, s, c) {
            s = ""
            for (i = 0; i < cnt; i++) {
                c = b[o + i]
                if (c == 0) break
                s = s sprintf("%c", c)
            }
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        function val_offset(entry, type, cnt,    sz) {
            sz = (type == 1 || type == 2 || type == 7) ? 1 : (type == 3 ? 2 : (type == 4 || type == 9 ? 4 : (type == 5 || type == 10 ? 8 : 1)))
            if (cnt * sz <= 4) return entry + 8
            return tiff + u32(entry + 8)
        }
        function fmt_exp(num, den,    r) {
            if (den == 0 || num == 0) return "-"
            if (num < den) {
                r = int(den / num + 0.5)
                return "1/" r
            }
            if (num % den == 0) return sprintf("%d", num / den)
            return sprintf("%.1f", num / den)
        }
        function fmt_fl(num, den,    v) {
            if (den == 0) return "-"
            v = num / den
            if (v == int(v)) return sprintf("%d mm", v)
            return sprintf("%.1f mm", v)
        }
        function fmt_fnum(num, den) {
            if (den == 0) return "-"
            return sprintf("%.1f", num / den)
        }
        function fmt_dt(raw, mode) {
            if (length(raw) < 19) return "-"
            if (mode == "touch") {
                return substr(raw,1,4) substr(raw,6,2) substr(raw,9,2) substr(raw,12,2) substr(raw,15,2) "." substr(raw,18,2)
            }
            return substr(raw,1,4) "-" substr(raw,6,2) "-" substr(raw,9,2) " " substr(raw,12,5)
        }
        BEGIN { n = 0 }
        {
            for (i = 1; i <= NF; i++) b[n++] = $i + 0
        }
        END {
            model = "-"; orient = "-"; dt = "-"; fl = "-"; fnum = "-"; exp_t = "-"; iso = "-"; img_w = 0; img_h = 0
            if (n >= 4 && b[0] == 255 && b[1] == 216) {
                pos = 2
                while (pos + 3 < n) {
                    if (b[pos] != 255) break
                    while (pos < n && b[pos] == 255) pos++
                    if (pos >= n) break
                    marker = b[pos++]
                    if (marker == 218 || marker == 217) break
                    if (pos + 1 >= n) break
                    seg_len = b[pos]*256 + b[pos+1]
                    if (seg_len < 2) break
                    seg_start = pos + 2
                    next_pos = pos + seg_len
                    if (marker == 225 && seg_start + 14 < n &&
                        b[seg_start]==69 && b[seg_start+1]==120 && b[seg_start+2]==105 &&
                        b[seg_start+3]==102 && b[seg_start+4]==0 && b[seg_start+5]==0) {
                        tiff = seg_start + 6
                        le = (b[tiff] == 73 && b[tiff+1] == 73) ? 1 : 0
                        ifd0 = tiff + u32(tiff + 4)
                        exif_ifd = 0
                        if (ifd0 + 2 < n) {
                            cnt0 = u16(ifd0)
                            for (k = 0; k < cnt0; k++) {
                                e = ifd0 + 2 + k * 12
                                if (e + 11 >= n) break
                                tag = u16(e); typ = u16(e+2); cnt = u32(e+4)
                                vo = val_offset(e, typ, cnt)
                                if (tag == 272 && vo + cnt <= n) {
                                    model = read_str(vo, cnt)
                                } else if (tag == 274 && vo + 1 < n) {
                                    ov = u16(vo)
                                    if (ov == 1) orient = "Horizontal (normal)"
                                    else if (ov == 3) orient = "Rotate 180"
                                    else if (ov == 6) orient = "Rotate 90 CW"
                                    else if (ov == 8) orient = "Rotate 270 CW"
                                    else orient = ov
                                } else if (tag == 34665) {
                                    exif_ifd = tiff + u32(e + 8)
                                }
                            }
                        }
                        if (exif_ifd > 0 && exif_ifd + 2 < n) {
                            cnt1 = u16(exif_ifd)
                            for (k = 0; k < cnt1; k++) {
                                e = exif_ifd + 2 + k * 12
                                if (e + 11 >= n) break
                                tag = u16(e); typ = u16(e+2); cnt = u32(e+4)
                                vo = val_offset(e, typ, cnt)
                                if (tag == 36867 && vo + cnt <= n) {
                                    dt = fmt_dt(read_str(vo, cnt), ENVIRON["DT_MODE"])
                                } else if (tag == 33434 && vo + 7 < n) {
                                    exp_t = fmt_exp(u32(vo), u32(vo+4))
                                } else if (tag == 33437 && vo + 7 < n) {
                                    fnum = fmt_fnum(u32(vo), u32(vo+4))
                                } else if (tag == 34855 && vo + 1 < n) {
                                    iso = u16(vo)
                                } else if (tag == 37386 && vo + 7 < n) {
                                    fl = fmt_fl(u32(vo), u32(vo+4))
                                }
                            }
                        }
                    } else if ((marker == 192 || marker == 193 || marker == 194) && seg_start + 5 < n) {
                        img_h = b[seg_start+1]*256 + b[seg_start+2]
                        img_w = b[seg_start+3]*256 + b[seg_start+4]
                    }
                    pos = next_pos
                }
            }
            printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%s\n", \
                   ENVIRON["DIR"], ENVIRON["FN"], dt, model, fl, fnum, exp_t, iso, img_w, img_h, orient
        }'
    done < <(find "$target_dir" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 | sort -z)
}

# 統一 EXIF 批次讀取（優先使用 exiftool，未安裝時自動切換內建純 Shell 解析器）
# 輸出 11 欄 TSV：Directory FileName DateTimeOriginal Model FocalLength FNumber ExposureTime ISO ImageWidth ImageHeight Orientation
read_exif_records() {
    local target_dir="$1"
    local dt_mode="${2:-hm}"
    local d_fmt="%Y-%m-%d %H:%M"
    [ "$dt_mode" = "touch" ] && d_fmt="%Y%m%d%H%M.%S"

    if [ "${PHOTOBOX_FORCE_BUILTIN_EXIF:-0}" != "1" ] && command -v exiftool >/dev/null 2>&1; then
        exiftool -q -q -r -f -T -ext jpg -ext jpeg \
            -d "$d_fmt" \
            -Directory -FileName -DateTimeOriginal -Model -FocalLength -FNumber \
            -ExposureTime -ISO -ImageWidth -ImageHeight -Orientation \
            "$target_dir" 2>/dev/null \
            | LC_ALL=C awk -F'\t' -v OFS='\t' '{for (i = 1; i <= NF; i++) if ($i ~ /^[[:space:]]*$/) $i = "-"; print}'
    else
        _read_exif_builtin "$target_dir" "$dt_mode"
    fi
}

# 跨平台取得檔案修改時間（相容 Linux GNU 與 FreeBSD/macOS）
file_mtime_fmt() {
    local path="$1"
    local fmt="$2"
    case "$(uname -s)" in
        FreeBSD|Darwin|OpenBSD|NetBSD)
            stat -f '%Sm' -t "$fmt" -- "$path" 2>/dev/null
            ;;
        *)
            local epoch
            epoch="$(stat -c '%Y' -- "$path" 2>/dev/null)"
            [ -n "$epoch" ] && date -d "@$epoch" "+$fmt" 2>/dev/null
            ;;
    esac
}

# 暫停畫面，等待使用者按 Enter 後返回主選單
pause_screen() {
    echo ""
    read -r -p "按 Enter 鍵返回主選單..." _
}

# 載入主題分類對照表（Data/theme-map.conf，相容 CRLF 與註解）
THEME_DIRS=()
THEME_KEYS=()

# 依序從 THEME_MAP / DATA_DIR / META_DB 推導 theme-map.conf 路徑
_resolve_theme_map_path() {
    if [ -n "${THEME_MAP:-}" ]; then
        printf '%s' "$THEME_MAP"
    elif [ -n "${DATA_DIR:-}" ]; then
        printf '%s' "$DATA_DIR/theme-map.conf"
    elif [ -n "${META_DB:-}" ]; then
        printf '%s' "$(dirname -- "$META_DB")/theme-map.conf"
    fi
}

# 依常見英文資料夾名稱回傳預設中英文標籤關鍵字（未知名稱則沿用原名）
_default_theme_keys_for_dir() {
    local d="$1"
    local dl="${d,,}"
    case "$dl" in
        portrait)     printf '%s' "人像,Cosplay,portrait" ;;
        vehicle)      printf '%s' "載具,交通,vehicle" ;;
        architecture) printf '%s' "建築,古蹟,architecture" ;;
        street)       printf '%s' "街拍,人文,紀實,street" ;;
        animal|animals|pet|pets) printf '%s' "動物,寵物,生態,${dl}" ;;
        landscape|nature)        printf '%s' "風景,自然,山海,${dl}" ;;
        food|cafe)               printf '%s' "美食,食物,咖啡,${dl}" ;;
        plant|plants|flower)     printf '%s' "植物,花卉,花草,${dl}" ;;
        night)                   printf '%s' "夜景,星空,銀河,煙火,night" ;;
        event|events)            printf '%s' "活動,展演,廟會,祭典,${dl}" ;;
        sport|sports)            printf '%s' "運動,賽事,${dl}" ;;
        macro)                   printf '%s' "微距,特寫,macro" ;;
        travel)                  printf '%s' "旅遊,旅行,travel" ;;
        stilllife)               printf '%s' "靜物,商品,stilllife" ;;
        railway|train)           printf '%s' "鐵道,火車,${dl}" ;;
        aviation)                printf '%s' "航空,飛機,aviation" ;;
        aerial|drone)            printf '%s' "航拍,空拍,${dl}" ;;
        *)                       printf '%s' "$d" ;;
    esac
}

# 偵測 Gallery/ 中尚未登記的新子資料夾，自動寫入 Data/theme-map.conf
sync_gallery_themes() {
    local map_file
    map_file="$(_resolve_theme_map_path)"
    [ -z "$map_file" ] && return 0
    [ -n "${WORK_DIR:-}" ] && [ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] || return 0

    local map_dir
    map_dir="$(dirname -- "$map_file")"
    [ -d "$map_dir" ] && [ -w "$map_dir" ] || return 0

    local -A known_dirs=()
    if [ -r "$map_file" ]; then
        local line dir _keys
        while IFS= read -r line || [ -n "$line" ]; do
            line="${line%$'\r'}"
            line="${line#"${line%%[![:space:]]*}"}"
            if [ -z "$line" ] || [[ "$line" == \#* ]]; then
                continue
            fi
            IFS='|' read -r dir _keys <<< "$line"
            dir="${dir#"${dir%%[![:space:]]*}"}"
            dir="${dir%"${dir##*[![:space:]]}"}"
            [ -n "$dir" ] && known_dirs["${dir,,}"]=1
        done < "$map_file"
    fi

    local d bn keys
    while IFS= read -r -d '' d; do
        bn="$(basename -- "$d")"
        [ -z "$bn" ] && continue
        [[ "$bn" == *"|"* ]] && continue
        if [ -z "${known_dirs[${bn,,}]:-}" ]; then
            if [ ! -f "$map_file" ]; then
                printf '# 主題分類對照表（格式：英文資料夾名|主標籤關鍵字，多個以逗號分隔）\n' > "$map_file"
                printf '# 在 Gallery/ 新增子資料夾時，系統會自動偵測並寫入此檔（可直接增補關鍵字或調整順序）\n' >> "$map_file"
            elif [ -s "$map_file" ] && [ "$(tail -c 1 "$map_file" | wc -l | tr -d ' ')" -eq 0 ]; then
                printf '\n' >> "$map_file"
            fi
            keys="$(_default_theme_keys_for_dir "$bn")"
            printf '%s|%s\n' "$bn" "$keys" >> "$map_file"
            known_dirs["${bn,,}"]=1
        fi
    done < <(find "$WORK_DIR" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -print0 2>/dev/null | LC_ALL=C sort -z)
}

# 讀取 Data/theme-map.conf 填入 THEME_DIRS 與 THEME_KEYS（空檔時退回四大預設）
load_theme_map() {
    sync_gallery_themes
    local map_file
    map_file="$(_resolve_theme_map_path)"

    THEME_DIRS=()
    THEME_KEYS=()
    if [ -n "$map_file" ] && [ -r "$map_file" ]; then
        local line dir keys
        while IFS= read -r line || [ -n "$line" ]; do
            line="${line%$'\r'}"
            line="${line#"${line%%[![:space:]]*}"}"
            if [ -z "$line" ] || [[ "$line" == \#* ]]; then
                continue
            fi
            IFS='|' read -r dir keys <<< "$line"
            dir="${dir#"${dir%%[![:space:]]*}"}"
            dir="${dir%"${dir##*[![:space:]]}"}"
            if [ -z "$dir" ] || [ -z "$keys" ]; then
                continue
            fi
            THEME_DIRS+=("$dir")
            THEME_KEYS+=("$keys")
        done < "$map_file"
    fi

    if [ "${#THEME_DIRS[@]}" -eq 0 ]; then
        THEME_DIRS=("Portrait" "Vehicle" "Architecture" "Street")
        THEME_KEYS=("人像,Cosplay,portrait" "載具,交通,vehicle" "建築,古蹟,architecture" "街拍,人文,紀實,street")
    fi
}

# 依主標籤回傳對應於 THEME_DIRS 的索引（找不到回傳 -1）
resolve_theme_index() {
    local raw="$1"
    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"
    if [ -z "$raw" ]; then
        printf '%s' "-1"
        return
    fi

    local rl="${raw,,}"
    local i k
    local -a keys_arr
    for i in "${!THEME_DIRS[@]}"; do
        IFS=',' read -ra keys_arr <<< "${THEME_KEYS[$i]}"
        for k in "${keys_arr[@]}"; do
            k="${k#"${k%%[![:space:]]*}"}"
            k="${k%"${k##*[![:space:]]}"}"
            [ -z "$k" ] && continue
            if [[ "$rl" == *"${k,,}"* ]]; then
                printf '%s' "$i"
                return
            fi
        done
    done
    printf '%s' "-1"
}

# 設備縮寫對照表（Data/device-map.conf，相容 CRLF 與註解）
_resolve_device_map_path() {
    if [ -n "${DEVICE_MAP:-}" ]; then
        printf '%s' "$DEVICE_MAP"
    elif [ -n "${DATA_DIR:-}" ]; then
        printf '%s' "$DATA_DIR/device-map.conf"
    elif [ -n "${META_DB:-}" ]; then
        printf '%s' "$(dirname -- "$META_DB")/device-map.conf"
    fi
}

# 查詢 EXIF 機身對應的檔名縮寫（不含尾端 '-'；查無回傳空字串）
lookup_device_prefix() {
    local target="$1"
    [ -z "$target" ] || [ "$target" = "-" ] || [ "$target" = "未知設備" ] && return 0

    local map_file
    map_file="$(_resolve_device_map_path)"
    [ -n "$map_file" ] && [ -r "$map_file" ] || return 0

    local tl="${target,,}"
    local line model abbr
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        if [ -z "$line" ] || [[ "$line" == \#* ]]; then
            continue
        fi
        IFS='|' read -r model abbr <<< "$line"
        model="${model#"${model%%[![:space:]]*}"}"
        model="${model%"${model##*[![:space:]]}"}"
        abbr="${abbr#"${abbr%%[![:space:]]*}"}"
        abbr="${abbr%"${abbr##*[![:space:]]}"}"
        abbr="${abbr%-}"
        if [ "${model,,}" = "$tl" ] && [ -n "$abbr" ]; then
            printf '%s' "$abbr"
            return 0
        fi
    done < "$map_file"
}

# 寫入新的 EXIF 機身與縮寫對應至 Data/device-map.conf
save_device_prefix() {
    local model="$1"
    local abbr="$2"
    abbr="${abbr%-}"
    [ -z "$model" ] || [ -z "$abbr" ] && return 1

    local map_file
    map_file="$(_resolve_device_map_path)"
    [ -z "$map_file" ] && return 1

    local map_dir
    map_dir="$(dirname -- "$map_file")"
    mkdir -p "$map_dir" 2>/dev/null || return 1

    if [ ! -f "$map_file" ]; then
        printf '# 設備流水號縮寫對照表（格式：EXIF 機身型號|檔名縮寫前綴）\n' > "$map_file"
        printf '# 首次遇到未設定的新設備時，系統會詢問一次欲使用的縮寫並自動寫入此檔，後續同設備自動編號\n' >> "$map_file"
    elif [ -s "$map_file" ] && [ "$(tail -c 1 "$map_file" | wc -l | tr -d ' ')" -eq 0 ]; then
        printf '\n' >> "$map_file"
    fi
    printf '%s|%s\n' "$model" "$abbr" >> "$map_file"
}
