"""iOS migration checks; no signing keys, network, or Apple writes."""

import json
import importlib.util
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "verify_ios_build", ROOT / "scripts/verify_ios_build.py",
)
VERIFY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(VERIFY)


class IOSMinimumTest(unittest.TestCase):
    def test_native_configuration_uses_ios_15(self):
        podfile = (ROOT / "ios/Podfile").read_text()
        self.assertIn("platform :ios, '15.0'", podfile)
        self.assertIn("ensure_minimum_ios_deployment_target(config)", podfile)
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        targets = re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+);", project)
        self.assertEqual(len(targets), 3)  # Debug, Profile, Release project settings
        self.assertEqual(set(targets), {"15.0"})
        with (ROOT / "ios/Flutter/AppFrameworkInfo.plist").open("rb") as stream:
            self.assertEqual(plistlib.load(stream)["MinimumOSVersion"], "15.0")

    def test_real_pod_floor_preserves_higher_requirements(self):
        program = """
require 'json'
require_relative './scripts/ios_deployment_target'
results = [nil, '12.0', '14.0', '15.0', '15.1', '16.0', '17.0'].map do |version|
  config = Struct.new(:build_settings).new({'IPHONEOS_DEPLOYMENT_TARGET' => version})
  ensure_minimum_ios_deployment_target(config)
  config.build_settings['IPHONEOS_DEPLOYMENT_TARGET']
end
puts JSON.generate(results)
"""
        result = subprocess.run(
            ["ruby", "-e", program], cwd=ROOT, text=True,
            capture_output=True, check=True,
        )
        self.assertEqual(
            json.loads(result.stdout),
            ["15.0", "15.0", "15.0", "15.0", "15.1", "16.0", "17.0"],
        )


class IOSReleaseGateTest(unittest.TestCase):
    def test_pinned_toolchain_and_metadata_gate_before_upload(self):
        workflow = (ROOT / ".github/workflows/build.yml").read_text()
        ios = workflow.split("\n  ios:\n", 1)[1]
        self.assertIn("runs-on: xcode-27", ios)
        self.assertIn("DEVELOPER_DIR: /Applications/Xcode_27.2.app/Contents/Developer", ios)
        self.assertLess(ios.index("Verify iOS toolchain"), ios.index("Set up Flutter"))
        self.assertLess(ios.index("Verify exported iOS release"), ios.index("Prepare iOS API Key"))
        self.assertIn("codesign --verify --deep --strict", ios)

    @patch.object(VERIFY.subprocess, "check_output")
    def test_actual_toolchain_accepted(self, command):
        command.side_effect = ["Xcode 27.2\nBuild version 27B52\n", "27.2\n"]
        VERIFY.verify_toolchain()

    @patch.object(VERIFY.subprocess, "check_output")
    def test_old_xcode_rejected(self, command):
        command.return_value = "Xcode 26.6\nBuild version dummy\n"
        with self.assertRaisesRegex(ValueError, "Expected Xcode"):
            VERIFY.verify_toolchain()

    @patch.object(VERIFY.subprocess, "check_output")
    def test_wrong_sdk_rejected_even_with_correct_xcode(self, command):
        command.side_effect = ["Xcode 27.2\n", "26.5\n"]
        with self.assertRaisesRegex(ValueError, "Expected iOS SDK"):
            VERIFY.verify_toolchain()

    def verify_fixture(self, metadata, name="Payload/Test.app/Info.plist"):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "synthetic.ipa"
            with zipfile.ZipFile(path, "w") as ipa:
                ipa.writestr(name, plistlib.dumps(metadata))
            VERIFY.verify_ipa(path, "1.0.1", "198")

    def test_correct_export_accepted(self):
        self.verify_fixture({
            "DTSDKName": "iphoneos27.2", "MinimumOSVersion": "15.0",
            "CFBundleShortVersionString": "1.0.1", "CFBundleVersion": "198",
        })

    def test_old_minimum_sdk_wrong_version_and_build_rejected(self):
        valid = {
            "DTSDKName": "iphoneos27.2", "MinimumOSVersion": "15.0",
            "CFBundleShortVersionString": "1.0.1", "CFBundleVersion": "198",
        }
        for key, wrong in [
            ("DTSDKName", "iphoneos26.5"), ("MinimumOSVersion", "14.0"),
            ("CFBundleShortVersionString", "1.0.0"), ("CFBundleVersion", "197"),
        ]:
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                self.verify_fixture({**valid, key: wrong})

    def test_missing_top_level_application_rejected(self):
        with self.assertRaisesRegex(ValueError, "exactly one"):
            self.verify_fixture({}, "Payload/Test.app/Frameworks/Foo.framework/Info.plist")


if __name__ == "__main__":
    unittest.main()
