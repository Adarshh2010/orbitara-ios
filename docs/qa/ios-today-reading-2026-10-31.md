# Today reading and exported card — 31 October 2026

## Active Android reference and change

Compared the current `TodayHomeScreen`, `today/HoroscopeCard`, `DailyReadingPresentation`,
`LuckyWhy` and `ShareCards.dayCard` sources, including the owner's uncommitted Android
changes. The old insight/mystery banner files have no current callers; they were not added
to the iOS surface simply because they still exist in the repository.

iOS previously hid every paragraph after the first and showed the older Lean into/Let go
of columns. It now displays all paragraphs of readings of at most 75 whitespace-separated
words, while older long readings retain the disclosure. The published focus and placement
note appear before practical Wear, Carry, Try and Not today rows. Scores and saved-to-journal
practice actions remain available under More for today. Empty colour/suggestions stay absent;
Carry appears only with a valid reading date. The Why note explains that the reading is shared
by people reading for the same sign, including readers using a Rising selection.

The pure current Android pick and weekday-tradition functions were ported into the common
Kotlin core using `kotlinx.datetime`; a JSON boundary supplies iOS presentation values. Android
production source was left intact. Tests compile the original Android functions in a reference
package to compare copy and choices rather than maintaining a second test-only copy.

The DAY sharing contract now carries the actual reading date key, colour, focus and placement
note. Shared preparation derives the same four picks; the native renderer uses these rows
instead of the older two columns. Localized display date and computational Gregorian date
key stay separate. The other five share-card kinds retain their existing behavior.

## Native component: daily pick rows and explanation sheet

- Uses existing gold/ink/inkSecondary/hairline/canvas tokens and ritual/todayBody typography.
  Existing Hairline and text tokens supply the visual system; there are no new colour values.
- Wear and Carry use full-width native buttons, at least 48 points tall, with a decorative
  information symbol and an accessibility hint. Try and Not today are combined reading rows.
- Normal text uses two columns with a scaled label width; accessibility text stacks label
  and value. Rows grow vertically without a line limit. Mood/number details also stack at
  accessibility sizes.
- Explanations use a scrolling native sheet, medium/large detents, a heading, selectable copy
  and a Done toolbar action. Weekday copy describes traditions and optional suggestions.
- There is no automatic rotation. Existing reading expansion respects Reduce Motion.
- Loading remains the existing skeleton; nil reading produces no fabricated picks. The JSON
  boundary can omit explanations when the supplied date is invalid.

## Verification

- Shared JVM suite: 101 tests, zero failures/errors/skips, recorded in
  `/tmp/orbitara-today-card-shared-tests.log` and the Gradle test-result XML files.
- The new parity cases compare picks and exact Wear/Carry explanations for 800 dates,
  including week boundaries and dates around the Unix epoch, with four empty/English/
  Hindi/Japanese input variants. Additional cases cover the 75/76-word boundary and invalid
  date input. Sharing tests assert that Today and DAY exports use identical picks/facts.
- `bash scripts/check-daily-reading-presentation.sh` passed against 56 JSON fixtures emitted
  by the production shared boundary, checking native decoding, missing optional values and
  multilingual text. Log: `/tmp/orbitara-today-picks-native-checks.log`.
- `scripts/check-share-cards.sh` passed: 40 actual production light/dark story/post renders,
  nonoverlapping text, safe crop band, intact typical daily picks/focus, privacy and existing
  preview/account/cancellation/retry tests. Log: `/tmp/orbitara-today-card-render-checks.log`.
  Proofs: `/tmp/orbitara-today-card-render-checks/proofs`; light day and dark long-copy post
  images were visually inspected.
- Shared framework rebuilt successfully in `/tmp/orbitara-today-card-core-build.log`.
  The bundled/source revision both equal
  `420b74bf020d9e62b4bf343a51bdf86c2a67c9668f4787bf7b371742c2eab689`.
- Generic app SDK build passed in `/tmp/orbitara-today-card-sdk-build.log`. That build
  exposed a default-argument actor-isolation warning in the preceding developer-tools
  addition. Replaced the defaults with an actor-bound convenience initializer;
  `check-admin-preview.sh` still passes (`/tmp/orbitara-today-card-admin-regression.log`).
  The final single-worker SDK build passed in `/tmp/orbitara-today-card-final-serial-build.log`,
  with that warning absent. An earlier follow-up process exited 137 before compilation
  (`/tmp/orbitara-today-card-final-sdk-build.log`). The existing Separator asset-name and
  Firebase token deprecation warnings remain; this is not a warning-free release claim.

## Remaining acceptance

Manually check Today expansion, scrolling, sheet dismissal, normal/largest text sizes,
VoiceOver reading order and Increase Contrast/Reduce Motion. Check live published readings
with short and older long copy, missing fields, and local midnight/account/sign changes.
Review the actual native export preview and explicit sharing action on device. Static image
proofs establish renderer output, not full SwiftUI or system share-sheet acceptance.

Android's newer remembered Sun/Moon/Rising selector is a separate remaining parity change;
this pass preserves iOS's existing Sun/Rising selector. No emulator, real account action,
network reading fetch, share/Photos operation, trial, deployment, domain change or recurring
automation was performed. No acceptance checkbox is ticked from compilation or host tests.

Follow-up on 1 November: [remembered reading-choice code and checks](ios-reading-choice-2026-11-01.md)
now cover that selector and selected-sign widget/reminder integration. Its app/widget SDK
builds passed on the verified bundled revision; later concurrent library changes remain
separate integration work.
