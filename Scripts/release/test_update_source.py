# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.
import copy
import json
import plistlib
import tempfile
import unittest
import zipfile
from pathlib import Path

from update_source import read_ipa, update

LISTING = json.loads((Path(__file__).parents[2] / "altstore/source.json").read_text())


def info(version, build="400", **extra):
    return {"CFBundleIdentifier": "com.owencramer.vnhub", "CFBundleShortVersionString": version,
            "CFBundleVersion": build, "MinimumOSVersion": "26.0", "ShioriSideloaded": True,
            "NSBluetoothAlwaysUsageDescription": "Controllers.", **extra}


def add(published, version, **extra):
    return update(copy.deepcopy(LISTING), published, info(version, **extra), size=10,
                  url=f"https://example.com/v{version}/Shiori.ipa", date="2027-01-01", notes="")


class SourceTests(unittest.TestCase):
    def versions(self, source):
        return [v["version"] for v in source["apps"][0]["versions"]]

    def test_first_release(self):
        app = add(None, "0.2.0")["apps"][0]
        self.assertEqual(app["versions"][0]["buildVersion"], "400")
        self.assertEqual(app["appPermissions"], {"entitlements": [], "privacy": {"NSBluetoothAlwaysUsageDescription": "Controllers."}})

    def test_newest_first_by_number(self):
        source = add(add(add(None, "0.9.0"), "0.10.0"), "0.9.1")
        self.assertEqual(self.versions(source), ["0.10.0", "0.9.1", "0.9.0"])

    def test_same_version_is_replaced(self):
        source = add(add(None, "0.2.0"), "0.2.0", build="401")
        self.assertEqual([v["buildVersion"] for v in source["apps"][0]["versions"]], ["401"])

    def test_other_app_is_refused(self):
        with self.assertRaises(ValueError):
            add(None, "0.2.0", CFBundleIdentifier="com.example.other")

    def test_only_unsigned_sideload_ipas(self):
        with tempfile.TemporaryDirectory() as folder:
            def ipa(plist, *others):
                path = Path(folder) / "Shiori.ipa"
                with zipfile.ZipFile(path, "w") as z:
                    z.writestr("Payload/Shiori.app/Info.plist", plistlib.dumps(plist))
                    for name in others:
                        z.writestr("Payload/Shiori.app/" + name, b"")
                return path
            self.assertEqual(read_ipa(ipa(info("0.2.0")))["CFBundleVersion"], "400")
            with self.assertRaises(ValueError):
                read_ipa(ipa(info("0.2.0"), "_CodeSignature/CodeResources"))
            with self.assertRaises(ValueError):
                read_ipa(ipa(info("0.2.0", ShioriSideloaded=False)))


if __name__ == "__main__":
    unittest.main()
