#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# Build the native iOS framework. The Swift loader remains the upstream package.
set -euo pipefail
cd "$(dirname "$0")/.."
export SHIORI_FFMPEG="$PWD"
unset SHIORIKRKR_TARGET VCPKG_COMMIT
revision=04635a539dcfae92df378f504472fc9218d91bce
engine=build/engines/KiriKit
if [[ ! -d Vendor/ShioriFFmpeg.xcframework ]]; then
    echo "Build FFmpeg first with Scripts/ffmpeg/fetch-ffmpeg.sh and Scripts/ffmpeg/build-ios-ffmpeg.sh." >&2
    exit 1
fi

# Use a dedicated checkout. Never reset a developer's copy or silently use a different engine.
if [[ ! -e "$engine" ]]; then
    git init -q "$engine"
    git -C "$engine" fetch --no-tags --depth 1 https://github.com/nVitius/KiriKit.git "$revision"
    git -C "$engine" checkout -q --detach "$revision"
fi
if [[ ! -d "$engine/.git" || "$(git -C "$engine" rev-parse HEAD)" != "$revision" ]] ||
   ! git -C "$engine" diff --quiet HEAD || [[ -n "$(git -C "$engine" ls-files --others --exclude-standard)" ]]; then
    echo "Expected a clean KiriKit at $revision. Move $engine aside and rerun $0." >&2
    exit 1
fi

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
