# In-app answer reporting — 13 November 2026

## Implemented

The active Android references are `ui/ask/AskVisuals.kt`, `AnswerReportSheet.kt`
and `data/AnswerReports.kt`, with the contract in `backend/firestore.rules`.
Completed AI replies in iOS Ask now offer **Report this answer**. User messages
and notices do not offer it. The native form has the same four reasons and an
optional note, explains that the original question and answer are included,
and sends only after the reader chooses a reason and taps Send.

The report target freezes the selected reply and its preceding question in
that conversation. A later reply, topic change or resumed request cannot
replace them. Account/session changes close the form and hide its draft;
late acknowledgements cannot appear in another session, including A/B/A.
Automatic offers, person prompts and routed question submission wait while the
form is open. Closing it resumes eligible current routing rather than sending
a question behind the report sheet.

`AnswerReportBridge` writes the existing fields to
`users/{uid}/answer_reports`, with a server timestamp. It checks the original
profile lease, the admitted Firebase identity, the SDK's current UID and the
local account-deletion flag. Anonymous Firebase readers can report, as on
Android. The reason keys and field caps match the current server rules.
Bounded strings retain whole user-visible characters within Android's UTF-16
limits rather than splitting an emoji or combining sequence.

The form keeps Close available while a write waits. A pending/offline write is
not called sent: Firebase's
[collection-write completion](https://firebase.google.com/docs/reference/swift/firebasefirestore/api/reference/Classes/CollectionReference)
waits for server acceptance. Closing the form clears its editable draft and
suppresses later UI changes; it does not cancel a chosen Firestore write.
There is no automatic resubmission or private report content in app analytics.
The app's privacy manifest now declares linked customer-support data for app
functionality, with tracking disabled.

## Account-deletion protection

The local Firestore rule now also requires the account document to exist and
not be marked deleted before creating a report, following the existing journal
writer fence. The backend's account erasure already recursively deletes the
user's subcollections. The new rule is saved in the Android worktree and has
**not been deployed**. Publishing and testing it remains an owner action;
the local source checks do not establish production enforcement.

## Verification

- `scripts/check-answer-reports.sh` passes with fake writes: current rule
  reasons/field caps, Unicode boundaries, explicit selection/submission,
  immutable payloads, duplicate suppression, error/retry, server acknowledgement,
  close/cancel and account-epoch changes.
- `scripts/check-ask-model.sh` passes, including new checks that first/second
  replies report their own original questions, a recovered reply keeps its
  question, user messages cannot be reported and old-account targets are absent.
- The customer-support privacy entry passes local structure/flag checks. The
  built app/widget resources match source and all 38 bundled privacy manifests
  pass the existing local structure check; Apple/privacy-label acceptance is
  separate.
- The integrated fresh ARM64 Release app build passes. An initial
  incremental build was deliberately cancelled before fresh app recompilation
  because prior view/state changes exposed stale app-object references.

Logs are saved in `.local-verification/2026-11-12-answer-reports` in the iOS
project. Source files, rule changes and notes are written to disk. No report,
real account operation, emulator or production deployment was run.

## Manual acceptance

Check every reason, note editing and retry, large text, VoiceOver reading order,
keyboard dismissal, narrow/landscape layout and closing by button or gesture.
Report an earlier reply after another question completes and check the stored
question/answer association. Switch accounts, sign out/back into the same
account, change tabs and follow an Ask link while the sheet is open.

After publishing the updated rules in the appropriate test environment, verify
authenticated and anonymous ownership, server timestamps, field limits,
denied cross-account/read/update/delete operations, and account-deletion
fencing. Test offline queuing and later acknowledgement without a false
success message. Confirm actual erasure of reports with account deletion and
update the App Store privacy answers for customer support before release.
These checks remain open; host fixtures and compilation do not replace them.
