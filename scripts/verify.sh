#!/bin/sh
# 本地结构校验（Linux 无 Xcode，编译在 GitHub Actions 做）。
set -e
cd "$(dirname "$0")/.."
fail() { echo "FAIL: $1"; exit 1; }

for f in project.yml Iris.entitlements README.md \
         .github/workflows/build-ipa.yml \
         Resources/Assets.xcassets/Contents.json \
         Resources/Assets.xcassets/AppIcon.appiconset/Contents.json \
         Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png; do
  [ -f "$f" ] || fail "missing $f"
done

grep -q "ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon" project.yml \
  || fail "project.yml icon name missing"
grep -q '"filename": *"icon-1024.png"' \
  Resources/Assets.xcassets/AppIcon.appiconset/Contents.json \
  || fail "Contents.json does not reference icon-1024.png"
grep -q "CFBundleDisplayName: Iris" project.yml || fail "display name missing"
grep -q "NSMicrophoneUsageDescription" project.yml || fail "mic usage missing"
grep -q "NSCameraUsageDescription" project.yml || fail "camera usage missing"

python3 - <<'PY'
from PIL import Image
im = Image.open("Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png")
assert im.size == (1024, 1024), im.size
assert im.mode == "RGB", im.mode
print("icon ok:", im.size, im.mode)
PY

echo "Swift files:"
ls Sources/*.swift
echo "verify OK"
