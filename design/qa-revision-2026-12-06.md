# QA revision — 2026-12-06

> Historical release report. Owner decision on 2026-12-07 supersedes the
> all-audio-requires-Premium policy below: the first three catalog IDs
> (`velvet_night`, `peaceful_drift`, `amber_glow`) and Water are free.
> Only the remaining sounds require verified SDK Premium/trial.
> Current authority: `../AGENTS.md` and `AudioAccessPolicy`.

## Scope and delivery status

Owner approved the detailed QA plan and clarified: do not display “No Payment
Now”; keep Close visible now, including for review, with remote control for a
later change. The same policy applies to every user. No reviewer/date bypass.

Source changes only. No commit, push, native/cloud build, TestFlight upload,
Qonversion write/publish, product/price/trial change or Functions deploy was run.
Pre-existing changes in `.gitignore`, `AGENTS.md`, `PLAN.md`,
`design/ios-launch-fix-2026-12-05.md`, `ios/RunnerTests/RunnerTests.swift`,
`test/ios_migration_test.py`, SwiftPM files and `opencode.json` were preserved.
Documentation changes in AGENTS/PLAN below relate only to this revision.

### Publication authorization

After the local implementation report, the owner explicitly selected
**GitHub + TestFlight**, including the existing workflow's Android internal
draft upload. Public App Store release and Qonversion publication are not
included. The source-only status above describes the implementation checkpoint;
delivery evidence will be recorded separately. Pre-existing permission-sheet
follow-up changes in RunnerTests/Python contracts are not part of this QA
revision and must not be silently included.

## Fixes

- Browse is not playback permission. Closing the paywall goes straight to Home,
  without waiting for a network entitlement refresh. `/main` and MainShell no
  longer block browsing. Reopening a completed onboarding opens the library.
  All playback still requires verified, unexpired Qonversion `premium`.
- Tested actual Flutter paywall → actual MainShell → all five tabs. Library,
  Player, Favourites and Water playback attempts without access reopen the
  paywall without loading or playing native audio in the test adapter.
- Get 4.7.3 `addTranslations` replaces whole locale maps. Feature registration
  now uses `appendTranslations`; original navigation/Settings translations
  survive onboarding/paywall registration. Tests cover this sequence, not just
  isolated Settings rendering.
- The first prepared track gets its category queue without autoplay. A fresh
  Player also has catalog metadata for Next before its first Play. IDs and
  favourite identity are unchanged. Start duration is applied to the real
  timer; speaker-test duration is visibly selected.
- Eight screens per onboarding branch: goal → context/utility → experience →
  actual controls explainer → intended frequency → sound/speaker safety →
  duration → summary. Removed repeated context/session questions, the redundant
  primary-goal screen and all decorative waveform/no-audio screens from this
  flow. One primary goal. Back retains answers, upstream changes invalidate
  dependent sound, and validated drafts resume after restart.
- Added copy in all 12 supported locales. No fake assessment, medical result,
  reviews or processing delay. Existing ATT/review timing remains.
- Catalog labels distinguish a tone frequency from a binaural channel
  difference. Card height uses measured localized copy rather than a fixed
  height multiplier. App/native media sources share neutral translated titles.
  Updating an already loaded lock-screen title on locale change still needs
  separate native validation.

## Paywall implementation and remote Close

Current `PaywallScreen` uses the app-owned Flutter
`qonversion_paywall_screen.dart`, with Qonversion for product metadata,
eligibility, purchase, restore and entitlement. The old NoCodes adapter remains
available explicitly and the remote `final_screen` was not edited or published.

This is the plan's fallback, not migration to another purchase vendor.
The live [Update a screen API](https://documentation.qonversion.io/api-reference/screens/update-a-screen)
still accepts only a name and marks Screens as deprecated for existing
integrations. It cannot upload the new layout. The old Q9SgP3MO read still
reports `modified`; that is not proof of its exact published render.

- Preserve Weekly → Yearly, `weekly_premium`/`year_premium`, default
  `year_premium`. Do not add monthly or substitute example aliases.
- Full localized store price is most prominent. Yearly monthly-equivalent
  comes from the numeric store price/currency, not a hard-coded price.
- No “No Payment Now”. Trial CTA/period require SDK eligibility and trial
  metadata. Unknown/ineligible does not advertise free access.
- Cancel, pending, error, fallback success or a success without verified access
  do not unlock. A verified entitlement update can finish a pending flow.
- Restore and legal links remain. Store loading failure has Retry/Restore and
  a usable Close, even if a hard-paywall flag had been requested.

Remote source: Qonversion context `main_paywall`, configuration
`56211379-f41a-4be8-94ca-3b0985b3edc3` in project `cxm1PO8A`.
Read-only inspection found only `products` in its payload; the Close flag is
currently absent. **No remote value was changed.**

Future payload key: `"paywall_close_visible": true` (default) or `false`.
For the custom Flutter paywall it controls both X and route Back, not audio
authorization. Read before each presentation; do not change midway through a
transaction. An unfetched configuration cannot take effect offline; default
stays visible. Error UI always has an escape.
Legacy NoCodes keeps its separate honest capability fallback.
Real iOS edge-swipe/Android Back behavior must still be checked on devices.
Remote payload/mapping changes must preserve all existing fields and require
normal owner/server approval. No confirmation form was bypassed.

## Audio repair and rollback

`scripts/repair_audio.py` regenerated 15 affected WAVs from mathematical sine
signals, without downloading recordings or assuming rights to stock audio.
Neutral titles and stable IDs remain. Seven pure-tone presets now have
identical L/R signals at their displayed 528/432/285/174/639/396/741 Hz.
The other presets remain binaural: L=220 Hz, R=220 Hz + displayed difference.

Eight nonperiodic loops now complete integer cycles in both channels, without
duplicating the endpoint or fading to a silent gap at each repeat. Carrier,
channel difference, 44.1 kHz PCM16 stereo and original 0.6 peak ceiling remain.
The cosmic_connection/silk_comfort alias remains byte-identical. Six aliases
for the repaired pure tones were removed and their own assets added to
pubspec; the seventh was already independently bundled.

Command:

```sh
python3 scripts/repair_audio.py --apply \
  --backup-dir /private/var/folders/n4/fwvw8mbx4554wtn5kn6dyg300000gn/T/opencode/amir-frequency-audio-originals-20261206 \
  --report design/audio-repair-2026-12-06.json
```

All originals were copied to that private, mode-700 directory **before**
replacement. The JSON report contains before/after hashes, bytes and semantics.
Rollback: restore only these 15 WAVs from that backup, restore the associated
six aliases and six pubspec entries together, then run all checks. Do not reset
other worktree changes. The backup is not a permanent archive and was not
committed.

`test/audio_signal_test.py` checks real PCM for all 42 preset frequencies,
L/R semantics, clipping, DC offset and nonzero RMS; repaired files additionally
have deterministic hashes and periodic seam/slope checks. This does not prove
subjective pleasantness, medical benefit, native gaplessness or safe volume on
every device. Water MP3 was not replaced. New ambient/nature recordings were
not added.

Current declared bundled audio: 34 files, 16,297,064 uncompressed bytes.
Longer exact-cycle loops and independent pure-tone assets increase the bundle.
Previous 48% asset-saving estimates no longer describe this source revision.
This is not an IPA/download-size measurement.

## Verification and visual evidence

- Initial targeted group: 139 app tests passed.
- Expanded targeted browse/paywall/asset group: 34 passed.
- Three real-signal Python tests passed.
- The first full run found clipped long frequency labels; fixed using measured
  text height. A subsequent run passed 218 app tests but correctly failed the
  analyzer on four new brace-style infos; those were fixed, not waived.
- Final `python3 scripts/checks.py` passed: **226 app tests, 34 Python tests,
  3 plugin tests, 4 Functions tests; analyzer and TypeScript clean**.
  Local log:
  `/private/var/folders/n4/fwvw8mbx4554wtn5kn6dyg300000gn/T/opencode/amir-frequency-checks-20261206.log`.
- `flutter test --no-pub tool/capture_funnel_revision_test.dart` passed; actual
  Flutter PNGs are in `design/qa-revision-2026-12-06/`. **Prices, eligibility and
  access in these captures are explicit fixtures, not live StoreKit evidence.**

Still required before release: real Sandbox purchase/trial/restore/cancel/
pending/expiry/revocation, fresh and returning offline launch, native X/Back/
swipe, all playback entry points and interruptions, old iOS compatibility,
real listening/loop transitions, device locales, actual StoreKit prices/offers,
and measured signed IPA/download size. No claim that TestFlight 207 contains
this revision or that Apple processing/device QA has passed.
