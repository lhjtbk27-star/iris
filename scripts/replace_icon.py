#!/usr/bin/env python3
"""换 App 图标：python3 scripts/replace_icon.py <新图标图片路径>
把任意图片转成 1024x1024 PNG 放进 asset catalog，并校验引用还在。
当前图标是临时占位（光圈版），用户选定最终版后用这个脚本一键替换。"""
import json
import sys
from pathlib import Path

from PIL import Image

root = Path(__file__).resolve().parent.parent
iconset = root / "Resources/Assets.xcassets/AppIcon.appiconset"
out = iconset / "icon-1024.png"

if len(sys.argv) != 2:
    print(__doc__)
    sys.exit(1)

src = Path(sys.argv[1]).expanduser()
im = Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS)
iconset.mkdir(parents=True, exist_ok=True)
im.save(out, "PNG")

contents = {
    "images": [{"filename": "icon-1024.png", "idiom": "universal",
                "platform": "ios", "size": "1024x1024"}],
    "info": {"author": "xcode", "version": 1},
}
(iconset / "Contents.json").write_text(json.dumps(contents))
print(f"icon replaced from {src} -> {out} ({Image.open(out).size})")
print("记得确认 project.yml 里 ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon 还在")
