# iOS continuation — invites and Home offers

Emulator work remains cancelled. All verification in this pass uses code builds and offline/local fixtures. No real referral registration, reward claim, model call, purchase, share, message, photo-library write or deployment was performed.

## Added

- **Profile → Invite a friend**, also reachable through `orbitara://invite?ref=CODE`. An incoming code is shown at the top, can wait through sign-in, and binds to the first eligible signed-in account before another code can replace it. Codes pending under one account are not retried under another.
- Own invite codes use Android's SHA-256 derivation/alphabet and three deterministic candidates. Firebase registers ownership in a transaction under the existing `referralCodes` rules, using only the UID and server timestamp. Collisions advance to the next candidate. Only a confirmed own code is available to share.
- Native code entry and the existing `POST /referral/claim` endpoint. Pending intent is persisted before HTTP. A network/server failure retains that exact code for retry; invalid/unknown codes can be corrected. Confirmed success/already-used states stop repeated redemption. All wallet values come from server account responses; the client never awards questions locally.
- The page shows the server-confirmed balance and paid-referral count. Terms explain the existing five-question reward to the new reader, the referrer's reward after a first answered question, the 30-day new-account window and the 25-reward referrer limit.
- **A friend / Your partner / Your story** choices, a constellation-based card preview and native sharing. The exported card is designed at 1080×1920, includes the invite code, and uses fixed artifact typography and a settled engraving. The actual image export/appearance still needs device verification. Card/code sharing requires sign-in and a registered own code.
- Apple’s share sheet receives the image plus editable invitation text. Opening it suppresses later share prompts, as Android does; no “shared successfully” claim is inferred from merely opening a composer. Nothing sends automatically. A purpose string supports Save Image's add-only photo-library access.
- The caption contains an installed-app invite link and Android's existing Play Install Referrer link, with the same UTM/ref parameters. It includes a validated App Store listing only when the optional `APP_STORE_URL` setting has been supplied. No listing ID or website referral behavior is invented.
- **Home offer rotation** for notifications, Pro, question packs, the natal report, compatibility and invites. The shared policy matches Android's visit counting, notification weighting, owned-item exclusions, repeat avoidance, two-to-four-visit spacing, fourteen-day invite rest and bounded share fatigue. Opening the invite offer begins its rest; opening the actual share composer records only that a composer was opened.
- Offers wait 2.5 seconds, require Home to be visible/active, and yield to an existing presentation or checkout. Leaving Home or changing accounts dismisses them. Paid offers are suppressed when account holdings could not be refreshed; paused compatibility is excluded. A previously granted compatibility report suppresses that offer even after its allowance has been used.
- Offer actions open the existing native store/report/invite pages; they never purchase automatically. Prices come only from loaded App Store packages. Notifications use the system permission/settings flow and existing reminder scheduler. The iOS notification headline omits Android's hard-coded “at 7” because this app's current morning slot is 8 AM.

## Backend reward recovery

The existing backend had two interruption windows. These code changes keep the current reward amounts and eligibility rules:

- An accepted referral can retry its referee grant with the same ledger key after the referral document committed but the wallet grant failed. An already-paid grant cannot be issued again.
- A referrer's pending marker is cleared only after the idempotent wallet grant succeeds. The paid marker and bonus count finalize together, so retries cannot count the same friend twice.
- A completed answer replay can finish a pending referral payout without a second charged/generated answer. A valid, successfully answered palm question also qualifies; an invalid palm detection does not. Existing Ask qualification remains.

These backend fixes have **not been deployed**. Release them through the normal backend review/release process before relying on the new recovery behavior. This pass does not migrate or audit historical payout anomalies.

## Platform differences and limits

- iOS uses its native share sheet rather than choosing WhatsApp/Instagram on the reader's behalf. The same friend/partner/story intent and core card wording are retained; the code is printed on the image so an image-only story remains useful.
- iOS does not use Android's Play Install Referrer. Existing users can open the custom link; new iPhone users can enter the code after installing/creating an account. An App Store link is optional and currently unconfigured. Automatic attribution across a new iPhone install, universal-link/domain setup and listing publication remain outside this implementation; domain work stays with the owner.
- iOS waits for a real signed-in account to register/redeem, and keeps retry state per account. An unbound pre-sign-in code can bind once. Unlike Android's permanent terminal flag for every rejection, a mistyped/unknown code can be corrected; the server still enforces one accepted referral per account.
- Full share-studio parity for readings/matches and high-point prompts after Ask/streak milestones remain to do. This pass implements the explicit invite flow and Home offers, not every sharing surface.

## Verification

- **61 shared JVM tests, zero failures.** New cases compare weighted choices, visits and share fatigue against the actual Android source over thousands of combinations; also cover invite rest, excluded capabilities, code derivation/format and display cadence. The existing abstract Android test-preference interfaces were preserved while adding an in-memory policy fixture.
- Shared device/simulator frameworks assembled successfully. Log: `/tmp/orbitara-invites-core-build.log`.
- `bash scripts/check-invitations.sh` passes against production Swift model/persistence/response/payload code with fake registration/HTTP boundaries. It covers durable identical retries, proof before wallet application, invalid/self codes, sign-in binding, first-code retention, account switches, stale responses, cancelled claims, duplicate taps, fatigue persistence, accept-vs-share semantics and nested install-link encoding.
- App-link, config, reading-history and Ask model regressions pass. No actual Firebase/StoreKit/share UI boundary is executed by these checks.
- **12 selected backend API tests pass**, including grant interruption/recovery, ledger deduplication, bonus-count finalization, free answer replays, palm qualification and existing limits. These use an in-memory Firestore and fake model/provider responses.
- A clean generic iOS Simulator build passed after recompiling the changed view layout; final incremental verification also passed. Logs: `/tmp/orbitara-invites-final-ios-build.log` and `/tmp/orbitara-invites-verified-ios-build.log`. No emulator was booted, installed to or launched. Existing asset-name/older concurrency warnings remain; no new invite source errors.
- Plist and whitespace checks pass. Firebase transaction/rules behavior, card rendering/export, photo permission, native presentation, store and notification interactions remain for device/manual verification.

## Owner's manual checks

Use authorized test accounts and a test backend for reward checks.

1. Open Profile → Invite a friend. Check friend/partner/story choices, card preview, large text, VoiceOver, light/dark surroundings and the code. Verify the page can recover from unavailable registration without sharing a nonexistent code.
2. Share each card, cancel sharing, and inspect the exported image/caption in supported destinations. Verify 9:16 layout, legible code, no clipping, and Save Image permission/denial behavior on a physical phone. Apple’s composer should let the reader choose the recipient and send/cancel normally.
3. Open `orbitara://invite?ref=...` while signed out, then sign in. Confirm the incoming code stays visible, binds to that account and cannot be replaced while unresolved. Try a bad code, own code, unknown code, already-used code and an account over 30 days old.
4. With two test accounts, confirm the new reader receives only the server-confirmed five questions. After a first valid answered Ask or palm question, refresh the inviter's balance/count. Repeat/replay requests: reward and bonus count must remain single. Test network interruption before/after a claim; a pending code must survive relaunch without being applied to the next account.
5. Inspect the Android link's Install Referrer parameters. For iPhone installation links, configure the real public App Store URL in `Secrets.xcconfig` when available, using the same URL escaping convention as the existing config. Check that codes still work through manual entry; this is not deferred iOS install attribution.
6. On a clean test install/isolated preferences, verify no Home offer on the first counted visit. Background/reopen for later visits and check two-to-four-visit spacing after display. Switching tabs within a foreground session must not count extra visits.
7. Verify owned Pro/natal/compatibility items and paused compatibility are excluded. When holdings cannot refresh, paid offers should be absent. Open another sheet/checkout while an offer is settling; it should yield. Check account changes and navigation away dismiss the offer/destination.
8. Check live prices, Not now, swipe-down dismissal, notification authorization/denial/settings recovery and the actual reminder time. Accept an invite offer and cancel before sharing: it should rest without claiming a message was sent. Open a real composer: later automatic invite prompts should be suppressed.
9. Check smaller screens/iPad presentations, large text and VoiceOver for all offer and activity-sheet controls. These native presentation/export paths were not run during code-only verification.

The original acceptance checkboxes remain open for manual visual/runtime comparison. App Store/RevenueCat setup, backend release, Apple signing/provider/push configuration, remaining sharing/Profile/Apple features and the broader accessibility/release review remain unfinished.
