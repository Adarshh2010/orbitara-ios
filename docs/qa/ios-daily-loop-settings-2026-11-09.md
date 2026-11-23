# DailyLoop preference and reset policy — 9 November 2026

An account with no saved contextual settings remains on the existing reminder mode. Reading
that default creates no files and does not copy or alter the morning/night switches. Contextual
notifications require an explicit mode change; the starting choice allows up to two a day
with discreet previews. Turning them off retains the selected options. The model carries the
preview, sound, time, category and quiet-hour choices for the future native settings page.

The quiet-hour rule uses local minutes with a start-inclusive/end-exclusive interval, including
overnight windows and the Android default of 10:30 p.m. to 6:45 a.m. Equal times block the full
day. Every supported beat has a category, with separate controls for journal, streak and
discovery notes in addition to readings, Ask, relationships, sky and tarot.

The settings store reads the current owned record, preserves unrecognized or damaged files,
and rotates the consent revision on changes. Unavailable settings are separate from an absent
record, so callers can stop rather than mistake a failed read for an opt-in. No settings change
can authorize a callback captured under the previous revision. Turning off Ask also prevents
question/follow-up writes at the history store boundary, even with a valid general history lease.

Leaving contextual mode, turning off Ask, or requesting a reset saves a marker together with
the new preferences before deleting history. Until the marker is cleared, no history lease is
issued. If deletion or the final write fails, a later session for the same owner can retry the
removal. The old lease cannot be reused. Turning off Ask clears the existing history as a unit;
future habit learning can resume with no question text.

`scripts/check-daily-loop-settings.sh` passes under Swift 6 with default MainActor isolation.
It exercises the real settings and signals stores with in-memory persistence, including no-op
upgrade behavior, a failed first write, a failed erasure followed by restart, a failed final
write, account changes, locked storage, malformed/future records, and quiet-hour edges. The
signals regression uses temporary files and fake identities. Logs:
`/tmp/orbitara-daily-loop-settings-final-checks.log` and
`/tmp/orbitara-daily-loop-signals-final-checks.log`. The final Release iOS SDK build compiled
the settings and history changes with no errors or warnings in those files. Build log:
`/tmp/orbitara-daily-loop-settings-sdk-build.log`.

The model and reset transaction do not yet install a live preference file, expose settings,
change the legacy scheduler, collect app activity or send a notification. The live adapter
must use separate settings/history storage, combine OS permission with the account and consent
checks, and suspend recording during sign-out or deletion. An interrupted preference change
must be read back before updating notification delivery. Existing reminders stay in effect;
the broad DailyLoop acceptance item is still open. No emulator was used.
