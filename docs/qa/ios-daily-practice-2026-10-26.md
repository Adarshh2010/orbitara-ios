# iOS continuation — personalized daily practice

Emulator work remains cancelled. This pass uses source parity, shared tests, isolated native host checks and generic-target builds. No real journal write, review request, question, reward, purchase, deployment, domain change or emulator operation was executed.

## Added

Home's expanded **One thing to do** now includes the reading's own task followed by Android's separate daily practice. Both have their own **Mark done** / **Done, in your journal** state. Each saves its exact words, Calm mood and “One thing to do” context through the existing protected/cloud-backed journal. The practice cannot complete the reading's task or vice versa. A write failure remains retryable and does not create a review opportunity.

The shared practice catalog preserves Android's forty general lines, focus-specific lines, younger/older groups and India/elsewhere groups. The reader's own lines receive the same weighting. Selection follows Android's deterministic UID/date hash and coprime walk, skipping lines used on the previous fourteen local dates. It does not query a server, ask for location or spend a question.

The age is Android's calendar-year difference, used only in the existing 10–110 range; missing/invalid details use the general age pool. iOS uses the phone's region and Kolkata/Calcutta time-zone fallback for the India branch. It does not read a SIM/mobile-network country. This is the platform-specific difference from Android's SIM-first detection.

## Persistence and lifecycle

- Selection begins when the expanded reading is opened, matching Android's detail surface. After selection, today's authored line is retained across relaunch, focus/age/region edits and Sun/Rising switching. Those edits affect later dates, while today's choice stays stable.
- Only generic authored line/date history is stored per UID. Focus, age/birth year, questions and journal content are not stored in this cache. The pre-authentication `local` identity receives a durable device installation ID.
- Selection history is device-local, matching Android's preference scope. Devices with different recent histories may choose different practices for the same account/date; the existing journal backup remains the journal's own format.
- Authored line/date history is retained like Android, so a date already visited keeps its choice even after a long clock rollback/recovery. Only the preceding fourteen dates influence the next choice. Unknown dates/non-catalog text are discarded by the shared boundary.
- Generic per-UID selection history survives sign-out so signing back in does not reroll today's practice. Account deletion removes only the captured UID's selection metadata. Another account's history remains separate.
- Current UID/day are checked before selection and again before persistence. A stale day or account cannot save an old task into the new journal. Home refreshes completion receipts after journal changes and returning to its tab.
- The prior reading-task entry ID remains compatible; the new practice uses a separate deterministic receipt. Deleting a receipt from Journal allows it to be recorded again, consistent with the receipt being the completion record. It never silently changes an existing journal entry.
- Review opportunities reuse the already bounded native review flow, and arise only after a successful explicit journal save. No review is requested during choice calculation or display.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | **84 tests; zero failures/errors/skips** |
| Actual Android reference | The complete catalog, weighting and selection walk are compiled from current Android source with only platform persistence inputs removed |
| Pool parity | All 112 focus/age/country combinations match Android's actual pool, including duplicate weighting |
| Selection parity | 2,160 daily cases across four identities (including non-Latin/emoji), three focus choices and two country branches match the actual Android walk; none repeats a line from the preceding fourteen dates |
| Shared boundaries | Same-day profile edits, absent/invalid birth years, malformed dates/history, short/long clock rollback and production JSON serialization pass |
| `scripts/check-daily-practice.sh` | Actual shared fixtures, relaunch persistence, durable local identity, per-UID history, stale UID/day gates, reentrant account changes, invalid plans, deletion isolation and independent journal receipts pass |
| Existing engagement regression | Review/reading counters, account cleanup, task write failure/duplicate handling and listing checks still pass |
| Shared XCFramework | Device and arm64-simulator frameworks built successfully; no emulator launched |

The final generic iOS build passes with the rebuilt shared core and expanded-reading timing (`/tmp/orbitara-daily-practice-verified-ios-build.log`). Source whitespace and the property list checks pass. Host checks cannot establish the expanded Home layout or native review/journal interactions on a device.

## Owner's manual checks

1. Expand today's reading. Verify the reading's task and the separate personalized practice, same words/order as Android, independent completion buttons and appropriate empty-task behavior. Check light/dark, narrow screens, larger text, VoiceOver and both Sun/Rising views.
2. Mark each item done separately. Each must add exactly one Calm journal entry with its own displayed text/context. Repeated taps, returning Home and switching Sun/Rising must not duplicate it or finish the other item. Verify the existing cloud backup/restore using an isolated test account.
3. Force an isolated journal write failure, unlock/retry and delete a saved receipt. No failed write should be reported as done. A review opportunity must wait for an actual successful save and the existing timing/budget rules.
4. Relaunch and change focus/age/phone-region settings on the same local date; today's practice should remain unchanged. On later dates, verify the weighted selection and fourteen-date rest. Test local midnight, time-zone changes and a backwards/forwards clock on an isolated test build.
5. Switch accounts during display or return to an old Home view. No old task may be saved into the new journal, and choices must use the correct UID history. Confirm sign-out/re-entry keeps that account's generic line history, while deletion removes only its metadata. No real account deletion was performed here.

## Remaining

Tarot history, chart caching, final active-screen sharing parity, admin tools, analytics/Crashlytics, additional Apple integrations and full device/store/release acceptance remain. The broad acceptance boxes stay open for manual checks. Domain/sender and provider/product/signing/release setup remain with the owner.
