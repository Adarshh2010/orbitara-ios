# Native iOS polish — 29 October 2026

The owner's latest direction is a native iPhone experience, with Android/shared content and
business rules kept aligned. Platform-specific UI differences are welcome. The hourly comparison
check and its tracking files were removed at the owner's request. No recurring work remains.
Emulator interaction remains cancelled.

## Changes

- Ask uses the existing shared `FeaturedQuestions.discovery` API for its five daily openers,
  full native question-library list and Surprise me. All seven authored language editions are
  respected; language, topic, person, foreground and significant clock changes refresh openers.
  Self, Work and Social are displayed through the shared labels while backend category IDs remain
  Growth, Career and Family. Routed non-tab categories use free non-Love editions in round-robin
  order. The explicit question actions retain the existing submission/account/allowance gates.
- “See all questions” opens the native searchable sheet. Its link and Surprise me stack at
  accessibility text sizes. Link touch targets remain at least 44 points high; the decorative
  chevron is excluded from VoiceOver.
- `editorialTitle` is the upright Cormorant style for section headings, event/tool names, signs
  and values in Explore/Profile. `ritual` retains italic accents at regular weight, matching the
  current Android readability improvement. Quoted prose and sentence accents stay italic.
- Today's reading uses a real button with an expanded/collapsed accessibility value. Its prose
  is no longer an implicit container gesture, keeping text and nested task actions separate.
  The opening sign label has no fixed-height text box. The existing first-paragraph/details
  structure, score calculations, task receipts and review eligibility are retained.
- Lean into / Let go of stack at accessibility sizes. Scores use five columns at regular sizes,
  two at XX Large/XXX Large, and one at accessibility sizes. Each score exposes its own name and
  percentage to VoiceOver; color is supplementary.
- Skeleton placeholders stop pulsing with Reduce Motion. Shared pill press feedback retains
  opacity and haptics while disabling scale/spring motion under that preference.

Android reference reviewed: Ask commit `4af7060` and typography commit `414ca04`, plus the
current Today source. Its newer compact Moon/question layouts are not copied wholesale into
this pass. Android's dirty welcome, slider, dock and test changes were inspected and preserved.
This is not a claim of complete Android/iOS parity or full accessibility acceptance.

## Verification

- The prior Ask/typography generic app build passed:
  `/tmp/orbitara-android-parity-2026-10-29-build.log`.
- Ask model and answer host checks passed, covering account races, frozen retries, duplicate
  sends, gates, notices, topic history, metadata/legacy parsing and follow-up limits.
- The previously pending Live Activity shared suite is confirmed at 96 tests with no failures,
  errors or skips, and its app/widget generic build passed. The older report now points to the
  final suite log. No shared-engine or backend code is changed in this native polish pass.
- Daily practice host checks passed with real shared selection fixtures, durable per-account
  history, account/day races, deletion isolation and independent successful journal receipts.
  No emulator, production journal or network operation was used. Log:
  `/tmp/orbitara-native-today-practice.log`.
- Final Today/Reduce Motion generic app/widget build passed:
  `/tmp/orbitara-native-today-2026-10-29-build.log`. No emulator was started.
  Existing asset-symbol and unrelated actor-isolation warnings remain;
  this pass does not claim a warning-free or runtime-verified release.

## Owner's manual checks

1. Ask: switch all seven languages and all four topics; check five opening questions, the full
   searchable library, Surprise me, correct backend category and the existing account gates.
   The library link must only open a sheet. Test long Hindi/translated lines at the largest
   text size and on a narrow phone; links must stack without clipping.
2. Today: expand/collapse using the explicit button and VoiceOver; check scrolling, practice
   actions and independent journal receipts. Prose taps must not expand/collapse the container.
3. Set every Dynamic Type size. Check the sign label, tendency lists and scores in light/dark;
   VoiceOver must read each area's percentage with the area name. Verify focus order and the
   expanded/collapsed button value on device.
4. Enable Reduce Motion before launch and while loading. Skeletons must remain still and pill
   presses must avoid scaling; ordinary appearance and taps should retain familiar feedback.
5. Check the new upright headings against the real fonts on Explore, event/article readers,
   Profile and Days in tune. This source/build review does not establish contrast ratios or
   runtime VoiceOver/maximum-text acceptance.

The existing checklist contains 49 checked items out of 80 (about 61% acceptance), reflecting
intervening work already in the repository. That is not a percentage of code written. No new
acceptance boxes were checked by this pass. Store/provider setup, device accessibility and
visual acceptance, purchase sandbox testing and remaining release work are still open.

## Explore, Profile and Pro continuation

The next native layout pass keeps the existing regular-size arrangement and adapts to the
reader's text preference:

- Explore's Tonight section stacks its orbit ring and sky words at accessibility sizes. Planet
  lines can wrap. Big Three switches from three columns to labelled vertical rows, with full
  sign/missing-input wording and a 44-point minimum action height.
- Explore tools use three columns normally, two at XX Large/XXX Large, and a single list-like
  column with a small engraving beside the full title at accessibility sizes. Decorative art
  is excluded from VoiceOver. Wellness breathing stops when Reduce Motion is enabled while
  the view is already open, rather than only checking the preference on first appearance.
- Zodiac cards scale their text width with Dynamic Type (capped at 260 points in the horizontal
  scroller), wrap status lines, and expose date range/Moon/season status to VoiceOver.
- Profile names wrap instead of truncating. The avatar/name header and Big Three use vertical
  layouts at accessibility sizes. The chart action's hint correctly describes opening an Ask
  draft; it does not claim that the draft has been submitted.
- Pro prices, checkout and renewal information move inside the scroll view at XX Large and
  above. Plans stack instead of squeezing three prices into narrow columns; large text no
  longer shrinks to fit those prices. Terms, Privacy and Restore each have a 44-by-44-point
  minimum target and stack with larger text. Plan-selection scaling honors Reduce Motion.
  Product lookup, pricing, eligibility, checkout, receipts and restore logic are unchanged.

Store catalogue parity passed for all four question packs and the existing one-time products.
The follow-up generic app/widget build passed:
`/tmp/orbitara-native-explore-2026-10-29-build.log`. Existing asset-symbol and unrelated
actor-isolation warnings remain. No emulator or store operation was performed.

Additional owner checks: compare Explore/Profile at every text size on a narrow phone, including
long names, missing Moon/Rising inputs and the longest tool names. Check sign-card status with
VoiceOver and toggle Reduce Motion while the tools are visible. In the Pro sheet, verify every
price, plan name, billing period, checkout action and legal/Restore control remains reachable
with maximum text and landscape height. Rotate and change text size while a plan is selected;
selection must remain stable. Store sandbox purchasing and runtime accessibility remain manual.
These source/build checks are not a full app accessibility audit.

## Pro subscriptions without trials

The owner requested no subscription trials. Trial wording and the temporary introductory-offer eligibility
feature/tests have been removed. Pro uses regular localized plan prices, billing periods and
renewal terms, with the existing checkout and Restore paths. Removing client wording does not
change App Store Connect offer configuration; the owner must remove any configured trials
there as part of store setup ([Apple’s removal steps](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions/)). No store configuration or payment operation was performed.
The follow-up generic app/widget build passed: `/tmp/orbitara-paid-only-build.log`.
Product catalogue checks passed. Device/store acceptance remains manual.
