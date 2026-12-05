# Startup failure after build 199

## Baseline and evidence

- Baseline: `25c565e78e53603cf213e1f88e49ea93516c6770`, TestFlight upload
  run93 https://github.com/aman-tiger/Amir-frequency/actions/runs/47494750898.
- Actual exported artifact: `com.hidavo.frequencygenerator`, 1.0.1 (199),
  iphoneos27.2, minimum15.0. Upload success did not validate launch.
- Owner reports failure **after opening the installed app** and authorized
  Flutter/UIScene migration, native launch checks and a replacement candidate.
- Supplied report is `com.apple.WorkflowKit.BackgroundShortcutRunner`,
  bug_type145, disk writes, action taken none, dated November20.
  It is not a crash report for our app and cannot identify its termination reason.
- Device reported in that unrelated report: iPhone15,3 / iOS27.2.1.
  Current connection via devicectl: unavailable. No local simulator runtimes.
  About12GiB disk available: no multi-GB simulator download was initiated.

## Confirmed compatibility defect, not crash-log diagnosis

Build199 used Flutter3.35.2 and Xcode27.2 without UIApplicationSceneManifest,
with plugin registration in didFinishLaunchingWithOptions.
Flutter explicitly documents startup failure with Xcode27 without UIScene:
https://docs.flutter.dev/release/breaking-changes/uiscenedelegate

This is a concrete startup compatibility defect and the leading explanation,
but no matching application crash report has been obtained.
No further manual log collection is required from the owner to proceed.

## Changes

- CI Flutter pinned to locally installed stable3.44.4 on iOS and Android.
- `pub get` changes only five Flutter SDK-pinned packages: characters,
  matcher, material_color_utilities, meta, test_api, plus derived Dart constraint.
  No plugin upgrade, pod update, Swift6 or SwiftPM migration.
- AppDelegate adopts FlutterImplicitEngineDelegate; plugins registered through
  engineBridge.pluginRegistry. Notification delegate stays in native launch.
- Single-scene manifest uses FlutterSceneDelegate, UIWindowScene and Main.
- Exported IPA gate now checks exact Bundle ID and required scene fields.
- Existing placeholder RunnerTests converted to XCUITest target:
  real production main, English fresh onboarding, permission denial if prompted,
  background/foreground, terminate/relaunch without clearing storage.
  No SDK mocks, access/trial flags, purchases or audio.
- CI gate uses isolated iOS27+ simulator, fails when runtime unavailable,
  captures xcresult, precedes signing/import/archive/upload.
  Deletes only its own newly created simulator, never existing devices.

## Checks so far

- `python3 scripts/checks.py`: exit0, 182 app /24 Python /3 plugin /4 Functions;
  analyzer and TypeScript clean.
- `plutil -lint`: Info.plist and project.pbxproj valid.
- `xcodebuild -list -project ios/Runner.xcodeproj`: Runner and RunnerTests
  targets and Runner scheme parse correctly.
- Standalone `swiftc -typecheck` of XCUITest with iPhoneSimulator27.2 SDK,
  XCTest framework and Swift overlay search paths: passed without a runtime.
  This checks source types, not actual execution.
- Flutter added missing optional CocoaPods includes to Debug/Release xcconfig;
  reviewed and retained to make native SDK linkage explicit.
- Native unsigned device compilation started separately; result pending.
- Native launch test not executed locally: runtime absent.

## Still required

1. Successful native compile and CI simulator UI test; diagnose any failure,
   never bypass the new gate to upload.
2. Check actual new IPA and upload, Apple processing and tester availability.
3. Physical release launch and subscription/audio/lifecycle device QA.
   Simulator Debug launch is not proof of release or minimum iOS15 compatibility.
4. Earlier key exposure remains unresolved by owner's decision; no rotation,
   credential extraction, production Functions deployment or store release.

The audio-label/loop defects in PLAN.md are unchanged.
