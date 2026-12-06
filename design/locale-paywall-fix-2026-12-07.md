# Trial catalog, automatic locale and navigation audit — 2026-12-07

## Status and scope

**DONE_WITH_CONCERNS:** source fixes and regressions pass; physical release
StoreKit/Sandbox verification and a separately authorized delivery remain.

Owner selected **“Исправить всё”** after the investigation: fix the paywall,
automatic locale and short tab labels, with tests for all supported locales.
This approval excludes publishing or another TestFlight build.
Support destination stays unchanged until the owner supplies another address.
Pre-existing iOS permission-sheet follow-up, configuration and migration notes
remain untouched.

After the local verification report, the owner separately requested **send to
TestFlight**. That authorizes a source push and the existing workflow's
TestFlight/Android-internal-draft delivery, not a public App Store release.
The source-only statements below describe the pre-publication checkpoint.

Previous release evidence: commit `4c477cc46e02517bbe39b504785c074c731cddf4`,
[Actions run102](https://github.com/aman-tiger/Amir-frequency/actions/runs/47651888598)
completed successfully, including native launch gate, exported IPA verification,
TestFlight upload and Android internal draft. Build number208 is
`106 + run_number102`; source version1.0.1. That gate tested native launch, not
real product availability or Sandbox purchases. Apple processing and physical
purchase QA were not established by that success.

## Root causes reproduced before the fix

### Paywall

`PaywallCatalog` accepted only `QProductType.subscription`. Qonversion uses
`QProductType.trial` for a subscription with a trial, and `intro` for an Android
subscription with a paid introductory offer. Rejecting one valid product
discarded the whole catalog and was incorrectly shown as a connection problem.

The old fixture also forced a trial-bearing product to type `Subscription` and
manually assigned numeric price/currency. It therefore missed the real contract.
Reproduction uses `QProduct.fromJson` with native-response-shaped JSON and valid
StoreKit price/currency/period. Under commit4c477cc it throws:

```text
documented SDK Trial product must be accepted as a subscription
Bad state: Store subscription metadata unavailable
```

This proves a deterministic client defect sufficient to produce the reported
screen. It does not mean the screenshot establishes the exact device's native
payload or rules out an additional store/network failure.

[SDK documentation](https://documentation.qonversion.io/docs/displaying-products)
and installed SDK11.12.1 `dto/product_type.dart` both establish the distinction.
Read-only Qonversion product inspection still returns existing weekly/monthly/
yearly IDs and store bindings. No remote product, price, eligibility or trial
setting was changed.

Fix: accept documented recurring subscription types, retain validation of full
store price/currency and weekly/yearly period. Equivalent 7-day weekly and
12-month annual periods are accepted without changing plans. Trial eligibility
remains a separate SDK check; type `Trial` alone does not promise a trial or
grant audio access.

Fixtures now decode real SDK JSON shapes on both StoreKit and Google Play
paths, without setting price/currency by hand. This is SDK-contract testing,
not live purchases.

Catalog failures have fixed, non-personal support codes:

| Code | Meaning |
| --- | --- |
| P01 | Required configured products are missing |
| P02 | Unsupported product type |
| P03 | Missing/mismatched subscription period |
| P04 | Missing/invalid store price or currency |
| P05 | Other catalog loading failure, including SDK/transport exceptions |

Error copy no longer blames the user's connection without evidence. All 12
locales have the new copy; Retry, Restore and Close remain usable.

### Automatic language

Storage ignored device languages and defaulted to `en_US` when there was no
saved choice. An actual Flutter dispatcher test reproduces:

```text
fresh Spanish device must not be forced into English
Expected: es_ES
Actual:   en_US
```

Fix precedence: validated saved in-app choice → valid legacy saved choice →
ordered device language preferences → English fallback. Auto-detection is not
persisted as a manual override. A manual choice still survives restart.
Country/IP/storefront does not select the UI language or change currency.
Spanish device language in Spain resolves to `es_ES`; an English-language phone
in Spain still uses English. Regional variants fall back to a translated
variant of the same language. Only Simplified Chinese is translated; an
explicit Traditional Chinese preference tries the next supported language.

There are **12 locale variants / 11 languages, not 15**:
en_US, es_ES, es_MX, pt_BR, fr_FR, de_DE, it_IT, tr_TR, ko_KR, zh_CN, ja_JP, ru_RU.
No additional languages were silently advertised or added.

### Navigation

The old tests checked layout exceptions, not whether a tab label wrapped.
Real-font audit at320px found two-line labels in:

- English: Favourites.
- Spanish (Spain and Mexico): Reproductor.
- Italian: Espulsione Acqua.
- Turkish: Su Çıkarma, Daha Fazla.
- Russian: Избранное, Очистка от воды.

Short navigation labels now have separate translation keys in all 12 locales.
Full page titles and tooltips remain descriptive. Russian tabs:
**Главная · Избран. · Плеер · Вода · Ещё**.
Navigation uses readable12px labels, not unlimited shrink-to-fit.
Regression tests inspect the actual MainShell's rendered line boxes at
320/375/390/430px, text100%/200%, with each label required to stay on one line.

## Support destination

`SupportScreen` opens `mailto:support@flyprox.com` in the user's mail app,
including the entered subject/message/reply email. It does not submit a ticket
to a backend or send mail automatically. The user must press Send in that app.
Tests assert the actual URI recipient; no test mail was sent. Inbox existence
and delivery have not been verified. Old unused translation values mentioning
another address are not the active destination.

## Verification

- Before fix: temporary audit had13 passing checks and two intentionally failing
  reproductions (SDK Trial catalog and fresh Spanish device).
- First targeted fix run:68 tests passed, including actual MainShell label
  measurements for all locales and widths.
- Re-ran the two original failing reproductions after the fix: **2 passed**.
- The first full run passed276 app tests but stopped on one new unnecessary
  import info; the import was removed instead of ignoring the analyzer result.
- Final `python3 scripts/checks.py` passed: **276 app tests, 34 Python tests,
  3 plugin tests, 4 Functions tests; analyzer and TypeScript clean**.
  Log:
  `/private/var/folders/n4/fwvw8mbx4554wtn5kn6dyg300000gn/T/opencode/amir-locale-paywall-full-checks-20261207.log`.
- Flutter previews in `design/locale-paywall-fix-2026-12-07/`:
  Russian Water with mini-player/tabs, Spanish trial paywall, Russian store-data
  error. Prices and eligibility are explicit fixtures; KZT in the Spanish
  preview demonstrates that UI language does not invent storefront currency.

Remaining: physical release/Sandbox check that both real store prices load,
eligible/ineligible trial behavior, purchase/cancel/pending/restore and native
locale behavior. No new push/build/upload or Qonversion write was performed.
These local changes do not repair the already-installed binary by themselves.
