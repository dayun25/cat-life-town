"""Offline release gate checks. No SDK, credentials or publishing access needed."""
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
sys.dont_write_bytecode = True
import release


class ReleaseChecks(unittest.TestCase):
    def setUp(self):
        self.meta = release.metadata("v1.2.3-rc.1", 9, 1)
        self.cert = "ab" * 32
        self.signer = f"Signer #1 certificate SHA-256 digest: {self.cert}\n"
        self.badging = ("package: name='com.catlifetown.game' versionCode='901' versionName='1.2.3-rc.1'\n"
                        "application-icon-192:'res/a.png'\n")

    def test_version(self):
        self.assertLess(self.meta["code"], release.metadata("v1.2.3", 9, 2)["code"])
        self.assertLess(release.metadata("v1.2.3", 9, 99)["code"], release.metadata("v1.2.4", 10, 1)["code"])
        for tag in ("v", "../escape", "v1.2.3\ncode=1", "v1.2.3-$(whoami)"):
            with self.assertRaises(ValueError):
                release.metadata(tag, 1, 1)
        with self.assertRaises(ValueError):
            release.metadata("v1.2.3", 21000000, 1)

    def test_preset(self):
        template = (ROOT / "export_presets.template.cfg").read_text(encoding="utf-8")
        preset = release.render(template, self.meta)
        self.assertIn("version/code=901", preset)
        self.assertIn('version/name="1.2.3-rc.1"', preset)
        self.assertIn("package/signed=false", preset)
        self.assertIn("tests/*", preset)
        for key in ("debug", "debug_user", "debug_password", "release", "release_user", "release_password"):
            self.assertIn(f'keystore/{key}=""', preset)
        for name in release.ICONS:
            self.assertIn(f'res://assets/ui/{name}', preset)
        with self.assertRaises(ValueError):
            release.render(template.replace("version/code=", "ignored="), self.meta)

    def test_no_debug_fallback(self):
        for env in ({}, {"ANDROID_KEYSTORE_BASE64": "invalid", "ANDROID_KEYSTORE_USER": "androiddebugkey",
                         "ANDROID_KEYSTORE_PASSWORD": "unused"}):
            with patch.dict(os.environ, env, clear=True), self.assertRaises(SystemExit):
                release.sign(self.meta)

    def test_signer_and_manifest(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(release, "tool", side_effect=lambda tool: tool):
            directory = Path(tmp)
            apk = directory / "example.apk"
            with zipfile.ZipFile(apk, "w") as archive:
                archive.writestr("AndroidManifest.xml", "fixture")
                archive.writestr("classes.dex", "fixture")
                for name in ("assets/assets/fonts/OFL.txt", "res/mipmap-anydpi-v26/icon.xml",
                             "lib/arm64-v8a/libgodot_android.so", "lib/armeabi-v7a/libgodot_android.so"):
                    archive.writestr(name, "fixture")
            for cert, badge in [("00" * 32, self.badging), (self.cert, self.badging + "application-debuggable"),
                                (self.cert, self.badging.replace("901", "900"))]:
                with patch.object(release, "run_private", side_effect=["", self.signer, badge]), self.assertRaises(ValueError):
                    release.inspect_apk(apk, cert, self.meta)
            with patch.object(release, "run_private", side_effect=["", self.signer, self.badging]):
                info = release.inspect_apk(apk, self.cert, self.meta)
            release.manifest(directory, self.meta, "a" * 40, info)
            release.verify_manifest(directory / "release-manifest.json", info)
            with self.assertRaises(ValueError):
                release.verify_manifest(directory / "release-manifest.json", dict(info, sha256="00" * 32))
            data = json.loads((directory / "release-manifest.json").read_text())
            self.assertEqual(data["android"]["version_code"], 901)
            self.assertEqual(data["commit"], "a" * 40)
            lines = (directory / "SHA256SUMS.txt").read_text().splitlines()
            self.assertEqual(len(lines), 2)
            for line in lines:
                checksum, name = line.split("  ")
                self.assertEqual(checksum, hashlib.sha256((directory / name).read_bytes()).hexdigest())


if __name__ == "__main__":
    unittest.main(verbosity=2)
