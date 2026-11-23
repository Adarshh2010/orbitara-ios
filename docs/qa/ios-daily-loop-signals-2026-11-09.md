# Owned notification history — 9 November 2026

The DailyLoop port has a storage layer for habits, question context and observed notification
engagement. It requires the current account/session and notification consent, plus access to
protected data. Creating the store does not collect anything. There is no live writer yet.

- The Android open-hour histogram and decay, newest 21 active dates, newest six questions, and
  48-hour follow-up window are carried over. Question text expires after four days. Text limits
  preserve whole characters; expired text is removed from storage on the next successful access.
- The receipt history keeps at most 128 observed sends for up to 30 days. One known receipt can
  count as opened once, including after restart. Scheduling a request is not a send and this
  history does not prove a cross-source delivery cap. Counts and copy rotation stay bounded.
- Each account has a separate hashed file name. iOS writes atomically with complete file
  protection, and the folder and file are marked to stay out of backups. No cloud copy is made.
  Invalid, foreign or newer records remain untouched; a failed write cannot publish stale data.
- Clearing invalidates memory and pending callbacks. Failed removals block the owner in the
  current process. Before calling clear, the future preference adapter must save a reset marker
  so a relaunch cannot reuse old history when deletion failed. Cleanup is not yet wired to
  opt-out, sign-out or account deletion.

`scripts/check-daily-loop-signals.sh` passes with fake identities and temporary files, covering
restart, history limits, exact expiry edges, denied access, corruption preservation, failed
writes and reads, interrupted erasure and backup exclusion. The three files compile with strict
Swift 6 MainActor isolation and in the Release iOS SDK build. Logs:
`/tmp/orbitara-daily-loop-signals-final-checks.log`,
`/tmp/orbitara-daily-loop-signals-isolation.log`, and
`/tmp/orbitara-daily-loop-signals-sdk-build.log`. The host check does not verify locked iOS device
behavior; no emulator was started and no notifications or live account data were touched.
