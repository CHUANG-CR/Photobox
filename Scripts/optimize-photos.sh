#!/usr/bin/env bash
# 子程式：啟動時自動將超過長邊上限的 JPG 照片縮小最佳化並覆蓋舊原檔（保留 EXIF）

# 可透過環境變數覆寫最大長邊像素與 JPEG 輸出品質
MAX_EDGE="${PHOTOBOX_MAX_EDGE:-2560}"
JPEG_QUALITY="${PHOTOBOX_JPEG_QUALITY:-92}"

# 確認目標目錄可讀寫；未安裝 Pillow 時安全略過
[ -d "$WORK_DIR" ] && [ -r "$WORK_DIR" ] && [ -w "$WORK_DIR" ] || { echo "目錄無法讀寫"; exit 0; }

if ! command -v python3 >/dev/null 2>&1 || ! python3 -c "import PIL" >/dev/null 2>&1; then
    echo "略過（環境無 Pillow，不影響其他功能）"
    exit 0
fi

# 透過 Python Pillow 遞迴縮圖，保留 EXIF 與 ICC 色彩設定檔
python3 - "$WORK_DIR" "$MAX_EDGE" "$JPEG_QUALITY" << 'PY'
import os
import shutil
import sys
from PIL import Image

work_dir = sys.argv[1]
max_edge = int(sys.argv[2])
quality = int(sys.argv[3])

total = 0
resized = 0
saved_bytes = 0

for root, _, files in os.walk(work_dir):
    for fn in sorted(files):
        if not fn.lower().endswith((".jpg", ".jpeg")):
            continue
        if fn.endswith(".photobox-tmp.jpg"):
            continue
        path = os.path.join(root, fn)
        if not os.path.isfile(path):
            continue
        total += 1
        sz_before = os.path.getsize(path)
        tmp_out = path + ".photobox-tmp.jpg"
        # 僅在長邊超過上限時才執行等比例縮圖，避免重複壓縮
        try:
            with Image.open(path) as im:
                w, h = im.size
                if max(w, h) <= max_edge:
                    continue
                exif = im.info.get("exif")
                icc = im.info.get("icc_profile")
                if im.mode not in ("RGB", "L"):
                    im = im.convert("RGB")
                im.thumbnail((max_edge, max_edge), Image.Resampling.LANCZOS)
                save_kw = {
                    "format": "JPEG",
                    "quality": quality,
                    "subsampling": 0,      # 4:4:4 無色度降採樣以維持畫質
                    "optimize": True,
                    "progressive": True,
                }
                if exif:
                    save_kw["exif"] = exif
                if icc:
                    save_kw["icc_profile"] = icc
                im.save(tmp_out, **save_kw)

            # 僅於輸出體積確實變小時才覆蓋原檔（並保留檔案權限）
            sz_after = os.path.getsize(tmp_out)
            if 0 < sz_after < sz_before:
                shutil.copymode(path, tmp_out)
                os.replace(tmp_out, path)
                resized += 1
                saved_bytes += sz_before - sz_after
            else:
                os.remove(tmp_out)
        except Exception:
            if os.path.exists(tmp_out):
                try:
                    os.remove(tmp_out)
                except OSError:
                    pass

if total == 0:
    print("無照片")
elif resized > 0:
    saved_mb = saved_bytes / (1024 * 1024)
    print(f"已縮小 {resized} 張（節省 {saved_mb:.1f} MB，長邊上限 {max_edge}px）")
else:
    print(f"全部已最佳化（{total} 張，<= {max_edge}px）")
PY
