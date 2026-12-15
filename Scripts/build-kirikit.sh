#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# Build the native iOS framework. The Swift loader remains the upstream package.
set -euo pipefail
cd "$(dirname "$0")/.."
export SHIORI_FFMPEG="$PWD"
unset SHIORIKRKR_TARGET VCPKG_COMMIT
engine=build/engines/KiriKit
if [[ ! -d Vendor/ShioriFFmpeg.xcframework ]]; then
    echo "Build FFmpeg first with Scripts/ffmpeg/fetch-ffmpeg.sh and Scripts/ffmpeg/build-ios-ffmpeg.sh." >&2
    exit 1
fi

# Resolve the native engine from upstream main on every run. The Swift package
# supplies the existing loader, so the reader doesn't need a new package tag.
if [[ ! -e "$engine" ]]; then
    git init -q "$engine"
fi
if [[ ! -d "$engine/.git" ]] || [[ -n "$(git -C "$engine" status --porcelain)" ]]; then
    echo "Expected a clean KiriKit build directory. Move $engine aside and rerun $0." >&2
    exit 1
fi
git -C "$engine" fetch --no-tags --depth 1 https://github.com/OWCramer/KiriKit.git refs/heads/main
revision=$(git -C "$engine" rev-parse FETCH_HEAD)
echo "Building OWCramer/KiriKit at $revision"
if ! git -C "$engine" cat-file -e "$revision:Scripts/krkr2/build-local-hx.sh" 2>/dev/null; then
    echo "Upstream KiriKit is missing the local Hx reader. This build requires https://github.com/OWCramer/KiriKit/pull/1." >&2
    exit 1
fi
git -C "$engine" checkout -q --detach "$revision"

(
    export RUSTFLAGS="--remap-path-prefix=$PWD=/build/shiori --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/build/cargo"
    cd "$engine"
    Scripts/krkr2/fetch.sh arm64-ios arm64-ios-simulator
    SHIORIKRKR_LOCAL_HX=1 Scripts/krkr2/build-framework.sh device simulator
)
for slice in ios-arm64 ios-arm64-simulator; do
    Scripts/check-kirikit.sh "$engine/Vendor/ShioriKrkr.xcframework/$slice/ShioriKrkr.framework/ShioriKrkr"
done
for item in ShioriKrkr.xcframework ShioriKrkr.dSYM; do
    rm -rf "Vendor/$item"
    ditto "$engine/Vendor/$item" "Vendor/$item"
done
