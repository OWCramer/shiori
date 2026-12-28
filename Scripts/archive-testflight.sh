#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Archives a Release build for TestFlight and exports the App Store Connect IPA into
# build/export (nothing is uploaded). Releases do this on GitHub instead (.github/RELEASING.md);
# this is for a build from your own Mac. The build number follows the commit count on this branch,
# so each archive from a newer commit is higher than the last.
# Upload afterwards with Xcode's Organizer (Window › Organizer › Distribute App), or
# Transporter with build/export/Shiori.ipa.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
if [ -n "$(git status --porcelain)" ]; then echo "Commit first: the build number comes from the commit count."; exit 1; fi
BUILD=$(Scripts/build-number.sh)
VERSION=$(grep 'MARKETING_VERSION' project.yml | head -1 | sed -E 's/.*"(.*)".*/\1/')
./Scripts/add-privacy-manifests.sh >/dev/null
./Scripts/generate-project.sh
rm -rf build/Shiori.xcarchive build/export
xcodebuild -project Shiori.xcodeproj -scheme Shiori -configuration Release -destination 'generic/platform=iOS' \
    -archivePath build/Shiori.xcarchive CURRENT_PROJECT_VERSION="$BUILD" -allowProvisioningUpdates archive \
    | grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)"
# Nothing of the Standard KiriKiri engine (AetherKrkr, GPL-3.0): it left the app on 2026-10-15.
./Scripts/check-no-aether.sh build/Shiori.xcarchive/Products/Applications/Shiori.app
./Scripts/add-framework-dsyms.sh build/Shiori.xcarchive
# The team comes from Signing.local.xcconfig (not committed).
TEAM=$(sed -n 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*\([A-Z0-9]*\).*/\1/p' Signing.local.xcconfig 2>/dev/null | head -1)
[ -n "$TEAM" ] || { echo "Set DEVELOPMENT_TEAM in Signing.local.xcconfig" >&2; exit 1; }
OPTIONS=$(mktemp -t ExportOptions).plist
sed "s/YOUR_TEAM_ID/$TEAM/" Scripts/ExportOptions.plist > "$OPTIONS"
xcodebuild -exportArchive -archivePath build/Shiori.xcarchive -exportOptionsPlist "$OPTIONS" \
    -exportPath build/export -allowProvisioningUpdates | grep -E "error:|EXPORT (SUCCEEDED|FAILED)"
echo "Shiori $VERSION ($BUILD): build/Shiori.xcarchive, build/export/Shiori.ipa"
