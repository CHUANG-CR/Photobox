#!/usr/bin/env bash
# 子程式：EXIF 拍攝參數總覽、習慣分析（ASCII 長條圖）與條件篩選
source "$LIBRARY_DIR/utils.sh"

clear
echo "=== EXIF 拍攝習慣分析與篩選 ==="
echo "目標目錄：$WORK_DIR"
echo ""
check_workdir || exit 1

# 顯示分析子選單並驗證輸入
echo "  1. 瀏覽全部照片拍攝參數總表（時間 / 焦段 / 光圈 / 快門 / ISO / 構圖）"
echo "  2. 拍攝習慣統計儀表板（ISO 區間、焦段、光圈 ASCII 長條圖與橫直圖比例）"
echo "  3. 條件篩選照片（依高 ISO 下限或焦段區間）"
echo "  0. 返回主選單"
echo ""
read -r -p "請選擇分析模式 [0-3]: " mode

[ "$mode" = "0" ] && exit 0
if [[ ! "$mode" =~ ^[1-3]$ ]]; then
    echo "[錯誤] 無效選項。"
    pause_screen
    exit 1
fi

# 一次性批次讀取 EXIF 並依檔名排序（欄位：檔名 時間 機身 焦段 光圈 快門 ISO 寬 高 旋轉方向）
exif_data="$(read_exif_records "$WORK_DIR" "hm" | awk -F'\t' '{print $2 "\t" $3 "\t" $4 "\t" $5 "\t" $6 "\t" $7 "\t" $8 "\t" $9 "\t" $10 "\t" $11}' | LC_ALL=C sort -t$'\t' -k1,1)"

if [ -z "$exif_data" ]; then
    echo ""
    echo "目標目錄中找不到可讀取的 JPG 照片。"
    pause_screen
    exit 0
fi

echo ""

case "$mode" in
    1)
        # 模式 1：拍攝參數總表（依 EXIF 旋轉方向校正寬高後判定橫圖／直圖）
        {
            printf '檔名\t拍攝時間\t焦段\t光圈\t快門\tISO\t構圖\t機身\n'
            echo "$exif_data" | awk -F'\t' '
            {
                w = $8 + 0; h = $9 + 0
                if ($10 ~ /90|270/) { tmp = w; w = h; h = tmp }
                orient = (w == 0 || h == 0) ? "-" : (h > w ? "直圖" : "橫圖")
                fnum = ($5 == "-") ? "-" : ("f/" $5)
                printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", \
                       $1, $2, $4, fnum, $6, $7, orient, $3
            }'
        } | print_centered_table
        ;;
    2)
        # 模式 2：拍攝習慣統計儀表板（橫直圖比例 + ISO／焦段／光圈 ASCII 長條圖）
        summary_line="$(echo "$exif_data" | awk -F'\t' '
        {
            total++
            w = $8 + 0; h = $9 + 0
            if ($10 ~ /90|270/) { tmp = w; w = h; h = tmp }
            if (w > 0 && h > 0) {
                if (h > w) port++; else land++
            }
        }
        END {
            printf "共分析 %d 張 JPG 照片（橫圖 %d 張 / 直圖 %d 張）", total, land+0, port+0
        }')"
        echo "$summary_line"
        echo ""

        echo "[一、ISO 感光度分佈]"
        {
            printf 'ISO 區間\t張數\t比例\t分佈圖\n'
            echo "$exif_data" | awk -F'\t' '
            function draw_bar(count, total,    len, i, bar) {
                len = int((count / total) * 25 + 0.5)
                bar = ""
                for (i = 0; i < len; i++) bar = bar "#"
                return bar
            }
            {
                total++
                if ($7 == "-") { iso_grp = "未知" }
                else {
                    v = $7 + 0
                    if (v <= 400)       iso_grp = "低 ISO (<= 400)"
                    else if (v <= 1600) iso_grp = "中 ISO (401~1600)"
                    else                iso_grp = "高 ISO (> 1600)"
                }
                iso_cnt[iso_grp]++
            }
            END {
                order[1] = "低 ISO (<= 400)"
                order[2] = "中 ISO (401~1600)"
                order[3] = "高 ISO (> 1600)"
                order[4] = "未知"
                for (i = 1; i <= 4; i++) {
                    k = order[i]
                    if (iso_cnt[k] > 0) {
                        pct = (iso_cnt[k] / total) * 100
                        printf "%s\t%d 張\t%.1f%%\t%s\n", k, iso_cnt[k], pct, draw_bar(iso_cnt[k], total)
                    }
                }
            }'
        } | print_centered_table $'\t' "4"

        echo ""
        echo "[二、常用焦段分佈]"
        {
            printf '焦段\t張數\t比例\t分佈圖\n'
            echo "$exif_data" | awk -F'\t' '
            function draw_bar(count, total,    len, i, bar) {
                len = int((count / total) * 25 + 0.5)
                bar = ""
                for (i = 0; i < len; i++) bar = bar "#"
                return bar
            }
            {
                total++
                fl = ($4 == "-") ? "未知" : (int($4 + 0.5) " mm")
                fl_cnt[fl]++
            }
            END {
                for (k in fl_cnt) {
                    pct = (fl_cnt[k] / total) * 100
                    printf "%s\t%d 張\t%.1f%%\t%s\n", k, fl_cnt[k], pct, draw_bar(fl_cnt[k], total)
                }
            }' | sort -n
        } | print_centered_table $'\t' "4"

        echo ""
        echo "[三、常用光圈分佈]"
        {
            printf '光圈\t張數\t比例\t分佈圖\n'
            echo "$exif_data" | awk -F'\t' '
            function draw_bar(count, total,    len, i, bar) {
                len = int((count / total) * 25 + 0.5)
                bar = ""
                for (i = 0; i < len; i++) bar = bar "#"
                return bar
            }
            {
                total++
                ap = ($5 == "-") ? "未知" : ("f/" $5)
                ap_cnt[ap]++
            }
            END {
                for (k in ap_cnt) {
                    pct = (ap_cnt[k] / total) * 100
                    printf "%s\t%d 張\t%.1f%%\t%s\n", k, ap_cnt[k], pct, draw_bar(ap_cnt[k], total)
                }
            }' | sort -t/ -k2 -n
        } | print_centered_table $'\t' "4"
        ;;
    3)
        # 模式 3：條件篩選（依高 ISO 下限或焦段區間列出符合的照片）
        echo "篩選條件："
        echo "  1. 依 ISO 下限篩選（例：找出 ISO >= 1600 的夜拍照片）"
        echo "  2. 依焦段區間篩選（例：找出 18~28 mm 廣角照片）"
        read -r -p "請選擇 [1-2]: " f_choice

        if [ "$f_choice" = "1" ]; then
            read -r -p "請輸入最低 ISO 數值（正整數，例 1600）: " min_iso
            if ! [[ "$min_iso" =~ ^[0-9]+$ ]]; then
                echo "[錯誤] ISO 必須為非負整數。"
            else
                echo ""
                filtered="$(echo "$exif_data" | awk -F'\t' -v m="$min_iso" '
                $7 != "-" && ($7 + 0) >= m {
                    fnum = ($5 == "-") ? "-" : ("f/" $5)
                    printf "%s\tISO %s\t%s\t%s\t%s\t%s\n", $1, $7, fnum, $6, $4, $2
                }')"
                if [ -z "$filtered" ]; then
                    echo "  查無 ISO >= $min_iso 的照片。"
                else
                    {
                        printf '檔名\tISO\t光圈\t快門\t焦段\t拍攝時間\n'
                        printf '%s\n' "$filtered"
                    } | print_centered_table
                    cnt="$(printf '%s\n' "$filtered" | wc -l)"
                    printf '\n共找到 %d 張符合條件的照片。\n' "$cnt"
                fi
            fi
        elif [ "$f_choice" = "2" ]; then
            read -r -p "請輸入最小焦段 mm（例 18）: " fl_min
            read -r -p "請輸入最大焦段 mm（例 35）: " fl_max
            if ! [[ "$fl_min" =~ ^[0-9]+$ ]] || ! [[ "$fl_max" =~ ^[0-9]+$ ]] || [ "$fl_min" -gt "$fl_max" ]; then
                echo "[錯誤] 焦段格式錯誤（須為整數且最小值 <= 最大值）。"
            else
                echo ""
                filtered="$(echo "$exif_data" | awk -F'\t' -v lo="$fl_min" -v hi="$fl_max" '
                $4 != "-" {
                    val = $4 + 0
                    if (val >= lo && val <= hi) {
                        fnum = ($5 == "-") ? "-" : ("f/" $5)
                        printf "%s\t%s\t%s\t%s\tISO %s\t%s\n", $1, $4, fnum, $6, $7, $2
                    }
                }')"
                if [ -z "$filtered" ]; then
                    echo "  查無焦段介於 ${fl_min}~${fl_max} mm 的照片。"
                else
                    {
                        printf '檔名\t焦段\t光圈\t快門\tISO\t拍攝時間\n'
                        printf '%s\n' "$filtered"
                    } | print_centered_table
                    cnt="$(printf '%s\n' "$filtered" | wc -l)"
                    printf '\n共找到 %d 張符合條件的照片。\n' "$cnt"
                fi
            fi
        else
            echo "[錯誤] 無效選項。"
        fi
        ;;
esac

pause_screen
