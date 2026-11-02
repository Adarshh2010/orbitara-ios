# Native library continuation — 1 November 2026

## Current Android behavior and iOS implementation

Compared the active Android `ExploreLibrary`, `ReadablePage`, `LibraryProgress`,
`LibraryPersonalization`, `PublishedLibrary` and shared `LibraryCatalog`/parser sources.
iOS now has native All reads/Saved/Unread shelves, a subject/category filter sheet,
last-unfinished-article navigation, all seven ordered reading paths with completion counts,
and the shared daily recommendation policy. Explore's old weekday/sign/house rotation was
replaced with the current shared recommendations, including recent/completed exclusions.

Articles have a native bookmark toolbar action and explicit Mark as read/Mark unread control.
Opening records the article and civil day; it does not mark the article completed. Library rows
also expose save and completion through native swipe/context actions. Readable titles and
section headings have header semantics. Rows grow with content; shelves use a menu at larger
text sizes. Filters use a grouped native Form, and reading paths are pushed through the existing
Explore navigation stack. Source links and reflection prompts remain available.

Recommendations use only the matching current chart snapshot. Sun is available from the
profile; the other established placements require a known birth time and valid birth-place
time zone. Rising is supplied only when the shared chart establishes it. Missing details
never produce an invented placement. Birth-detail/account-transition behavior still needs
device acceptance alongside the broader existing Profile lifecycle.

## Local progress and account boundaries

`LibraryProgressStore` commits saved ids, explicit completions, opened civil days and the last
opened id through a schema-versioned per-owner envelope. Filenames hash the identity; iOS
writes use complete file protection and the directory is excluded from automatic backup.
These are local library preferences, not a new cloud-sync format.

An account change hides the old snapshot immediately. Stale-owner actions are rejected.
Normal logout/permanent deletion integrate with existing account-file cleanup, targeting that
owner and the local guest state. Opening and toggles publish changes only after a successful
atomic write. A corrupt/locked/oversized/wrong-owner/future-schema file is preserved and cannot
be overwritten by a failed load; the library offers retry. Another owner's file/state is left
alone. Removed editorial ids remain in the protected file but are hidden from active shelves,
so republishing the same id restores its bookmark without exposing an unavailable article.

Civil-day conversion and the inclusive 14-day recent-opening window live in the shared core.
The parity test compiles Android's actual Snapshot helper under a reference package.

## Published articles and offline behavior

The existing public `GET /content/published?type=article&locale=en` is connected on foreground
and explicit library refresh. A five-minute attempt throttle/coalescing avoids duplicate work;
there is no new recurring timer. The public request carries App Check/client id without invoking
Auth/idToken or creating an anonymous account. Its bounded stream runs off the UI actor and
propagates cancellation. Declared/actual bodies above 1 MiB and invalid UTF-8 are rejected.

The actual shared parser controls eligibility, metadata, safe sources and article size. A valid
snapshot replaces editorial articles, including removals; bundled ids cannot be overridden.
Invalid/offline responses retain the last good snapshot. Valid cached content loads offline.
Cache write failures preserve the previous file while allowing valid new content in memory.
Generation guards prevent a cancelled/late response from replacing a newer feed. The feed is
public and separate from each reader's protected library progress.

## Verification

- `bash scripts/check-library-progress.sh` passed against production native store/storage with
  temporary files and fake owners. It covers reopen, explicit completion, immediate UID guards,
  stale actions, deletion isolation, hidden/re-published ids, corrupt/oversized/wrong-owner/
  schema preservation and write failure/retry. Log: `/tmp/orbitara-library-progress-checks.log`.
- `bash scripts/check-published-library.sh` passed production cache/coordinator tests and the
  production stream with intercepted URLProtocol responses. Cases include last-good retention,
  throttling, coalescing, explicit removals, cancellation/late replies, clock rollback, failed
  persistence, public GET/header preservation, non-200/offline, byte bounds and UTF-8 rejection.
  Log: `/tmp/orbitara-published-library-verified-checks.log`.
- Shared JVM suite passed: **113 tests**, zero failures/errors/skips, including current content,
  search/recommendation, published parser and new recent-window checks.
  Log: `/tmp/orbitara-library-native-shared-tests.log` and Gradle test-result XML.
- Shared device/simulator framework rebuilt and was installed only after the source-revision
  guard passed (`/tmp/orbitara-library-native-core-build.log`). The bundled/source revision at
  that point was `d3d3d84a74ff7a061ca200d73fb2b008daf8f0fd124580b84302f5d2261dc6eb`.
- Initial generic app SDK build found a SwiftUI inference error in the subject Picker.
  The filter sheet now uses a smaller view and converts the Kotlin mutable dictionary into
  typed native options. Follow-up generic app/widget SDK build passed in
  `/tmp/orbitara-library-native-fixed-sdk-build.log` (`BUILD SUCCEEDED`, process exit 0).
  Bundled/source revisions still matched after the build. Existing Separator asset-name and
  Firebase token deprecation warnings remain; no warning-free release claim is made.

## Manual acceptance still required

Check all shelves/filters, multiword/alias searches, empty states, article saving/removal,
completion/unread, resume and seven path orders/counts. Verify state updates across surfaces,
reopening, logout/account transfer and deletion on dedicated accounts. Exercise file protection
while locked and retry after unlock. Verify publication additions, updates, removals, offline
cache and an invalid feed in a controlled environment. Review normal/accessibility text,
VoiceOver actions/order, swipe-back, filter/sheet dismissal and both themes. Test date rollover
and incomplete birth details, especially missing time zone and uncertain Moon/Rising.

These tools did not run an emulator, fetch the real feed, touch a real account/preferences,
send analytics, write cloud data, purchase, share, deploy, change a domain or schedule an
automation. Compilation/host checks do not establish full UI/live-service acceptance. No
acceptance checklist box is ticked from this pass alone.
