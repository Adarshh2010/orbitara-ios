# Live Activity lifecycle continuation — 13 November 2026

This pass hardens the existing local Live Activities. It preserves explicit starts, the two-activity limit, and refreshing an existing activity after a saved-place or phone-clock change. It adds no background schedule or remote delivery. Emulator/device interaction remains cancelled.

## Reproduction and changes

The new held-calculation check failed against the previous store: a pending start was accepted after permission was revoked and re-enabled. The original store invalidated work only on account/input changes. It also cleared its busy ticket before awaiting an ActivityKit update, allowing newer refreshes to overtake that update. Asynchronous cleanup records could return to the followed list before their end call completed.

- Authorization transitions now invalidate pending work. The driver forwards the Boolean authorization event itself, so a queued revocation is retained even when the current system property has already returned to enabled. A stale enable event cannot override a currently disabled system property.
- Refreshes serialize by activity ID across calculation and the SDK update. The gate survives account/input generations. A new foreground refresh waits for the old operation, then checks its own account, input, cancellation, permission, foreground state and record before calculating or publishing. Updating a saved sky context keeps the same activity ID.
- Busy state lasts through the SDK operation. Capacity counts each followed or pending target once, so refreshing one activity does not occupy both slots.
- IDs being ended are hidden immediately and scheduled once. They stay hidden through permission/account round trips while cleanup is pending. SDK completions and old-account cleanup affect only captured IDs; they cannot end a replacement activity. Already absent IDs are not submitted for another end call.
- An activity dismissed while calculation is pending is not updated or restarted. An unavailable refresh ends its existing activity rather than retaining it as followed.

The gate covers native client calls; it does not claim control over ActivityKit's internal rendering order or callback delivery. A call already submitted to the OS cannot be cancelled by these model guards.

## Local verification

- `bash scripts/check-sky-live.sh` passes with **112 real shared payloads**, existing payload-size/privacy/app-link checks, and lifecycle checks. The injected client deliberately holds calculations, SDK updates and end calls. New cases cover permission off/on, delayed authorization events, overlapping context refreshes with cancellation, delayed retirement, account round trips, OS dismissal during calculation, account changes during an SDK update, unavailable refreshes and capacity during refresh.
- The pre-fix failure is preserved in `.local-verification/2026-11-13-live-lifecycle/before.log`; the final passing result is in `after.log`.
- The fresh ARM64 Release app/widget SDK build passes (`** BUILD SUCCEEDED **`, terminal exit 0). The final lifecycle source hashes match the recorded build inputs. The earlier compile was deliberately cancelled after the authorization-event fix changed its input; this was not an emulator startup or an observation timeout.
- The built privacy-resource check passes for all **38 bundled manifests**, including the app's existing source declarations. This does not verify App Store privacy answers or device behavior.
- The shared source fingerprint matches the bundled Release framework and resource revision: `909c3fb8e3a2c1c7101a8fa39a122e4ddbd1db5e8893394360b4765ba54f5292`. No shared engine or Android code changed in this pass. Android's latest commit, `09a9c6c`, adds an AAB handoff document rather than application behavior.

Source fingerprints and build/test logs are saved under `.local-verification/2026-11-13-live-lifecycle/`. The broad checklist remains **49/80 (61%)**; these checks do not establish manual acceptance.

## Remaining manual acceptance

On a signed installation, exercise real permission off/on, a saved-place/time-zone edit during refresh, rapid account switching and stop/dismiss followed by foreground entry. Confirm that a dismissed/ending activity stays absent, the latest context appears on the existing activity, and the second follow slot remains available while one activity refreshes. Check VoiceOver, large text, Lock Screen and each Dynamic Island presentation.

These are model/client checks and an SDK build, not real ActivityKit/device execution. Remote refresh/end delivery remains unimplemented (`pushType: nil`); signing/APNs/provider configuration, production deployment and the earlier device/store/accessibility acceptance gates remain open. No live activity, account operation, report or purchase was sent. Domain/sender configuration remains with the owner.
