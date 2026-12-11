#!/usr/bin/env bash
# 在 Mac 上編譯 .app 並打包成 .dmg（本機簽章，不做 Apple 公證）。
# 需要：Xcode 26 以上、XcodeGen（brew install xcodegen）。
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="LeoHubStudio"
VOLUME_NAME="LeoHub Studio"
BUILD_DIR="build"
DMG_DIR="$BUILD_DIR/dmg"
VERSION="$(grep 'MARKETING_VERSION' project.yml | head -1 | sed -E 's/.*"(.*)".*/\1/')"
DMG_PATH="$BUILD_DIR/${APP_NAME}-${VERSION}-arm64.dmg"

echo "1/4 產生 Xcode 專案"
xcodegen generate

echo "2/4 編譯 Release 版本"
mkdir -p "$BUILD_DIR"
if ! xcodebuild -project "${APP_NAME}.xcodeproj" -scheme "$APP_NAME" -configuration Release \
  -derivedDataPath "$BUILD_DIR/DerivedData" -destination 'platform=macOS,arch=arm64' build > "$BUILD_DIR/xcodebuild.log" 2>&1; then
  # 編譯失敗：把錯誤列出來（在 GitHub Actions 上會變成可直接看到的註記）
  grep -E "error:" "$BUILD_DIR/xcodebuild.log" | sort -u | head -n 40 | while IFS= read -r line; do
    if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::error::${line#$PWD/}"; else echo "$line"; fi
  done
  exit 1
fi
tail -n 5 "$BUILD_DIR/xcodebuild.log"

APP_PATH="$BUILD_DIR/DerivedData/Build/Products/Release/${APP_NAME}.app"
[ -d "$APP_PATH" ] || { echo "找不到編譯結果：$APP_PATH"; exit 1; }

echo "3/4 本機簽章（ad-hoc）"
codesign --force --deep --sign - "$APP_PATH"

echo "4/4 打包 .dmg"
rm -rf "$DMG_DIR" "$DMG_PATH"
mkdir -p "$DMG_DIR"
cp -R "$APP_PATH" "$DMG_DIR/"
ln -s /Applications "$DMG_DIR/Applications"
hdiutil create -volname "$VOLUME_NAME" -srcfolder "$DMG_DIR" -ov -format UDZO "$DMG_PATH"
echo "完成：$DMG_PATH"
echo "第一次打開時若被擋：系統設定 → 隱私權與安全性 → 仍要打開"
