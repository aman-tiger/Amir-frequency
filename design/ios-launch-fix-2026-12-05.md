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
- Native unsigned device build exited1 before compilation: CocoaPods download
  of BoringSSL-GRPC failed (`git clone` of google/boringssl, curl56 timeout /
  early EOF). This is a dependency transport failure, not evidence that native
  source compiles or that UIScene migration failed. No dependency version changed
  to work around the network failure.
- Native launch test not executed locally: runtime absent.

## Candidate delivery

- Commit `be5fd9ef0ff9b27952034bf9df5847ebcd904212` pushed to `taha-new-master`.
- CI run94: https://github.com/aman-tiger/Amir-frequency/actions/runs/47507143274
  iOS failed at simulator creation, before compilation/signing/upload.
  Build200 was NOT delivered to TestFlight.
- Root cause in new gate: `simctl list devicetypes` lists oldest devices last;
  selecting the last iPhone chose iPhone6sPlus (maximum iOS15) for iOS27.2.
  Selection now checks device min/max runtime bounds and chooses a compatible
  iPhone independently of list ordering. Regression test covers both orders and
  rejects an old-only list. Python suite now25 passed.
- Local network retry uses `http.version=HTTP/1.1` only in the build subprocess
  environment, with a20-minute outer timeout. No global Git config, TLS bypass,
  SSH/remote rewrite, cache deletion or dependency changes.
  Result pending; HTTP/2 being the underlying cause is not established.
- Research: Atlassian explains curl56/early EOF as an incomplete receive caused
  by interrupted transport; firewall/VPN/proxy are possible, not proven here:
  https://confluence.atlassian.com/stashkb/git-clone-fails-error-rpc-failed-result-56-http-code-200-693897332.html
  Git documents `http.version` and process-scoped configuration:
  https://git-scm.com/docs/git-config
- Run95 https://github.com/aman-tiger/Amir-frequency/actions/runs/47508220109
  also stopped before native build/upload: version bounds admitted iPhoneDuo
  but simulator creation returned `Incompatible device`. Build201 not delivered.
  Follow-up uses runtime supportedDeviceTypes when available, prefers a
  conventional iPhone17Pro/16Pro/15Pro, and tries the next candidate only on an
  explicit incompatibility response. Other simctl errors and exhaustion fail
  closed. Python suite27 passed, including runtime profile filtering, fallback,
  exhaustion and service-error propagation. No launch gate removed or skipped.
- Run96 https://github.com/aman-tiger/Amir-frequency/actions/runs/47509037323:
  simulator creation succeeded (Duo), but boot output reported data migration
  failure; the script did not catch that text. Pods installed in709s, then the
  complete Flutter simulator build hit its1200s cap before XCUITest. No IPA/
  TestFlight delivery. Android internal draft succeeded.
- Follow-up excludes nonstandard phone profiles (numeric iPhone models only),
  checks boot migration failure even when simctl exits0, prepares Flutter/Pods
  with `--config-only`, then compiles and tests once through xcodebuild.
  Simulator boots after Pods to avoid competing during dependency preparation.
  Xcode test cap40min, CI step cap75min; UI startup deadline stays120s.
  Python suite29 passed. This fixes infrastructure, not evidence of app launch.
- Local HTTP/1.1 retry exceeded20min still in `pod install`; no successful
  local native compilation. HTTP/1.1 is not a confirmed fix for this network.
- Run97 https://github.com/aman-tiger/Amir-frequency/actions/runs/47511594327:
  reached actual xcodebuild compilation; no compiler diagnostic errors in
  retrieved launch section, but timed out after2400s while compiling gRPC-Core.
  Logs prove both x86_64 and arm64 were compiled. UI test never started and
  build203 was not uploaded. Android internal draft succeeded.
- Follow-up scopes simulator compilation to arm64/ONLY_ACTIVE_ARCH, disables
  index-store work and caps Xcode parallel jobs at2. Allows90min for the first
  cold native build/test (step115min including Pods/boot). Production archive
  architecture/signing unchanged. Python29 tests pass; actual native execution
  remains required and must not be inferred from these static contracts.
- Run98 https://github.com/aman-tiger/Amir-frequency/actions/runs/47519524727:
  no matching device type after strict numeric-name filtering; no compilation,
  UI execution or TestFlight upload. Build204 not delivered.
- Follow-up restores all iPhone profile names as candidates but ranks ordinary
  numeric phones first, uses installed supported profiles/version bounds and
  actual creation results. Prefers runtime27.2 and tries other available27+
  runtimes when a runtime has no usable phone; never falls back to pre27 or skip.
  Prints only public simulator metadata to diagnose runner image differences.
  Python30 tests passed, including runtime-pair fallback/exhaustion.
- Run99 https://github.com/aman-tiger/Amir-frequency/actions/runs/47522106684:
  iPhone17Pro/iOS27.2 selected, native compilation completed and XCUITest ran.
  Process remained foreground but the expected onboarding title did not appear
  within120s. Test failed143s after start; no build205/TestFlight upload.
  Compressed run-log download succeeded after raw log downloads timed out.
  xcresult artifact15935400270 is~97MB; manual artifact retrieval timed out900s,
  streaming `gh run download` is still pending. No screenshot diagnosis yet.
- Code inspection found a definite bootstrap blocking hazard: before runApp,
  main awaited NotificationService.init(), which awaits FCM registration and
  Firestore profile writes without an overall deadline. A denied notification
  prompt was observed in the UI test; this is consistent with waiting inside
  startup but not a stack-level confirmation of the exact pending await.
- Follow-up moves notification initialization/cold-message lookup after the first
  Flutter frame, keeps all notifications/cold-message calls and catches optional
  initialization failures without logging IDs/tokens/payloads. No subscription,
  entitlement, pricing, ATT or audio-policy changes. Native assertion unchanged.
- Full local pipeline after bootstrap change:182 app/31 Python/3 plugin/
  4 Functions tests passed; analyzer/TypeScript clean. This is a new candidate,
  not proof that the reported device failure or native test is fixed.
- Run100 https://github.com/aman-tiger/Amir-frequency/actions/runs/47531103988
  (`a0849f8`): native build and cold launch reached the real onboarding in~37s;
  title assertion passed and attachment `Real onboarding after cold launch`
  was saved. This confirms removal of the observed splash-blocking path in
  this simulator run, not physical release QA.
  Next assertion failed after Home press: Runner was not observed in background
  or suspended state within10s. Actual state was not recorded by that assertion.
  Build206 was NOT sent to TestFlight. Android internal draft succeeded.
- Follow-up UI automation launches Settings to force a real app-to-app
  background transition rather than relying on a Home press potentially consumed
  by a permission sheet. Still requires Settings foreground AND Runner background/
  suspended, then real onboarding after return/relaunch. Adds transition
  screenshot and actual Runner state to failure diagnostics. No production code
  changed in this follow-up; whether the prior Home failure is app/automation
  remains unproven. Swift typecheck and Python31 tests passed.
- Run99 xcresult retrieved successfully via streaming CLI. Exported hierarchy
  shows native `LaunchImage` only; app stdout shows Qonversion initialized and
  notification permission denied before UI stalls. FirebaseSessions also reports
  SecItemCopyMatching(-34018) in the unsigned simulator. No matching native crash
  is established from these SDK warnings. Run100 artifact15939706816 retrieval
  pending for independent screenshot/lifecycle inspection.

## Still required

1. Successful native compile and CI simulator UI test; diagnose any failure,
   never bypass the new gate to upload.
2. Check actual new IPA and upload, Apple processing and tester availability.
3. Physical release launch and subscription/audio/lifecycle device QA.
   Simulator Debug launch is not proof of release or minimum iOS15 compatibility.
4. Earlier key exposure remains unresolved by owner's decision; no rotation,
   credential extraction, production Functions deployment or store release.

The audio-label/loop defects in PLAN.md are unchanged.
