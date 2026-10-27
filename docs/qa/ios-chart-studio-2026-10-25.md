# iOS continuation — chart print, cards and wallpaper

Emulator work remains cancelled. This pass adds code, host checks, mock PDF proofs and generic-target builds. It does not run the iPhone UI, make a real purchase, request paid report writing, share a file, add a photo, change a domain or deploy a server.

## Added

- **Chart studio:** entry points from the birth chart, its story and Profile's Library. Choose Android's Ivory / Midnight stock and Small (12 × 18 inches), Medium (18 × 24 inches) or A2 page. The free preview and exported cover use the same CoreGraphics drawing. Download creates a correctly sized poster cover followed by the complete natal reading on A4 pages. Wheel geometry, glyphs and text are vector; the approved small Orbitara logo is an image mask. This is a digital PDF, with no physical shipment.
- **Ownership:** PDF download and natal-card preview/export require the separate natal purchase. Pro alone grants neither. Each export checks access before and after rendering; sharing, saving to Files and saving to Photos check again. An explicit backend denial takes priority over RevenueCat. If the backend is unavailable, only the matching signed-in account's cached RevenueCat `natal_chart` entitlement can establish access. The purchase sheet uses existing live-price checkout and restore behavior.
- **Complete reading:** download first uses that account's saved complete natal report. If needed, the existing owned-report flow can retrieve/write it on the explicit Download action. Its existing library reading is available as fallback. The PDF writer rejects incomplete reports and a report with a different subject. No paid writing is triggered by opening the studio or changing its controls. Report requests now also retain the original expected account during token lookup.
- **Chart cards:** Story (1080 × 1920) and Post (1080 × 1350), day/night, optional name off by default, and an editable caption. The post crops the same fixed safe-band artwork. Birth date, time, place and coordinates do not appear on the card. Preview and export reuse the same PNG bytes.
- **Wallpaper:** the Big Three introduction offers a free 1080 × 1920 lock-screen image with a clear top third, original engravings, established signs and no personal birth metadata. Saving is explicit; the app does not change the phone's wallpaper automatically.
- **Delivery:** Quick Look, an explicit iOS share composer, an export-as-copy Files picker, and add-only Photos permission. Files success is reported only after the picker confirms a destination. Opening the share composer records existing share-fatigue policy; it does not claim that a message was delivered.

## Facts, privacy and lifecycle

- Pure catalog, formatting, ownership policy and birth-clock normalization live in shared Kotlin. Legacy Android values such as `2:30 p.m.` normalize to the same chart/report facts as `14:30`; invalid values remain unknown.
- The paid poster and its written report use the same exact-time basis, or the same labelled noon UTC reference whenever time, birthplace zone or coordinates are incomplete. Their body sets, signs, degrees, houses and rising are checked against one another. The free chart/card/wallpaper retain their existing stricter local-date Moon certainty policy. An incomplete-input artifact labels its basis and never invents rising, houses or coordinates.
- Rendering and PDF layout work use background workers where platform APIs permit. The SwiftUI image renderer stays on the main actor.
- Account, profile, tab, control changes and cancellation invalidate pending work. Old proofs/files cannot become current after a later selection. Revocation clears a paid card preview and disposes staged artifacts. Older ownership checks cannot overwrite a newer denial.
- PDF/PNG staging uses the existing protected per-account report export folder. Abandoned generated files are disposed. Captured Photos data is reauthorized after the system permission prompt. The photo permission description now covers both chart cards and wallpaper.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | **74 tests; zero failures, errors or skips**. Includes actual Android catalog/clock parity, every ownership bit combination, invalid/legacy inputs and poster/report reference consistency |
| Shared device + arm64 simulator XCFramework | Built successfully; no emulator launched |
| `scripts/check-chart-studio.sh` | All six page/stock combinations, exact cover/A4 dimensions, selectable metadata and every report block, vector-only logo-free covers, bounded file size, incomplete-document rejection, reference disclosure and approved-logo proofs pass |
| Native artifact model | Free preview/wallpaper, paid-card gate, access before/after work, revocation during preview/export, UID/options races, cancellation, wrong artifact type, overlapping access checks and staged-file disposal pass |
| Existing chart regression | Shared JSON, content decoding, generation/account races, cancellation, retry and first-open persistence pass |
| Existing report regression | Exact/date-only natal facts, compatibility and 22 year sections, preview boundary, all exported blocks and long pagination; unlock/retry/offline/account lifecycle checks pass |
| PDF visual inspection | Mock branded Midnight, Ivory/A2, incomplete-input cover and written-reading page inspected; no clipping, missing glyphs or overlapping text observed |

The final generic iOS app build passes with the rebuilt shared core (`/tmp/orbitara-studio-final-ios-build.log`). Test fixtures use a fictional profile. Host PDF proofs do not validate SwiftUI image output or native permission/store UI.

iOS/shared tracked-source whitespace checks, explicit checks of the new studio sources and the updated property-list validation pass. Generated executable/PDF intermediates were removed after verification; selected mock PNG proofs remain below.

Selected mock proofs are saved in [previews/chart-studio-2026-10-25](previews/chart-studio-2026-10-25/).

## Owner's manual checks

1. Open Chart studio from Profile, the chart and its story. Check every stock/size, loading/retry, native navigation and preview at small screen sizes, large text, VoiceOver and both app appearances. Read the separate-purchase explanation with an unowned account.
2. Use sandbox purchase/restore accounts. Test unowned, Pro-only, natal-owned and refunded states; a backend denial must defeat an old receipt. Test offline receipt fallback and changing accounts while verification, proof rendering and PDF creation are in flight. No old account's preview/file should survive.
3. Inspect the downloaded file in Quick Look and Files: exact first-page size, vector-sharp wheel, complete A4 reading, correct subject, birth record, logo and both stocks. Test unknown/legacy time, absent zone/coordinates and a date when the Moon changes signs; disclosures and report/cover placements must agree.
4. Inspect Story and Post at full resolution; check name-off/name-on, day/night, all signs, long names and the 4:5 crop. Birth metadata must remain absent. Confirm the wallpaper leaves the clock area clear. Free wallpaper should work without natal ownership.
5. Try share cancellation, Files cancellation/success, Photos denial then Settings authorization, repeated taps and account changes while a sheet or permission prompt is open. Verify actual saves on an isolated test device. These native delivery paths have not been executed here.

The broader port is still incomplete. Automatic completed-reading invites/review policy were added in the [next engagement pass](ios-engagement-2026-10-25.md). Remaining image-card surfaces, the separate personalized practice, Tarot history, chart caching, admin tools, analytics/Crashlytics, further Apple integrations and device/store/release acceptance remain. Provider/product/signing setup and domain/password-reset sender work remain with the owner.
