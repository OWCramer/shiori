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

Scripts/checkout-engine.sh KiriKit
if [[ ! -x "$engine/Scripts/krkr2/build-local-hx.sh" ]]; then
    echo "The KiriKit release in Scripts/Package.resolved lacks the local Hx reader." >&2
    echo "This build requires a release containing https://github.com/OWCramer/KiriKit/pull/1." >&2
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
