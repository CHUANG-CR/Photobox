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

# 將管線輸入的 photo-meta.db 紀錄轉成置中對齊表格輸出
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

# 依第 1 個主標籤查詢對應的分類資料夾名稱（讀取 Data/theme-map.conf）
get_theme_dir() {
    local idx
    [ "${#THEME_DIRS[@]}" -eq 0 ] && load_theme_map
    idx="$(resolve_theme_index "$1")"
    if [ "$idx" -ge 0 ]; then
        printf '%s' "${THEME_DIRS[$idx]}"
    fi
}

# 掃描 Gallery/ 與 photo-meta.db，計算指定前綴的下一個流水號檔名（兩位數補零）
next_seq_filename() {
    local prefix="$1"
    local max_n=0
    local f bn num

    while IFS= read -r -d '' f; do
        bn="$(basename -- "$f")"
        if [[ "$bn" =~ ^${prefix}([0-9]+)\.[Jj][Pp][Ee]?[Gg]$ ]]; then
            num=$((10#${BASH_REMATCH[1]}))
            [ "$num" -gt "$max_n" ] && max_n="$num"
        fi
    done < <(find "$WORK_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0)

    if [ -s "$META_DB" ]; then
        while IFS='|' read -r bn _rest; do
            if [[ "$bn" =~ ^${prefix}([0-9]+)\.[Jj][Pp][Ee]?[Gg]$ ]]; then
                num=$((10#${BASH_REMATCH[1]}))
                [ "$num" -gt "$max_n" ] && max_n="$num"
            fi
        done < "$META_DB"
    fi

    printf '%s%02d.JPG' "$prefix" "$((max_n + 1))"
}

case "$op" in
    1)
        # 操作 1：瀏覽全部紀錄（依星等由高到低、同星等依檔名排序）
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
        # 操作 2：新增或更新照片資訊欄（依設備篩選 -> 編輯 -> 自動流水號改名 -> 主題歸類 -> 寫入資料庫）
        check_workdir || exit 1
        echo ""
        # 透過 EXIF 機身型號動態依設備分類照片
        exif_items=()
        declare -A dev_count_map=()
        while IFS=$'\t' read -r dir fn _dt raw_model _rest; do
            [ -z "$dir" ] && continue
            [ -z "$raw_model" ] && raw_model="-"
            if [ "$raw_model" = "-" ]; then
                dev_group="未知設備"
            elif [[ "${raw_model,,}" == *iphone* ]]; then
                dev_group="iPhone"
            else
                dev_group="$raw_model"
            fi
            exif_items+=("${fn}"$'\t'"${dev_group}"$'\t'"${raw_model}"$'\t'"${dir}/${fn}")
            dev_count_map["$dev_group"]=$(( ${dev_count_map["$dev_group"]:-0} + 1 ))
        done < <(read_exif_records "$WORK_DIR" "hm")

        if [ "${#exif_items[@]}" -eq 0 ]; then
            echo "目標目錄中找不到 JPG 照片，請先放入照片。"
            pause_screen
            exit 0
        fi

        # 依檔名排序全部照片，並整理設備選單順序（未知設備置底）
        mapfile -t sorted_items < <(printf '%s\n' "${exif_items[@]}" | LC_ALL=C sort -t$'\t' -k1,1)

        device_names=()
        has_unknown=0
        while IFS= read -r dev; do
            [ -z "$dev" ] && continue
            if [ "$dev" = "未知設備" ]; then
                has_unknown=1
            else
                device_names+=("$dev")
            fi
        done < <(printf '%s\n' "${!dev_count_map[@]}" | LC_ALL=C sort)
        [ "$has_unknown" -eq 1 ] && device_names+=("未知設備")

        selected_label="全部設備"
        found_files=()
        found_raw_models=()

        if [ "${#device_names[@]}" -gt 0 ]; then
            echo "請選擇要操作的設備："
            opt_idx=1
            opt_types=()
            opt_vals=()

            for dev in "${device_names[@]}"; do
                printf "  %2d. %s（%s 張）\n" "$opt_idx" "$dev" "${dev_count_map[$dev]}"
                opt_types+=("dev")
                opt_vals+=("$dev")
                opt_idx=$((opt_idx + 1))
            done

            printf "  %2d. 全部設備（共 %s 張）\n" "$opt_idx" "${#sorted_items[@]}"
            opt_types+=("all")
            opt_vals+=("")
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
                dev)
                    target_dev="${opt_vals[$sel_i]}"
                    selected_label="$target_dev"
                    for item in "${sorted_items[@]}"; do
                        IFS=$'\t' read -r _fn _group _raw_model _path <<< "$item"
                        if [ "$_group" = "$target_dev" ]; then
                            found_files+=("$_path")
                            found_raw_models+=("$_raw_model")
                        fi
                    done
                    ;;
                all)
                    selected_label="全部設備"
                    for item in "${sorted_items[@]}"; do
                        IFS=$'\t' read -r _fn _group _raw_model _path <<< "$item"
                        found_files+=("$_path")
                        found_raw_models+=("$_raw_model")
                    done
                    ;;
            esac
            echo ""
        fi

        # 列出選定設備的照片清單，並標註所屬主題資料夾與是否已有資訊欄紀錄
        echo "[${selected_label}] 照片清單："
        for i in "${!found_files[@]}"; do
            rel="${found_files[$i]#"$WORK_DIR/"}"
            bn="$(basename -- "${found_files[$i]}")"
            sub_dir="$(dirname -- "$rel")"
            if [ "$sub_dir" = "." ]; then
                disp="$bn"
            else
                disp="${bn} (${sub_dir})"
            fi
            mark=""
            awk -F'|' -v fn="$bn" '$1 == fn { found=1; exit } END { exit !found }' "$META_DB" \
                && mark=" [已記錄]"
            printf "  %2d. %s%s\n" "$((i + 1))" "$disp" "$mark"
        done
        echo ""
        read -r -p "請輸入照片編號 [1-${#found_files[@]}]（輸入 q 取消）: " idx
        [ "$idx" = "q" ] && exit 0

        if ! [[ "$idx" =~ ^[0-9]+$ ]] || [ "$idx" -lt 1 ] || [ "$idx" -gt "${#found_files[@]}" ]; then
            echo "[錯誤] 編號超出範圍或格式不正確。"
            pause_screen
            exit 1
        fi

        selected_path="${found_files[$((idx - 1))]}"
        selected_raw_model="${found_raw_models[$((idx - 1))]}"
        orig_fname="$(basename -- "$selected_path")"
        fname="$orig_fname"
        echo ""
        echo "已選擇照片：$fname"

        # 讀取既有紀錄（若有），按 Enter 可保留原本欄位內容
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

        # 動態從 theme-map.conf 組合主標籤提示文字，並自動將全形逗號／頓號轉為半形逗號
        load_theme_map
        theme_hint=""
        for klist in "${THEME_KEYS[@]}"; do
            primary_k="${klist%%,*}"
            primary_k="${primary_k#"${primary_k%%[![:space:]]*}"}"
            primary_k="${primary_k%"${primary_k##*[![:space:]]}"}"
            if [ -n "$primary_k" ]; then
                [ -n "$theme_hint" ] && theme_hint+="/"
                theme_hint+="$primary_k"
            fi
        done
        theme_hint="${theme_hint:-人像/載具/建築/街拍}"

        while true; do
            read -r -p "分類標籤（主: ${theme_hint}；副: Cosplay/夜拍，例: 建築,夜拍）: " tags
            tags="${tags:-$old_tags}"
            tags="${tags:-未分類}"
            tags="${tags//，/,}"
            tags="${tags//、/,}"
            if is_safe_field "$tags"; then break; fi
            echo "[錯誤] 標籤不可包含 '|' 字元。"
        done

        while true; do
            read -r -p "拍攝地點備註（可留白）: " note
            note="${note:-$old_note}"
            if is_safe_field "$note"; then break; fi
            echo "[錯誤] 拍攝地點備註不可包含 '|' 字元。"
        done

        echo ""
        # 1. 先改名流水號（從 Data/device-map.conf 讀取縮寫；首次遇到新設備時詢問並記憶）
        cur_dir="$(dirname -- "$selected_path")"
        dev_abbr=""
        if [ -n "$selected_raw_model" ] && [ "$selected_raw_model" != "-" ] && [ "$selected_raw_model" != "未知設備" ]; then
            dev_abbr="$(lookup_device_prefix "$selected_raw_model")"
            if [ -z "$dev_abbr" ]; then
                echo "[新設備] 偵測到尚未設定縮寫的設備：${selected_raw_model}"
                while true; do
                    read -r -p "請輸入此設備的檔名縮寫（限英數、'-'、'_'，例: R50；直接按 Enter 暫不改名）: " input_abbr
                    input_abbr="${input_abbr#"${input_abbr%%[![:space:]]*}"}"
                    input_abbr="${input_abbr%"${input_abbr##*[![:space:]]}"}"
                    while [[ "$input_abbr" == *- ]]; do input_abbr="${input_abbr%-}"; done
                    if [ -z "$input_abbr" ]; then
                        break
                    elif [[ "$input_abbr" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
                        dev_abbr="$input_abbr"
                        if save_device_prefix "$selected_raw_model" "$dev_abbr"; then
                            echo "[設定] 已記錄設備縮寫：${selected_raw_model} -> ${dev_abbr}-XX.JPG"
                        fi
                        break
                    else
                        echo "[錯誤] 縮寫只能包含英文字母、數字、'-' 與 '_'，且需以英數開頭。"
                    fi
                done
            fi
        fi

        dev_prefix=""
        [ -n "$dev_abbr" ] && dev_prefix="${dev_abbr}-"
        if [ -n "$dev_prefix" ] && ! [[ "$orig_fname" =~ ^${dev_prefix}[0-9]+\.[Jj][Pp][Ee]?[Gg]$ ]]; then
            new_fname="$(next_seq_filename "$dev_prefix")"
            if [ ! -e "${cur_dir}/${new_fname}" ]; then
                if mv -- "$selected_path" "${cur_dir}/${new_fname}"; then
                    selected_path="${cur_dir}/${new_fname}"
                    fname="$new_fname"
                    echo "[改名] ${orig_fname} -> ${fname}"
                else
                    echo "[警告] 改名失敗，保留原檔名：${orig_fname}"
                fi
            else
                echo "[警告] 目標檔名已存在，保留原檔名：${orig_fname}"
            fi
        fi

        # 2. 再依第 1 個主題標籤自動搬移至對應資料夾
        first_tag="${tags%%,*}"
        theme_folder="$(get_theme_dir "$first_tag")"
        if [ -n "$theme_folder" ]; then
            target_dir="${WORK_DIR}/${theme_folder}"
            target_path="${target_dir}/${fname}"
            if [ "$selected_path" != "$target_path" ]; then
                mkdir -p "$target_dir"
                if [ ! -e "$target_path" ]; then
                    if mv -- "$selected_path" "$target_path"; then
                        selected_path="$target_path"
                        echo "[歸類] 已搬移至 ${theme_folder}/${fname}"
                    else
                        echo "[警告] 搬移失敗，檔案保留於：${selected_path#"$WORK_DIR/"}"
                    fi
                else
                    echo "[警告] ${theme_folder}/${fname} 已存在，未覆蓋原檔。"
                fi
            fi
        fi

        # 3. 寫入資訊欄資料庫（若曾改名則一併移除舊檔名紀錄）
        awk -F'|' -v fn="$fname" -v ofn="$orig_fname" '$1 != fn && $1 != ofn' "$META_DB" > "${META_DB}.tmp"
        printf '%s|%s|%s|%s|%s\n' "$fname" "$title" "$rating" "$tags" "$note" >> "${META_DB}.tmp"
        LC_ALL=C sort -t'|' -k1,1 "${META_DB}.tmp" -o "${META_DB}.tmp"
        mv "${META_DB}.tmp" "$META_DB"

        echo "[成功] 已儲存 '$fname' 的資訊欄紀錄（${rating}★ / $tags）。"
        ;;
    3)
        # 操作 3：依關鍵字或最低星等查詢資料庫紀錄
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
        # 操作 4：刪除指定檔名的資料庫紀錄（保留實體照片）
        echo ""
        if [ ! -s "$META_DB" ]; then
            echo "資料庫目前為空，無可刪除紀錄。"
            pause_screen
            exit 0
        fi
        print_table < "$META_DB"
        echo ""
        read -r -p "請輸入欲刪除紀錄的照片檔名（例: R50-01.JPG）: " del_fn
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
