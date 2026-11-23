# iOS build warning cleanup — 14 November 2026

Fixed an actor-isolated default argument in `AskModel` by resolving the live recovery store inside the main-actor initializer. Rewrote two method references as explicit SwiftUI closures to remove compiler actor-isolation warnings. Renamed the `Separator` color asset to `LineSeparator` and updated its source references, removing the generated-symbol collision.

The ARM64 generic iOS Simulator Release SDK build passes. Its remaining warning is Firebase Messaging's deprecated `token(completion:)` API. The app deliberately uses token mode because the existing account/backend contract stores `users/{uid}.fcmToken`; Firebase's replacement `register(completion:)` registers a Firebase Installation ID and requires the separate Installation-ID mode. Changing that contract needs coordinated server/client work, so this pass preserves current push behavior.

The simulator was not launched. Build log: `.local-verification/2026-11-14-warning-cleanup-release.log`.
