#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="dist/PaperDesk.app"
contents="$app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources/Samples" Build
cache="${SWIFT_MODULE_CACHE_PATH:-$PWD/Build/ModuleCache}"
args=(-swift-version 5 -module-cache-path "$cache" -target arm64-apple-macos15.0)
plutil -lint Info.plist
cp Info.plist "$contents/"
cp LICENSE "$contents/Resources/"
node Web/font-notices.mjs --verify
cp -R Renderer "$contents/Resources/"
swiftc "${args[@]}" BuildAssets.swift -o Build/Assets
Build/Assets
node --check Zotero/bootstrap.js
python3 scripts/plugin.py
cp dist/PaperDesk.xpi "$contents/Resources/"
swiftc "${args[@]}" Sources/*.swift -o Build/PaperDesk
mv Build/PaperDesk "$contents/MacOS/PaperDesk"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
cmp dist/PaperDesk.xpi "$contents/Resources/PaperDesk.xpi"
cp docs/guide.zh-CN.md dist/使用说明.md
echo "Built $app and dist/PaperDesk.xpi"
