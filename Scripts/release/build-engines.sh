#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Builds everything Vendor/ needs for the iOS app, from the engine releases locked in
# Scripts/Package.resolved. For CI: a clean checkout only, about 35 minutes, cached by --key.
#   Scripts/release/build-engines.sh          # build into Vendor/
#   Scripts/release/build-engines.sh --key    # print what the result depends on, hashed
set -euo pipefail
cd "$(dirname "$0")/../.."
ENGINES=(KiriKit SiglusKit LucaKit)

pin() { # engine -> "version commit"
    python3 - "$1" <<'PY'
import json, sys
pins = json.load(open("Scripts/Package.resolved"))["pins"]
(pin,) = [p for p in pins if p["identity"] == sys.argv[1].lower()]
print(pin["state"]["version"], pin["state"]["revision"])
PY
}

if [ "${1:-}" = --key ]; then
    {
        for engine in "${ENGINES[@]}"; do echo "$engine $(pin "$engine")"; done
        cat Scripts/release/build-engines.sh Scripts/ffmpeg/fetch-ffmpeg.sh Scripts/ffmpeg/build-ios-ffmpeg.sh \
            Scripts/fetch-renios.sh Scripts/build-renpy-runtimes.sh Scripts/add-privacy-manifests.sh \
            Scripts/privacy/Framework.xcprivacy
        git ls-files -s App/RenPy
    } | shasum -a 256 | cut -c1-20
    exit
fi

# This replaces the frameworks in Vendor/. A linked Vendor belongs to another checkout.
if [ -L Vendor ]; then echo "Vendor is a link to $(readlink Vendor); use a checkout with its own." >&2; exit 1; fi

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export DEVELOPER_DIR_OVERRIDE=$DEVELOPER_DIR
export SHIORI_FFMPEG=$PWD
# krkrsdl3, a source of KiriKit's, was deleted from GitHub in December 2026. KiriKit asks for
# one commit by its hash, which git checks, so a mirror can only supply the same files.
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0=url.https://github.com/KoiYuri/krkrsdl3.insteadOf
export GIT_CONFIG_VALUE_0=https://github.com/krkrsdl3/krkrsdl3

mkdir -p Vendor build/engines
for engine in "${ENGINES[@]}"; do
    read -r version commit <<< "$(pin "$engine")"
    dir=build/engines/$engine
    [ -d "$dir" ] || git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$version" \
        "https://github.com/OWCramer/$engine.git" "$dir"
    if [ "$(git -C "$dir" rev-parse HEAD)" != "$commit" ]; then
        echo "$engine $version isn't the locked commit $commit" >&2; exit 1
    fi
    echo "==> $engine $version ($commit)"
done

Scripts/ffmpeg/fetch-ffmpeg.sh
Scripts/ffmpeg/build-ios-ffmpeg.sh
(cd build/engines/KiriKit && Scripts/krkr2/fetch.sh arm64-ios arm64-ios-simulator && Scripts/krkr2/build-framework.sh simulator device)
(cd build/engines/SiglusKit && Scripts/siglus/fetch-siglus.sh && Scripts/siglus/build-ios-framework.sh)
(cd build/engines/LucaKit && Scripts/luca/fetch-vpx.sh && Scripts/luca/build-ios-vpx.sh)
Scripts/build-renpy-runtimes.sh

rm -rf Vendor/ShioriKrkr.xcframework Vendor/ShioriKrkr.dSYM Vendor/ShioriSiglus.xcframework Vendor/ShioriVPX.xcframework
cp -R build/engines/KiriKit/Vendor/ShioriKrkr.xcframework build/engines/KiriKit/Vendor/ShioriKrkr.dSYM \
    build/engines/SiglusKit/Vendor/ShioriSiglus.xcframework build/engines/LucaKit/Vendor/ShioriVPX.xcframework Vendor/
Scripts/add-privacy-manifests.sh

# The source these frameworks were built from, patches applied, to offer beside the binary.
tar -cJf Vendor/Shiori-engine-sources.tar.xz --exclude .git --exclude target \
    Vendor/ffmpeg Scripts/ffmpeg \
    build/engines/KiriKit/{Engine,Scripts,Vendor/krkr2,Vendor/krkrsdl3,Vendor/upstream-plugins} \
    build/engines/SiglusKit/{Scripts,Vendor/siglus_rs} \
    build/engines/LucaKit/{Scripts,Vendor/libvpx,Vendor/nestegg}
ls -lh Vendor/Shiori-engine-sources.tar.xz
