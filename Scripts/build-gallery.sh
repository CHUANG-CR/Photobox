#!/usr/bin/env bash
# 子程式：更新或建立整合 EXIF 參數與資訊欄的靜態網頁相簿 (index.html)
source "$LIBRARY_DIR/utils.sh"

clear
echo "=== 靜態網頁相簿更新 / 生成器 ==="
echo "目標目錄：$WORK_DIR"
echo ""
check_workdir || exit 1

# 檢查是否已有既有 index.html；若有則採「保留自訂樣式、只更新標題與卡片」的更新模式
out_html="$WORK_DIR/index.html"
is_update=0
existing_title=""
if [ -f "$out_html" ] && grep -q '<main>' "$out_html" && grep -q '</main>' "$out_html"; then
    is_update=1
    existing_title="$(awk '
        /<title>.*<\/title>/ {
            i1 = index($0, "<title>")
            i2 = index($0, "</title>")
            if (i1 > 0 && i2 > i1) {
                print substr($0, i1 + 7, i2 - i1 - 7)
                exit
            }
        }
    ' "$out_html")"
    echo "[模式] 偵測到既有網頁相簿，將直接修改更新：$out_html"
    echo ""
fi

# 詢問網頁標題（更新模式按 Enter 保留原標題，新建模式預設為「我的攝影作品集」）
if [ "$is_update" -eq 1 ] && [ -n "$existing_title" ]; then
    read -r -p "請輸入相簿網頁標題（直接按 Enter 保留目前標題 '${existing_title}'）: " g_title
    if [ -z "$g_title" ]; then
        esc_gtitle="$existing_title"
    else
        esc_gtitle="$(html_escape "$g_title")"
    fi
else
    read -r -p "請輸入相簿網頁標題（直接按 Enter 預設 '我的攝影作品集'）: " g_title
    g_title="${g_title:-我的攝影作品集}"
    esc_gtitle="$(html_escape "$g_title")"
fi

# 選擇要收錄進網頁的照片範圍
echo ""
echo "請選擇要收錄的照片範圍："
echo "  1. 全部照片"
echo "  2. 排除人像"
echo "  3. 喜愛程度5星"
echo "  0. 返回主選單"
read -r -p "請選擇 [0-3]: " filter_mode

case "$filter_mode" in
    1|2|3) ;;
    0) exit 0 ;;
    *)
        echo "[錯誤] 無效選項。"
        pause_screen
        exit 1
        ;;
esac

# 將 Data/photo-meta.db 載入記憶體關聯陣列以便快速查詢
declare -A m_title m_rating m_tags m_note
if [ -s "$META_DB" ]; then
    while IFS='|' read -r fn ti ra ta no; do
        [ -z "$fn" ] && continue
        m_title["$fn"]="$ti"
        m_rating["$fn"]="$ra"
        m_tags["$fn"]="$ta"
        m_note["$fn"]="$no"
    done < "$META_DB"
fi

# 載入主題排序表並批次讀取全部照片 EXIF，組成待排序紀錄
load_theme_map

records=()
while IFS=$'\t' read -r dir fn dt model fl fnum exp iso _w _h _orient; do
    [ -z "$dir" ] && continue; src="${dir}/${fn}"
    if [ "$dt" = "-" ] || [ -z "$dt" ]; then
        dt="$(file_mtime_fmt "$src" '%Y-%m-%d %H:%M')"
    fi
    rating="${m_rating[$fn]:-0}"
    first_tag="${m_tags[$fn]%%,*}"
    t_idx="$(resolve_theme_index "$first_tag")"
    if [ "$t_idx" -ge 0 ]; then
        theme_rank=$((t_idx + 1))
    else
        theme_rank=999
    fi

    records+=("${theme_rank}"$'\t'"${rating}"$'\t'"${dt}"$'\t'"${src}"$'\t'"${fn}"$'\t'"${model}"$'\t'"${fl}"$'\t'"${fnum}"$'\t'"${exp}"$'\t'"${iso}")


done < <(read_exif_records "$WORK_DIR" "hm")

if [ "${#records[@]}" -eq 0 ]; then
    echo ""
    echo "目標目錄中找不到任何 JPG 照片。"
    pause_screen
    exit 0
fi

# 排序順序：星等（降冪）-> 主題順序（升冪）-> 拍攝時間（新到舊）-> 檔名（升冪）
mapfile -t sorted_records < <(printf '%s\n' "${records[@]}" | sort -t$'\t' -k2,2nr -k1,1n -k3,3r -k5,5)

# 逐張篩選並組裝 HTML 作品卡片寫入暫存檔
tmp_cards="$(mktemp "${TMPDIR:-/tmp}/photobox.XXXXXX")"
included=0

for rec in "${sorted_records[@]}"; do
    IFS=$'\t' read -r _theme_rank rating dt src fn model fl fnum exp iso <<< "$rec"


    rating="${m_rating[$fn]:-0}"
    tags="${m_tags[$fn]}"
    title="${m_title[$fn]:-$fn}"
    note="${m_note[$fn]}"

    rel_path="${src#"$WORK_DIR/"}"

    # 依所選收錄範圍過濾照片（2: 排除人像；3: 僅 5 星）
    if [ "$filter_mode" = "2" ]; then
        if [[ "${rel_path,,}" == portrait/* ]] \
            || { [ "$_theme_rank" -ge 1 ] && [ "$_theme_rank" -le "${#THEME_DIRS[@]}" ] && [ "${THEME_DIRS[$((_theme_rank - 1))],,}" = "portrait" ]; } \
            || [[ "${tags,,}" == *人像* || "${tags,,}" == *portrait* ]]; then
            continue
        fi
    elif [ "$filter_mode" = "3" ] && [ "$rating" -ne 5 ]; then
        continue
    fi

    img_url="$(url_encode_path "$rel_path")"
    esc_title="$(html_escape "$title")"
    esc_fn="$(html_escape "$fn")"
    esc_note="$(html_escape "$note")"

    # 組合星等圖示、EXIF 參數列與標籤膠囊 HTML
    stars_html=""
    if [ "$rating" -gt 0 ]; then
        s_str=""
        for ((i = 1; i <= rating; i++)); do s_str+="★"; done
        stars_html="<span class=\"stars\">${s_str}</span>"
    fi

    exif_parts=()
    [ "$model" != "-" ] && [ -n "$model" ] && exif_parts+=("$(html_escape "$model")")
    [ "$fl" != "-" ]    && [ -n "$fl" ]    && exif_parts+=("$(html_escape "$fl")")
    [ "$fnum" != "-" ]  && [ -n "$fnum" ]  && exif_parts+=("f/$(html_escape "$fnum")")
    [ "$exp" != "-" ]   && [ -n "$exp" ]   && exif_parts+=("$(html_escape "$exp")s")
    [ "$iso" != "-" ]   && [ -n "$iso" ]   && exif_parts+=("ISO $(html_escape "$iso")")

    exif_line=""
    for p in "${exif_parts[@]}"; do
        if [ -z "$exif_line" ]; then
            exif_line="$p"
        else
            exif_line="${exif_line} · ${p}"
        fi
    done
    [ -z "$exif_line" ] && exif_line="無 EXIF 參數"

    tags_html=""
    if [ -n "$tags" ]; then
        IFS=',' read -ra tag_arr <<< "$tags"
        for t in "${tag_arr[@]}"; do
            t="${t#"${t%%[![:space:]]*}"}"
            t="${t%"${t##*[![:space:]]}"}"
            [ -n "$t" ] && tags_html+="<span class=\"tag\">#$(html_escape "$t")</span>"
        done
    fi

    {
        cat << EOF
      <article class="card">
        <div class="thumb-wrap" data-src="${img_url}" data-title="${esc_title}" data-exif="${exif_line}" onclick="openLightbox(this)">
          <img src="${img_url}" alt="${esc_title}" loading="lazy">
        </div>
        <div class="meta">
          <div class="title-row">
            <h2>${esc_title}</h2>
            ${stars_html}
          </div>
          <div class="sub">${dt} · ${esc_fn}</div>
          <div class="exif">${exif_line}</div>
EOF
        [ -n "$tags_html" ] && printf '          <div class="tags">%s</div>\n' "$tags_html"
        [ -n "$esc_note" ]  && printf '          <p class="note">%s</p>\n' "$esc_note"
        cat << 'EOF'
        </div>
      </article>
EOF
    } >> "$tmp_cards"
    included=$((included + 1))
done

if [ "$included" -eq 0 ]; then
    rm -f "$tmp_cards"
    echo ""
    echo "[提示] 沒有符合篩選條件的照片，未更新網頁檔。"
    pause_screen
    exit 0
fi

# 依是否已有既有網頁決定「局部更新」或「從頭建立完整 HTML」
gen_time="$(date '+%Y-%m-%d %H:%M')"

if [ "$is_update" -eq 1 ]; then
    # 更新模式：透過 awk 只替換 <title>、header <h1>/<p> 與 <main> 內卡片，保留自訂 CSS/JS
    tmp_out="$(mktemp "${TMPDIR:-/tmp}/photobox.XXXXXX")"
    summary_text="共收錄 ${included} 張作品 · 更新時間：${gen_time} · 點擊照片可放大檢視原圖"
    if NEW_TITLE="$esc_gtitle" NEW_SUMMARY="$summary_text" CARDS_FILE="$tmp_cards" awk '
        BEGIN {
            in_header = 0
            in_main = 0
            header_p_done = 0
            title = ENVIRON["NEW_TITLE"]
            summary = ENVIRON["NEW_SUMMARY"]
            cards_file = ENVIRON["CARDS_FILE"]
        }
        /<header>/ { in_header = 1 }
        /<\/header>/ { in_header = 0 }
        /<title>.*<\/title>/ {
            i1 = index($0, "<title>")
            i2 = index($0, "</title>")
            if (i1 > 0 && i2 > i1) {
                print substr($0, 1, i1 + 6) title substr($0, i2)
                next
            }
        }
        in_header && /<h1>.*<\/h1>/ {
            i1 = index($0, "<h1>")
            i2 = index($0, "</h1>")
            if (i1 > 0 && i2 > i1) {
                print substr($0, 1, i1 + 3) title substr($0, i2)
                next
            }
        }
        in_header && !header_p_done && /<p>.*<\/p>/ {
            i1 = index($0, "<p>")
            i2 = index($0, "</p>")
            if (i1 > 0 && i2 > i1) {
                print substr($0, 1, i1 + 2) summary substr($0, i2)
                header_p_done = 1
                next
            }
        }
        /<main>/ {
            print
            while ((getline line < cards_file) > 0) {
                print line
            }
            close(cards_file)
            in_main = 1
            next
        }
        /<\/main>/ {
            in_main = 0
            print
            next
        }
        !in_main {
            print
        }
    ' "$out_html" > "$tmp_out"; then
        chmod 644 "$tmp_out"
        mv "$tmp_out" "$out_html"
    else
        rm -f "$tmp_out" "$tmp_cards"
        echo "[錯誤] 更新網頁相簿失敗。"
        pause_screen
        exit 1
    fi
    rm -f "$tmp_cards"

    echo ""
    echo "[成功] 已直接更新既有網頁相簿！"
else
    # 新建模式：輸出完整暗色系響應式相簿模板（含燈箱放大與 Esc 關閉）
    cat << EOF > "$out_html"
<!DOCTYPE html>
<html lang="zh-Hant">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${esc_gtitle}</title>
  <style>
    :root { --bg: #121418; --card: #1b1f26; --text: #eef1f5; --muted: #9aa4b2; --accent: #f5b942; --tag: #2a313d; }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: system-ui, -apple-system, "Noto Sans TC", sans-serif; background: var(--bg); color: var(--text); }
    header { max-width: 1280px; margin: 0 auto; padding: 32px 24px 16px; border-bottom: 1px solid #262c36; }
    header h1 { margin: 0 0 6px; font-size: 1.8rem; }
    header p { margin: 0; color: var(--muted); font-size: 0.92rem; }
    .header-notice { margin-top: 8px; font-size: 0.84rem; line-height: 1.6; color: var(--muted); }
    .header-notice a { color: var(--accent); text-decoration: none; border-bottom: 1px solid rgba(245, 185, 66, 0.4); padding-bottom: 1px; transition: opacity 0.2s ease; }
    .header-notice a:hover { opacity: 0.85; border-bottom-color: var(--accent); }
    main { max-width: 1280px; margin: 0 auto; padding: 24px; display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 20px; }
    .card { background: var(--card); border-radius: 12px; overflow: hidden; border: 1px solid #262c36; display: flex; flex-direction: column; }
    .thumb-wrap { aspect-ratio: 4 / 3; background: #0b0d10; overflow: hidden; cursor: zoom-in; }
    .thumb-wrap img { width: 100%; height: 100%; object-fit: cover; transition: transform 0.25s ease; display: block; }
    .thumb-wrap:hover img { transform: scale(1.03); }
    .meta { padding: 14px 16px 16px; display: flex; flex-direction: column; gap: 6px; }
    .title-row { display: flex; justify-content: space-between; align-items: center; gap: 8px; }
    .title-row h2 { margin: 0; font-size: 1.05rem; font-weight: 600; word-break: break-word; }
    .stars { color: var(--accent); font-size: 0.95rem; white-space: nowrap; }
    .sub { color: var(--muted); font-size: 0.8rem; }
    .exif { font-family: ui-monospace, SFMono-Regular, monospace; font-size: 0.78rem; color: #c7d0dc; background: #14181e; padding: 6px 8px; border-radius: 6px; }
    .tags { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 2px; }
    .tag { background: var(--tag); color: #cbd5e1; font-size: 0.76rem; padding: 2px 8px; border-radius: 999px; }
    .note { margin: 4px 0 0; font-size: 0.88rem; line-height: 1.5; color: #dbe2ea; }
    #lightbox { position: fixed; inset: 0; background: rgba(0,0,0,0.9); display: none; flex-direction: column; align-items: center; justify-content: center; padding: 24px; z-index: 99; cursor: zoom-out; }
    #lightbox.open { display: flex; }
    #lightbox img { max-width: 92vw; max-height: 80vh; border-radius: 8px; box-shadow: 0 12px 40px rgba(0,0,0,0.6); }
    #lb-cap { margin-top: 14px; text-align: center; color: #e2e8f0; font-size: 0.95rem; }
    #lb-exif { margin-top: 4px; color: var(--muted); font-family: ui-monospace, monospace; font-size: 0.82rem; }
  </style>
</head>
<body>
  <header>
    <h1>${esc_gtitle}</h1>
    <p>共收錄 ${included} 張作品 · 生成時間：${gen_time} · 點擊照片可放大檢視原圖</p>
    <p class="header-notice">非商業個人攝影展示 · 交流、合作邀約、原圖索取或入鏡照片撤除申請（請附檔名）請聯繫 <a href="https://www.instagram.com/qiren.zhuang/" target="_blank" rel="noopener noreferrer">Instagram (@qiren.zhuang)</a></p>
  </header>
  <main>
EOF

    cat "$tmp_cards" >> "$out_html"
    rm -f "$tmp_cards"

    cat << 'EOF' >> "$out_html"
  </main>
  <div id="lightbox" onclick="this.classList.remove('open')">
    <img id="lb-img" src="" alt="">
    <div id="lb-cap"></div>
    <div id="lb-exif"></div>
  </div>
  <script>
    function openLightbox(el) {
      document.getElementById('lb-img').src = el.dataset.src;
      document.getElementById('lb-cap').textContent = el.dataset.title;
      document.getElementById('lb-exif').textContent = el.dataset.exif;
      document.getElementById('lightbox').classList.add('open');
    }
    document.addEventListener('keydown', e => {
      if (e.key === 'Escape') document.getElementById('lightbox').classList.remove('open');
    });
  </script>
</body>
</html>
EOF

    echo ""
    echo "[成功] 尚無既有相簿，已建立全新網頁相簿！"
fi
echo "       收錄張數：$included 張"
echo "       檔案位置：$out_html"
echo ""

# Linux 環境若有 xdg-open，詢問是否立即以預設瀏覽器開啟預覽
if command -v xdg-open >/dev/null 2>&1; then
    read -r -p "是否立即使用預設瀏覽器開啟相簿？(y/N): " open_now
    if [[ "$open_now" =~ ^[Yy]$ ]]; then
        xdg-open "$out_html" >/dev/null 2>&1 &
        echo "已呼叫瀏覽器開啟相簿。"
    fi
fi

pause_screen
