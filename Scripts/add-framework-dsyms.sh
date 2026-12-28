#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# The engine frameworks are prebuilt, so an archive has no dSYMs for them and App Store
# Connect's symbol upload warns. Adds one per framework, made from its binary so the UUIDs
# match (symbolicated as far as the binary's debug info allows).
#   Scripts/add-framework-dsyms.sh path/to/Shiori.xcarchive
set -euo pipefail
ARCHIVE=${1:?usage: add-framework-dsyms.sh Shiori.xcarchive}
REPO="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ARCHIVE/dSYMs"
for fw in "$ARCHIVE"/Products/Applications/Shiori.app/Frameworks/*.framework; do
    name=$(basename "$fw" .framework)
    dsym="$ARCHIVE/dSYMs/$name.framework.dSYM"
    built="$REPO/Vendor/$name.dSYM/device/$name.framework.dSYM"
    [ ! -d "$dsym" ] || continue
    # ShioriKrkr keeps the real one from its build (KiriKit, Scripts/krkr2/build-framework.sh).
    if [ -d "$built" ]; then
        cp -R "$built" "$dsym"
    else
        dsymutil "$fw/$name" -o "$dsym" 2>/dev/null || true
    fi
done
