# iOS continuation — compatibility reports and partner changes

Emulator work remains cancelled at the owner's request. This pass changes code and runs builds, automated checks and host-side PDF rendering. It does not exercise the iOS UI or make real purchases, request paid writing, send email, change domains or deploy the backend.

## Implemented

- Profile → Library → Compatibility reports, and an entry from Compatibility. A report has its own independent name and full birthday; it never reads or changes Your person. The birthday must be confirmed before opening the preview.
- Shared Kotlin Western chart/report facts, using Android's seven-body chart, score, contacts, element counts, templates and chapter order. Exact time and location are used only when known. Date-only charts omit an uncertain Moon rather than assigning one. Calculations and report wording are not duplicated in Swift.
- Native reader with cover and two free preview sections, followed by the full 12-section report after server unlock. Checking status cannot consume a report. Spending an existing allowance requires explicit confirmation. Pro is not treated as a report entitlement.
- The existing `/report-writing` pipeline, with per-couple server unlocks, server-owned allowances, timeout/error handling and free retries after generation fails. A write-limit response directs the reader to saved reports/support instead of repeating an impossible generation.
- Account-scoped, file-protected offline reports and native PDF export. A server response confirming the report is required before it enters the archive. Full PDFs cannot be exported from locked previews. Reports and export files are removed locally at sign-out.
- Native consumable purchase screens for `orbitara_compatibility_report` and `orbitara_partner_change`. Prices come from RevenueCat offerings. Checkout requires matching Firebase/RevenueCat identities, and the backend confirms delivery.
- Checkout intent is saved before opening the store. An uncertain result remains pending across process exits and relaunches; another checkout for that product is blocked until confirmation. Cancelling checkout clears the intent.
- A partner-change purchase returns to the editor with its draft intact. Buying it does not change Your person; the reader must tap Save, and the existing `/partner` endpoint decides whether the change is allowed.
- Question purchases now require a successful fresh balance check before checkout, rather than accepting an older cached balance when the network fails.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | 43 tests passed |
| Chart/facts parity | 76 date pairs match Android, including Moon uncertainty, aspects and scores |
| Report builder parity | All document content matches Android word for word across 12 sign/date cases |
| Structured content | All 12 sections preserved; missing/malformed personal writing uses the existing Android fallback |
| Backend contract | Actual backend facts validator accepts a generated shared-core fixture, without a network request |
| Existing report backend tests | 24 tests passed using fake storage/model calls, including money rules |
| Native report state machine | Preview, explicit spend, free reopen/retry, 402/409 handling, offline cache, ambiguous failures, cancellation and account changes passed with fake platform boundaries |
| PDF export | Every content block extracted from the real writer's 14-page fixture; a 900-sentence chapter spans 89 pages without losing sentences; preview export rejected |
| PDF visual check | Cover and contact section rendered and inspected on the host; no emulator involved |
| Store catalogue | Four question packs plus the two new consumables match Android/backend IDs |
| Existing checks | Ask parser, streaks and app links passed |
| Shared framework | Device and simulator XCFramework compilation passed |
| Final iOS build | Passed against the generic simulator destination, with no emulator launch |

The iOS target is built against a generic simulator destination; no simulator is booted, installed to or launched. Build log: `/tmp/orbitara-report-final-build.log`.

Commands for repeating the checks:

```sh
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home \
  '../Astrology 2/gradlew' -p '../Astrology 2/shared' jvmTest --console=plain
bash scripts/build-core.sh
bash scripts/check-reports.sh
python3 scripts/check-store-catalog.py
```

## Manual verification left to the owner

1. Open Compatibility reports from Profile. Confirm the partner's full birthday; check the preview, light/dark layouts, large text and VoiceOver. Your person must remain unchanged.
2. With a sandbox account, check status with zero allowance: only the cover and first two sections should show. Opening a preview must not reduce the balance.
3. Configure App Store consumables and RevenueCat offerings, then verify live price, cancellation and successful payment. Pro must not bypass the report purchase. A delayed or interrupted checkout must offer Check purchase rather than another charge.
4. With one confirmed allowance, explicitly open a couple's report. Confirm the allowance changes on the server, all 12 sections show, and reopening the same couple uses no further allowance. Simulate generation failure after unlock and retry without purchasing again.
5. Close and reopen a completed report offline. Export and share its PDF; check long names and a real personal report with long chapters. A locked preview must have no PDF export action.
6. Exhaust free partner changes, open the extra-change purchase and cancel: the current person must stay. After a successful sandbox purchase, the draft must remain; only Save should change Your person.
7. Switch accounts/sign out while status, writing or purchase confirmation is pending. No previous account's report, export link or balance should be shown.

Conservative pending-purchase verification has a known limitation: if a purchased report/change is immediately used on another device, the resulting balance increase may no longer be visible. An interrupted checkout that never reached payment can also remain pending. The app directs the reader to support instead of offering a potentially duplicate charge. Resolving that automatically requires a server receipt-delivery identifier; no backend changes were made here.

## Remaining development

- Natal and 2027 forecast code was added in the [next continuation](ios-personal-reports-2026-10-24.md); manual/store acceptance remains.
- Palm reading/capture; remaining Explore guides and remote feature flags.
- Remaining Home banners/offer rotation/compact header and Ask voice/composer/motion parity.
- Referrals/invites, avatars, membership/print tools, admin-only tools, tarot history and chart caching.
- Analytics/Crashlytics, complete accessibility pass, Live Activities/Dynamic Island, App Attest and APNs.
- Sandbox purchases, device/UI acceptance, privacy/release review and App Store delivery.

The inherited acceptance checklist remains **46 of 78 boxes (59%)** because its boxes require runtime/visual acceptance. This is a checklist percentage, not an estimate of code effort or release readiness. New code should not be counted as manually verified.

Apple/Firebase provider activation, iOS RevenueCat/App Store setup, signing/push credentials and App Store events/submission still need the owner's accounts. Domain and password-reset sender setup remain with the owner.
