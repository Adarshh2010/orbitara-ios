# iOS continuation — completed-reading invites and review opportunities

Emulator work remains cancelled. This pass uses shared tests, isolated native host checks and generic-target builds. No real question, reward claim, store review, journal save, purchase, share or deployment was executed.

## Added

- A successful, nonempty Ask answer emits an opaque completion event for its original account/request ID. An error, empty answer, duplicate tap/retry or stale account response cannot produce another event. Shared Kotlin counts unique completions on the reader's local date and supplies Android's three/five/ten-reading acknowledgement lines.
- After the second completed Ask reading, the existing friend/partner/story invitation can open after 1.8 seconds. It requires the same account, visible Ask tab, active scene, idle composer/request state, no other dialog and no checkout. Home and Ask share the existing weekly/lifetime fatigue gate: at least seven days apart, at most six showings, stop after three declines or after a share composer is opened. It does not automatically send anything.
- Review opportunities follow Android's engagement triggers: completing the Big Three introduction, successfully saving today's task, or a confirmed streak milestone from day seven onward. Day 30 is excluded because Android reserves that reward for its compatibility reveal. A failed reward claim cannot trigger a review; its matching `granted`/`day` receipt is now required, with the original expected account retained through the request.
- Shared review policy permits at most three requests per installation, at least 60 days apart, starting after three days. iOS has no public Android-style first-install timestamp, so the first app launch establishes a conservative age floor. The installation budget survives sign-out; the request is spent before calling StoreKit, which may display nothing. Backwards clocks rebase without spending or restoring the budget.
- The native review modifier waits for the active originating screen, a key foreground window, no existing presentation and no checkout. It discards a pending opportunity on disappearance, backgrounding or account changes; call sites also discard it on tab/profile changes. Streak claims finishing after an interrupted visit do not reintroduce a prompt.
- Profile's explicit **Rate Orbitara** action now opens the App Store's `action=write-review` page rather than calling a system prompt that may silently do nothing. It is unavailable until a valid existing `APP_STORE_URL` is configured; no app identifier or listing was invented.
- Ask/Today text sharing uses the existing native activity controller. Invite fatigue is recorded on the actual composer's appearance, without claiming a post/message was sent. Account, tab and content changes invalidate the pending handoff.

The review implementation uses [Apple's system review API](https://developer.apple.com/documentation/storekit/requesting-app-store-reviews), with no custom rating screen or sentiment screening. This follows the API requirement in [App Review Guideline 5.6.1](https://developer.apple.com/app-store/review/guidelines/#app-store-reviews). StoreKit controls whether a dialog appears; the app has no rating-completion signal.

## Corrected task completion

Previously Home's **Mark done** button only changed a local label while saying “Done, in your journal.” It now writes `Done today: …` with Calm mood and “One thing to do” context to the existing protected/cloud-backed journal. The saved entry is the completion receipt. Failed writes leave the task retryable, show an error and do not create a review opportunity. Repeated taps and Sun/Rising switching cannot duplicate that day's reading task. A stale account cannot save it to the new reader's journal; yesterday's still-visible task cannot be logged as today's completion.

The separate personalized practice selected from Android's 40-line/focus/age/country pool was added in the [later Home pass](ios-daily-practice-2026-10-26.md). This pass fixed the already displayed reading task.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | **77 tests; zero failures/errors/skips**. New tests cover age/gap/lifetime boundaries, clock rollback, supported triggers, local-day reset, duplicate IDs and bounded request metadata. Review constants and acknowledgement words are checked against current Android source |
| `scripts/check-engagement.sh` | Native persistence tested with actual shared decision fixtures, installation budget, wrong-account/signed-out gates, account cleanup, journal failure/duplicate/stale-owner receipts and validated explicit listing links |
| `scripts/check-ask-model.sh` | Frozen retries, duplicate submits, token/response account races, gates/notices/history and successful-completion event boundaries pass |
| `scripts/check-invitations.sh` | Existing referral/offer checks plus the common Home/high-point fatigue entry point pass |
| `scripts/check-streak.sh` | Existing day/freeze/recovery/vacation checks plus matching/malformed/denied receipts, repeat claims and account-switch races pass |
| Shared XCFramework | Device and arm64 simulator targets built successfully; no emulator launched |

The final generic iOS app build passes with all lifecycle and old-day journal guards included (`/tmp/orbitara-engagement-final-verified-ios-build.log`). The shared production JSON contracts and the final native fixtures pass as well. Host checks do not prove native presentation, accessibility or StoreKit behavior on a device.

## Manual checks

1. On an isolated test account with authorized question balance, complete two Ask readings. The invitation should appear only after the second, with the same audience choices as Profile. Fail/retry one request, change topics, restart and switch accounts; none should fabricate extra completed readings. Check acknowledgements at counts three, five and ten and reset on the next local date.
2. During the 1.8-second delay, focus the composer, begin another request, open a library/person/voice/purchase/share sheet, background, switch tabs or switch accounts. No delayed invite should interrupt the newer action. Declines and actual share-composer opening must affect the same fatigue gate used by Home. No share is sent automatically.
3. Mark today's reading task done. Confirm its exact words, Calm mood and context appear once in Journal, survive normal relaunch and use the existing backup format. Force an isolated journal write failure and retry; no false “done” state or review request should result. Test Sun/Rising switching and the next local date.
4. Use a test build/time injection to exercise review eligibility without waiting in production. Finish the introduction via its final action, claim a valid milestone and save a task. At most the system dialog may appear, with no custom rating prompt. Test a denied/malformed reward receipt, day 3/day 30 rewards, switching accounts, navigation/background interruptions, an existing modal and a checkout. None should spend/show a review request in those cases. TestFlight may suppress StoreKit requests.
5. With the real public App Store URL configured, Profile's Rate action should open its write-review page and remain outside the automatic budget. With missing/invalid config the action is unavailable. Check Ask/Today sharing cancellation and app switching on an isolated device; actual sharing was not exercised here.
6. Verify larger text, VoiceOver, reduced motion, light/dark, compact screens and invitation navigation/dismissal.

## Remaining

Streak/reading/compatibility/Tarot/journal image-card studios were added in the [next sharing pass](ios-share-cards-2026-10-26.md); the [personalized practice](ios-daily-practice-2026-10-26.md) followed. Tarot history, chart caching, admin tools, analytics/Crashlytics, further Apple integrations and full device/store/release acceptance remain. Acceptance checkboxes stay open for manual verification. Domain/sender/provider/product/signing work remains with the owner.
