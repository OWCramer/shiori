#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# Produce an ad-hoc distribution IPA for AltStore Classic to re-sign.
# Never consult the developer's signing config or write to the TestFlight project.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
BUILD=${1:-$(git rev-list --count HEAD)}
[[ "$BUILD" =~ ^[1-9][0-9]*$ && $# -le 1 ]] || { echo "Usage: $0 [positive-build-number]" >&2; exit 1; }

OUT="$PWD/build/altstore"
mkdir -p "$OUT"
STAGE=$(mktemp -d "$OUT/stage.XXXXXXXX")
trap 'rm -rf "$STAGE"' EXIT
# Only tracked app inputs, never Signing.local.xcconfig, user data or project.local.yml.
git ls-files -z -- App Packages project.yml Signing.xcconfig | tar -cf - --null -T - | tar -xf - -C "$STAGE"
ln -s "$PWD/Vendor" "$STAGE/Vendor"
(cd "$STAGE" && xcodegen generate --quiet)
project="$STAGE/Shiori.xcodeproj"
swiftpm="$project/project.xcworkspace/xcshareddata/swiftpm"
mkdir -p "$swiftpm"
cp Scripts/altstore/Package.resolved "$swiftpm/Package.resolved"

xcodebuild -project "$project" -scheme Shiori -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath "$OUT/DerivedData" -clonedSourcePackagesDirPath "$OUT/SourcePackages" \
    -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution \
    CURRENT_PROJECT_VERSION="$BUILD" "SWIFT_ACTIVE_COMPILATION_CONDITIONS=\$(inherited) SHIORI_ALTSTORE" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGN_ENTITLEMENTS= build
cmp "$swiftpm/Package.resolved" Scripts/altstore/Package.resolved

app="$STAGE/Payload/Shiori.app"
mkdir -p "$STAGE/Payload" "$STAGE/export"
ditto --norsrc --noextattr --noacl "$OUT/DerivedData/Build/Products/Release-iphoneos/Shiori.app" "$app"
# These SDK test suites include example TLS keys. Leave the runtime CA bundles intact.
rm -rf "$app/RenPy7Base/lib/python2.7/future/backports/test" \
       "$app/RenPy8Base/lib/python3.9/future/backports/test"
echo "Checking for excluded engines and validating bundled resources…"
Scripts/check-no-aether.sh "$app"
if [[ -f Scripts/check-kirikit.sh ]]; then
    Scripts/check-kirikit.sh "$app/Frameworks/ShioriKrkr.framework/ShioriKrkr"
fi
for name in ShioriKrkr ShioriSiglus RenPy7 RenPy8 MetalANGLE; do
    test -f "$app/Frameworks/$name.framework/PrivacyInfo.xcprivacy"
done
test -f "$app/PrivacyInfo.xcprivacy"
python3 - "$app/Acknowledgements" <<'PYNOTICES'
import json, pathlib, sys
directory = pathlib.Path(sys.argv[1])
notices = json.loads((directory / "acknowledgements.json").read_text())
if not notices or any(not (directory / n["file"]).stat().st_size for n in notices):
    raise SystemExit("Missing acknowledgements")
PYNOTICES
test -d "$app/RenPy7Base"
test -d "$app/RenPy8Base"
test "$(plutil -extract CFBundleVersion raw "$app/Info.plist")" = "$BUILD"
# Remove debug records containing absolute object paths before signing.
xcrun strip -S "$app/Shiori"
for engine in RenPy7 RenPy8; do
    xcrun strip -S "$app/Frameworks/$engine.framework/$engine"
done
for item in "$app"/Frameworks/*.framework "$app"/Frameworks/*.dylib "$app"; do
    [ -e "$item" ] || continue
    codesign --force --sign - --timestamp=none "$item"
    codesign --display --entitlements - "$item" > "$STAGE/entitlements.plist"
    if [ -s "$STAGE/entitlements.plist" ]; then
        echo "Unexpected entitlements in $item" >&2
        exit 1
    fi
done
codesign --verify --strict --deep "$app"
export_dir="$STAGE/export"
(cd "$STAGE" && COPYFILE_DISABLE=1 /usr/bin/zip -q -r -X "$export_dir/Shiori.ipa" Payload)
python3 -B Scripts/altstore/source.py --ipa "$export_dir/Shiori.ipa" --check-only
ditto -x -k "$export_dir/Shiori.ipa" "$STAGE/check"
codesign --verify --strict --deep "$STAGE/check/Payload/Shiori.app"
cp App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png "$export_dir/Icon.png"
(cd "$export_dir" && shasum -a 256 Shiori.ipa Icon.png > SHA256SUMS)
mkdir -p "$OUT/export"
mv "$export_dir"/{Shiori.ipa,Icon.png,SHA256SUMS} "$OUT/export/"
echo "AltStore Classic build $BUILD ready in $OUT/export"
