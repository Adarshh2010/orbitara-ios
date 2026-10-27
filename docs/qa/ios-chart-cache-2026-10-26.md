# iOS chart cache — 26 October 2026

Emulator work remains cancelled. This pass adds code and host/build verification; it does not mark device or store acceptance complete.

## Behavior

- Home's rising sign, Explore's Big Three, Profile's chart, retrograde personalization and the full birth-chart reader reuse the same free explorer snapshot. Their planetary calculations run in background work rather than inside a view's body or synchronous profile initializer.
- Memory and disk entries belong to a single account. File and folder names use SHA-256 fingerprints. Disk snapshots use complete iOS file protection and are excluded from backup; the operating system may purge this cache. Existing backup fields are unchanged.
- Shared `NatalCachePolicy` includes normalized birth clock, date, name, time zone, latitude/longitude and engine/content revision in the identity. Name is required because the snapshot includes personal story copy. Unknown birth time and missing birth-place details retain the explorer's labelled reference rules; real zero coordinates remain valid.
- Android's `ChartCacheManager.kt` invalidates by app version and birth details and rejects placeholder planetary positions. The native policy additionally checks typed planet/sign, rising/house, introduction and story consistency before reusing an entry. Missing, corrupt, oversized or incompatible entries fall back to calculation. Read/write failure does not prevent a fresh chart from appearing.
- `build-core.sh` now fingerprints shared engine/content sources and dependency inputs, verifies they did not change during compilation, and bundles the resulting revision beside the rebuilt framework. Cache identity also includes app version/build and operating-system version. Missing revision disables cache reuse while allowing fresh charts. Rebuild the framework through this script after shared changes.
- Simultaneous requests share calculation work. Account changes, cancelled screen tasks and account cleanup reject stale completions. Logout/deletion clears that UID and the temporary local-account chart cache; a late worker cannot recreate cleared account files. Profile changes immediately hide a mismatched summary before its replacement task begins.
- Home waits for a selected Rising chart before fetching the corresponding daily reading, and hides readings from another account/date/sign while loading.
- Paid natal reports/posters retain their separate strict report reference basis and existing entitlement checks. This cache grants no paid access and is not used as a paid-report receipt.

## Verification

- Full shared JVM suite: **89 tests; zero failures, errors or skips**. New cases cover every identity field and engine revision, legacy clock equivalence, seven real known/missing-input snapshots, Swift-style omission of nil fields, invalid dates and placeholder/inconsistent snapshots.
- `bash scripts/check-chart-cache.sh`: real shared fixtures decode in native Swift; cold/warm/relaunch behavior, input/version/account misses, hashed file paths, wrong-owner/oversized/unsafe/corrupt records, recovery, invalid fresh results, concurrent readers, caller cancellation, clear/account-switch races, unwritable storage and unavailable revision all pass.
- `bash scripts/check-chart.sh`: full real chart contents, profile/account visibility, cancellation, retry and introduction preference checks pass.
- `bash scripts/check-chart-studio.sh`: native chart/PDF regressions pass. No real chart export, Photos write, purchase or delivery was performed.
- Shared source hashing is deterministic, changes with source edits, and matches the generated revision resource. The rebuilt app includes that resource.
- Generic iOS simulator-target build passed; no emulator was booted, installed, launched or controlled.

Logs: `/tmp/orbitara-chart-cache-shared.log`, `/tmp/orbitara-chart-cache-native.log`, `/tmp/orbitara-chart-cache-page-regression.log`, `/tmp/orbitara-chart-cache-studio-regression.log`, `/tmp/orbitara-chart-cache-core.log`, and `/tmp/orbitara-chart-cache-verified-ios-build.log`.

## Owner's manual checks

1. Open Home, Explore, Profile and Birth chart for a test profile. Reopen and relaunch; all positions, houses, introduction and story should agree, with no synchronous chart pause. Check that Home's Sun/Rising selector loads the selected sign's daily reading.
2. Edit the name, birth date/time, time zone and coordinates. Check that an old chart never appears under new details. Repeat with unknown time, missing time zone, missing coordinates and valid coordinates at zero. Confirm the existing reference notes and unavailable Moon/rising/house behavior.
3. Log out or switch test accounts during chart loading, then sign in again. Check that old personalized content disappears, deleted cache files do not reappear, and the other UID's charts remain separate. Actual logout/deletion was not performed during these checks.
4. Test locked-device file protection, low-storage/write failure, app update and operating-system cache eviction on a device. These platform paths have not been exercised by host tests.
5. Check small screens, largest text sizes, VoiceOver, light/dark appearance and navigation while charts load. Verify paid report/poster reference facts and store access separately; this pass does not replace their manual/store acceptance.

## Remaining

The broader port is unfinished. Active-screen/sharing/history scope acceptance, admin tools, analytics/Crashlytics, more Apple integrations, accessibility/performance review, backend release and device/store acceptance remain. Provider/product/signing/push/release configuration and domain/sender setup remain with the owner. Broad `PORTING.md` acceptance boxes stay open.
