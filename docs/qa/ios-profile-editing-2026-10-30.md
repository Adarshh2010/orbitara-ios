# Native profile editing and navigation — 30 October 2026

## Changes

Explore's missing Moon/Rising birth-detail prompts now push the existing native Edit profile
form. They are actions rather than disabled buttons that say “Add.” Confirmed placements still
open their readings. The new route is internal to Explore; no new public deep link or automatic
submission is added.

The editor freezes its opening profile and account in view state, preserving the comparison
basis if the parent refreshes. Save merges only the changed name and newly supplied birth
time/place into the latest profile. Newer portraits, focus, life rating and other fields remain
intact. Concurrent changes to the same edited field are rejected, while identical completed
edits are idempotent, including normalized place labels. Previously complete birth details and the birth date remain locked. New
values are checked for normalized name length, a valid 24-hour time, finite/in-range coordinates
and a recognized time zone. Rejected edits do not partially persist. Account changes dismiss
the editor and are checked again at the actual save operation.

Profile and journal saves capture the originating account before scheduling a cloud backup.
The Firebase adapter requires that account to match both Firebase and the app before building
an upload, and checks again before the identity-mirror write following the first await. An
already-started Firebase request may still complete for its captured document; it is not
retargeted to another account. This pass adds no server or Firestore-rule change.

The compact dock retains Orbitara's existing appearance. A native horizontal fit check can
choose icon-only controls when the selected title would leave too little width for the other
tabs' 44-point minimum targets. Every button retains its full accessibility label and selected
state, and opts into iOS's native large-content viewer with its symbol and name. The compact
bar's existing text-size cap remains; this is not a claim that the bar itself expands to the
largest body-text size. Native viewer behavior still needs device acceptance.

## Verification

- `bash scripts/check-profile-edits.sh` passed against the actual `UserProfile` and
  `ProfileStore` source. Cases cover merging/persistence, retained newer fields, concurrent
  name/time edits, idempotence, immutable details, invalid input, cleared profiles, stale
  accounts and the original account argument on a queued backup.
- Auth, avatars and cloud transport are local fakes in that test. The queued-backup check proves
  capture by the real ProfileStore task; it does not execute Firebase's network guards.
- Portrait checks passed, including all 14 current Android asset IDs. App-link/parser and
  actual-router regressions passed, including draft-only routing and invite capture.
- The generic app/widget build against real platform/Firebase SDKs passed:
  `/tmp/orbitara-profile-edit-build.log`. A final source build after the normalized-place
  replay check and separate dock fit-candidate geometry groups passed:
  `/tmp/orbitara-profile-edit-final-build.log`.
- Emulator interaction remains cancelled. No actual profile, account, journal, cloud backup,
  payment, trial offer or production configuration was changed by verification. No schedules
  were created and no acceptance boxes are checked.

## Owner's manual checks

1. In Explore, tap a missing Moon/Rising birth-detail prompt. Check the pushed form, swipe-back,
   time/place sheets, confirmation, successful return and refreshed chart. Existing details must
   stay locked. Confirmed placements must still open their readings.
2. Open two editing entry paths or leave one open while a profile refresh arrives. Save an
   independent name/portrait change, then a missing time/place; unrelated newer data must remain.
   Conflicting edits must show an error instead of overwriting each other. Try the same change
   twice, account switching, clearing the profile and a delayed confirmation.
3. With a dedicated signed test account, save a profile/journal and switch accounts before its
   backup starts or while the first write is in flight. Verify the document paths and mirror
   guard in Firebase. These live cloud/SDK timing checks were not executed here.
4. On a narrow phone and at every text size, check all five dock controls, selected appearance,
   44-point targets, large-content previews, VoiceOver names/selected state, Reduce Motion and
   switching tabs with drafts or pushed pages. A long press must not submit a question or invoke
   an unrelated action. Preview presentation and native gesture behavior remain unverified on
   device.
