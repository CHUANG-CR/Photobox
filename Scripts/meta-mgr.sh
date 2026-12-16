#!/usr/bin/env bash
# 子程式：照片標籤、評分與資訊欄資料庫管理 (CRUD)
source "$LIBRARY_DIR/utils.sh"

clear
echo "=== 照片標籤、評分與資訊欄 ==="
echo "資料庫：$META_DB"
echo ""
echo "  1. 瀏覽全部資訊欄與評分清單"
echo "  2. 新增 / 更新照片資訊欄"
echo "  3. 查詢紀錄（依關鍵字 / 標籤 / 最低星等）"
echo "  4. 刪除照片資訊欄紀錄"
echo "  0. 返回主選單"
echo ""
read -r -p "請選擇操作 [0-4]: " op

print_table() {
    {
        printf '檔名\t星等\t標籤\t作品標題\t拍攝地點\n'
        awk -F'|' '
        NF > 0 {
            stars = ""
            for (i = 1; i <= $3; i++) stars = stars "*"
            printf "%s\t%-5s\t%s\t%s\t%s\n", $1, stars, $4, $2, $5
        }'
    } | print_centered_table
}

case "$op" in
    1)
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "目前尚無任何照片資訊欄紀錄，請先使用 [2] 新增。"
        else
            LC_ALL=C sort -t'|' -k3,3nr -k1,1 "$META_DB" | print_table
            echo ""
            echo "共 $(wc -l < "$META_DB" | tr -d ' ') 筆紀錄。"
        fi
        ;;
    2)
        check_workdir || exit 1
        echo ""
        mapfile -d '' -t all_files < <(
            find "$WORK_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 | LC_ALL=C sort -z
        )

        if [ "${#all_files[@]}" -eq 0 ]; then
            echo "目標目錄中找不到 JPG 照片，請先放入照片。"
            pause_screen
            exit 0
        fi

        # 動態掃描目標目錄下的設備分類子資料夾
        device_names=()
        device_dirs=()
        device_counts=()

        while IFS= read -r -d '' d; do
            cnt="$(find "$d" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) 2>/dev/null | wc -l | tr -d ' ')"
            if [ "$cnt" -gt 0 ]; then
                device_names+=("$(basename -- "$d")")
                device_dirs+=("$d")
                device_counts+=("$cnt")
            fi
        done < <(find "$WORK_DIR" -mindepth 1 -maxdepth 1 -type d -print0 | LC_ALL=C sort -z)

        root_count="$(find "$WORK_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) 2>/dev/null | wc -l | tr -d ' ')"

        selected_label="全部設備"
        scan_root="$WORK_DIR"
        found_files=()

        if [ "${#device_names[@]}" -gt 0 ]; then
            echo "請選擇要操作的設備："
            opt_idx=1
            opt_types=()
            opt_vals=()

            for i in "${!device_names[@]}"; do
                printf "  %2d. %s（%s 張）\n" "$opt_idx" "${device_names[$i]}" "${device_counts[$i]}"
                opt_types+=("dir")
                opt_vals+=("${device_dirs[$i]}")
                opt_idx=$((opt_idx + 1))
            done

            if [ "$root_count" -gt 0 ]; then
                printf "  %2d. 未分類（根目錄，%s 張）\n" "$opt_idx" "$root_count"
                opt_types+=("root")
                opt_vals+=("$WORK_DIR")
                opt_idx=$((opt_idx + 1))
            fi

            printf "  %2d. 全部設備（共 %s 張）\n" "$opt_idx" "${#all_files[@]}"
            opt_types+=("all")
            opt_vals+=("$WORK_DIR")
            max_dev_opt="$opt_idx"

            echo "   0. 取消返回"
            echo ""
            read -r -p "請選擇設備 [0-${max_dev_opt}]: " dev_choice
            if [ "$dev_choice" = "0" ] || [ "$dev_choice" = "q" ]; then
                exit 0
            fi

            if ! [[ "$dev_choice" =~ ^[0-9]+$ ]] || [ "$dev_choice" -lt 1 ] || [ "$dev_choice" -gt "$max_dev_opt" ]; then
                echo "[錯誤] 編號超出範圍或格式不正確。"
                pause_screen
                exit 1
            fi

            sel_i=$((dev_choice - 1))
            case "${opt_types[$sel_i]}" in
                dir)
                    scan_root="${opt_vals[$sel_i]}"
                    selected_label="$(basename -- "$scan_root")"
                    mapfile -d '' -t found_files < <(
                        find "$scan_root" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 | LC_ALL=C sort -z
                    )
                    ;;
                root)
                    scan_root="$WORK_DIR"
                    selected_label="未分類"
                    mapfile -d '' -t found_files < <(
                        find "$WORK_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 | LC_ALL=C sort -z
                    )
                    ;;
                all)
                    scan_root="$WORK_DIR"
                    selected_label="全部設備"
                    found_files=("${all_files[@]}")
                    ;;
            esac
            echo ""
        else
            found_files=("${all_files[@]}")
        fi

        echo "[${selected_label}] 照片清單："
        for i in "${!found_files[@]}"; do
            bn="$(basename -- "${found_files[$i]}")"
            mark=""
            awk -F'|' -v fn="$bn" '$1 == fn { found=1; exit } END { exit !found }' "$META_DB" \
                && mark=" [已記錄]"
            printf "  %2d. %s%s\n" "$((i + 1))" "${found_files[$i]#"$scan_root/"}" "$mark"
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
            echo "[既有紀錄] 標題：$old_title | 星等：${old_rating}★ | 標籤：$old_tags | 地點：$old_note"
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
            read -r -p "分類標籤（多標籤以逗號分隔，例: 建築,夜拍）: " tags
            tags="${tags:-$old_tags}"
            tags="${tags:-未分類}"
            if is_safe_field "$tags"; then break; fi
            echo "[錯誤] 標籤不可包含 '|' 字元。"
        done

        while true; do
            read -r -p "拍攝地點備註（可留白）: " note
            note="${note:-$old_note}"
            if is_safe_field "$note"; then break; fi
            echo "[錯誤] 拍攝地點備註不可包含 '|' 字元。"
        done

        awk -F'|' -v fn="$fname" '$1 != fn' "$META_DB" > "${META_DB}.tmp"
        printf '%s|%s|%s|%s|%s\n' "$fname" "$title" "$rating" "$tags" "$note" >> "${META_DB}.tmp"
        LC_ALL=C sort -t'|' -k1,1 "${META_DB}.tmp" -o "${META_DB}.tmp"
        mv "${META_DB}.tmp" "$META_DB"

        echo ""
        echo "[成功] 已儲存 '$fname' 的資訊欄紀錄（${rating}★ / $tags）。"
        ;;
    3)
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "資料庫目前為空。"
            pause_screen
            exit 0
        fi
        echo "  1. 依關鍵字查詢（搜尋檔名、標題、標籤與地點）"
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
            read -r -p "確定刪除 '$del_fn' 的資訊欄紀錄（不會刪除原照片）？(y/N): " confirm
            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                awk -F'|' -v fn="$del_fn" '$1 != fn' "$META_DB" > "${META_DB}.tmp" \
                    && mv "${META_DB}.tmp" "$META_DB"
                echo "[成功] 已刪除 '$del_fn' 的資訊欄紀錄。"
            else
                echo "已取消刪除。"
            fi
        fi
        ;;
    0) exit 0 ;;
    *) echo "[錯誤] 無效選項。" ;;
esac

pause_screen
