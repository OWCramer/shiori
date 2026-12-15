#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# XcodeGen regenerates the project. Restore the same lock used for the native engines.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
swiftpm=Shiori.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$swiftpm"
cp Scripts/Package.resolved "$swiftpm/Package.resolved"
