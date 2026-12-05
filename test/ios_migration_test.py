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
LAUNCH_SPEC = importlib.util.spec_from_file_location(
    "ios_launch_test", ROOT / "scripts/ios_launch_test.py",
)
LAUNCH = importlib.util.module_from_spec(LAUNCH_SPEC)
LAUNCH_SPEC.loader.exec_module(LAUNCH)


def scene_manifest():
    return {
        "UIApplicationSupportsMultipleScenes": False,
        "UISceneConfigurations": {
            "UIWindowSceneSessionRoleApplication": [{
                "UISceneClassName": "UIWindowScene",
                "UISceneDelegateClassName": "FlutterSceneDelegate",
                "UISceneConfigurationName": "flutter",
                "UISceneStoryboardFile": "Main",
            }],
        },
    }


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
        metadata = {
            "CFBundleIdentifier": "com.hidavo.frequencygenerator",
            "UIApplicationSceneManifest": scene_manifest(),
            **metadata,
        }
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
            ("CFBundleIdentifier", "com.example.wrong"),
        ]:
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                self.verify_fixture({**valid, key: wrong})

    def test_missing_top_level_application_rejected(self):
        with self.assertRaisesRegex(ValueError, "exactly one"):
            self.verify_fixture({}, "Payload/Test.app/Frameworks/Foo.framework/Info.plist")


class IOSSceneTest(unittest.TestCase):
    def test_native_manifest_matches_flutter_lifecycle(self):
        info = plistlib.loads((ROOT / "ios/Runner/Info.plist").read_bytes())
        VERIFY.verify_scene_manifest(info)
        delegate = (ROOT / "ios/Runner/AppDelegate.swift").read_text()
        self.assertIn("FlutterImplicitEngineDelegate", delegate)
        launch, callback = delegate.split("func didInitializeImplicitFlutterEngine", 1)
        self.assertNotIn("GeneratedPluginRegistrant.register", launch)
        self.assertIn("GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)", callback)
        self.assertIn("UNUserNotificationCenter.current().delegate = self", launch)
        self.assertNotIn("rootViewController", delegate)

    def test_missing_manifest_rejected(self):
        with self.assertRaisesRegex(ValueError, "scene check"):
            VERIFY.verify_scene_manifest({})

    def test_broken_scene_configuration_rejected(self):
        for key in ["UISceneClassName", "UISceneDelegateClassName",
                    "UISceneConfigurationName", "UISceneStoryboardFile"]:
            with self.subTest(key=key):
                manifest = scene_manifest()
                manifest["UISceneConfigurations"]["UIWindowSceneSessionRoleApplication"][0][key] = "wrong"
                with self.assertRaisesRegex(ValueError, key):
                    VERIFY.verify_scene_manifest({"UIApplicationSceneManifest": manifest})

    def test_real_ipa_gate_rejects_absent_manifest(self):
        with self.assertRaisesRegex(ValueError, "scene check"):
            IOSReleaseGateTest().verify_fixture({
                "DTSDKName": "iphoneos27.2", "MinimumOSVersion": "15.0",
                "CFBundleShortVersionString": "1.0.1", "CFBundleVersion": "198",
                "UIApplicationSceneManifest": {},
            })

    def test_ci_flutter_pin_and_native_gate_before_signing(self):
        workflow = (ROOT / ".github/workflows/build.yml").read_text()
        self.assertEqual(workflow.count('flutter-version: "3.44.4"'), 2)
        ios = workflow.split("\n  ios:\n", 1)[1]
        self.assertLess(ios.index("Native iOS launch gate"), ios.index("Import iOS Certificate"))
        self.assertIn("python3 scripts/ios_launch_test.py", ios)
        self.assertNotIn("continue-on-error", ios)
        project = (ROOT / "ios/Runner.xcodeproj/project.pbxproj").read_text()
        self.assertIn('productType = "com.apple.product-type.bundle.ui-testing"', project)
        self.assertEqual(project.count("TEST_TARGET_NAME = Runner;"), 3)
        native_test = (ROOT / "ios/RunnerTests/RunnerTests.swift").read_text()
        for check in ['app.launch()', 'title.exists', 'app.activate()', 'app.terminate()']:
            self.assertIn(check, native_test)
        self.assertIn('XCUIApplication(bundleIdentifier: "com.apple.Preferences")', native_test)
        self.assertIn("settings.wait(for: .runningForeground", native_test)
        self.assertIn("app.state.rawValue", native_test)

    def test_runtime_gate_rejects_absent_old_unavailable(self):
        for runtimes in [[], [{
            "identifier": "com.apple.CoreSimulator.SimRuntime.iOS-26-2",
            "version": "26.2", "isAvailable": True,
        }], [{
            "identifier": "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
            "version": "27.2", "isAvailable": False,
        }]]:
            with self.subTest(runtimes=runtimes), self.assertRaises(ValueError):
                LAUNCH.select_runtime(runtimes)

    def test_latest_available_ios_runtime_selected(self):
        runtimes = [{
            "identifier": f"com.apple.CoreSimulator.SimRuntime.iOS-{version.replace('.', '-')}",
            "version": version, "isAvailable": True,
        } for version in ["27.1", "27.2", "26.5"]]
        self.assertEqual(LAUNCH.select_runtime(runtimes)["version"], "27.2")

    def test_old_device_last_in_list_never_selected_for_ios27(self):
        modern = {
            "name": "iPhone 18 Pro", "minRuntimeVersion": 27 << 16,
            "maxRuntimeVersion": 0xFFFFFFFF,
        }
        old = {
            "name": "iPhone 6s Plus", "minRuntimeVersion": 9 << 16,
            "maxRuntimeVersion": (15 << 16) | 0xFFFF,
        }
        runtime = {"version": "27.2"}
        self.assertEqual(LAUNCH.select_device_type(runtime, [modern, old]), modern)
        self.assertEqual(LAUNCH.select_device_type(runtime, [old, modern]), modern)
        with self.assertRaisesRegex(ValueError, "compatible"):
            LAUNCH.select_device_type(runtime, [old])

    def test_runtime_supported_profiles_override_loose_version_bounds(self):
        modern = {
            "name": "iPhone 17 Pro", "identifier": "phone",
            "minRuntimeVersion": 26 << 16, "maxRuntimeVersion": 0xFFFFFFFF,
        }
        duo = {**modern, "name": "iPhone Duo", "identifier": "duo"}
        runtime = {"version": "27.2", "supportedDeviceTypes": [{"identifier": "phone"}]}
        self.assertEqual(LAUNCH.compatible_device_types(runtime, [duo, modern]), [modern])
        runtime.pop("supportedDeviceTypes")
        self.assertEqual(LAUNCH.select_device_type(runtime, [duo, modern]), modern)

    @patch.object(LAUNCH.subprocess, "run")
    def test_incompatible_profile_fallback_then_real_creation(self, run):
        types = [{
            "name": name, "identifier": name, "minRuntimeVersion": 27 << 16,
            "maxRuntimeVersion": 0xFFFFFFFF,
        } for name in ["iPhone 18", "iPhone 19"]]
        runtime = {"version": "27.2", "identifier": "runtime"}
        incompatible = subprocess.CalledProcessError(147, ["simctl"], stderr="Incompatible device")
        run.side_effect = [incompatible, subprocess.CompletedProcess([], 0, stdout="new-device\n")]
        self.assertEqual(LAUNCH.create_device(runtime, types), "new-device")
        self.assertEqual(run.call_count, 2)
        run.side_effect = [incompatible, incompatible]
        with self.assertRaisesRegex(ValueError, "cannot be skipped"):
            LAUNCH.create_device(runtime, types)
        run.side_effect = subprocess.CalledProcessError(1, ["simctl"], stderr="Service unavailable")
        with self.assertRaises(subprocess.CalledProcessError):
            LAUNCH.create_device(runtime, types)

    def test_special_device_not_selected_even_if_numeric_phone_is_newer(self):
        base = {"minRuntimeVersion": 27 << 16, "maxRuntimeVersion": 0xFFFFFFFF}
        duo = {**base, "name": "iPhone Duo", "identifier": "duo"}
        phone = {**base, "name": "iPhone 18 Pro", "identifier": "phone"}
        self.assertEqual(
            LAUNCH.compatible_device_types({"version": "27.2"}, [duo, phone]), [phone, duo],
        )
        self.assertEqual(LAUNCH.select_device_type({"version": "27.2"}, [duo]), duo)

    @patch.object(LAUNCH, "create_device")
    def test_unusable_runtime_does_not_mask_another_available_ios27(self, create):
        runtimes = [{
            "identifier": f"com.apple.CoreSimulator.SimRuntime.iOS-{version}",
            "version": version, "isAvailable": True,
        } for version in ["27.2", "27.1", "26.5"]]
        create.side_effect = [ValueError("no compatible profile"), "new-device"]
        runtime, device = LAUNCH.create_test_device(runtimes, [])
        self.assertEqual(runtime["version"], "27.1")
        self.assertEqual(device, "new-device")
        create.side_effect = ValueError("no compatible profile")
        with self.assertRaisesRegex(ValueError, "cannot be skipped"):
            LAUNCH.create_test_device(runtimes, [])

    def test_single_native_compilation_and_boot_failure_gate(self):
        script = (ROOT / "scripts/ios_launch_test.py").read_text()
        self.assertIn('"--config-only"', script)
        self.assertIn('"Data Migration Failed"', script)
        self.assertLess(script.index('"--config-only"'), script.index('simctl("boot", device)'))
        self.assertIn("timeout=5400", script)
        self.assertIn('"-jobs", "2"', script)
        self.assertIn('"ARCHS=arm64"', script)
        self.assertIn('"ONLY_ACTIVE_ARCH=YES"', script)
        self.assertIn('"COMPILER_INDEX_STORE_ENABLE=NO"', script)


if __name__ == "__main__":
    unittest.main()
