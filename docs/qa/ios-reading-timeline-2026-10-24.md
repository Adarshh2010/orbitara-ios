# iOS continuation — dated reading timeline

Emulator work remains cancelled. This pass changes code and uses build/offline checks. No actual horoscope request, model call, purchase, deployment, account operation or real notification was performed during verification.

## Added

- Home's placeholder **On record → Journal** link is replaced by Android's actual **Timeline**: six earlier date stamps, oldest to newest. A dot marks an available reading; a missing date stays disabled with the accessible description “nothing kept.”
- A date opens a native sheet with swipeable pages, newer/earlier buttons, date, headline and full words. **On record** identifies a reading kept on this phone; **Published that day** identifies a missed day's actual published reading. Today's recorded reading is also available through the sheet's page controls, matching Android's available-page list.
- Records keep only date, displayed headline and full reading paragraphs. They exclude scores, colors, numbers and tomorrow's prefetch. The same headline/paragraph formatting used by Home supplies the saved words. Revisiting a date replaces that date's entry, matching Android, including the last Sun/Rising reading selected that day. The newest **120 recorded dates** are retained; this is a count cap, not a 120-day expiry.
- Records are partitioned by Firebase identity, stored under hashed file names, written atomically with iOS Complete File Protection, and excluded from device/cloud backups. Logout clears the current and signed-out local record. Malformed/oversized/unreadable files are preserved and block destructive updates until they can be read again.
- A displayed reading carries the account, date and sign it was loaded for. Home only records while visible and active with matching context. Midnight rollover, profile/sign changes, account switches and returning from another tab cannot attribute yesterday's/another account's words to the next record. Tomorrow's fetch never passes through this recording path.
- The past-week timeline prioritizes local records over published/cached readings, fetches missing days concurrently, rejects blank/malformed responses, and ignores stale results after an account/sign change or cancellation. Looking at a missed day does not mark it as a reading previously seen on this phone.
- Home now follows Android's active section order: reading/tense-sky line, Your person, add-widget link, timeline, Moon and daily questions. Backend date keys always use Gregorian calendar dates in the phone's time zone, regardless of its preferred display calendar.

## Shared policy and server route

- Android's `ReadingRecord.merge` policy is ported to shared Kotlin with parity tests. The native persistence adapter calls its JSON boundary; calendar windows use the shared date library for leap days/year boundaries.
- Added **`GET /horoscope/published?sign=&date=`** to the existing backend functions app. It uses the same optional authentication/rate limiting and allowed date windows as shared daily reads, but only reads an already-ready stored document. Missing, generating, failed, blank or prompt-leaked records remain unavailable. It never claims generation, writes a document or calls a model/provider.
- This distinct route is necessary because `/horoscope/daily` may generate a missing recent date, including yesterday in the current generation window. Both iOS's new history service and Android's existing timeline now use `/horoscope/published`, with their standard session headers when available.
- **No fallback to `/horoscope/daily` is permitted for history.** If the new route is not deployed/available yet, previously unseen dates can remain missing; locally kept dates and the ordinary Today reading still work. Deployment was not performed. Review and release the backend change through the normal release process before expecting missed-day retrieval in an installed app.

## Verification

- Shared JVM suite: **57 tests, zero failures**. Added merge parity against Android's actual source over shuffled/replaced/capped records, record JSON/invalid-data behavior, and leap-day/year-boundary windows.
- Device and arm64 simulator shared framework assembly passed. Log: `/tmp/orbitara-timeline-core-build.log`.
- `bash scripts/check-reading-history.sh` passes. Production Swift storage/model/service checks cover disk round trips, envelope/account separation, corrupt/oversized-file preservation, write failure, policy handoff, local-record priority, published vs seen status, gaps, cancellation, superseded sign/account results and Gregorian/time-zone date keys.
- HTTP checks intercept all requests locally. They verify the read-only path, exact query/session headers, missing/offline/invalid payloads and that failures never fall back to generation. No real account or backend is contacted.
- Backend published-reading and existing daily-cost tests: **13 pass**, including explicit zero-write/zero-model assertions and unavailable/corrupted-day handling. A matching existing app-router horoscope regression also passes.
- Android client **Kotlin compile** passes, including the new shared published-reading call. No Android device/emulator was started. Log: `/tmp/orbitara-timeline-android-compile.log`.
- Final generic iOS Simulator **build only** passes, including the widgets. Log: `/tmp/orbitara-timeline-final-ios-build.log`. Native voice, Ask, app-link and config regressions also pass. No emulator boot, install or launch.
- Whitespace checks pass for the touched code in both repositories. Existing generated asset-name and older concurrency warnings remain. The native-to-Kotlin adapter is compiled but was not run on a device; iOS file protection and visual/page behavior still require manual verification.

## Owner's manual review

1. Open Home and read today's card. Check the new section order, six earlier date stamps, larger text, light/dark appearance and VoiceOver labels. The former Journal placeholder should be gone.
2. With actual saved or published past readings available, open a stamp and swipe between pages. Check its date, words, page counter, newer/earlier buttons, scrolling and Done. “On record” must show the phone's kept words; “Published that day” must show only actual publication data.
3. Verify a day that has no published reading stays unavailable. Before the new backend route is released, expect previously unseen dates to remain unavailable rather than being generated by a fallback request.
4. Open/reopen offline. Previously kept readings and readings already in the normal daily cache should remain readable. Published-only results are held in the current timeline view; they are not silently turned into “seen here” records or promised as a durable offline archive.
5. Switch Sun/Rising, cross local midnight, change time zone and edit birth details. Confirm the new record has the correct date/context, and an older in-flight response cannot replace it. Prefetched tomorrow must not appear as seen before that day is opened.
6. Use two test accounts. A reading kept under one must not appear in the other's “On record” data. Switch accounts during a slow past-week fetch, then log out and back in; logout should clear that account's local record. Public missed-day readings may legitimately be identical for two people with the same sign.
7. Background/return, change tabs while the sheet is open, and enable Reduce Motion/VoiceOver. Sheets must close when leaving Home or changing accounts; page buttons must remain accessible with large text and have meaningful newer/earlier labels.
8. On a physical phone, verify protected-file/unlock recovery and storage-failure messaging. The host tests validate actual disk behavior but cannot establish the runtime iOS protection state.

Offer rotation/invites, remaining Profile/share features, analytics/cache/history gaps and remaining Apple integrations are still unfinished. Runtime/visual acceptance boxes remain open for the owner's manual review; domain/password-reset sender setup remains with the owner.
