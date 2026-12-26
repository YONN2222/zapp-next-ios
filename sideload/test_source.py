import json
import plistlib
import shutil
import tempfile
import unittest
import zipfile
from pathlib import Path

import source


class SourceTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        for name in ("Zapp.xcodeproj/project.pbxproj", "sideload/source.json", "Zapp.entitlements"):
            (self.root / name).parent.mkdir(exist_ok=True)
            shutil.copy(source.ROOT / name, self.root / name)
        self.version = source.project_version(self.root)
        (self.root / "CHANGELOG.md").write_text(
            f"# Changes\n\n## {self.version}\n\n- New\n\n## 0.0.1\n\n- Old\n", encoding="utf-8"
        )

    def ipa(self, version, bundle_id=source.BUNDLE_ID):
        path = self.root / "Zapp.ipa"
        info = {
            "CFBundleShortVersionString": version,
            "CFBundleVersion": "14",
            "CFBundleIdentifier": bundle_id,
            "MinimumOSVersion": "18.6",
            "NSCameraUsageDescription": "Camera",
        }
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("Payload/Zapp.app/Info.plist", plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
        return path

    def add(self, ipa, date="2026-12-24T10:00:00Z"):
        source.add(self.root, f"v{self.version}", ipa, date, "someone/Fork")
        return json.loads((self.root / "sideload/source.json").read_text(encoding="utf-8"))["apps"][0]

    def test_release_is_added_once_with_facts_of_the_file(self):
        ipa = self.ipa(self.version)
        self.add(ipa)
        app = self.add(ipa)

        self.assertEqual([entry["version"] for entry in app["versions"]].count(self.version), 1)
        entry = app["versions"][0]
        self.assertEqual(entry["size"], ipa.stat().st_size)
        self.assertEqual(entry["minOSVersion"], "18.6")
        self.assertEqual(app["appPermissions"]["entitlements"], ["com.apple.security.application-groups"])
        self.assertEqual(app["appPermissions"]["privacy"], {"NSCameraUsageDescription": "Camera"})
        self.assertEqual(entry["localizedDescription"], "- New")
        self.assertEqual(
            entry["downloadURL"],
            f"https://github.com/someone/Fork/releases/download/v{self.version}/Zapp-{self.version}.ipa",
        )

    def test_wrong_file_or_date_is_refused(self):
        for ipa in (self.ipa("9.9.9"), self.ipa(self.version, "com.example.other")):
            with self.assertRaises(SystemExit):
                self.add(ipa)
        with self.assertRaises(SystemExit):
            self.add(self.ipa(self.version), date="today")

    def test_tag_must_be_the_version_of_the_app(self):
        self.assertEqual(source.version_of_tag(self.root, f"v{self.version}"), self.version)
        for tag in ("v9.9.9", self.version, f"v{self.version}; echo"):
            with self.assertRaises(SystemExit):
                source.version_of_tag(self.root, tag)


if __name__ == "__main__":
    unittest.main()
