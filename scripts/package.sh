#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Expected a MAJOR.MINOR.PATCH version." >&2
    exit 1
fi
if [[ -n ${RELEASE_TAG:-} && $RELEASE_TAG != "v$version" ]]; then
    echo "Version mismatch between tag and Info.plist" >&2
    exit 1
fi
mkdir -p dist
stage=$(mktemp -d build/package.XXXXXXXX)
trap 'rm -rf -- "$stage"' EXIT
name="Yubai-$version-universal.zip"
ditto -c -k --keepParent --norsrc build/余白.app "$stage/$name"
ditto -x -k "$stage/$name" "$stage/unpacked"
./scripts/verify.sh "$stage/unpacked/余白.app"
mv "$stage/$name" dist/
(cd dist && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
echo "Created dist/$name"
