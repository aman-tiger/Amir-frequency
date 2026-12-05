# iOS SDK / minimum OS migration — 2026-12-05

## Scope and baseline

Owner approved the researched plan, with checks after each change.
No new product features, credentials, subscription terms or audio content changes.

Baseline: `9cd894e`, app 1.0.1 (197), Actions
[47486831405 / run 91](https://github.com/aman-tiger/Amir-frequency/actions/runs/47486831405).
iOS archive/export/upload to TestFlight succeeded. Apple processing and device
availability were not independently verified. Android build in that run failed;
not evidence that iOS failed.

Apple warnings ITMS-90725 / ITMS-90068 concern April 2027 requirements:
iOS SDK >=27, minimum deployment target >=15.

## Chosen configuration

- Xcode **27.2 stable** / iOS SDK **27.2**, not 27.3 beta.
- GitHub runner **xcode-27**, with `DEVELOPER_DIR` explicitly set to
  `/Applications/Xcode_27.2.app/Contents/Developer`. Its default was 27.1.
  `macos-26` defaults to Xcode 26.6 / iOS SDK 26.5 and is not sufficient.
- App minimum iOS **15.0**, not 27. This drops new-install/update support on iOS14.
- Keep Flutter CI **3.35.2**, existing dependency locks and CocoaPods initially.
  Upgrade Flutter/plugins only if the actual new-Xcode build proves necessary.
  Local installed Flutter **3.44.4** is a separate test environment, not proof
  of CI compiler compatibility. CI now runs app/Python regressions itself.
- Keep Swift language mode 5; no incidental Swift6/SwiftPM migration.

Sources checked:

- https://developer.apple.com/app-store/submitting/
- https://developer.apple.com/xcode/system-requirements/
- https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md
- https://github.com/actions/runner-images/issues/15397
- https://docs.flutter.dev/install/upgrade

## Stage 1 — minimum OS

- Updated `ios/Podfile`, all three project configuration deployment targets in
  `ios/Runner.xcodeproj/project.pbxproj`, `ios/Flutter/AppFrameworkInfo.plist`.
- `scripts/ios_deployment_target.rb` applies a floor of 15, preserving higher pod
  requirements. Replaces the previous unconditional assignment of 14.
- Verified Ruby syntax, Xcode project/framework plist syntax, configuration
  contracts and execution of the actual Ruby helper for nil/12/14/15/15.1/16/17.
- No `pod update` / dependency upgrade or lockfile deletion.

## Stage 2 — compiler and artifact gates

- CI selects Xcode27.2 explicitly. `scripts/verify_ios_build.py toolchain`
  fails before dependency installation if actual Xcode/SDK differs.
- Real local toolchain check passed: Xcode27.2 build27B52, SDK27.2.
- CI runs Python contracts and Flutter app tests before importing signing keys.
- Before TestFlight, `verify_ios_build.py ipa` inspects the exported top-level
  app plist for SDK27.2, minimum15.0, expected version and computed build number.
  It never edits or spoofs SDK metadata. Missing/incorrect metadata fails closed.
- CI verifies the archived app's signature using `codesign --verify --deep --strict`.
- Nine migration regression tests: configuration/floor, accepted toolchain,
  old compiler rejected, wrong SDK rejected, CI ordering, correct IPA accepted,
  wrong SDK/minimum/version/build rejected, missing top-level app rejected.
  Synthetic IPA fixtures test the gate, not real native runtime or signatures.

## Remaining external validation

Migration committed/pushed as `c7057ec2ef0bf8e37e1e76a1e04c040316b61a40`.
Actions [47493725888 / run92](https://github.com/aman-tiger/Amir-frequency/actions/runs/47493725888)
started automatically. Expected version/build: **1.0.1 (198)**.
Run92 result: actual toolchain gate passed on Xcode27.2 / SDK27.2. All17 Python
contracts passed. Flutter tests:181 passed /1 failed, stopped before importing
certificates or native compilation. Android build/internal draft upload passed.

Failure: `post_paywall_ui_test.dart` looked for exact `OutlinedButton` type for
Timer. Flutter3.35.2 returns `_OutlinedButtonWithIcon` from `OutlinedButton.icon`;
confirmed in the versioned Flutter source. This is a brittle test finder,
not evidence of a new compiler/plugin incompatibility.

Follow-up: added stable `player-timer` key; test still asserts the label,
opens the real timer sheet and checks900 seconds after choosing15 minutes.
Targeted regression passed locally; full suite re-run before another push.
No test skipped and no Flutter/dependency update performed.
Follow-up committed/pushed as `25c565e78e53603cf213e1f88e49ea93516c6770`.
[Actions run93 / 47494750898](https://github.com/aman-tiger/Amir-frequency/actions/runs/47494750898)
completed **successfully**, both iOS and Android:

- Actual CI toolchain: Xcode27.2 / SDK27.2.
- CI regressions:17 Python and182 Flutter app tests passed on Flutter3.35.2.
- Archive, fallback export and signature gate succeeded.
- Actual exported IPA gate: **1.0.1 (199)**, SDK27.2, minimum iOS15.0.
- TestFlight upload: **UPLOAD SUCCEEDED with no errors**.
- ITMS-90725 / ITMS-90068 absent from available upload logs.
- No unmasked private-key PEM marker detected in the retrieved iOS job logs.
  This does not revoke the earlier exposure or prove all secrets safe.
- Android build and Google Play internal draft upload succeeded.

Apple post-upload processing/email and device availability/QA remain unverified.
No Flutter/plugin upgrade was necessary to compile/upload this build.
**This did not establish startup compatibility.** The owner subsequently
reported a failure on opening199; the missing UIScene migration requires
Flutter3.44.4 and a native launch gate. Follow-up:
[startup incident and fix](ios-launch-fix-2026-12-05.md).

Local full pipeline passed: `python3 scripts/checks.py`, exit0:
182 Flutter app, 17 Python, 3 plugin, 4 Functions tests; full analyzer and
TypeScript clean. Ruby/plist/YAML syntax checks and real local toolchain check
passed independently. No dependency lock changes were required.

- Confirm Apple post-upload processing/email and TestFlight availability; the
  original warnings are absent from upload logs, not yet independently checked
  in a subsequent Apple processing report.
- Device QA on minimum supported iOS and newest iOS: launch, Qonversion
  purchase/trial/restore, access denied paths, background audio, interruptions,
  Bluetooth, saved state/locales and UI. New Xcode simulators do not by themselves
  cover iOS15 device support.
- Existing leaked App Store API key remains unrotated by owner's decision.
  Masking prevents new logging, not use of previously exposed credentials.

## Rollback policy

Keep baseline SHA and build197 available for comparison. If the candidate fails,
do not auto-publish or hide the failure. Diagnose the first failing stage and
revert only this migration's commits when authorized, without resetting user work.
Do not submit an old-SDK fallback after Apple's deadline.
