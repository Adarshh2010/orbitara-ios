# Native developer tools and Pro welcome — 31 October 2026

## Implementation

The current Android `AdminPanelScreen` is a local QA panel, separate from the backend
Control Center. iOS now offers a native grouped Developer tools page from Profile to
eligible accounts. Internal Debug builds permit QA access; Release builds require a
signed-in, verified email matching a configured salted SHA-256 hash. Unconfigured or
unresolved build settings deny access. `ADMIN_EMAIL_HASHES` is documented in the example
configuration; no owner email or production configuration was set by this pass.

Local Pro, natal, 2027, compatibility-count, question-count and streak previews are kept
in a separate memory-only presentation store. They are bounded, account-scoped, cleared
on account changes/logout and lost at app restart. Canonical balances, receipts, backups,
backend permissions and purchase delivery continue to use the real account. Checkout is
blocked while preview mode is active. Streak reward claims/restore are disabled in preview,
and chart studio export licensing remains canonical. These are presentation previews,
not simulated server grants or a backend administration interface.

The panel links to paywalls, studios and the streak page; it can build authored 2027 and
compatibility sample PDFs for Quick Look using fictional birth details. It also offers
explicit local chart-cache clearing and normal published-reading reload. A normal reading
reload can perform the existing published-content request. Sample PDF generation makes no
report-writing request and does not buy or grant a report. No panel action was invoked on
a real account during verification.

Pro purchase and restore success now show a shared native welcome screen before closing
the paywall. The result is accepted only for the initiating signed-in account; changing
accounts dismisses the old success state. The welcome supports growing text, scrolling
and Reduce Motion. The tools also expose an explicit welcome preview.

All server-derived AccountState grants and balances now check their owning UID when read,
so a changed account cannot briefly display the preceding account's values before async
reset completes.

## Verification

- `bash scripts/check-admin-preview.sh` passed against production policy, preview and
  AccountState types with injected fake identities/transports. Checks cover verified
  release hashes, denied/unconfigured gates, Debug access, bounded input, permission
  changes, presentation-only grants, live refresh, account changes and reset.
- `bash scripts/check-account-access.sh` passed, including immediate rejection of another
  account's Pro/natal/forecast grants and quota values, plus late-response rejection.
- Generic iOS Simulator destination app build passed (`BUILD SUCCEEDED` in
  `/tmp/orbitara-admin-tools-fixed-build.log`). This compiles the app without launching
  or controlling a simulator.

Check logs: `/tmp/orbitara-admin-preview-checks.log` and
`/tmp/orbitara-admin-account-regression.log`. These tests used no real account, purchase,
network request, clipboard or preference write. Compilation is not visual acceptance.

## Remaining manual acceptance

Check the Profile entry and all Form controls with normal and accessibility text sizes,
VoiceOver and Reduce Motion. Exercise preview/stop, account switch/logout and app restart;
confirm real balances remain unchanged. Verify both configured and denied Release access
on dedicated test accounts. Review sample PDF pages, Quick Look dismissal and cache tools.
Check real purchase cancellation/pending/success and restore, then welcome dismissal and
account changes, using the appropriate store testing environment. No trial was added.

No emulator interaction, real account action, store configuration, production deployment,
domain operation or recurring automation was performed. These checklist items remain open
until their broader manual acceptance is completed.
