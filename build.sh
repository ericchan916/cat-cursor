#!/bin/zsh
# 构建亲密版，不安装、不接管指针，也不覆盖用户的原版应用。
set -euo pipefail
cd "${0:A:h}"
APP="build/Cat Cursor 亲密版.app"
binary="$APP/Contents/MacOS/CatCursorAffinity"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/Cat.iconset
if [[ "${1:-}" == "--debug" ]]; then
  swiftc -j 8 -target "$(uname -m)-apple-macos14.0" -Onone -D AFFINITY_TESTS Sources/*.swift -o "$binary"
else
  pids=()
  for arch in arm64 x86_64; do
    swiftc -j 5 -O -target "$arch-apple-macos14.0" Sources/*.swift -o "build/$arch" & pids+=($!)
  done
  for p in $pids; do wait "$p"; done
  lipo -create build/arm64 build/x86_64 -output "$binary"
fi
# 与原版相同，从程序内置猫咪生成图标，不使用外部安装包或用户外观。
for s in 16 32 128 256 512; do
  "$binary" --icon "$s" "build/Cat.iconset/icon_${s}x${s}.png"
  "$binary" --icon "$((s*2))" "build/Cat.iconset/icon_${s}x${s}@2x.png"
done
iconutil -c icns -o "$APP/Contents/Resources/Cat.icns" build/Cat.iconset
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources/Languages"
cp Languages/*.json "$APP/Contents/Resources/Languages/"
cp -R Sounds "$APP/Contents/Resources/"
codesign --force --sign - -r='designated => identifier "local.catcursor.affinity"' "$APP"
codesign --verify --deep --strict "$APP"
echo "构建完成，文件位于 $APP"
