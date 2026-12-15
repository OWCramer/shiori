#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# The engine is loaded dynamically, so a successful link can still leave out the Hx reader.
set -euo pipefail
binary=${1:?usage: check-kirikit.sh path/to/ShioriKrkr.framework/ShioriKrkr}
if ! xcrun nm -gU "$binary" | grep -w _shiorikrkr_probe_local_hx >/dev/null; then
    echo "Missing the local Hx reader in $binary. Run Scripts/build-kirikit.sh and rebuild." >&2
    exit 1
fi
