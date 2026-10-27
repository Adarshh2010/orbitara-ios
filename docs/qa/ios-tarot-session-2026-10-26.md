# iOS continuation — Tarot session and account boundaries

Emulator work remains cancelled. This pass uses the current Android source, shared tests, isolated native host checks and generic-target builds. No real draw in the installed app, purchase, question, account deletion, network operation, deployment or domain change was executed.

## Corrected

- **Daily card:** replaced device-wide static preferences with a UID-specific date/card record. Reopening or repeated taps restore today's valid card and do not consume a new draw. The native view refreshes on entry, foreground and significant time changes; a new local date offers its own explicit draw.
- **Legacy cache:** the old two preferences have no UID, so their owner cannot be established. The first use of the new store removes those keys instead of assigning the record to a different reader. An upgraded install may therefore offer a new daily draw once. These are only generic card ID/date values; private questions were never stored there. No installed-app preferences were changed during this work.
- **Spread question:** the original question is frozen with a successful three-card draw. Editing the draft for a later draw no longer changes the existing synthesis or Ask handoff. Drawing without a question clears the draft only after an allowed successful draw; tapping the locked option no longer silently erases it.
- **Account changes:** old daily/spread content is hidden immediately when its owner/day no longer matches. Refresh clears another reader's draft, spread and original question. User actions and published results recheck the original UID/date; stale read/draw callbacks cannot save/publish a new account's card.
- **Pro:** three-card drawing requires current access. A revoked access flag hides and clears the process-only spread while preserving the reader's editable draft. Cards are validated for correct count, membership and uniqueness before display. Malformed draws and daily-write failures keep a retry message rather than publishing a false result.
- **Memory/storage:** only a daily card ID/date persists; private questions and spread data remain in memory. Logout and deletion clear the captured UID's daily metadata. Another UID's record is retained.
- **Reading and sharing:** the existing full 78-card library, positions, authored synthesis, daily-card image studio and explicit Ask actions remain. A restored daily card opens settled rather than replaying a new draw. Ask uses the frozen spread question and rechecks current access/account.

## Shared account-access fix

The Tarot check exposed a general account-switch window: `AccountState`'s cached server Pro flag and RevenueCat's raw cached Pro flag could be read before the new UID completed its asynchronous reset/bind. Server Pro now requires a matching signed-in UID; store Pro requires the matching signed-in Firebase/RevenueCat identity and configured SDK. Ownership fields participate in observation so switching context immediately refreshes their derived flags. Natal's existing strict identity check shares the same store-identity guard.

Account-state and purchase-sync requests also pass the original expected UID through token lookup. Late server responses are rejected. The app still accepts server or current-account store access as before; this does not locally grant questions, rewards or a new purchase. Actual RevenueCat binding/refund/store behavior still needs the owner's sandbox checks.

## Source scope

The current active Android `TarotManager` persists only the last daily card/date, and `TarotReadingScreen` restores it before drawing. Its account cleanup wipes `tarot_prefs`. The active Tarot sources contain no separate history list/reader. This pass implements that existing persistence/session contract. The older broad “Tarot history” checklist entry remains open for the final scope/acceptance audit rather than claiming a history feature was built.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | **86 tests; zero failures/errors/skips** |
| Daily restoration | All 78 cards tested against same/prior/missing date cases; malformed date/unknown card recovery and production JSON pass |
| Actual Android shuffle | 300 seeded count cases (one, three and full deck) match the compiled Android function; only its wall clock is replaced with the supplied test seed. No duplicates or foreign IDs |
| `scripts/check-tarot-session.sh` | Real shared restore fixtures, per-UID persistence/relaunch/cleanup, same-day reuse, midnight, frozen questions, locked/revoked Pro, failed-write retry, malformed draws and account/draw races pass |
| `scripts/check-account-access.sh` | Actual `AccountState` source checked for immediate UID-bound server Pro, signed-out rejection, independent current-store access and late server-response rejection |
| Existing Ask regression | Frozen paid intents, duplicate submits, account/token races, gates/notices and topic history still pass |
| Existing chart/PDF regression | Six print combinations, complete reading text, vector-only logo-free covers, reference facts, paid artifact access and lifecycle checks still pass |
| Shared XCFramework | Device and arm64-simulator builds pass; no emulator launched |
| Generic iOS build | Passes with the final signed-in entitlement guard (`/tmp/orbitara-tarot-session-verified-ios-build.log`) |

Source whitespace checks are performed before handoff. Native presentation, animation, StoreKit/RevenueCat and installed-app migration were not run on a device.

## Owner's manual checks

1. Upgrade an isolated test install with the old device-wide daily preference present. It may offer one fresh draw; subsequent taps/reopens/relaunches on that local date must keep exactly the same card and reading. Verify invalid/missing cache recovery and failure/retry with a test build.
2. Cross local midnight, background/foreground and change time zone. The previous daily card must not silently get re-recorded as tomorrow's pull. Confirm restored cards are settled, new draws honor Reduce Motion, and all visible meanings/positions match Android.
3. Enter a private spread question with a sandbox Pro account and draw. Edit the draft without drawing: the shown question, synthesis and Ask handoff must retain the original question. Draw without a question and test a blocked non-Pro tap; the latter must retain the draft and open the existing paywall.
4. Switch accounts while the screen or a paywall is open. Old questions, spreads and Pro access must immediately disappear. Repeat with store/server refresh in flight, restore, refund/revocation and offline access. The installed SDK paths have not been executed here.
5. Check the daily-card share studio and explicit Ask handoffs after day/account changes. The three-card feature must never share one card as the whole spread. Test light/dark, large text, VoiceOver, smaller screens and back navigation.
6. Verify logout/deletion cleanup on an isolated test account and that another UID's daily record is unaffected. No real account operation was performed here.

## Remaining

The broader port remains incomplete: chart caching, final active-screen/sharing/history scope audit, admin tools, analytics/Crashlytics, more Apple integrations and full device/store/release acceptance remain. Broad acceptance boxes stay open; emulator work remains cancelled. Domain/sender and provider/product/signing/release setup remain with the owner.
