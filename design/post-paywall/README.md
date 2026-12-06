# Post-paywall implementation

> Access policy updated by the owner on 2026-12-07: the first three catalog
> sounds and Water are free; all other sounds require SDK Premium/trial.
> Historical implementation notes do not override `../../AGENTS.md`.

Local source changes, not a release. Full implementation report and device
limitations: [`POST_PAYWALL_PLAN.md §10`](../../POST_PAYWALL_PLAN.md).

## Screenshots

These are the actual Flutter widgets with fake purchase/audio/storage adapters,
not AI-generated images. Normal captures use 390×844; large-text captures use
320×568 and 200% content text. Screens scroll where controls do not fit.

| Screen | Normal | Large text |
| --- | --- | --- |
| Home | [PNG](tab-0-scale-1.png) | [PNG](tab-0-scale-2.png) |
| Favourites | [PNG](tab-1-scale-1.png) | [PNG](tab-1-scale-2.png) |
| Player | [PNG](tab-2-scale-1.png) | [PNG](tab-2-scale-2.png) |
| Water | [PNG](tab-3-scale-1.png) | [PNG](tab-3-scale-2.png) |
| Settings | [PNG](tab-4-scale-1.png) | [PNG](tab-4-scale-2.png) |

Generate them without production services:

```sh
flutter test --no-pub tool/capture_studio_test.dart
```

## Shared verification

```sh
python3 scripts/checks.py
```

Final completed pipeline (`python3 scripts/checks.py`, exit 0):

- Flutter app suite: **182 passed**, including the other agent's tests.
- Full Flutter analyzer: **No issues found**.
- Python financial/runner contracts: **6 passed**.
- Standalone source_base plugin: **3 passed**.
- Functions TypeScript: **noEmit passed**.
- Functions mocked security tests: **4 passed**.
- Screenshot generator: **1 passed**, 10 PNGs.

The pipeline does not run real purchases, native device audio, deployments or
uploads. Native decoding/interruptions/lock-screen playback remain unverified.
Any later test result supersedes these counts; do not treat counts as a live
production status.

## Asset audit and size

[`audio-audit.json`](audio-audit.json) records source assets and byte-identical
groups. Reproduce using:

```sh
python3 scripts/audit_audio.py --output design/post-paywall/audio-audit.json
```

Source originals are preserved. Explicit bundle entries and verified aliases
reduce declared uncompressed assets from 18,531,435 to 9,593,600 bytes. This is not
an IPA/App Store download measurement. No audio re-encoding was performed.

## Operational limitations

- Local Firebase plist/signing setup and an iOS/Android device are still needed.
- Google Fonts in the separate global/onboarding theme were not changed.
- Backend notification safeguards are source-only until an explicitly authorized
  deploy. Live deployment was neither inspected nor changed.
- Original catalog frequency semantics/duplicate content and sound quality still
  need an actual audio review. No medical effects are claimed by the new UI.
- SharedPreferences tombstones protect this client's deletions; this is not a
  server-side conflict-free synchronization protocol across arbitrary devices.
- Five SDK-pinned lock entries retain the original CI Flutter 3.35.2 versions.
  Tests use installed Flutter 3.44.4's existing package context; a local pub get
  will recalculate those SDK-only entries. New runtime dependencies were limited
  to Flutter localization/intl and promoting existing package_info_plus to direct.
