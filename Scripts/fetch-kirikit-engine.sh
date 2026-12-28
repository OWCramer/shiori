#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Downloads KiriKit's engine, ShioriKrkr.xcframework, into Engines/ (git-ignored) from the KiriKit
# release Scripts/Package.resolved locks. The other engines' libraries come with their Swift
# packages; this one can't, because Shiori embeds it without linking it (it loads when a game
# starts) and Xcode always links a package's library. generate-project.sh runs this.
#
# To use a build of your own, link it: ln -s ../../KiriKit/Vendor/ShioriKrkr.xcframework Engines/
set -euo pipefail
cd "$(dirname "$0")/.."
ENGINE=Engines/ShioriKrkr.xcframework
if [ -L "$ENGINE" ]; then echo "KiriKit's engine: $(readlink "$ENGINE")"; exit; fi

commit=$(python3 - <<'PY'
import json
pins = json.load(open("Scripts/Package.resolved"))["pins"]
print(next(p["state"]["revision"] for p in pins if p["identity"] == "kirikit"))
PY
)
if [ -d "$ENGINE" ] && [ "$(cat Engines/.commit 2>/dev/null)" = "$commit" ]; then exit; fi

# The version and checksum are the ones that commit's own Package.swift gives.
manifest=$(curl -fsSL --retry 3 "https://raw.githubusercontent.com/OWCramer/KiriKit/$commit/Package.swift")
version=$(sed -n 's/.*version: "\([0-9.]*\)".*/\1/p' <<< "$manifest")
checksum=$(sed -n 's/.*checksum: "\([0-9a-f]\{64\}\)".*/\1/p' <<< "$manifest")
if [ -z "$version" ] || [ -z "$checksum" ]; then echo "KiriKit at $commit has no released engine" >&2; exit 1; fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL --retry 3 -o "$work/engine.zip" \
    "https://github.com/OWCramer/KiriKit/releases/download/$version/ShioriKrkr.xcframework.zip"
echo "$checksum  $work/engine.zip" | shasum -a 256 -c - >/dev/null
ditto -x -k "$work/engine.zip" "$work"
mkdir -p Engines
rm -rf "$ENGINE"
mv "$work/ShioriKrkr.xcframework" "$ENGINE"
echo "$commit" > Engines/.commit
echo "KiriKit's engine: $version"
