#!/bin/zsh
# Builds build/Pano.zip (universal: Apple Silicon + Intel).
# Pass --install to also copy the app into /Applications and launch it.
set -e
cd "$(dirname "$0")"

# Build and sign outside the repo: iCloud-synced folders like Documents keep adding Finder metadata, which codesign rejects.
work=$(mktemp -d)
app=$work/Pano.app
mkdir -p $app/Contents/MacOS $app/Contents/Resources
cp Info.plist $app/Contents/
cp Resources/AppIcon.icns $app/Contents/Resources/

for arch in arm64 x86_64; do
    swiftc -O -swift-version 5 -target $arch-apple-macos14 Sources/*.swift -o $work/Pano-$arch
done
lipo -create $work/Pano-arm64 $work/Pano-x86_64 -output $app/Contents/MacOS/Pano

# Sign with a local certificate if there is one, so macOS keeps the Accessibility permission across rebuilds.
# Without it, fall back to ad-hoc signing (permission must be re-granted after every build).
identity=-
security find-identity -p codesigning | grep -q "Pano Local Signing" && identity="Pano Local Signing"
xattr -cr $app
codesign --force --sign "$identity" $app

# Only keep the zip: Spotlight would list an app in here as a second Pano.
rm -rf build && mkdir build
ditto -c -k --norsrc --keepParent $app build/Pano.zip

if [[ "$1" == "--install" ]]; then
    pkill -x Pano || true
    for i in {1..50}; do pgrep -x Pano >/dev/null || break; sleep 0.1; done  # let it put windows back first
    rm -rf /Applications/Pano.app
    ditto --norsrc $app /Applications/Pano.app
    open /Applications/Pano.app
fi
rm -rf $work
echo "Built build/Pano.zip"
