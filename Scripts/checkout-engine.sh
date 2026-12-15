#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

# Build native frameworks from the same release and commit as the Swift packages.
set -euo pipefail
cd "$(dirname "$0")/.."
engine=${1:?usage: checkout-engine.sh KiriKit|LucaKit|SiglusKit}
case "$engine" in
    KiriKit|LucaKit|SiglusKit) ;;
    *) echo "Unknown native engine: $engine" >&2; exit 1 ;;
esac
url="https://github.com/OWCramer/$engine.git"
read -r version revision < <(python3 - "$engine" "$url" <<'PY'
import json, re, sys
with open("Scripts/Package.resolved") as file:
    (pin,) = [p for p in json.load(file)["pins"] if p["identity"] == sys.argv[1].lower()]
state = pin["state"]
if pin["location"] != sys.argv[2] or not state.get("version") or not re.fullmatch("[0-9a-f]{40}", state["revision"]):
    raise SystemExit(f"Expected an upstream release and commit for {sys.argv[1]} in Scripts/Package.resolved")
print(state["version"], state["revision"])
PY
)
dir="build/engines/$engine"
if [[ ! -e "$dir" ]]; then
    git init -q "$dir"
fi
if [[ ! -d "$dir/.git" || -n "$(git -C "$dir" status --porcelain)" ]]; then
    echo "Expected a clean engine checkout in $dir. Move it aside and try again." >&2
    exit 1
fi
git -C "$dir" fetch --quiet --depth 1 --no-tags "$url" "refs/tags/$version"
if [[ "$(git -C "$dir" rev-parse 'FETCH_HEAD^{commit}')" != "$revision" ]]; then
    echo "$engine $version does not match the locked commit $revision." >&2
    exit 1
fi
git -C "$dir" checkout --quiet --detach "$revision"
echo "$engine $version ($revision)"
