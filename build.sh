#!/bin/zsh
# Builds build/Tiler.app and build/Tiler.zip (universal: Apple Silicon + Intel).
# Pass --install to also copy the app into /Applications and launch it.
set -e
cd "$(dirname "$0")"

app=build/Tiler.app
rm -rf build && mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp Info.plist $app/Contents/
cp Resources/AppIcon.icns $app/Contents/Resources/

for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target $arch-apple-macos14 Sources/*.swift -o build/Tiler-$arch
done
lipo -create build/Tiler-arm64 build/Tiler-x86_64 -output $app/Contents/MacOS/Tiler
rm build/Tiler-*

xattr -cr $app  # codesign rejects Finder metadata
codesign --force --sign - $app
ditto -c -k --keepParent $app build/Tiler.zip

if [[ "$1" == "--install" ]]; then
    pkill -x Tiler || true
    rm -rf /Applications/Tiler.app
    cp -R $app /Applications/
    open /Applications/Tiler.app
fi
echo "Built $app and build/Tiler.zip"
