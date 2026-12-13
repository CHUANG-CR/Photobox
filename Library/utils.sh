#!/usr/bin/env bash
# 共用驗證與文字處理函式庫

check_workdir() {
    if [ ! -d "$WORK_DIR" ] || [ ! -r "$WORK_DIR" ]; then
        echo "[錯誤] 目標目錄不存在或無法讀取：$WORK_DIR"
        pause_screen
        return 1
    fi
    return 0
}

require_exiftool() {
    if ! command -v exiftool >/dev/null 2>&1; then
        echo "[錯誤] 此功能需要 exiftool 才能讀取照片 EXIF 資訊。"
        echo "       請先安裝：sudo apt update && sudo apt install -y libimage-exiftool-perl"
        pause_screen
        return 1
    fi
    return 0
}

is_safe_field() {
    [[ "$1" != *"|"* ]]
}

html_escape() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    s="${s//\"/&quot;}"
    s="${s//\'/&#39;}"
    printf '%s' "$s"
}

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

pause_screen() {
    echo ""
    read -r -p "按 Enter 鍵返回主選單..." _
}
