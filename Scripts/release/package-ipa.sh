#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Packages the archived app as an unsigned IPA, for AltStore, SideStore and other sideloading,
# which sign it with the player's own Apple account. The only change to the app is
# ShioriSideloaded in its Info.plist (App/Sources/Distribution.swift).
#   Scripts/release/package-ipa.sh [archive] [output folder]
set -euo pipefail
cd "$(dirname "$0")/../.."
ARCHIVE=${1:-build/Shiori.xcarchive}
OUT=${2:-build/release}
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$OUT" "$STAGE/Payload"
OUT=$(cd "$OUT" && pwd)
APP=$STAGE/Payload/Shiori.app
ditto --norsrc --noextattr --noacl "$ARCHIVE/Products/Applications/Shiori.app" "$APP"
plutil -replace ShioriSideloaded -bool true "$APP/Info.plist"

# Some prebuilt frameworks arrive signed by whoever built them.
rm -f "$APP/embedded.mobileprovision"
find "$APP" -name _CodeSignature -type d -prune -exec rm -rf {} +
while IFS= read -r -d '' file; do
    if file -b "$file" | grep -q Mach-O && codesign -d "$file" 2>/dev/null; then
        codesign --remove-signature "$file"
        if codesign -d "$file" 2>/dev/null; then echo "Still signed: ${file#"$APP"/}" >&2; exit 1; fi
    fi
done < <(find "$APP" -type f \( -perm -u+x -o -name '*.dylib' -o -name '*.so' -o -path '*.framework/*' \) -print0)

rm -f "$OUT/Shiori.ipa"
(cd "$STAGE" && COPYFILE_DISABLE=1 zip -qry -X "$OUT/Shiori.ipa" Payload)
unzip -tq "$OUT/Shiori.ipa"
ls -lh "$OUT/Shiori.ipa"
