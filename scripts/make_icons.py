#!/usr/bin/env python3
"""用使用者提供的 LeoHub Studio 標誌產生 App 圖示與介面用的品牌圖片。

用法：python3 scripts/make_icons.py 標誌原圖.png
需要 Pillow（pip install pillow）。原圖是透明背景的橫式標誌（左邊圓形小鳥、右邊文字）。
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App" / "Assets.xcassets"
CREAM = (251, 236, 212, 255)
BROWN = (42, 23, 18, 255)


def bbox(im, box):
    alpha = im.getchannel("A").point(lambda v: 255 if v > 128 else 0)
    x0, y0, _, _ = box
    b = alpha.crop(box).getbbox()
    return (b[0] + x0, b[1] + y0, b[2] + x0, b[3] + y0)


def write_imageset(name, base, image, sizes=(1, 2, 3)):
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    w, h = image.size
    images = []
    for s in sizes:
        fn = f"{base}@{s}x.png"
        scale = s / max(sizes)
        image.resize((max(1, round(w * scale)), max(1, round(h * scale))), Image.LANCZOS).save(folder / fn)
        images.append({"idiom": "universal", "scale": f"{s}x", "filename": fn})
    (folder / "Contents.json").write_text(json.dumps({"images": images, "info": {"version": 1, "author": "xcode"}}, indent=2))


def app_icon(circle):
    """macOS 圖示：1024 畫布、824 的圓角方塊（奶油色）裡放圓形小鳥。"""
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    big = Image.new("RGBA", (824 * 4, 824 * 4), (0, 0, 0, 0))
    ImageDraw.Draw(big).rounded_rectangle((0, 0, big.width - 1, big.height - 1), radius=185 * 4, fill=CREAM)
    tile = big.resize((824, 824), Image.LANCZOS)
    canvas.alpha_composite(tile, (100, 100))
    bird = circle.resize((700, 700), Image.LANCZOS)
    canvas.alpha_composite(bird, (162, 162))
    folder = ASSETS / "AppIcon.appiconset"
    folder.mkdir(parents=True, exist_ok=True)
    images = []
    for size in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            fn = f"icon_{size}x{size}@{scale}x.png"
            canvas.resize((size * scale, size * scale), Image.LANCZOS).save(folder / fn)
            images.append({"idiom": "mac", "size": f"{size}x{size}", "scale": f"{scale}x", "filename": fn})
    (folder / "Contents.json").write_text(json.dumps({"images": images, "info": {"version": 1, "author": "xcode"}}, indent=2))
    return canvas


def main():
    src = Image.open(sys.argv[1]).convert("RGBA")
    w, h = src.size
    split = int(w * 0.28)  # 圓形在左邊約 28% 的範圍
    cb = bbox(src, (0, 0, split, h))
    side = max(cb[2] - cb[0], cb[3] - cb[1])
    cx, cy = (cb[0] + cb[2]) // 2, (cb[1] + cb[3]) // 2
    circle = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    circle.alpha_composite(src.crop((cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)))
    full = src.crop(bbox(src, (0, 0, w, h)))

    write_imageset("BrandIcon", "brand_icon", circle.resize((192, 192), Image.LANCZOS))
    ww = 900
    write_imageset("BrandWordmark", "wordmark", full.resize((ww, round(full.height * ww / full.width)), Image.LANCZOS))
    (ASSETS / "Contents.json").write_text(json.dumps({"info": {"version": 1, "author": "xcode"}}, indent=2))
    icon = app_icon(circle)
    icon.save(ROOT / "docs-icon-preview.png")
    print("完成：", cb, full.size)


if __name__ == "__main__":
    main()
