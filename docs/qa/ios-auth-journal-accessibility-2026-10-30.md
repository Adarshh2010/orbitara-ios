# Auth and Journal accessibility continuation — 30 October 2026

The [31 October Journal continuation](ios-journal-drafts-reader-2026-10-31.md) adds draft recovery
and the dedicated reader. Its Done/keep-draft and explicit Discard actions supersede the Cancel
confirmation described below. The layout/build evidence here records the preceding pass.

## Review scope

Source review using the design accessibility-review skill, guided by text resizing, names/roles,
focus and operability principles. Seven grouped findings were addressed in code: four major and
three minor. This is not a completed WCAG audit or an assistive-technology acceptance result.
No screen, keyboard, VoiceOver or contrast measurement was run on a device/emulator.

| Finding | Severity | Change |
| --- | --- | --- |
| Continue and Google labels were constrained to a fixed 54-point height; Google text did not scale | Major | Wrapping labels, minimum height and content padding; Google label uses a scaled metric |
| Password toggle, entry menu and some text actions had small label bounds | Major | At least 44-point label bounds/content shapes for the password toggle, entry menu, recovery, reflection and mood actions |
| Journal's fixed 56-point custom header and non-scrolling editor could squeeze writing with large text/keyboard | Major | Native navigation toolbar, scrollable content, growing multiline writing field and interactive keyboard dismissal |
| Entry date/mood and pages/count remained side by side at accessibility text sizes | Minor | Stack metadata at accessibility sizes; allow wrapping and preserve separate entry menu access |
| Some empty-title fields lacked explicit names; new errors/notices did not request accessibility focus | Major | Explicit first-name/journal labels, semantic headings and focus requests for auth banners/save errors; decorative icons hidden |
| Existing-entry prompt remained a button whose action did nothing | Minor | Existing-entry prompt is static heading text; only a new entry's prompt is an actionable, named control |
| Auth transitions and Journal question/mood changes used unconditional animations | Minor | Respect Reduce Motion for the touched transitions and controls |

## Native editing behavior

Journal composition now has a native navigation bar with Cancel and Save. Date, prompt, moods,
errors and writing are in one scrolling area; the long entry grows within it. Existing prompts
are preserved when editing. Cancelling changed writing asks before discarding it; unchanged or
empty new writing can close directly. Save remains disabled for blank text or another account.
The composer captures its opening account and closes when that identity changes, rather than
saving the old writing into the next account's journal. File format, saved entries, mood values,
backup and reflection-question behavior are unchanged by this pass.

Auth retains native email/password controls, autofill, Sign in with Apple, Google and recovery.
The password eye keeps its small visible circle but receives a larger touch label. Error and
notice focus changes are requests to the accessibility system, not a verified claim about
exact VoiceOver timing. Recovery sender/domain configuration remains the owner's work.

The current Android Journal source still uses the same mood labels and reflection handoff.
It now also has resumable drafts and a dedicated Spotlight reader. Those newer flows are not
ported by these layout changes and remain explicit follow-up work in the Journal checklist.
Android layouts were not copied, and no Android files were edited.

## Verification

- Generic app/widget build passed (`BUILD SUCCEEDED` in
  `/tmp/orbitara-auth-journal-accessibility-build.log`).
- Edited-source whitespace checks pass.
- Reviewed changes to confirm existing authentication operations and Journal storage/backup
  APIs remain in place. No mirror tests were added for declarative sizing or labels.

## Manual checks remaining

On small and larger iPhones, check default through largest accessibility text, portrait and
landscape, light/dark appearances and keyboard open/closed. In Auth verify full CTA/Google labels,
password toggle targets, autofill, recovery and VoiceOver focus on an error or reset notice.
In Journal verify metadata/menu focus order, all moods and new/existing prompt behavior, long
writing/caret scrolling, Save/Cancel reachability and save-error focus. Check Keep writing,
Discard changes, unchanged Cancel, save, blank text and an account change during composition.
Check Reduce Motion and switch/keyboard access with real assistive technology. Contrast and
remaining screens still need their own review; full accessibility acceptance stays open.

No emulator, actual account, email, cloud write, journal write, purchase, trial, domain change
or automation was used by verification. Existing dirty work is preserved, and no broad
acceptance boxes were ticked from a build.
