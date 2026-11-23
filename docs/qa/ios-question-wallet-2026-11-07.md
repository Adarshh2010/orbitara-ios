# Question wallet and intentional pack selection — 7 November 2026

## Reference and native change

Reviewed Android's active Profile Questions row, Ask balance control,
`PremiumOverlayDialogs.kt`, `BuyCreditsScreen.kt` and `BillingManager.purchaseCredits`.
The Questions entry opens the credits/wallet screen, and selecting a pack is separate from
starting checkout. Pro readers may buy packs too; only the Pro cross-sell is hidden for them.
The recent admin-dashboard Questions history commit is not a reader-app history feature and
was not ported as one.

Profile's Questions row and Ask's balance now open the native question store. The store's
balance section separates server-confirmed total availability, today's Pro allowance and
bought/earned questions. It explains daily-first spending, the daily reset and nonexpiring
wallet questions. The existing backend `accountState` supplies `dailyQuestionsCap`, nullable
`dailyQuestionsRemaining`, wallet `questions` and total `questionsAvailable`. No client quota
or grant is calculated from marketing text.

`AccountState` retains those daily fields with its existing account boundary. Missing/null
values stay unknown; absent wallet fields no longer become invented zeroes. Booleans,
fractional/nonfinite values and nonnumeric strings cannot become question counts. A daily
remainder above the supplied cap is unconfirmed. The native wallet labels unavailable Pro
allowances explicitly, including the interval when the store entitlement arrives before the
backend allowance. Administrator previews do not mix real daily counters into synthetic
balances.

Pack rows now select a quantity and show its exact store price. Only the separate native buy
button opens checkout; it names that quantity and price. Large text stacks each pack's price
under its description, and VoiceOver exposes selected state. Missing prices disable checkout.
The old Pro prohibition has been removed from the UI and service, matching the backend's
daily-then-wallet spending and Android's current flow. The pre-checkout recovery, account
proof and verified-delivery checks from the preceding pass still apply to Pro purchases.

Found two remaining stale 15-question claims in Profile membership and the Today offer.
All native Pro allowance marketing now uses `ProBenefits.questionAllowance`, currently “Up
to 10 questions a day.” Source inspection confirmed the native value, Android's
`PREMIUM_FAIR_USE_DAILY_QUESTIONS` and the backend's `PRO_DAILY_QUESTION_CAP` all equal 10.
Live allowances still come from the server. No trial or new offer/configuration was added.

## Verification

- `bash scripts/check-account-access.sh` passed the production account model, extended with
  daily/wallet separation, exhausted Pro plus usable wallet questions, null/missing counts,
  legacy credits, malformed count types, negative clamping and immediate account isolation.
  Log: `/tmp/orbitara-wallet-account-checks.log`.
- `bash scripts/check-admin-preview.sh` passed presentation/account boundaries, including
  daily-counter exclusion from synthetic preview balances.
  Log: `/tmp/orbitara-wallet-preview-checks.log`.
- `bash scripts/check-question-checkout.sh` passed recovery/delivery regression fixtures.
  Log: `/tmp/orbitara-wallet-checkout-checks.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0):
  `/tmp/orbitara-question-wallet-sdk-build.log`. The wallet/selection view, Profile and Ask
  entry points, account fields and Pro checkout adapter all compiled. Source search found
  no remaining native 15-question claim.
- No new tests mirror row selection or text styling; those reversible native changes need
  the manual interaction checks below.

## Remaining manual acceptance

Open Questions from Profile and Ask. Verify totals/daily/wallet rows for a free account, Pro
with allowance remaining, Pro with daily questions exhausted and a nonzero wallet, and an
unavailable daily counter. Check bought/earned questions carry through midnight while Pro
allowance resets. Tap pack rows: they must only change selection. Verify the explicit buy
button's quantity/price against the system purchase sheet, cancellation, pending recovery
and Pro delivery with dedicated store-test accounts. Check VoiceOver and maximum text size.

This pass did not launch/control an emulator or call real account/store/cloud services.
The existing transaction-attribution limits in the preceding checkout report remain;
compilation/model checks do not establish actual StoreKit delivery or native sheet behavior.
No acceptance checkbox is ticked by these isolated checks.
