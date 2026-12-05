"""Fail closed before TestFlight if toolchain or exported metadata regresses."""

import argparse
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import zipfile

XCODE_VERSION = "27.2"
SDK_VERSION = "27.2"
MINIMUM_IOS = "15.0"


def verify_scene_manifest(info):
    manifest = info.get("UIApplicationSceneManifest", {})
    if manifest.get("UIApplicationSupportsMultipleScenes") is not False:
        raise ValueError("IPA scene check failed: UIApplicationSupportsMultipleScenes")
    scenes = manifest.get("UISceneConfigurations", {}).get(
        "UIWindowSceneSessionRoleApplication", [],
    )
    if len(scenes) != 1:
        raise ValueError("IPA scene check failed: UIWindowSceneSessionRoleApplication")
    expected = {
        "UISceneClassName": "UIWindowScene",
        "UISceneDelegateClassName": "FlutterSceneDelegate",
        "UISceneConfigurationName": "flutter",
        "UISceneStoryboardFile": "Main",
    }
    for key, value in expected.items():
        if scenes[0].get(key) != value:
            raise ValueError(f"IPA scene check failed: {key}")


def verify_toolchain():
    xcode = subprocess.check_output(["xcodebuild", "-version"], text=True)
    match = re.search(r"^Xcode ([\d.]+)$", xcode, re.MULTILINE)
    if not match or match.group(1) != XCODE_VERSION:
        raise ValueError(f"Expected Xcode {XCODE_VERSION}; selected toolchain differs")
    sdk = subprocess.check_output(
        ["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], text=True,
    ).strip()
    if sdk != SDK_VERSION:
        raise ValueError(f"Expected iOS SDK {SDK_VERSION}; selected SDK differs")
    print(f"Verified Xcode {XCODE_VERSION} / iOS SDK {SDK_VERSION}")


def verify_ipa(path, version, build_number):
    with zipfile.ZipFile(path) as ipa:
        candidates = [
            name for name in ipa.namelist()
            if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)
        ]
        if len(candidates) != 1:
            raise ValueError("Expected exactly one top-level application in IPA")
        info = plistlib.loads(ipa.read(candidates[0]))
    expected = {
        "CFBundleIdentifier": "com.hidavo.frequencygenerator",
        "DTSDKName": f"iphoneos{SDK_VERSION}",
        "MinimumOSVersion": MINIMUM_IOS,
        "CFBundleShortVersionString": version,
        "CFBundleVersion": str(build_number),
    }
    for key, value in expected.items():
        if info.get(key) != value:
            # Do not dump Info.plist or environment: only the failed field name.
            raise ValueError(f"IPA metadata check failed: {key}")
    verify_scene_manifest(info)
    print(
        f"Verified IPA {version} ({build_number}), "
        f"iOS SDK {SDK_VERSION}, minimum iOS {MINIMUM_IOS}"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("toolchain")
    ipa = commands.add_parser("ipa")
    ipa.add_argument("path", type=Path)
    ipa.add_argument("--version", required=True)
    ipa.add_argument("--build-number", required=True)
    args = parser.parse_args()
    try:
        if args.command == "toolchain":
            verify_toolchain()
        else:
            verify_ipa(args.path, args.version, args.build_number)
    except (OSError, ValueError, zipfile.BadZipFile, plistlib.InvalidFileException,
            subprocess.CalledProcessError) as error:
        print(f"::error::iOS verification failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
