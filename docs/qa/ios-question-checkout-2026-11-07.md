# Question-pack checkout recovery — 7 November 2026

## Gap and behavior

The old native question-pack path saved its pending receipt only after RevenueCat's purchase
callback succeeded. A process exit after payment but before that write, or an ambiguous
store/network failure, left no durable hold and could offer another checkout. The subscription
error path also told readers they had not been charged for every error. RevenueCat explicitly
documents that a store-problem error can leave the charge outcome uncertain; its pending
error must also be handled as an unresolved transaction. See its primary
[error guidance](https://www.revenuecat.com/docs/test-and-launch/errors) and
[purchase API guidance](https://www.revenuecat.com/docs/getting-started/making-purchases).

`QuestionCheckout` now coordinates the actual production checkout. Before opening StoreKit it
reads account recovery, refreshes the server balance and the selected product's current
RevenueCat transaction history, then writes an owned pending record atomically. A failed
write prevents the store call. The record includes an attempt UUID, product, starting balance
and previously known transaction IDs; no credential, receipt/JWS, email or chart is stored.

Unknown errors and interrupted callers retain the hold across restart. A second checkout is
refused until it is resolved. Confirmed cancellation or a definitive purchase-disabled/
product-unavailable rejection clears the hold only if the cleared state is durably written.
Those two SDK errors have friendly retry guidance; other errors remain conservative. A late
callback cannot clear a newer attempt or a different account's receipt. Session leases cover
SDK binding, preflight, store completion and reconciliation, including A/B/A identity changes.

New records require both a new verified non-subscription transaction for this exact product
and the expected server balance increase before clearing. Unrelated wallet growth alone is
insufficient. The installed SDK's `CustomerInfo.nonSubscriptions` includes consumables; the
adapter uses `customerInfo(fetchPolicy: .fetchCurrent)` and filters exact product IDs. The
backend's existing authenticated `/sync-purchases` remains the grant authority. No local
question count or entitlement is granted by this coordinator.

Recovery metadata uses a protected atomic file per hashed account name. Empty records have
an explicit ready phase, preventing legacy preferences from being imported again after
completion. Valid legacy records are migrated before use; these were written only after a
successful old store callback, so their original balance-based completion policy is retained.
Malformed, oversized, mismatched or future-schema records stay preserved and block another
purchase. An unreadable recovery record is never silently treated as an empty cart.

## Native presentation and copy

- The question store distinguishes reading previous recovery, an unreadable record and an
  unresolved checkout. It offers checking/support instead of asserting payment succeeded.
- A pending marker no longer counts as a verified paywall conversion. Actual store-completion
  events and confirmed delivery retain their existing telemetry paths.
- The subscription error message asks the reader to check Settings/Restore instead of making
  an unsupported no-charge promise. The Pro benefit now says “Up to 10 questions a day,”
  matching Android's current fair-use cap and the existing server cap.
- No trial copy, trial logic, new offer, product price, store/dashboard or domain configuration
  was added or changed.

## Evidence

- `bash scripts/check-question-checkout.sh` passed the production coordinator with injected
  store/balance/history boundaries and the real file adapter in a disposable directory.
  Covers durable state before store entry, process restart, duplicate refusal, matching new
  transactions plus balance, unrelated credit rejection, cancellation and cleanup failures,
  known rejection, account epochs, simultaneous checkout/check, late-check attempt isolation, preserved corrupt/future/
  oversized/mismatched records, unavailable reads, legacy migration and hashed atomic files.
  Log: `/tmp/orbitara-question-checkout-checks.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0):
  `/tmp/orbitara-question-checkout-sdk-build.log`. The production coordinator, protected-file
  bridge, RevenueCat adapter and updated question/subscription views compiled in the app.
- Source inspection of `/sync-purchases` confirms the route reconciles RevenueCat and returns
  account state; it does not return transaction-level grant acknowledgments. Backend code and
  its deployment were not changed by this pass.

## Remaining acceptance and limits

Use dedicated store-test accounts to test approval-pending, cancellation, network loss after
payment, force quit/relaunch, customer-history propagation, delayed server delivery, the exact
question balance and a second attempted purchase. Verify unreadable-record retry, account
switches and the native pending screen. No real purchase or store test was run here.

The server currently exposes a balance rather than an acknowledgment for the specific store
transaction. A matching new product transaction plus the expected balance is stronger than
the old balance-only heuristic, but is not transaction-level delivery proof. Concurrent
cross-device purchases/grants or spending questions while an earlier checkout is unresolved
can still make attribution uncertain; the hold stays conservative and support may be needed.
An old app crash before it wrote any legacy receipt cannot be reconstructed from nonexistent
metadata. App deletion also removes these app-container recovery files. Full recovery across
those boundaries requires authoritative server transaction acknowledgment/history and live
service acceptance. Pending holds never expire automatically to invite another charge.

No emulator, real StoreKit/RevenueCat/Firebase session, production preferences/files, cloud
write, transaction, notification, analytics, store/domain configuration or deployment was
used by verification. No acceptance checkbox is ticked by these isolated checks alone.
