#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Signs the archive release/archive.sh made and exports the App Store Connect IPA. Nothing is
# built or uploaded. Needs an Apple Distribution identity in a keychain, and an installed App
# Store provisioning profile.
#   PROFILE="profile name" Scripts/release/sign-for-testflight.sh [archive] [output folder]
set -euo pipefail
cd "$(dirname "$0")/../.."
ARCHIVE=${1:-build/Shiori.xcarchive}
OUT=${2:-build/testflight}
: "${PROFILE:?Set PROFILE to the name of the App Store provisioning profile}"
TEAM_ID=${TEAM_ID:-63LV533T6V}
BUNDLE_ID=com.owencramer.vnhub
# The version TestFlight sees, the same for every release: Apple reviews the first build of a
# version in full, and later builds of it often need none. Shiori shows its real version.
# Only change this once this version is live on the App Store, which closes it to new builds.
TESTFLIGHT_VERSION=0.1.0
APP=$ARCHIVE/Products/Applications/Shiori.app
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

RELEASE=$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist")
plutil -replace ShioriRelease -string "$RELEASE" "$APP/Info.plist"
plutil -replace CFBundleShortVersionString -string "$TESTFLIGHT_VERSION" "$APP/Info.plist"
plutil -replace ApplicationProperties.CFBundleShortVersionString -string "$TESTFLIGHT_VERSION" "$ARCHIVE/Info.plist"

# The export takes the entitlements from the archived app's signature and signs over it, so
# give the unsigned app an ad-hoc one that names them.
for framework in "$APP"/Frameworks/*.framework; do codesign --force --sign - "$framework"; done
codesign --force --sign - --entitlements "$ARCHIVE/Shiori.entitlements" "$APP"

plutil -convert xml1 -o "$WORK/options.plist" - <<JSON
{
  "method": "app-store-connect", "destination": "export", "teamID": "$TEAM_ID",
  "signingStyle": "manual", "signingCertificate": "Apple Distribution",
  "provisioningProfiles": { "$BUNDLE_ID": "$PROFILE" },
  "uploadSymbols": true, "manageAppVersionAndBuildNumber": false
}
JSON
rm -rf "$OUT"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$WORK/options.plist" -exportPath "$OUT"

# An entitlement the profile doesn't allow would only show up as a rejected upload.
unzip -q "$OUT/Shiori.ipa" -d "$WORK/ipa"
SIGNED=$WORK/ipa/Payload/Shiori.app
codesign --verify --deep --strict "$SIGNED"
codesign -d --entitlements - --xml "$SIGNED" 2>/dev/null > "$WORK/signed.plist"
python3 - "$ARCHIVE/Shiori.entitlements" "$WORK/signed.plist" <<'PY'
import plistlib, sys
wanted, signed = (plistlib.load(open(p, "rb")) for p in sys.argv[1:])
missing = sorted(k for k in wanted if signed.get(k) != wanted[k])
if missing:
    sys.exit("The signed app lost: " + ", ".join(missing) + ". Check the App ID's capabilities and the profile.")
PY
ls -lh "$OUT/Shiori.ipa"
