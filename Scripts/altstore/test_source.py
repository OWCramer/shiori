# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at
# https://mozilla.org/MPL/2.0/.

import json
from pathlib import Path
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile


class SourceTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.ipa = Path(directory.name) / "Shiori.ipa"
        self.output = self.ipa.with_suffix(".json")
        self.build()

    def build(self, extra=None, **changes):
        info = {
            "CFBundleIdentifier": "com.owencramer.vnhub",
            "CFBundleExecutable": "Shiori",
            "CFBundleSupportedPlatforms": ["iPhoneOS"],
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "9",
            "MinimumOSVersion": "26.0",
            "NSBluetoothAlwaysUsageDescription": "Connect controllers.",
            **changes,
        }
        with zipfile.ZipFile(self.ipa, "w") as ipa:
            ipa.writestr("Payload/Shiori.app/Info.plist", plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
            ipa.writestr("Payload/Shiori.app/Shiori", b"test")
            if extra:
                ipa.writestr(extra, b"unexpected")

    def invoke(self, *args, fails=False):
        command = [sys.executable, Path(__file__).with_name("source.py"), "--ipa", self.ipa, *args]
        result = subprocess.run(command, capture_output=True, text=True)
        self.assertEqual(result.returncode, 2 if fails else 0, result.stderr)

    def generate(self, *args, **kwargs):
        self.invoke("--identifier", "org.example.shiori", "--developer-name", "Example",
                    "--download-url", "https://example.org/9.ipa", "--icon-url", "https://example.org/icon.png",
                    "--date", "2026-12-14", "--output", self.output, *args, **kwargs)

    def test_source_uses_packaged_metadata(self):
        self.invoke("--check-only")
        self.assertFalse(self.output.exists())
        self.generate()
        source = json.loads(self.output.read_text())
        (app,) = source["apps"]
        self.assertEqual(app["bundleIdentifier"], "com.owencramer.vnhub")
        self.assertEqual(app["appPermissions"], {
            "entitlements": [], "privacy": {"NSBluetoothAlwaysUsageDescription": "Connect controllers."}})
        self.assertEqual(app["versions"], [{
            "version": "0.1.0", "buildVersion": "9", "date": "2026-12-14", "minOSVersion": "26.0",
            "downloadURL": "https://example.org/9.ipa", "size": self.ipa.stat().st_size}])

    def test_updates(self):
        self.generate()
        previous = ("--previous", self.output)
        self.build(CFBundleVersion="10")
        self.generate(*previous, fails=True)  # reused download URL
        self.generate(*previous, "--download-url", "https://example.org/10.ipa")
        before = self.output.read_text()
        self.assertEqual([v["buildVersion"] for v in json.loads(before)["apps"][0]["versions"]], ["10", "9"])
        for build in ("8", "10", "9"):
            self.build(CFBundleVersion=build)
            self.generate(*previous, "--download-url", "https://example.org/new.ipa", fails=True)
        self.assertEqual(self.output.read_text(), before)

    def test_rejects_incompatible_source_and_private_urls(self):
        self.generate()
        self.build(CFBundleVersion="10")
        self.generate("--previous", self.output, "--identifier", "org.other.source",
                      "--download-url", "https://example.org/10.ipa", fails=True)
        for url in ("http://example.org", "https://user:pass@example.org", "https://example.org/?token=test"):
            self.generate("--download-url", url, fails=True)

    def test_rejects_corrupt_archive_and_invalid_history(self):
        self.generate()
        previous = json.loads(self.output.read_text())
        del previous["apps"][0]["versions"][0]["size"]
        self.output.write_text(json.dumps(previous))
        self.build(CFBundleVersion="10")
        self.generate("--previous", self.output, "--download-url", "https://example.org/10.ipa", fails=True)
        self.ipa.write_bytes(self.ipa.read_bytes().replace(b"test", b"bad!", 1))
        self.invoke("--check-only", fails=True)

    def test_rejects_unexpected_contents(self):
        for path in ("Other", "Payload/Other.app/Info.plist", "Payload/Shiori.app/../x", "Payload/Shiori.app/data.xp3",
                     "Payload/Shiori.app/embedded.mobileprovision", "Payload/Shiori.app/signing.p12",
                     "Payload/Shiori.app/ssl_key.pem", "Payload/Shiori.app/AuthKey.p8"):
            with self.subTest(path=path):
                self.build(extra=path)
                self.invoke("--check-only", fails=True)
        for change in ({"CFBundleSupportedPlatforms": ["iPhoneSimulator"]}, {"CFBundleIdentifier": "org.other"},
                       {"CFBundleVersion": "$(CURRENT_PROJECT_VERSION)"}, {"NSCameraUsageDescription": ""}):
            with self.subTest(change=change):
                self.build(**change)
                self.invoke("--check-only", fails=True)
