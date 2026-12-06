#!/bin/sh
# 构建并安装到 /Applications。build 目录里的副本取消链接注册，避免链接打开到旧版本。
set -eu
cd "$(dirname "$0")/.."
scripts/build-app.sh
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
pkill -x MagicBox 2>/dev/null && sleep 1 || true
rm -rf /Applications/MagicBox.app
ditto build/MagicBox.app /Applications/MagicBox.app
"$LSREGISTER" -u "$PWD/build/MagicBox.app" 2>/dev/null || true
rm -rf build/MagicBox.app
"$LSREGISTER" -f /Applications/MagicBox.app
echo /Applications/MagicBox.app
