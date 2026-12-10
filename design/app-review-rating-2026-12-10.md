# App Review 5.6.3: rating request during onboarding

On December 10, 2026, App Review rejected iOS 1.0.1 (212) after a rating
request during onboarding on iPad Air 11-inch (M3).

## Cause and fix

The onboarding controller called the in-app review API one second after
entering the third screen. Removed that trigger and its timer; there is no
automatic rating request at launch, in onboarding, or on transition to the
paywall. The existing ATT permission flow, onboarding answers, paywall,
subscription code and explicit Settings → Rate Us action were not changed.

The regression test exercises the complete first-launch flow with a fake iOS
channel, allowing time for delayed calls at each step. On the old code it
failed on the third screen after seeing `isAvailable` and `requestReview`.
It expects only the ATT call, including after the paywall opens.

## Verified locally

`python3 scripts/checks.py`: 380 Flutter app tests, 34 Python tests,
3 Flutter plugin tests, and 4 Node tests passed. Flutter analysis and
Functions TypeScript checks passed. The Mac does not have an installed iOS
simulator runtime; no native or physical-device check was performed.

## Release verification

Before resubmitting, test a fresh install on iPad: wait at the third screen,
finish onboarding and confirm no rating sheet appears. Use a new build for
resubmission. A local source fix and widget tests do not update build 212 or
verify Apple's review outcome.
