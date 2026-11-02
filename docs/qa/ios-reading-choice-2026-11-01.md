# Remembered daily reading choice — 1 November 2026

## Behavior and native pattern

Today now offers Sun, Moon and Rising using the existing shared sign/day reading cache.
The basis is a device preference and survives reopening. Changing it does not change birth
details or create a personalized backend reading. Coinciding signs remain separate choices.
The shared policy validates the available names and falls back to Sun when the preferred
Moon/Rising cannot be established; it retains the requested preference for later birth-detail
completion. Existing iOS chart rules may omit an uncertain Moon or a Rising without a reliable
time/place. No missing placement is invented.

The native picker uses segmented controls at regular sizes and a menu from XXL upwards.
Unavailable choices are disabled and rejected by the binding as well. A saved chart-based
choice waits for the account-bound chart calculation; a caption identifies the effective sign
or explains the fallback. The local preference stores only the basis string. iOS had no
persisted Rising boolean to migrate; the shared policy also tests Android's legacy Rising
fallback for parity.

Today fetches/preloads the selected sign, writes that same sign/reading to the widget snapshot,
and asks the existing morning/night reminder scheduler to reconcile its current settings.
Morning text now uses the selected sign's cached headline. The scheduler captures the basis,
account and profile around chart lookup, permission/pending-list reads and notification adds.
A newer basis or account invalidates late callbacks; stale cleanup removes only its own IDs.
Today also checks that its profile is still current before publishing fetched words/widgets
or updating reminders.

During integration, an active Android library expansion added new article kinds. The native
index now derives categories from the shared catalogue, uses its multiword/alias/article-text search and
displays reflection prompts for all article kinds. This makes new shared articles discoverable
without a fixed five-category whitelist. Broader new Android library features (saved reads,
progress and reading paths) require a separate audit once that work is complete.

## Verification so far

- Initial shared JVM suite passed: 103 tests, zero failures/errors/skips, in
  `/tmp/orbitara-reading-choice-shared-tests.log`. The new cases compile Android's actual
  `availableSigns` function in a reference package and compare combinations of all signs,
  missing/invalid values, coinciding signs, saved bases and legacy fallback.
- `bash scripts/check-daily-reading-choice.sh` passed against the production native store
  and eight JSON fixtures emitted by the real shared boundary. It checks restored preferences,
  selection/fallback, case normalization and distinct bases. Only a temporary preference suite
  was written. Log: `/tmp/orbitara-reading-choice-native-checks.log`.
- `bash scripts/check-daily-reminders.sh` passed against the production scheduler with fake
  delivery/sign lookup. It covers selected-sign headline content, basis/account changes during
  sign lookup and existing add/pending/permission/cancellation races. No system notification
  operation was invoked. Log: `/tmp/orbitara-reading-choice-reminder-checks.log`.
- The initial framework build stopped on missing article files referenced by the
  concurrently edited shared library (`/tmp/orbitara-reading-choice-core-build.log`). The
  active **Expand astrology content library** chat confirms that catalogue work is in progress.
  Its files were preserved; the complete placement/field-guide/practice/Moon-cycle sources
  are now integrated in shared content.
- Current shared suite passed: **104 tests**, zero failures/errors/skips, in
  `/tmp/orbitara-reading-choice-verified-shared-tests.log`. A new catalogue test compares the
  real Android/shared search across queries, aliases, subjects, categories and shelves. Existing
  content parity compares every article field. The practice pool grew from 40 to 100 lines;
  replaced the stale count assertion with full Android-pool equality and duplicate checks.
  `check-daily-practice.sh` also passes on the regenerated shared fixtures
  (`/tmp/orbitara-reading-choice-practice-regression.log`).
- Framework rebuild passed in `/tmp/orbitara-reading-choice-verified-core-build.log`; bundled
  and source revision at that build both equalled
  `5b68979684d5915f63d9c7289aa004621c4f90ba1cd5c48534b21edb8f4652d5`.
  Generic app/widget SDK build passed in `/tmp/orbitara-reading-choice-sdk-build.log`.
  A follow-up fixed the pure `WesternSky.displayName` helper's actor-isolation warning;
  `/tmp/orbitara-reading-choice-final-sdk-build.log` also passed with that warning absent.
  Existing Separator asset and Firebase token deprecation warnings remain.
- The catalogue was corrected again while the other Android chat continued its work. The
  subsequent shared suite passed in `/tmp/orbitara-reading-choice-current-shared-tests.log`;
  the result XML then contained 108 tests with zero failures/errors/skips. During the next
  framework build, `PublishedLibraryParser` and further catalogue changes arrived. Both
  `/tmp/orbitara-reading-choice-integrated-core-build.log` and
  `/tmp/orbitara-reading-choice-current-core-build.log` correctly rejected changed-source
  outputs instead of installing a potentially inconsistent framework. The latest observed
  shared revision was `edab150697aa266e251ea641f079c9e0eb9725eff4349e1bc06a4b0879eef659`.
  Those later library changes remain unbundled; the app retains verified revision `5b6897…`.
  Further framework/SDK integration and published-library support remain active work.

Follow-up: [native library continuation](ios-library-2026-11-01.md) implements the shelves,
paths, protected progress, daily discovery and published-feed cache. It records the newer
matching framework revision, 113 passing shared tests, native failure/transport checks and
a passing app/widget SDK build. Manual acceptance remains separate.

## Manual acceptance

Check all three choices, reopen persistence, same-sign placements, missing time/place and
uncertain Moon cases. Test regular and accessibility text sizes, disabled options and VoiceOver.
Check a rapid basis/profile/account change during load, widget refresh and the next morning
headline on dedicated test data. Confirm local midnight and a later completed birth profile
use the expected preferred sign. Verify new library categories/search/reflection prompts after
the shared content build is complete.

No emulator, real preference/account action, network reading fetch, widget reload, notification
delivery, production deployment, trial, domain operation or recurring automation was used by
these tools. These changes are code awaiting SDK/manual acceptance; no checklist box is ticked.
