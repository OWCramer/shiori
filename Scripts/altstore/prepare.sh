#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# Build the iOS runtimes for AltStore. Use Shiori's native KiriKit build when
# available. Otherwise build the engine at the Swift package's revision.
set -euo pipefail
cd "$(dirname "$0")/../.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
export DEVELOPER_DIR_OVERRIDE="$DEVELOPER_DIR"
export SHIORI_FFMPEG="$PWD"
unset SHIORIKRKR_TARGET SHIORIKRKR_LOCAL_HX VCPKG_COMMIT
# Other vcpkg builds can embed paths from unrelated checkouts.
export VCPKG_BINARY_SOURCES=clear

# Shiori uses iOS 27.1 SDK types behind runtime availability checks.
if ! xcrun --sdk iphoneos --show-sdk-version | awk -F. '($1 > 27 || ($1 == 27 && $2 >= 1)) { ok = 1 } END { exit !ok }'; then
    echo "Select Xcode with the iOS 27.1 SDK or newer." >&2
    exit 1
fi

# Use the same search order as KiriKit's CMake project.
bison=/opt/homebrew/opt/bison/bin/bison
if [ ! -x "$bison" ]; then bison=bison; fi
if ! "$bison" --version | python3 -c 'import sys; sys.exit(tuple(map(int, sys.stdin.readline().split()[-1].split("."))) < (3, 8, 2))'; then
    echo "KiriKit requires Bison 3.8.2 or newer. Run brew install bison." >&2
    exit 1
fi

mkdir -p build/engines Vendor
engines=(LucaKit SiglusKit)
frameworks=(LucaKit/Vendor/ShioriVPX SiglusKit/Vendor/ShioriSiglus)
if [[ ! -f Scripts/build-kirikit.sh ]]; then
    engines+=(KiriKit)
    frameworks+=(KiriKit/Vendor/ShioriKrkr)
fi
for engine in "${engines[@]}"; do
    read -r version revision < <(python3 - "$engine" <<'PY'
import json, sys
with open("Scripts/altstore/Package.resolved") as file:
    (pin,) = [p for p in json.load(file)["pins"] if p["identity"] == sys.argv[1].lower()]
print(pin["state"]["version"], pin["state"]["revision"])
PY
    )
    dir="build/engines/$engine"
    if [ ! -d "$dir/.git" ]; then
        git clone --depth 1 --branch "$version" "https://github.com/OWCramer/$engine.git" "$dir"
    fi
    if [ "$(git -C "$dir" rev-parse HEAD)" != "$revision" ] || ! git -C "$dir" diff --quiet HEAD; then
        echo "Expected a clean $engine at $revision in $dir" >&2
        exit 1
    fi
done

Scripts/ffmpeg/fetch-ffmpeg.sh
Scripts/ffmpeg/build-ios-ffmpeg.sh
if [[ -f Scripts/build-kirikit.sh ]]; then
    Scripts/build-kirikit.sh
else
    (cd build/engines/KiriKit && Scripts/krkr2/fetch.sh arm64-ios arm64-ios-simulator && Scripts/krkr2/build-framework.sh device simulator)
fi
(
    export RUSTFLAGS="--remap-path-prefix=$PWD=/build/shiori --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/build/cargo"
    cd build/engines/SiglusKit
    Scripts/siglus/fetch-siglus.sh
    Scripts/siglus/build-ios-framework.sh
)
(cd build/engines/LucaKit && Scripts/luca/fetch-vpx.sh && Scripts/luca/build-ios-vpx.sh)
Scripts/build-renpy-runtimes.sh
for framework in "${frameworks[@]}"; do
    target="Vendor/${framework##*/}.xcframework"
    rm -rf "$target"
    ditto "build/engines/$framework.xcframework" "$target"
done
Scripts/add-privacy-manifests.sh
