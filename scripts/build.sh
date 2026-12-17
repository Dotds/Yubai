#!/bin/bash
# Build a local application bundle with the Apple toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $(uname -s) != Darwin ]]; then
    echo "Building the application needs macOS. Use make test for the portable suite." >&2
    exit 1
fi
case "${1:-native}" in
    native) archs=("$(uname -m)") ;;
    universal) archs=(x86_64 arm64) ;;
    *) echo "Usage: $0 [native|universal]" >&2; exit 2 ;;
esac
mkdir -p build
stage=$(mktemp -d build/stage.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
app="$stage/余白.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Yubai.icns "$app/Contents/Resources/"
plutil -lint "$app/Contents/Info.plist"
slices=()
for arch in "${archs[@]}"; do
    case "$arch" in
        x86_64|arm64) ;;
        *) echo "Unsupported architecture $arch" >&2; exit 1 ;;
    esac
    min=$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersionByArchitecture:$arch" Resources/Info.plist)
    xcrun --sdk macosx clang -std=gnu11 -Os -Wall -Wno-deprecated-declarations \
        -fobjc-arc -fblocks -arch "$arch" -mmacosx-version-min="$min" \
        Sources/Yubai.m -framework Cocoa -o "$stage/$arch"
    slices+=("$stage/$arch")
done
exe="$app/Contents/MacOS/Yubai"
if [[ ${#slices[@]} -eq 1 ]]; then
    cp "${slices[0]}" "$exe"
else
    xcrun lipo -create "${slices[@]}" -output "$exe"
fi
chmod 755 "$exe"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --all-architectures "$app"
rm -rf -- build/余白.app
mv "$app" build/
echo "Built build/余白.app (${archs[*]})"
