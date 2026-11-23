# Orba session and privacy continuation — 14 November 2026

Orba now has one account-bound, in-memory session model for its 60-second exercise. It has no pause/resume control. The timeline runs while the app is foregrounded, stops accumulating during background time and automatically continues when the reader returns. The written thought freezes when the session begins; it clears on close or account change and leaves only through the completed “Talk it through” action, which opens an unsent Ask draft.

The bridge checks the same current Firebase identity, profile lease, recovery state and deletion/blocked-credential state used elsewhere. The view closes and stops audio if its profile lease changes. The model itself hides its state whenever the original lease is no longer current, including a fast A-to-B-to-A switch.

Verification:

- `bash scripts/check-orba-session.sh` passes under Swift 6. It uses the real `UserProfile` and `ProfileSessionLease` definitions and checks empty/explicit start, the 400-character whole-character limit, frozen input, frame-clock bounds, automatic foreground continuation, background suspension, the full minute, one-time Android Ask copy, cleanup, and stale account epochs. Its harness invokes no audio or network operations.
- The fresh generic ARM64 iOS Simulator Release SDK build succeeds with the optimized shared Kotlin framework. Framework source revision and binary hashes were validated during `scripts/build-core.sh release`. No simulator was booted, installed or launched.
- The first app build exposed the workspace's Debug shared framework; rebuilding the framework in Release and repeating the app build passed. A SwiftUI binding error from the model integration was fixed before the passing build.
- Source, build/test logs and the final archive are saved locally under `.local-verification/2026-11-13-orba/` and `.local-verification/`.

Manual checks remain for dictation/keyboard behavior, VoiceOver, large text, audio interruptions, background/foreground transitions and the completed Ask draft on a signed iPhone. This SDK build does not establish visual or audio runtime acceptance. No purchase, live account operation or network request was made.
