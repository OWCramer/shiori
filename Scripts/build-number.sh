#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Prints this commit's build number: the commits on this branch, plus 1000 to stay above the
# builds made before this repository (TestFlight already had 365).
set -euo pipefail
cd "$(dirname "$0")/.."
echo $(( $(git rev-list --count HEAD) + 1000 ))
