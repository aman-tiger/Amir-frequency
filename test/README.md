# Shared Flutter test suite

## Размер пейволла — после build210

`qonversion_paywall_test.dart` проверяет координаты всех checkout-контролов
без scroll:320×568,375×667,390×844,430×932, safe areas, 12 локалей и оба
trial eligibility состояния. На полноразмерных телефонах верх также не
прокручивается. Используется реальный SF/Roboto вместо Ahem.
При крупном тексте остаётся доступная прокрутка. Карточка gentle_meadow из
сохранённого onboarding выбора не должна возвращаться.

Превью: `flutter test --no-pub tool/capture_paywall_fit_test.dart`.
Подробности: `design/paywall-fit-2026-12-07.md`.

## Бесплатный тариф и пейволл — 2026-12-07

`free_audio_access_test.dart` проверяет точный список бесплатных ID (первые
три звука общего каталога), блокировку остальных вопреки старым `isFree`,
нативную очередь и Next/Previous, retry, Water 15/30/60, паузу, таймер и
отзыв Premium во время загрузки/воспроизведения. Бесплатный доступ не
зависит от SDK/сети/локального `has_purchased`.

`browse_access_test.dart` проверяет Close без автозапуска, бесплатное
воспроизведение через каталог/избранное/Player/Water.
`qonversion_paywall_test.dart` проверяет фото, четыре пункта по референсу
в 12 локалях, плашку реального trial и условный No Payment Now только для
годового тарифа с подтверждённым trial. Это не проверка оффера в App Store.

All app tests, including onboarding/paywall and post-paywall tests, belong in
this directory. Run them together from the repository root:

```sh
flutter test --no-pub
```

For **all repository checks** (the same Flutter suite plus analyzer, the
standalone plugin, Python contracts, Functions TypeScript and safe mocked Node
tests), use one command:

```sh
python3 scripts/checks.py
```

First-time prerequisites: `flutter pub get` at the app root and dependencies
installed in `functions/`. The runner bootstraps the standalone plugin offline
if its package context is missing. It never builds/uploads/deploys the app.

Files are split by behavior, not by agent. No second runner or separate test
project is needed. Do not overwrite another agent's tests to add a new area.

Post-paywall tests currently include:

- `catalog_assets_test.dart`: catalog identity, WAV/PCM asset structure, model
  persistence round trip. Does not verify the audible frequencies or decoding.
- `home_screen_test.dart`: category selection, exact selected track identity,
  locale changes, access presentation and compact large-text layouts for the
  12 supported locales. Does not verify translation quality or native audio.
- `playback_critical_test.dart`: P0/P1 races, Stop/revocation/disposal during
  loading, retry, single-flight init, listening-time timers, Water cancellation
  and volume safety. Uses a fake native player, not a real decoder.
- `storage_critical_test.dart`: P0/P1 exact IDs, malformed legacy backups,
  deletion tombstones, late cloud responses, local-first durability and serialized
  snapshots. Uses mock preferences and injected cloud adapters.
- `post_paywall_ui_test.dart`: P2 controls, language selection/persistence,
  restore deduplication, legal-link/mail failures, Undo and 60 compact 200%-text
  screen/locale combinations.
- `native_contract_test.dart`: static Android permissions and iOS audio/locale
  declarations. These are not device tests.
- `checks_runner_test.py`: failed commands cannot silently become successful;
  the shared pipeline includes all check types and no deployment.

The Functions tests are in `functions/test/` because they are Node, not Flutter.
The shared command runs them too. They execute the exported handlers with mocked
Firebase modules: no network, real push tokens or production writes.

Tests must use in-memory/fake adapters for purchases, remote configuration,
Firebase and audio. Never initiate real payments or production writes.
Keep platform/device checks separate and report them explicitly; passing the
Flutter suite does not prove Bluetooth, interruptions or lock-screen playback.

## QA revision — 2026-12-06

- `browse_access_test.dart`: actual Flutter paywall → actual MainShell,
  all five tabs without access, and gated library/player/favourites/Water taps.
- `qonversion_paywall_test.dart`: existing product order/default, full price
  and monthly equivalent, eligibility, Close/Back flag, purchase statuses,
  restore, duplicate purchase prevention, optional analytics failure, 12 locales
  at 200% text. Uses fixture products, not live store evidence.
- `access_test.dart`: SDK-adapter catalog/eligibility/Remote Config/purchase
  handling as well as existing authoritative entitlement checks.
- `onboarding_flow_test.dart` and `widget_test.dart`: eight distinct screens per
  branch, validated resume, dependent answers, no decorative wave-only steps.
- `post_paywall_ui_test.dart`: feature registration cannot erase base translations.
- `playback_critical_test.dart`: first prepared queue/Next without autoplay.
- `audio_signal_test.py`: actual 42 WAV frequencies and channel semantics,
  clipping/DC/RMS, deterministic repaired PCM and periodic seam/slope checks.

Full local runner: 226 app + 34 Python + 3 plugin + 4 Functions tests; analyzer
and TypeScript clean. Screenshots:
`flutter test --no-pub tool/capture_funnel_revision_test.dart`.
See `design/qa-revision-2026-12-06.md` for release/device limits and audio backup.

## Trial/locale regression — 2026-12-07

- `paywall_catalog_contract_test.dart` decodes native-shaped StoreKit/Google
  Play JSON with the installed SDK. Trial/Intro are recurring subscriptions;
  eligibility is separate. Missing prices, invalid periods and one-time products
  remain rejected. `support/paywall_products.dart` no longer forces a trial to
  Subscription or manually assigns numeric price/currency.
- `locale_navigation_test.dart` verifies the 12 locale variants / 11 languages,
  first-launch device matching, saved-choice precedence and actual MainShell
  tab labels staying on one line at 320–430px / 100–200% text with real fonts.
- `qonversion_paywall_test.dart` additionally covers localized store-data errors
  and successful Retry across all 12 locales at compact/large text sizes, plus
  Spanish device → Spanish paywall without changing storefront currency.
- Support URI tests assert `mailto:support@flyprox.com`; no real message is sent.

These improve the SDK/locale contract coverage that missed build208's Trial
rejection. They still do not replace a physical StoreKit/Sandbox product fetch,
purchase or mail delivery check. See `design/locale-paywall-fix-2026-12-07.md`.

## Native iOS startup gate (separate from the mocked suite)

`python3 scripts/ios_launch_test.py` requires Xcode27.2, Flutter3.44.4,
CocoaPods dependencies/Firebase config, and an installed iOS27+ simulator runtime.
It creates an isolated simulator and runs `ios/RunnerTests/RunnerTests.swift`
as an XCUITest: real onboarding appears, background/return and process relaunch.
No SDK or entitlement mocks; no purchases or audio are initiated. The native
app may contact its normal SDK backends. CI runs this before signing/upload
and retains xcresult with a screenshot. A missing runtime fails rather than
skipping. Simulator Debug success still does not prove physical release launch,
purchase behavior, notification delivery or iOS15 support.

The broader regression matrix and pending checks are in
[`POST_PAYWALL_PLAN.md`](../POST_PAYWALL_PLAN.md); onboarding/paywall requirements
are in [`PLAN.md`](../PLAN.md).
