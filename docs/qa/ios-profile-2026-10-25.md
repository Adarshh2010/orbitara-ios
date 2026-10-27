# iOS continuation — Profile portraits, membership and account deletion

Emulator work remains cancelled. This pass uses source builds and local test fixtures. No real account was deleted, no Apple token revoked, no purchase made and no production backend deployed. Domain and password-reset sender setup remain with the owner.

## Added

- Profile's portrait opens **Choose a portrait**, with Android's exact 14 titles/IDs and original images. The native adaptive grid supports larger text, selected-state VoiceOver and a visible checkmark. Selecting a portrait closes the sheet and updates Profile and Today.
- The pure catalog, gender pools, random assignment and unknown-ID fallback now live in the shared Kotlin core, checked against Android's actual catalog source. Resource bindings stay native. The existing images are bundled as 256px PNGs, large enough for the 64pt portrait at 3×; no image-generation service or photo permission is involved.
- Existing profiles with an empty avatar receive one persisted selection. Later opens keep it. An explicit selection updates the latest stored profile, preserving an edited name or birth details. Invalid IDs and stale-account selections are rejected; a dismissed picker cannot recreate a signed-out profile.
- Avatar choice remains **device-local**, matching Android. The existing Firestore backup allowlist has no avatar field; no new cloud field/rule is introduced. A fresh cloud restore receives a local selection.
- A quiet **Orbitara Pro** membership card uses Android's wording and existing design tokens. Free readers see “15 questions each day. Deep Readings. Your complete birth chart.” and Explore Pro; Pro readers see Active and Manage plan. These open the existing paywall/Apple subscription management sheet. Prices and checkout stay with StoreKit/RevenueCat.

## Deletion fixes

- Deletion captures the original Firebase UID, including before an Apple reauthentication finishes. An account change cannot redirect the delete request to the next reader. The backend request enforces that UID before/after token lookup and on a 401 retry.
- Apple's token revocation runs while the Firebase identity still exists, before the backend erases it. Revocation errors stop the operation instead of being silently ignored.
- The current backend's `eraseAccountData` already deletes Firebase Auth. Its successful response now explicitly includes `authDeleted: true`; iOS then skips a second Firebase delete. A legacy success response without that field keeps the older data-then-client-identity deletion path. **The new response marker is source-only until the backend is deployed.** An older deployed backend that deletes Auth without the marker may still report a client deletion error; verify/release the matching endpoint before shipping.
- Successful deletion clears the original UID's saved reading timeline, palm session, reports/PDF exports, referral code/pending/used metadata, cached remote config and purchase retry metadata. An auth-listener sign-out cannot change that key to `local`. If another reader signed in during the operation, only the original reader's scoped data is removed; the new session is preserved.
- Normal logout keeps referral pending/used metadata for that same reader, while deletion removes it. Late referral/config responses are invalidated so they cannot repopulate the deleted metadata. Local auth state is invalidated synchronously on session exit.
- Offline, unconfirmed responses and failed legacy identity deletion preserve local files. Duplicate deletion taps are coalesced by the flow's in-progress guard. Already-revoked Apple authorization or an ambiguous network failure can require a fresh Apple confirmation before retry; no background deletion is scheduled.

## Verification

- Shared JVM suite: **63 tests, zero failures**, including catalog equality, all IDs/fallbacks and gender/random pools. The device/arm64-simulator shared XCFramework rebuild passes.
- `bash scripts/check-profile-portraits.sh`: stable assignment/migration, persistence, latest-profile edits, malformed ID, stale account, cleared profile, name normalization, no cloud writes and all 14 bundled PNGs pass.
- `bash scripts/check-account-deletion.sh`: legacy/server-completed deletion, auth-listener sign-out, switching identities during each stage, failure/retry/duplicate taps and the real backend client's intercepted identity/receipt checks pass. Firebase/account gateways are mocks, not live accounts.
- `bash scripts/check-invitations.sh` and `bash scripts/check-remote-config.sh`: regression checks pass, including deletion of just the intended account and rejection of late configuration responses.
- Backend `node --test --test-name-pattern='account deletion' src/app.test.js`: complete fake-user tree/Auth erasure and the new explicit response pass. No deployed service is called.
- Final iOS generic-target builds pass, including the last session-exit guard and comment edits (`/tmp/orbitara-profile-verified-ios-build.log`; preceding build `/tmp/orbitara-profile-final-ios-build.log`). No emulator was booted or controlled.

## Owner's manual checks

1. Open Profile, choose each portrait and revisit Today/Profile. Relaunch and verify it persists. Check smaller screens, landscape/iPad, light/dark, largest text and VoiceOver. Name, birthday, time and place must remain intact.
2. Open the picker, then sign out/change accounts through another supported surface. It must dismiss and cannot modify the new account. Check that a fresh cloud restore gets a local portrait without a denied Firestore write.
3. Check the free and Pro membership cards. Explore Pro must show real store prices; Manage plan must open Apple's existing management sheet. Use store sandbox accounts for purchase testing.
4. On an isolated test backend/account, verify Apple confirmation/revocation and the endpoint's `authDeleted: true` contract. A successful server deletion should finish once without a second client delete. Test offline/recent-login/revoke failures and retries; inspect original-UID local files after confirmed success.
5. With test identities, switch accounts while deletion is waiting. The new reader's profile, files, pending invite and session must survive. Verify ordinary logout preserves retry intent only for its original UID.

Acceptance boxes remain open because UI/device checks are deferred. Chart introduction/planet/house/story readers are now added; [chart verification](ios-chart-explorer-2026-10-25.md) records that continuation. Remaining code work includes chart print/sharing, high-point sharing prompts, tarot history/chart caches, admin-only tools and Apple platform integrations. Store/provider setup, backend release and full accessibility/privacy/device acceptance also remain.
