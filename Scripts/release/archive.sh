#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Archives the one Release build every channel ships, unsigned, as build/Shiori.xcarchive.
# package-ipa.sh makes the unsigned IPA from it and sign-for-testflight.sh the signed one.
#   Scripts/release/archive.sh [version]    # version: fail unless project.yml has it
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION=$(sed -n 's/^ *MARKETING_VERSION: "\([0-9.]*\)".*/\1/p' project.yml)
if [ -n "${1:-}" ] && [ "$1" != "$VERSION" ]; then echo "project.yml is $VERSION, not $1" >&2; exit 1; fi
# The time of the build, UTC, so each one is higher than the last: 202612280415.
BUILD=$(date -u +%Y%m%d%H%M)
ARCHIVE=build/Shiori.xcarchive
APP=$ARCHIVE/Products/Applications/Shiori.app

Scripts/generate-project.sh
rm -rf "$ARCHIVE"
mkdir -p build
xcodebuild archive -project Shiori.xcodeproj -scheme Shiori -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
    -derivedDataPath build/DerivedData -onlyUsePackageVersionsFromResolvedFile \
    -packageAuthorizationProvider netrc \
    CURRENT_PROJECT_VERSION="$BUILD" CODE_SIGNING_ALLOWED=NO > build/archive.log 2>&1 \
    || { grep -E "error:" build/archive.log | sort -u | head -30; tail -5 build/archive.log; exit 1; }

Scripts/check-no-aether.sh "$APP"
for name in ShioriKrkr ShioriSiglus RenPy7 RenPy8 MetalANGLE; do
    [ -f "$APP/Frameworks/$name.framework/$name" ] || { echo "$name.framework is missing" >&2; exit 1; }
done
Scripts/add-framework-dsyms.sh "$ARCHIVE"
# Signing needs the entitlements, which an unsigned build doesn't carry.
cp App/Shiori.entitlements "$ARCHIVE/Shiori.entitlements"
echo "Shiori $VERSION ($BUILD): $ARCHIVE"
