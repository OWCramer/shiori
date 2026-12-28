#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Generates Shiori.xcodeproj with the locked package versions (Scripts/Package.resolved), so
# every build uses the engine releases that lock names. XcodeGen alone keeps whatever
# versions this Mac resolved last.
#   Scripts/generate-project.sh             # generate with the locked versions
#   Scripts/generate-project.sh --update    # move to the newest allowed versions, rewrite the lock
set -euo pipefail
cd "$(dirname "$0")/.."
LOCK=Scripts/Package.resolved
SWIFTPM=Shiori.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
xcodegen generate --quiet
mkdir -p "$SWIFTPM"
case ${1:-} in
"") cp "$LOCK" "$SWIFTPM/Package.resolved" ;;
--update)
    rm -f "$SWIFTPM/Package.resolved"
    xcodebuild -resolvePackageDependencies -project Shiori.xcodeproj -scheme Shiori >/dev/null
    cp "$SWIFTPM/Package.resolved" "$LOCK"
    git --no-pager diff --stat -- "$LOCK"
    ;;
*) echo "usage: generate-project.sh [--update]" >&2; exit 1 ;;
esac
