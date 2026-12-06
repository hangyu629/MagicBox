#!/bin/sh
# 打包发布产物到 dist/：dmg（拖进“应用程序”安装）与 zip。版本号取自 Info.plist。
set -eu
cd "$(dirname "$0")/.."
VERSION=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
scripts/build-app.sh >/dev/null
ARCH=$(lipo -archs build/MagicBox.app/Contents/MacOS/MagicBox | tr ' ' '-')
NAME="MagicBox-$VERSION-$ARCH"
rm -rf dist && mkdir -p dist/stage
ditto build/MagicBox.app dist/stage/MagicBox.app
cp integrations/alfred/MagicBox.alfredworkflow dist/stage/
ln -s /Applications dist/stage/Applications
hdiutil create -quiet -volname "MagicBox $VERSION" -srcfolder dist/stage -ov -format UDZO "dist/$NAME.dmg"
ditto -c -k --keepParent build/MagicBox.app "dist/$NAME.zip"
rm -rf dist/stage
# 避免链接 magicbox:// 打开到 build 目录里的副本
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$PWD/build/MagicBox.app" 2>/dev/null || true
rm -rf build/MagicBox.app
(cd dist && shasum -a 256 "$NAME".* > SHA256SUMS.txt)
ls dist
