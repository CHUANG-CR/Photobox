#!/usr/bin/env bash
# 子程式：照片標籤、評分與拍攝心得資料庫管理 (CRUD)
source "$LIBRARY_DIR/utils.sh"

clear
echo "=== 照片標籤、評分與心得庫 ==="
echo "資料庫：$META_DB"
echo ""
echo "  1. 瀏覽全部心得與評分清單"
echo "  2. 新增 / 更新照片標籤與心得"
echo "  3. 查詢紀錄（依關鍵字 / 標籤 / 最低星等）"
echo "  4. 刪除照片心得紀錄"
echo "  0. 返回主選單"
echo ""
read -r -p "請選擇操作 [0-4]: " op

print_table() {
    {
        printf '檔名\t星等\t標籤\t作品標題\t拍攝心得\n'
        awk -F'|' '
        NF > 0 {
            stars = ""
            for (i = 1; i <= $3; i++) stars = stars "*"
            printf "%s\t%s\t%s\t%s\t%s\n", $1, stars, $4, $2, $5
        }'
    } | print_centered_table
}

case "$op" in
    1)
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "目前尚無任何照片心得紀錄，請先使用 [2] 新增。"
        else
            print_table < "$META_DB"
            echo ""
            echo "共 $(wc -l < "$META_DB" | tr -d ' ') 筆紀錄。"
        fi
        ;;
    2)
        check_workdir || exit 1
        echo ""
        mapfile -d '' -t found_files < <(
            find "$WORK_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 | sort -z
        )

        if [ "${#found_files[@]}" -eq 0 ]; then
            echo "目標目錄中找不到 JPG 照片，請先放入照片。"
            pause_screen
            exit 0
        fi

        echo "目前目錄中的照片清單："
        for i in "${!found_files[@]}"; do
            bn="$(basename -- "${found_files[$i]}")"
            mark=""
            awk -F'|' -v fn="$bn" '$1 == fn { found=1; exit } END { exit !found }' "$META_DB" \
                && mark=" [已記錄]"
            printf "  %2d. %s%s\n" "$((i + 1))" "${found_files[$i]#"$WORK_DIR/"}" "$mark"
        done
        echo ""
        read -r -p "請輸入照片編號 [1-${#found_files[@]}]（輸入 q 取消）: " idx
        [ "$idx" = "q" ] && exit 0

        if ! [[ "$idx" =~ ^[0-9]+$ ]] || [ "$idx" -lt 1 ] || [ "$idx" -gt "${#found_files[@]}" ]; then
            echo "[錯誤] 編號超出範圍或格式不正確。"
            pause_screen
            exit 1
        fi

        fname="$(basename -- "${found_files[$((idx - 1))]}")"
        echo ""
        echo "已選擇照片：$fname"

        old_title="" old_rating="" old_tags="" old_note=""
        existing="$(awk -F'|' -v fn="$fname" '$1 == fn { print; exit }' "$META_DB")"
        if [ -n "$existing" ]; then
            IFS='|' read -r _ old_title old_rating old_tags old_note <<< "$existing"
            echo "[既有紀錄] 標題：$old_title | 星等：${old_rating}★ | 標籤：$old_tags | 心得：$old_note"
            echo "（直接按 Enter 可保留原內容）"
        fi
        echo ""

        while true; do
            read -r -p "作品標題（不可含 '|'）: " title
            title="${title:-$old_title}"
            if [ -n "$title" ] && is_safe_field "$title"; then break; fi
            echo "[錯誤] 標題不可為空或包含 '|' 字元。"
        done

        while true; do
            read -r -p "喜愛評分 [1-5 星]: " rating
            rating="${rating:-$old_rating}"
            if [[ "$rating" =~ ^[1-5]$ ]]; then break; fi
            echo "[錯誤] 請輸入 1 到 5 之間的整數。"
        done

        while true; do
            read -r -p "分類標籤（多標籤以逗號分隔，例: 街拍,夜拍）: " tags
            tags="${tags:-$old_tags}"
            tags="${tags:-未分類}"
            if is_safe_field "$tags"; then break; fi
            echo "[錯誤] 標籤不可包含 '|' 字元。"
        done

        while true; do
            read -r -p "拍攝心得 / 地點備註（可留白）: " note
            note="${note:-$old_note}"
            if is_safe_field "$note"; then break; fi
            echo "[錯誤] 心得不可包含 '|' 字元。"
        done

        awk -F'|' -v fn="$fname" '$1 != fn' "$META_DB" > "${META_DB}.tmp"
        printf '%s|%s|%s|%s|%s\n' "$fname" "$title" "$rating" "$tags" "$note" >> "${META_DB}.tmp"
        LC_ALL=C sort -t'|' -k1,1 "${META_DB}.tmp" -o "${META_DB}.tmp"
        mv "${META_DB}.tmp" "$META_DB"

        echo ""
        echo "[成功] 已儲存 '$fname' 的評分與心得紀錄（${rating}★ / $tags）。"
        ;;
    3)
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "資料庫目前為空。"
            pause_screen
            exit 0
        fi
        echo "  1. 依關鍵字查詢（搜尋檔名、標題、標籤與心得）"
        echo "  2. 依最低星等篩選（例：列出 4 星以上精選）"
        read -r -p "請選擇查詢方式 [1-2]: " qmode
        echo ""

        if [ "$qmode" = "1" ]; then
            read -r -p "請輸入搜尋關鍵字: " kw
            if [ -z "$kw" ]; then
                echo "[錯誤] 關鍵字不可為空。"
            else
                res="$(grep -i -- "$kw" "$META_DB")"
                if [ -z "$res" ]; then
                    echo "查無符合 '$kw' 的紀錄。"
                else
                    echo "$res" | print_table
                fi
            fi
        elif [ "$qmode" = "2" ]; then
            read -r -p "請輸入最低星等 [1-5]: " min_r
            if ! [[ "$min_r" =~ ^[1-5]$ ]]; then
                echo "[錯誤] 請輸入 1 到 5 之間的數字。"
            else
                res="$(awk -F'|' -v m="$min_r" '($3 + 0) >= m' "$META_DB")"
                if [ -z "$res" ]; then
                    echo "查無評分 >= ${min_r}★ 的紀錄。"
                else
                    echo "$res" | print_table
                fi
            fi
        else
            echo "[錯誤] 無效選項。"
        fi
        ;;
    4)
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "資料庫目前為空，無可刪除紀錄。"
            pause_screen
            exit 0
        fi
        print_table < "$META_DB"
        echo ""
        read -r -p "請輸入欲刪除紀錄的照片檔名（例: IMG_0156.JPG）: " del_fn
        if ! awk -F'|' -v fn="$del_fn" '$1 == fn { f=1; exit } END { exit !f }' "$META_DB"; then
            echo "[錯誤] 資料庫中找不到 '$del_fn'。"
        else
            read -r -p "確定刪除 '$del_fn' 的心得紀錄（不會刪除原照片）？(y/N): " confirm
            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                awk -F'|' -v fn="$del_fn" '$1 != fn' "$META_DB" > "${META_DB}.tmp" \
                    && mv "${META_DB}.tmp" "$META_DB"
                echo "[成功] 已刪除 '$del_fn' 的心得紀錄。"
            else
                echo "已取消刪除。"
            fi
        fi
        ;;
    0) exit 0 ;;
    *) echo "[錯誤] 無效選項。" ;;
esac

pause_screen
