#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z "$1" ]]; then
    echo "Usage: $0 OUTPUT_DIR" >&2
    exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(<"$repo_root/version.txt")"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid release version in version.txt: $version" >&2
    exit 1
fi

mkdir -p -- "$1"
output_dir="$(cd -- "$1" && pwd)"
build_dir="$(mktemp -d "${TMPDIR:-/tmp}/boost-gauge-ios.XXXXXX")"
trap 'rm -rf -- "$build_dir"' EXIT

xcodebuild \
    -project "$repo_root/apps/ios/BoostGauge/BoostGauge.xcodeproj" \
    -scheme BoostGauge \
    -configuration Release \
    -destination 'generic/platform=iOS' \
    -derivedDataPath "$build_dir/DerivedData" \
    CODE_SIGNING_ALLOWED=NO ARCHS=arm64 build

app="$build_dir/DerivedData/Build/Products/Release-iphoneos/BoostGauge.app"
bundle_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")"
if [[ "$bundle_version" != "$version" ]]; then
    echo "Built iOS version $bundle_version does not match version.txt ($version)" >&2
    exit 1
fi
if [[ "$(xcrun lipo -archs "$app/BoostGauge")" != arm64 ]]; then
    echo "Expected an arm64-only BoostGauge device executable" >&2
    exit 1
fi

ipa_name="BoostGauge-${version}-ios.ipa"
zip_name="BoostGauge-ios-app.zip"
mkdir "$build_dir/Payload"
ditto "$app" "$build_dir/Payload/BoostGauge.app"
(
    cd "$build_dir"
    zip -qr "$ipa_name" Payload
    cd Payload
    zip -qr "../$zip_name" BoostGauge.app
)
unzip -tq "$build_dir/$ipa_name"
unzip -tq "$build_dir/$zip_name"
mv "$build_dir/$ipa_name" "$build_dir/$zip_name" "$output_dir/"
