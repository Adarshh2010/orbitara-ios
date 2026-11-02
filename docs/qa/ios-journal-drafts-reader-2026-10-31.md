# Journal drafts and native reader — 31 October 2026

The [following cloud continuation](ios-journal-cloud-2026-10-31.md) adds the per-entry outbox and
canonical recovery tracked as remaining below. Drafts remain local. This report records the
preceding draft/reader implementation and its verification.

## Current Android reference

Read active `JournalScreen.kt`, `JournalComposer.kt`, `JournalSpotlight.kt` and `JournalManager.kt`.
They keep separate drafts for new/edited pages, debounce draft persistence, retain writing on
close, commit a finished entry with draft removal, and provide a paged reader. Android's current
account-scoped journal stays private across logout. iOS now follows those rules with native
navigation, a scrolling editor and explicit accessible page controls.

## Editor and reader

- A new-entry draft shows Continue your draft on Journal. Edit/Resume editing opens a saved
  page's own draft. New and edited drafts retain words, mood, prompt and stable entry identity.
- Editing persists after a 700 ms pause, on background/inactive transitions and on Done.
  Done keeps the draft before closing; a failed write leaves the editor open with its words.
  Blank drafts are removed. Draft status/word count describe the current local save state.
- Save trims and publishes the entry, removes only its draft, requests the existing finished
  journal backup and opens the saved page after the composer has dismissed. Done, Save and
  explicit Discard are different actions. Destructive discard asks for confirmation.
- Editing a saved entry leaves the saved version unchanged until Save. If it changes meanwhile,
  the old draft remains readable/persistable, normal overwrite is disabled, and Save as a new
  page keeps both versions. This operation preserves an unrelated new-entry draft. A deleted
  entry cannot be silently resurrected by a late draft/save callback.
- New blank writing offers Another prompt and Write freely. Prompts are not changed under
  already-written text. Existing mood values, prompt content and reflection handoff stay intact.
- Journal rows show a bounded preview with Read entry. The native pushed reader supports full
  selectable text, swipe paging, explicit previous/next actions, date/mood, a saved confirmation,
  share-card preview, editing, deletion and Talk it through. Saved Ask readings remain readable
  and shareable without becoming editable journal originals.
- Owner guards close stale composition/reading UI and reject writes/restores for another account.
  Error focus requests, large-text layouts, minimum control bounds and Reduce Motion handling
  from the prior pass are retained. UI/device behavior still requires manual acceptance.

The previous pass's Cancel/discard-on-close behavior is superseded: Done now keeps a draft,
and Discard draft explicitly removes unfinished work while preserving a saved original.

## Local storage and migration

The actual `JournalStore` now publishes an account-bound state envelope containing finished
entries, nested draft payloads and deletion tombstones. One atomic file replacement commits
entry publication plus the matching draft removal. State is published in memory only after the
write succeeds. A malformed nested draft payload does not hide readable finished entries and
is retained unchanged until explicit discard; unrelated saves do not silently delete it.

Paths and the envelope use an owner hash; raw Firebase UIDs are not file names or envelope owner
fields. The iOS writer uses complete file protection and atomic writes. Account folders are
excluded from automatic device backup; only finished entries enter Orbitara's explicit cloud
backup. Drafts stay on this phone. These are device file-protection controls, not a separate
per-Firebase-user encryption key. Host tests do not verify actual iPhone lock/unlock behavior.

The old `Journal/journal.json` Android-compatible array migrates into the restored account's
envelope. A legacy-owner hash is recorded before reading/committing, and the original file stays
until the protected replacement succeeds. Failed migration is retryable by that owner; another
account cannot adopt a claimed file. Legacy deletion tombstones migrate too. The first upgrade
assumes the previously unscoped legacy file belongs to the restored session; the old file has
no independent owner metadata. Device acceptance must cover migration interruption/locked files.

Logout detaches the journal's in-memory state and retains protected account-bound files for
that same account's return, matching current Android. A different account opens a different
file and cannot export the old state. Permanent account deletion explicitly removes the original
account's folder, even if Auth already changed; it does not erase a new account's journal.

Finished-entry cloud export/restore remains Android's `id/dateIso/content/moodName/astrologicalContext`
array. Drafts never enter that export. Restore now carries its captured account into the store.
An unloaded/mismatched account is not reported as a safe empty journal to the backup adapter.
The newer Android per-entry cloud synchronization/outbox is separate follow-up work; this pass
retains the existing iOS whole-journal backup integration and does not deploy a service or rules.

## Verification

- `bash scripts/check-journal-drafts.sh` passed against the real store with temporary files,
  isolated preferences, injected account state and an injected local write failure. Coverage:
  new/edit draft reopening; original dates/IDs/prompts/moods; atomic finished save/removal and
  failure; blank/discard; edit conflicts and save-copy recovery; corrupt nested drafts; deletion
  and restore tombstones; account switches and stale restores; logout/relogin and owner-specific
  permanent cleanup; migration failure/retry/non-adoption; fractional Android date/content/mood
  fixture; unchanged finished-entry export shape; draft writes do not request cloud backup.
- First generic app/widget build passed: `/tmp/orbitara-journal-draft-reader-build.log`.
- Conflict/captured-restore build passed: `/tmp/orbitara-journal-draft-reader-final-build.log`.
- Final build including logout retention passed (`BUILD SUCCEEDED` in
  `/tmp/orbitara-journal-final-build.log`).
- Edited/new file whitespace checks pass. No UI snapshot or interaction test is claimed.

Host logs: `/tmp/orbitara-journal-draft-checks.log`,
`/tmp/orbitara-journal-draft-recovery-checks.log`, `/tmp/orbitara-journal-final-checks.log`.

## Manual acceptance still required

Test new/edit drafts, Done/resume, explicit discard, blank writing, completed Save, long writing,
prompts, moods and both conflict versions. Check a quick background/lock, a normal relaunch,
file-protection write failure, damaged drafts and legacy migration before/after interruption.
Verify offline logout/login for the same account and a different account, and permanent account
deletion on dedicated test data. Drafts cannot be promised to include keystrokes typed immediately
before a forced process termination inside the debounce window; Done/background saving and the
last successful local write are the recovery boundaries.

Verify native Back, paging, text selection, menu actions, share preview, default and largest
accessibility text, VoiceOver focus/reading order, keyboard/caret scrolling and Reduce Motion.
Check save-to-reader presentation and deleting the last/current page. The app's protected file
and live cloud/OS timing checks were not executed. Broader accessibility/release and per-entry
cloud sync acceptance remain open. No broad checklist acceptance boxes were ticked.

No emulator, actual journal/account, email, cloud write, share, Photos write, paid request,
purchase, trial, domain operation or automation was used by verification. Existing dirty work
is preserved, and no commit or deployment was made.
