# Qonversion design candidate — 2026-12-04

> This is a historical candidate, not the current Flutter paywall source.
> Owner decision 2026-12-07: three catalog sounds and Water are free; Premium
> unlocks the rest. Store prices, products and trial eligibility are unchanged.
> Show a trial badge only with verified SDK eligibility and actual duration.

Local review artifacts only. No remote changes, copy, publish, product writes or deployment were performed.

- Actual account project: **Hum razz**, UID `cxm1PO8A`.
- Actual screen: `Q9SgP3MO`, context `final_screen`, status **modified**. The screen ID was incorrectly described as a project UID in the earlier handover.
- Entitlement: `premium`, linked to `weekly_premium`, `monthly_premium`, `year_premium`.
- Visible order: weekly, yearly. Initial selection: `year_premium`. Monthly remains in the SDK product catalog and has not been added to the visible cards.
- Store prices, actual trial duration and eligibility were **not** returned by these MCP reads. The existing screen says “3 days free”; that inherited string is not proof of eligibility or the current store offer. Previews use `{Store price}` deliberately.

## Files

- `baseline.json`: read-only snapshot of the retrieved editor/render state, without project credentials. Because its status is modified, it is not evidence of the exact currently served published version.
- `draft.json`: offline editor/render design reference. **Do not submit it to `update_screen`: the documented API only updates the name.**
- `preview.html`: offline HTML preview. Its native loading mask is disabled and price bindings show explicit placeholders. These preview-only changes are not in `draft.json`.
- `paywall-en-US.png`, `paywall-ru-RU.png`, `paywall-de-DE.png`: screenshots of that preview.
- `layout-checks.json`: 24 browser measurements, 12 locales at 100% and 200% text at 320 px width. This is browser layout QA, not native purchasing QA.

## Design changes

Dark background `#101216`, mint accent `#72DCC6`, readable headers and legal links, three verified categories of gated audio functionality, wrapping product cards and visible selected state. Removed unsupported therapy/wellness outcomes and the unconditional “No Payment Now” claim. Favorites and timers are not advertised as paid benefits.

All product definitions, store IDs, price bindings, visible order, default selection and existing trial text are preserved. One action defect is corrected in the candidate: the trial badge and its label used `annual`, which is absent from the actual product list; they now select the already displayed `year_premium`. The Python contract tests explicitly allow only this correction.

## Remaining release checks

1. Read the currently published screen or compare the draft with the actual device screen; retain the owner's existing unpublished edits.
2. Read actual StoreKit/Play product metadata and eligibility. Replace the inherited static trial badge and generic disclosure with eligible-product-specific trial/renewal terms and CTA; do not invent template fields unsupported by this SDK/builder. No pricing changes are authorized.
3. Transfer the design through the dashboard editor on an isolated copy. The documented `update_screen` schema only changes `name`; it is not a layout import API. See `mcp-troubleshooting.md` for the failed copy-confirmation attempts. No remote change was applied.
4. Test native iOS/Android rendering, sandbox purchase/trial/restore, canceled and pending transactions, offline cold launch and lock-screen playback after entitlement expiry/revocation.
5. Only then obtain separate approval for publishing/push/deploy, as required by the owner's AGENTS.md and PLAN.md.

## Remote Close capability

The app now targets SDK 11.12.1 and uses official `loadScreen` preloading. Its presentation API still has no documented option to disable native Close, Back and swipe consistently. The app retains Close. `PaywallPresentationPolicy` parses the proposed `paywall_close_visible` boolean with default true, but its effective value remains true while `nativeDismissControlSupported` is false. A remote false therefore cannot silently hide Close in the current implementation.

The SDK reads the existing `main_paywall` configuration; its current payload does not define this flag. That configuration also contains example product aliases unrelated to the real product IDs; it is not used to build or substitute products. No configuration payload was changed.

A future implementation must verify native dismissal support and the builder's close action together, then enable the capability only after native tests. This part of the full plan is **not complete**, and no “remote false disables native dismissal” test is claimed.

## Reproduction

```sh
python3 tool/build_paywall_draft.py
python3 -m unittest discover -s test -p '*_test.py'
# Local installed Playwright/Chromium paths can be overridden with env vars:
bun tool/check_paywall_preview.mjs
flutter test --no-pub tool/capture_ui_test.dart
```

`PLAYWRIGHT_MODULE` and `CHROMIUM_PATH` override local browser paths. Browser QA blocks external network requests. The capture helper loads a local system font when available, and the bundled MaterialIcons font. No real purchases are initiated by any of these checks.
