#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
#
# Prints a release's notes as plain text, for TestFlight and AltStore (GitHub's are Markdown).
#   Scripts/release/notes.sh v0.2.0
set -euo pipefail
NOTES=$(gh release view "${1:?usage: notes.sh TAG}" --json body --jq .body \
    | sed -E -e '/^## /d' -e 's/ *\(\[[0-9a-f]{7,40}\]\([^)]*\)\)//g' -e 's/ *\(\[#[0-9]+\]\([^)]*\)\)//g' \
        -e 's/\[([^]]*)\]\([^)]*\)/\1/g' -e 's/\*\*//g' -e 's/^#+ +//' -e 's/^[*-] +/• /' \
    | cat -s | sed '/./,$!d')
# TestFlight allows 4000 characters.
printf '%s\n' "${NOTES:-Bug fixes and improvements.}" | python3 -c 'import sys; print(sys.stdin.read()[:3900].rstrip())'
