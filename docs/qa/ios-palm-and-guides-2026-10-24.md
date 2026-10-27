# iOS continuation — palm reading and retrograde guides

Emulator work remains cancelled at the owner's request. This pass adds code and uses builds, automated checks and synthetic image fixtures. No real photograph was uploaded, no paid reading or purchase was requested, and no backend/domain configuration was changed.

## Added

- **Explore → Readings → Palm reading**: native camera capture, camera-permission denial/settings handling and Apple's selected-photo picker. Capturing/selecting a photo prepares a preview locally. Upload requires a separate confirmation that explains it uses **one question** and sends the photo, name and relevant profile details to the reading service.
- Photos are downsampled before full decoding, normalized for EXIF orientation and rewritten as opaque JPEGs without source metadata/GPS. Small/extreme-aspect images are rejected without an upload. The result stays below the existing backend payload limit. There are no skin-color heuristics.
- The existing `/palmistry` endpoint supplies the reading. Shared Kotlin validates complete text, strict palm detection, bounded line coordinates and observed metrics. Missing scores/annotations stay missing; no fallback palm reading or health/lifespan scores are invented.
- Native reader with approximate trace overlays, original-photo toggle, area selection, available metrics, full paragraphs and the same traditional background text as Android. Heart/head text is available to everyone; life/mounts text follows the existing shared Pro-access policy. Text sharing and the Ask handoff include only accessible chapters. The Ask action fills a draft and waits for Send.
- A request identifier and exact image/context are saved before sending. Retrying an unfinished request uses that same identifier and body. Reopening the screen never automatically sends a paid request. Completed local readings can reopen without another request.
- Temporary photos/readings are stored with complete file protection, excluded from backups and scoped by a hashed account key. Sessions expire after 24 hours. Expired/corrupt sessions are pruned at app startup/foreground; Start over and sign-out remove the local copy. Locked files are preserved until they can be read. The photo is never added to the photo library by Orbitara.
- Account changes hide old photo/reading content immediately and cancel stale work. Upload checks the expected account before and after token lookup and before a 401 retry, preventing a photo from being resent under the next account's credentials.
- **Retrograde event guides**: Android's shared text for Mercury, Venus, Mars, Jupiter and Saturn, including what each looks after, useful activities, things to wait on, ordinary-life examples, rhythm and the personalized whole-sign house paragraph. Rising is preferred; the Sun is used when rising is unavailable. Missing birth details do not produce an invented personal house.

The palm reading is presented as a traditional reflection based on visible features, with the Android disclosure that palm lines do not establish personality, health or lifespan. The reading and its metrics are not presented as scientific or medical measurements.

## Verification

- Shared JVM suite: **51 tests passed**, including palm-access parity and retrograde guide/personal-house text comparison against Android across the event catalogue and all Sun/Rising combinations.
- Shared palm contract matches the backend normalizer across seven valid/malformed fixtures. Four backend parser tests and four intercepted HTTP route tests passed, covering successful charging, replay, missing photos and refunds after failure/incomplete writing. Their storage/model/network edges are fakes.
- Native image checks passed for dimensions, payload limits, orientation/pixel correspondence, metadata/GPS removal, bright/dark fixtures and rejected inputs.
- Native session checks passed for account separation, expiry, disk write/read, pruning and removal in an isolated temporary directory. Host checks use ordinary atomic writes because command-line macOS cannot apply iOS Data Protection flags; the iOS target always uses complete file protection, which still needs device verification.
- The actual Swift palm state machine passed tests for explicit submission, write-before-send, identical retries, no automatic resume, cached results, errors/gates, invalid/malformed replies, cancellation and stale-account results.
- The actual backend client passed tests for matching identity, account changes before send/during token lookup and a 401 refresh under another identity. All HTTP was intercepted locally; no photo left the test process.
- Shared XCFramework compilation and generic-target iOS build pass. Ask, streak, app-link, report/PDF and store-catalogue regression checks pass. No emulator was booted or launched.

Logs: `/tmp/orbitara-palm-core-check.log`, `/tmp/orbitara-palm-final-native-checks.log`, `/tmp/orbitara-palm-final-ios-build.log`, `/tmp/orbitara-palm-route-tests.log` and `/tmp/orbitara-palm-parser-tests.log`.

## Owner's manual checks

1. Open Explore → Palm reading. Try camera Allow/Deny, Settings recovery, no-camera behavior and a photo selected from the library. Choosing/capturing must not upload or use a question; the preview and send confirmation must come first.
2. On a device, verify portrait/landscape and front-camera orientation. The displayed photo and approximate traces must stay aligned without cropping. Check large text, VoiceOver, light/dark and Reduce Motion.
3. Use an appropriate test account and deliberately confirm one reading. Verify the server allowance changes by one, heart/head chapters appear for free accounts and life/mounts require Pro. Missing metrics/traces must remain absent. Test an unusable/non-palm photo separately; do not assume a non-palm answer is free—the backend controls charging/refunds.
4. Interrupt connectivity after sending, then reopen the reader. It must offer Check this reading, retain the same request and avoid automatic submission. A 409 may mean the prior response is not yet available; check again/contact support before creating another request.
5. Test out-of-questions, Pro gate and provider failure. Question packs/Pro should open the correct store surface. Starting over must explain that a previous request may already have used a question and a new reading uses a new one.
6. Close/reopen a completed reading, background/foreground after expiry, Start over and sign out. Check that the intended local copy is removed and another account never sees it. Sharing must omit locked chapters; Read it against my chart must only fill an Ask draft.
7. Open Mercury/Venus/Mars/Jupiter/Saturn retrograde events. Check guide text, Sun/Rising personalization, scrolling and missing-details behavior. Other event types should retain their existing pages.

Camera/picker behavior, actual photo-model responses, live entitlement delivery, iOS visuals/accessibility and device-level file protection remain for manual verification. A failed request can already have a server ledger entry or refund, so the app preserves its identity and never silently starts another chargeable request. A new request always needs a new explicit confirmation.

## Remaining development

Remote feature flags; remaining Home banners/offers/compact header and Ask voice/composer polish; referrals, avatars, membership/print/admin tools; tarot history/chart caching; analytics/Crashlytics; full accessibility/device acceptance; Live Activities, App Attest/APNs and release setup. App Store products, provider activation, signing and submission still need the owner's accounts. Domain/password-reset sender work remains with the owner.

The inherited acceptance checklist remains 46/78 (59%): its boxes require manual runtime/visual acceptance. These code additions are not counted as manually accepted.
