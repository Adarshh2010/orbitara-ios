# Moon widget next phase — 14 November 2026

Ported Android's “Full Moon in N days” / “New Moon in N days” detail to iOS. The day-rounding and wording rule now lives in the shared Kotlin core and serves Android Today and Moon widgets plus iOS Today and Moon widgets. The home-screen and rectangular Lock Screen widgets display the next phase; VoiceOver announces it across widget families.

The optimized shared core built for iPhone and simulator, and its source revision and binary hashes verified. The iPhoneOS ARM64 Release build succeeds; output is saved at `.local-verification/2026-11-14-shared-moon-phase-release.log`. No emulator or simulator was launched, so widget spacing and live VoiceOver behavior still need the owner's manual device check.

Orba has no pause or resume control. Its minute completes automatically; the in-session audio control only mutes or unmutes the piano. Audio pauses automatically when Orba is backgrounded or interrupted.
