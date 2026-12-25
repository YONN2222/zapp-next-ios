"""Keeps sideload/source.json, the source that SideStore, AltStore and LiveContainer read.

  python3 sideload/source.py check                    source and project fit together
  python3 sideload/source.py version [TAG]            print the version, fail if TAG is another one
  python3 sideload/source.py notes TAG                print what is new, from CHANGELOG.md
  python3 sideload/source.py add TAG IPA DATE         add a published release to the source

add reads the repository (owner/name) from GITHUB_REPOSITORY, so forks get their own addresses.
"""

import hashlib
import json
import os
import plistlib
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUNDLE_ID = "com.yonn2222.Zapp"
VERSION = re.compile(r"\d+\.\d+\.\d+")
DATE = re.compile(r"\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}:\d{2}Z)?")


def fail(message):
    sys.exit(f"error: {message}")


def project_version(root):
    project = (root / "Zapp.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    versions = set(re.findall(r"MARKETING_VERSION = ([^;]+);", project))
    if len(versions) != 1 or not VERSION.fullmatch(min(versions)):
        fail(f"MARKETING_VERSION must be one version like 1.2.3, found {sorted(versions)}")
    if f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};" not in project:
        fail(f"the project has no target with the bundle id {BUNDLE_ID}")
    return versions.pop()


def version_of_tag(root, tag):
    version = project_version(root)
    if tag is not None and tag != f"v{version}":
        fail(f"the tag must be v{version}, the version of the app")
    return version


def notes(root, version):
    changelog = (root / "CHANGELOG.md").read_text(encoding="utf-8")
    section = re.search(rf"^## {re.escape(version)}\n(.*?)(?=^## |\Z)", changelog, re.M | re.S)
    if not section or not section[1].strip():
        fail(f"CHANGELOG.md has no section '## {version}'")
    return section[1].strip()


def check(root):
    project = project_version(root)
    source = json.loads((root / "sideload/source.json").read_text(encoding="utf-8"))
    for key in ("name", "identifier", "iconURL", "apps"):
        if key not in source:
            fail(f"source.json has no '{key}'")

    for app in source["apps"]:
        for key in ("name", "bundleIdentifier", "developerName", "localizedDescription", "iconURL", "versions"):
            if not app.get(key):
                fail(f"the app in source.json has no '{key}'")
        if app["bundleIdentifier"] != BUNDLE_ID:
            fail(f"source.json names {app['bundleIdentifier']}, the app is {BUNDLE_ID}")
        for entry in app["versions"]:
            check_entry(entry, project)


def check_entry(entry, project):
    version = entry.get("version", "")
    if not VERSION.fullmatch(version):
        fail(f"'{version}' is not a version like 1.2.3")
    if tuple(map(int, version.split("."))) > tuple(map(int, project.split("."))):
        fail(f"source.json has {version}, the project is only at {project}")
    if not DATE.fullmatch(entry.get("date", "")):
        fail(f"version {version} has no date like 2026-12-24")
    if not entry.get("downloadURL", "").startswith("https://"):
        fail(f"version {version} has no https downloadURL")
    if not isinstance(entry.get("size"), int) or entry["size"] <= 0:
        fail(f"version {version} has no size in bytes")
    for key in ("buildVersion", "minOSVersion", "localizedDescription"):
        if not entry.get(key):
            fail(f"version {version} has no '{key}'")


def info_of(ipa):
    with zipfile.ZipFile(ipa) as archive:
        return plistlib.loads(archive.read("Payload/Zapp.app/Info.plist"))


def add(root, tag, ipa, date, repository):
    version = tag.removeprefix("v")
    info = info_of(ipa)
    if not VERSION.fullmatch(version) or info["CFBundleShortVersionString"] != version:
        fail(f"the tag {tag} does not fit the version {info['CFBundleShortVersionString']} in the IPA")
    if info["CFBundleIdentifier"] != BUNDLE_ID:
        fail(f"the IPA is {info['CFBundleIdentifier']}, not {BUNDLE_ID}")

    path = root / "sideload/source.json"
    source = json.loads(path.read_text(encoding="utf-8"))
    icon = f"https://raw.githubusercontent.com/{repository}/main/sideload/icon.png"
    old_versions = source["apps"][0]["versions"] if source["apps"] else []
    entry = {
        "version": version,
        "buildVersion": info["CFBundleVersion"],
        "date": date,
        "localizedDescription": notes(root, version),
        "downloadURL": f"https://github.com/{repository}/releases/download/{tag}/Zapp-{version}.ipa",
        "size": Path(ipa).stat().st_size,
        "sha256": hashlib.sha256(Path(ipa).read_bytes()).hexdigest(),
        "minOSVersion": info["MinimumOSVersion"],
    }
    source["website"] = f"https://github.com/{repository}"
    source["iconURL"] = icon
    source["apps"] = [{
        "name": "Zapp Next",
        "bundleIdentifier": BUNDLE_ID,
        "developerName": repository.split("/")[0],
        "localizedDescription": "ARD, ZDF, ARTE und mehr in einer App. Kostenlos, ohne Werbung, ohne Konto.\n\n"
                                "ARD, ZDF, ARTE and more in one app. Free, no ads, no account.",
        "iconURL": icon,
        "category": "entertainment",
        # AltStore refuses to install an app that asks for more than its source says.
        "appPermissions": {
            "entitlements": list(plistlib.loads((root / "Zapp.entitlements").read_bytes())),
            "privacy": {key: text for key, text in info.items() if key.endswith("UsageDescription")},
        },
        # The first entry counts as the latest version.
        "versions": [entry] + [old for old in old_versions if old["version"] != version],
    }]
    path.write_text(json.dumps(source, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    check(root)


def main(arguments):
    match arguments:
        case ["check"]:
            check(ROOT)
        case ["version"]:
            print(version_of_tag(ROOT, None))
        case ["version", tag]:
            version = version_of_tag(ROOT, tag)
            notes(ROOT, version)
            print(version)
        case ["notes", tag]:
            sys.stdout.reconfigure(encoding="utf-8")
            print(notes(ROOT, tag.removeprefix("v")))
        case ["add", tag, ipa, date]:
            add(ROOT, tag, ipa, date, os.environ["GITHUB_REPOSITORY"])
        case _:
            fail(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
