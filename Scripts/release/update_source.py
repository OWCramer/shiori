#!/usr/bin/env python3
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
"""Adds a release to Shiori's AltStore source.

The listing comes from altstore/source.json; the version, build, size, minimum iOS and
privacy permissions come from the IPA itself; earlier versions come from the published
source. Running it again for the same version replaces that version's entry.
"""

import argparse
import json
import plistlib
import re
import sys
import zipfile
from pathlib import Path


def version_key(version):
    if not re.fullmatch(r"\d+(\.\d+){0,2}", version):
        raise ValueError(f"Not a release version: {version!r}")
    return tuple(int(n) for n in (version.split(".") + ["0", "0"])[:3])


def read_ipa(path):
    with zipfile.ZipFile(path) as ipa:
        info = plistlib.loads(ipa.read("Payload/Shiori.app/Info.plist"))
        signed = [n for n in ipa.namelist() if "_CodeSignature/" in n or n.endswith(".mobileprovision")]
    if signed:
        raise ValueError(f"The IPA is signed: {signed[0]}")
    if info.get("ShioriSideloaded") is not True:
        raise ValueError("Not an IPA from package-ipa.sh (ShioriSideloaded isn't set)")
    return info


def update(listing, published, info, *, size, url, date, notes):
    (app,) = listing["apps"]
    if info["CFBundleIdentifier"] != app["bundleIdentifier"]:
        raise ValueError(f"The IPA is {info['CFBundleIdentifier']}, the listing {app['bundleIdentifier']}")
    release = {
        "version": info["CFBundleShortVersionString"],
        "buildVersion": info["CFBundleVersion"],
        "date": date,
        "localizedDescription": notes.strip() or "Bug fixes and improvements.",
        "downloadURL": url,
        "size": size,
        "minOSVersion": info["MinimumOSVersion"],
    }
    earlier = published["apps"][0]["versions"] if published else []
    versions = [v for v in earlier if v["version"] != release["version"]] + [release]
    # AltStore offers the first version the device can run, whatever the dates say.
    app["versions"] = sorted(versions, key=lambda v: version_key(v["version"]), reverse=True)
    app["appPermissions"] = {
        "entitlements": [],
        "privacy": {k: v for k, v in sorted(info.items()) if k.endswith("UsageDescription")},
    }
    return listing


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--listing", type=Path, default=Path("altstore/source.json"))
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--url", required=True, help="where the IPA is downloaded from")
    parser.add_argument("--date", required=True, help="release date, ISO 8601")
    parser.add_argument("--notes", type=Path, required=True)
    parser.add_argument("--source", type=Path, required=True, help="published source, updated in place")
    args = parser.parse_args()
    published = json.loads(args.source.read_text()) if args.source.exists() else None
    source = update(json.loads(args.listing.read_text()), published, read_ipa(args.ipa),
                    size=args.ipa.stat().st_size, url=args.url, date=args.date, notes=args.notes.read_text())
    args.source.write_text(json.dumps(source, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError) as error:
        sys.exit(f"update_source: {error}")
