# TestFlight delivery — 2026-12-04

- Owner explicitly authorized push to `taha-new-master` for TestFlight QA.
- Pushed successfully: `38f71d8..a5f1727`.
- Source commits: `f418600` (onboarding/access), `07d7286` (post-paywall),
  `a5f1727` (documentation).
- Actions run: [47381458129](https://github.com/aman-tiger/Amir-frequency/actions/runs/47381458129).
- Workflow run number: **90**; build **196** (`106 + 90`), confirmed in logs.
- Trigger: push; no manual dispatch needed.
- Attempt 1: cancelled before any steps; GitHub macOS ARM64 capacity shortage.
- Attempt 2: archive built successfully; initial Flutter export reported a
  missing provisioning profile, but the existing fallback `xcodebuild
  -exportArchive` succeeded. IPA: 61,182,664 bytes, not App Store download size.
- TestFlight upload FAILED: Apple errors 90062 / 90186, approved version 1.0.0
  is closed to new builds. Build 196 was not delivered to TestFlight.
- Android build and upload to Google Play internal draft succeeded.
- Git initially received 403 because an environment token selected another
  account. Push succeeded using existing `aman-tiger` CLI authentication,
  excluding `GITHUB_TOKEN`/`GH_TOKEN` from that command. No token values read.
- Local unrelated `.gitignore`, `opencode.json` and SwiftPM files not committed.
- Functions were not deployed. Qonversion screen was not published.
- Known 7 frequency-label mismatches and 8 possible loop discontinuities remain;
  see `PLAN.md`. This is a QA candidate, not a public release.

## Follow-up authorized by owner

- Version changed to 1.0.1; workflow keeps its increasing build number formula.
- Decoded API key was exposed by the old workflow's input/environment logging.
  Do not retrieve raw logs without secret redaction or copy private key contents.
- Owner declined credential rotation for now. No credentials changed/revoked;
  the exposed key remains a security risk. Masking future logs does not undo it.
- Preparation step now masks complete multiline PEM and its individual lines
  before writing to GITHUB_ENV. Added synthetic regression tests in
  `test/ci_key_masking_test.py`; no real secrets used.
- Owner explicitly authorized another build/push for these fixes.
- Push succeeded: `a5f1727..9cd894e`.
- New run: [47486831405 / №91](https://github.com/aman-tiger/Amir-frequency/actions/runs/47486831405),
  SHA `9cd894ee6429b7355d94ff1467998bad812665ba`.
  Version/build: **1.0.1 (197)**. iOS build/export and TestFlight upload succeeded.
  Apple sent SDK26.5/minimum14.0 future-requirement warnings. Processing/device
  availability not independently verified. Android failed at Build Android AAB.
  Follow-up migration: `ios-sdk-migration-2026-12-05.md`.
- Pre-push validation after masking correction: `python3 scripts/checks.py`
  exit 0; 182 Flutter app tests, 8 Python (including 2 masking regressions),
  3 plugin and 4 Functions tests; analyzer and TypeScript clean.
  Workflow YAML parsed successfully; `git diff --check` clean.
