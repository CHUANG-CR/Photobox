#!/usr/bin/env bash
# 子程式：啟動時自動清理已刪除照片的資訊欄紀錄，並將缺號的設備流水號往前補位
[ -n "$LIBRARY_DIR" ] && [ -f "$LIBRARY_DIR/utils.sh" ] && source "$LIBRARY_DIR/utils.sh"

# 基本讀寫檢查，環境異常時回報摘要並安全退出
[ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] && [ -w "$WORK_DIR" ] || { echo "目錄無法讀寫"; exit 0; }
[ -n "${META_DB:-}" ] || { echo "未設定資料庫"; exit 0; }
touch "$META_DB" 2>/dev/null || { echo "資料庫無法寫入"; exit 0; }

# 1. 掃描 Gallery/ 內所有實際存在的 JPG 檔案
declare -A bn_to_path=()
declare -A bn_dup=()
all_paths=()

while IFS= read -r -d '' f; do
    bn="$(basename -- "$f")"
    all_paths+=("$f")
    if [ -n "${bn_to_path[$bn]:-}" ]; then
        bn_dup["$bn"]=1
    else
        bn_to_path["$bn"]="$f"
    fi
done < <(find "$WORK_DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' \) -print0 2>/dev/null | LC_ALL=C sort -z)

# 2. 清理 Data/photo-meta.db 中實體照片已不存在的紀錄
pruned=0
if [ -s "$META_DB" ]; then
    tmp_db="${META_DB}.sync.tmp"
    : > "$tmp_db"
    while IFS= read -r line || [ -n "$line" ]; do
        [ -z "$line" ] && continue
        fn="${line%%|*}"
        if [ -n "${bn_to_path[$fn]:-}" ]; then
            printf '%s\n' "$line" >> "$tmp_db"
        else
            pruned=$((pruned + 1))
        fi
    done < "$META_DB"
    if [ "$pruned" -gt 0 ]; then
        mv "$tmp_db" "$META_DB"
    else
        rm -f "$tmp_db"
    fi
fi

# 3. 讀取 Data/device-map.conf 內設定的設備縮寫，將有缺號的流水號依序往前補位
map_file="$(_resolve_device_map_path)"
declare -A seen_abbr=()
abbr_list=()
if [ -n "$map_file" ] && [ -r "$map_file" ]; then
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        line="${line#"${line%%[![:space:]]*}"}"
        if [ -z "$line" ] || [[ "$line" == \#* ]]; then
            continue
        fi
        IFS='|' read -r _model abbr <<< "$line"
        abbr="${abbr#"${abbr%%[![:space:]]*}"}"
        abbr="${abbr%"${abbr##*[![:space:]]}"}"
        abbr="${abbr%-}"
        if [ -n "$abbr" ] && [[ "$abbr" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] && [ -z "${seen_abbr[$abbr]:-}" ]; then
            seen_abbr["$abbr"]=1
            abbr_list+=("$abbr")
        fi
    done < "$map_file"
fi

# 逐一檢查每個設備縮寫的流水號是否連續；若有同名或重複編號衝突則安全略過該設備
declare -A rename_map=()
shifted=0

for abbr in "${abbr_list[@]}"; do
    prefix="${abbr}-"
    matched_rows=()
    declare -A num_seen=()
    has_conflict=0

    for f in "${all_paths[@]}"; do
        bn="$(basename -- "$f")"
        if [[ "$bn" =~ ^${prefix}([0-9]+)\.[Jj][Pp][Ee]?[Gg]$ ]]; then
            num=$((10#${BASH_REMATCH[1]}))
            if [ -n "${bn_dup[$bn]:-}" ] || [ -n "${num_seen[$num]:-}" ] || [ "$num" -le 0 ]; then
                has_conflict=1
                break
            fi
            num_seen["$num"]=1
            matched_rows+=("${num}"$'\t'"${f}")
        fi
    done
    unset num_seen

    [ "$has_conflict" -eq 1 ] && continue
    [ "${#matched_rows[@]}" -eq 0 ] && continue

    # 依編號由小到大補位（k=1,2,...），保證目標位置必定已空出且不覆蓋現有檔案
    mapfile -t sorted_rows < <(printf '%s\n' "${matched_rows[@]}" | sort -t$'\t' -k1,1n)

    k=1
    for row in "${sorted_rows[@]}"; do
        IFS=$'\t' read -r cur_num cur_path <<< "$row"
        cur_bn="$(basename -- "$cur_path")"
        cur_dir="$(dirname -- "$cur_path")"
        new_bn="$(printf '%s%02d.JPG' "$prefix" "$k")"

        if [ "$cur_num" -ne "$k" ]; then
            if [ ! -e "${cur_dir}/${new_bn}" ] && [ -z "${bn_to_path[$new_bn]:-}" ]; then
                if mv -- "$cur_path" "${cur_dir}/${new_bn}"; then
                    unset 'bn_to_path[$cur_bn]'
                    bn_to_path["$new_bn"]="${cur_dir}/${new_bn}"
                    rename_map["$cur_bn"]="$new_bn"
                    shifted=$((shifted + 1))
                fi
            fi
        fi
        k=$((k + 1))
    done
done

# 4. 若有流水號補位，單次原子更新 Data/photo-meta.db 對應檔名並重新排序
if [ "$shifted" -gt 0 ] && [ -s "$META_DB" ]; then
    tmp_db="${META_DB}.rename.tmp"
    : > "$tmp_db"
    while IFS= read -r line || [ -n "$line" ]; do
        [ -z "$line" ] && continue
        fn="${line%%|*}"
        rest="${line#*|}"
        if [ -n "${rename_map[$fn]:-}" ]; then
            printf '%s|%s\n' "${rename_map[$fn]}" "$rest" >> "$tmp_db"
        else
            printf '%s\n' "$line" >> "$tmp_db"
        fi
    done < "$META_DB"
    LC_ALL=C sort -t'|' -k1,1 "$tmp_db" -o "$tmp_db"
    mv "$tmp_db" "$META_DB"
fi

# 5. 輸出摘要狀態供主選單顯示
if [ "$pruned" -eq 0 ] && [ "$shifted" -eq 0 ]; then
    echo "已同步（無失效紀錄與缺號）"
else
    parts=()
    [ "$pruned" -gt 0 ]  && parts+=("已清理 ${pruned} 筆失效紀錄")
    [ "$shifted" -gt 0 ] && parts+=("已補位重編 ${shifted} 張")
    msg="${parts[0]}"
    [ "${#parts[@]}" -gt 1 ] && msg="${parts[0]}、${parts[1]}"
    echo "${msg}（請選 3 更新相簿）"
fi
