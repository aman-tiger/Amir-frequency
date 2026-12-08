# Shortened onboarding and paywall layout — 2026-12-08

## Owner request

Remove the screens shown in IMG_1507–1509 (old steps 4, 6 and 8 of
the speaker-check branch). Fix paywall spacing and plan selection from
IMG_1510; test every supported locale. Local work only, no new release.

## Implemented

- Removed `explanation`, `safety` and `summary` from the active flow and
  removed their presentation widgets. The speaker-check branch now has five
  steps; the other branches have six because they retain sound selection.
- Progress uses the actual branch length. Duration is the final question:
  it requires an answer and its CTA opens the paywall directly after saving.
- Existing v2 drafts on removed screens resume at frequency or duration;
  validation still stops at an earlier unanswered/invalid question.
- ATT at launch and review on the third screen after one second are unchanged.
- Paywall cards put the plan label and selection indicator on the first row,
  then the full store-formatted price on its own full-width row. Annual
  monthly equivalent remains secondary. Whole-card selection is unchanged.
- The hero uses remaining height, eliminating the empty gap above checkout.
  Normal-text checkout stays pinned; the final benefit-to-card gap is tested
  at 8–20 logical pixels on full-height phones.
- Large text / low landscape uses one natural-height scroll view, not a
  340px nested scrolling intro that can hide the description.
- No changes to store products, prices, trial conditions, eligibility,
  Qonversion, product order/default, entitlements or playback.
  Water's in-feature safety notice remains.

## Automated checks

`python3 scripts/checks.py` passed:

- 380 Flutter app tests; analyzer clean.
- 34 Python contracts; 3 plugin tests.
- Functions TypeScript noEmit clean; 4 mocked Node tests.

Coverage includes:

- All 12 supported locales, both eligible/ineligible trial states.
- Checkout visibility at 320×568, 375×667, 390×844, 430×932 with safe areas.
- Device-like long KZT prices (`3 490,00 ₸`, `22 990,00 ₸`):
  full charge stays on one line at normal text size, verified with real font
  line metrics. This is fixture data, not a current store-price confirmation.
- 200% text, working weekly/yearly selection, landscape 844×390 and
  tablet 768×1024; description/cards/CTA/legal links remain reachable.
- All remaining onboarding questions across four branches, every locale
  at 200%; Back/required answers/draft migration and final navigation.

## Reproducible Flutter previews

`flutter test --no-pub tool/capture_onboarding_paywall_test.dart` writes
actual Flutter PNGs to `design/onboarding-paywall-2026-12-08/`: 12 locales
with and without a verified fixture trial, plus all five Russian
speaker-check onboarding screens. These use mocked store data, not StoreKit.
The headless renderer uses macOS Arial Unicode to measure real CJK glyphs
instead of missing-glyph blocks. This test face lacks the modern tenge sign:
some preview currency symbols appear as boxes. This is a preview-font
limitation, not proof of a device rendering defect; native system-font QA
remains required. The app's fonts were not changed.

## Limits

No native device/purchase QA, TestFlight build, push, store metadata changes,
release or deployment performed. Layout tests do not confirm Apple trial
configuration or eligibility on the owner's phone. Existing unrelated
working-tree changes were preserved.
