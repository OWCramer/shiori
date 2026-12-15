#!/usr/bin/env python3
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

"""Build a single-app AltStore Classic source from the packaged Shiori player."""

import argparse
import datetime
import json
from pathlib import Path
import plistlib
import re
import stat
from urllib.parse import urlsplit
import zipfile


APP = "Payload/Shiori.app/"
FORBIDDEN = (".mobileprovision", ".provisionprofile", ".p12", ".pfx", ".p8", ".key", ".xcconfig",
             ".app", ".appex", ".xp3", ".rpa", ".exe", ".ipa", ".dsym")


def version_key(value):
    if not isinstance(value, str) or not re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", value):
        raise ValueError("Expected a numeric version with one to three components")
    return tuple(int(n) for n in (value.split(".") + ["0", "0"])[:3])


def read_ipa(path):
    # This checks archive contents, not code signing. The packaging step verifies
    # that the app has no entitlements, as declared in the source below.
    with zipfile.ZipFile(path) as ipa:
        seen = set()
        for entry in ipa.infolist():
            name = entry.filename
            parts = name.removesuffix("/").split("/")
            canonical = tuple(p.casefold() for p in parts)
            if (name != "Payload/" and not name.startswith(APP)
                    or "\\" in name or any(p in ("", ".", "..") for p in parts)
                    or stat.S_ISLNK(entry.external_attr >> 16) or canonical in seen):
                raise ValueError(f"Unexpected IPA entry: {name}")
            seen.add(canonical)
            if name.lower().endswith((".pem", ".pem.pyc")) and not name.endswith(("/certifi/cacert.pem", "/certifi/cacert.pem.pyc")):
                raise ValueError(f"Unexpected certificate or key: {name}")
            if any(p.lower().endswith(FORBIDDEN) for p in parts[2:]):
                raise ValueError(f"Unexpected file in the player: {name}")
        if ipa.getinfo(APP + "Shiori").file_size == 0 or ipa.testzip() is not None:
            raise ValueError("Incomplete or corrupt IPA")
        info = plistlib.loads(ipa.read(APP + "Info.plist"))

    if (info["CFBundleIdentifier"] != "com.owencramer.vnhub" or info["CFBundleExecutable"] != "Shiori"
            or info["CFBundleSupportedPlatforms"] != ["iPhoneOS"]):
        raise ValueError("Expected a Shiori iPhoneOS build")
    for key in ("CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion"):
        version_key(info[key])
    for key, value in info.items():
        if "UsageDescription" in key and not (isinstance(value, str) and value.strip()):
            raise ValueError(f"Missing purpose string for {key}")
    return info


def check_url(value):
    parsed = urlsplit(value)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username is not None or parsed.port == 0
            or parsed.query or parsed.fragment or re.search(r"[\s\\]", value)):
        raise ValueError("Use a stable HTTPS asset URL without credentials, query or fragment")


def make_source(args, info):
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", args.identifier):
        raise ValueError("Use a reverse-DNS source identifier")
    if not args.name.strip() or not args.developer_name.strip():
        raise ValueError("Specify a source name and developer name")
    check_url(args.icon_url)
    check_url(args.download_url)
    release = {
        "version": info["CFBundleShortVersionString"],
        "buildVersion": info["CFBundleVersion"],
        "date": args.date.isoformat(),
        "downloadURL": args.download_url,
        "size": args.ipa.stat().st_size,
        "minOSVersion": info["MinimumOSVersion"],
    }
    app = {
        "name": "Shiori",
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": args.developer_name,
        "localizedDescription": "Play compatible visual novels you own on Steam. No games are included.",
        "iconURL": args.icon_url,
        "category": "games",
        "versions": [release],
        "appPermissions": {
            "entitlements": [],
            "privacy": {k: v for k, v in info.items() if "UsageDescription" in k},
        },
    }

    # Classic uses the first compatible version, regardless of release date.
    if args.previous:
        previous = json.loads(args.previous.read_text(encoding="utf-8"))
        (old,) = previous["apps"]
        if previous["identifier"] != args.identifier or old["bundleIdentifier"] != app["bundleIdentifier"]:
            raise ValueError("Previous source or bundle identifier does not match")
        if not (isinstance(old["versions"], list) and old["versions"]):
            raise ValueError("Missing previous releases")
        app["versions"].extend(old["versions"])
        newer = None
        urls = set()
        for item in app["versions"]:
            key = version_key(item["version"]), version_key(item["buildVersion"])
            if newer is not None and key >= newer:
                raise ValueError("Versions and builds must be unique and ordered newest first")
            datetime.date.fromisoformat(item["date"])
            version_key(item["minOSVersion"])
            if type(item["size"]) is not int or item["size"] <= 0:
                raise ValueError("Invalid IPA size")
            check_url(item["downloadURL"])
            if item["downloadURL"] in urls:
                raise ValueError("Each release must have its own download URL")
            urls.add(item["downloadURL"])
            newer = key

    return {"name": args.name, "identifier": args.identifier, "apps": [app], "news": []}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--check-only", action="store_true", help="Check the IPA without generating a source")
    parser.add_argument("--identifier", help="Stable reverse-DNS identifier for this source")
    parser.add_argument("--name", default="Shiori", help="Source display name")
    parser.add_argument("--developer-name")
    parser.add_argument("--download-url")
    parser.add_argument("--icon-url")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--previous", type=Path, help="Published source for this channel")
    parser.add_argument("--date", type=datetime.date.fromisoformat, default=datetime.datetime.now(datetime.timezone.utc).date())
    args = parser.parse_args()
    try:
        info = read_ipa(args.ipa)
        if args.check_only:
            return
        for key in ("identifier", "developer_name", "download_url", "icon_url", "output"):
            if not getattr(args, key):
                parser.error(f"--{key.replace('_', '-')} is required when generating a source")
        if args.output.exists() and args.output.samefile(args.ipa):
            raise ValueError("Output would overwrite the IPA")
        source = make_source(args, info)
        args.output.write_text(json.dumps(source, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    except (OSError, ValueError, KeyError, TypeError, RuntimeError, plistlib.InvalidFileException, zipfile.BadZipFile) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
