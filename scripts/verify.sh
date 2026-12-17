#!/bin/bash
set -euo pipefail
app=${1:-build/余白.app}
exe="$app/Contents/MacOS/Yubai"
test -x "$exe"
test -s "$app/Contents/Resources/Yubai.icns"
plutil -lint "$app/Contents/Info.plist"
xcrun lipo "$exe" -verify_arch x86_64 arm64
codesign --verify --strict --all-architectures --verbose=2 "$app"
"$exe" --self-test
