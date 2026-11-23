# iOS continuation — birth-chart readers

Update, 7 November: the fixed action area described below has been replaced by
[inline actions beneath the wheel in Profile and Birth chart](ios-inline-chart-actions-2026-11-07.md).

Emulator work remains cancelled. This pass adds code and uses local fixtures, shared tests and generic-target builds. No chart service, paid model request, real question, purchase, share or deployment was executed.

## Added

- **Birth chart** now introduces “Your sky, the moment you arrived,” with the actual wheel, Big Three, placement readers, all twelve house readers when their inputs are established, and the six closest qualifying angles. Wheel taps and the equivalent accessible list rows open the same content.
- **Your big three** opens automatically on the first chart visit and remains available from its rows. Native swipeable pages contain Android's sign, meaning, line, full body, ordinary-life moments, engraving and related sign article. Next/Close return to the chart; the final page offers the longer free reading. The first-open preference persists on the device, matching Android's scope.
- **Planet readers** include the actual sign/degree, retrograde where applicable, nakshatra metadata, classical dignity, written house interpretation, Strengths / Work and money / Watch for / Advice, and related planet/house articles. Generic fallback filler is suppressed in favor of the authored house overview.
- **House readers** contain the overview, themes and every occupant, with a Details path into its planet reader. Empty houses receive Android's explicit explanation rather than a fabricated prediction.
- **Close angles** omit the invariant Rahu–Ketu opposition and missing-position pairs. Each row opens the shared angle article with the reader's own pair/orb introduction.
- **Read more about you** includes Android's complete free story: Sun, Moon and rising chapters when established, their inner chemistry, love portrait, facts, recognitions, sky lore and closing. The native reader has chapter jumps, a start-reading action, reading progress, heading accessibility and Reduce Motion support. The ending and the chart's fixed action area link to the existing natal report/purchase/PDF flow; no new local unlock is granted.
- **Related reading** stays in the chart's navigation stack. The existing generic article page can accept a pair introduction and navigation callback, displays reflective questions, and now exposes its supplied HTTPS source links with their scope. The planet/house “See how this affects you” action retains Android's authored question; in the chart it closes the reader before handing that explicit action to the existing Ask route. The standalone article action fills a draft.
- The shared parity suite exposed an older mismatch: Android's extended planet/house article edition was not in the shared core. Synced `ReadableEdition` and its missing `PlanetHouseReadingDepth` dependency from the current Android source while retaining the existing platform-independent angle formatter.

## Facts and lifecycle

- All chart calculations, placement rules, questions, house content, story assembly and JSON content live in shared Kotlin. Native code decodes immutable values and presents them. Android's four pure match/story dependency files and `ChartStory` are copied unchanged; its dignity/generic-insight helpers are extracted without changing their rules.
- New chart-page calculation runs off the main actor. Edits, navigation cancellation, logout and later requests invalidate earlier results. A page opened for one account cannot start using a second account's identity; it asks the reader to reopen from their current profile. Reader actions are held until dismissal and recheck the original UID and visible tab before entering Ask.
- Dates are validated by the shared date type. A real time, historical birthplace time zone and finite in-range coordinates are required for houses/rising. Zero coordinates are accepted when actually supplied; missing coordinates are not quietly substituted as a real birthplace.
- Unknown time uses an explicitly labelled noon calculation in the supplied birth zone. A missing/invalid zone uses an explicitly labelled noon UTC fallback. Those cases never establish houses/rising. This boundary also now serves the existing Profile/Explore chart summaries through `CastChart`.
- **Intentional accuracy difference:** a Moon sign without a known time is retained only if the Moon stays in that sign through the entire local birth date. With no birth zone, the Moon is unconfirmed. An unconfirmed Moon is omitted from the wheel, angle list, Big Three and story; the UI explains the missing details. This replaces the older unconditional noon-Moon presentation and prevents a fallback placement from becoming an asserted personal reading.
- First-open tracking is a nonpersonal device preference. No new chart cache, cloud field or deletion workload is introduced.

## Verification

- Shared JVM suite: **69 tests, zero failures**. The new coverage checks 6,084 name/Big Three combinations against Android's actual story source, reading minutes, dignity and filler rules, three dates across UTC/Kolkata/New York, all twelve houses, missing/invalid inputs, uncertain Moon omission and the serialized content boundary. Existing content, reports, engine and offer parity tests run in the same suite.
- `bash scripts/check-chart.sh`: the real shared JSON fixture decodes into all native content models; generation/account races, cancellation, navigation invalidation, failure/retry and first-open persistence pass. This is a host model check, not an iPhone UI run.
- The updated device/arm64-simulator shared XCFramework and final iOS generic-target app build both pass, including the final Moon, ownership and reader-toolbar changes. Logs: `/tmp/orbitara-chart-final-core-build.log` and `/tmp/orbitara-chart-verified-ios-build.log`. No emulator was booted or controlled.
- Whitespace checks pass in the touched iOS/shared source scopes.

## Owner's manual checks

1. From Explore and Profile, open Birth chart on a test profile. Verify the first introduction, swiping, next/close, relaunch behavior and later reopening at each point. Test both readers with light/dark, smaller screens, large Dynamic Type, VoiceOver and Reduce Motion.
2. Tap every planet and house on the wheel and through the list. Confirm the same reader opens, selection stays visible, degrees/retrograde/nakshatra match the source facts, written readings appear where available, and generic filler does not. Check an empty house and a house with several occupants.
3. Remove/omit time, place or zone on isolated test profiles. No rising/house assertion should appear. Test a birth date when the Moon changes signs: its unconfirmed placement and associated angles/story chapter must be absent and the note visible.
4. Open every related article and several Keep reading links; swipe back through the same stack. Open a close angle and verify its personal lead is present. Check reflective copy and source link labels/destinations. Ask only with authorized test accounts and known balances; a selection alone must not send a question.
5. Read the entire free story. Test chapter menu jumps, Start reading, next-chapter lines, the progress bar, Back to my chart and the natal report entry. Confirm every block is legible and the existing report/purchase/restore/PDF behavior remains correct using store sandbox accounts.
6. Navigate away, edit details or switch accounts while the chart is calculating or a reader is open. Old results/readers/questions must not reappear for the new profile. Reopen from the current profile after switching accounts.

Chart print/share studios and introduction wallpaper export were added in the [next chart-studio pass](ios-chart-studio-2026-10-25.md), with their own code/PDF checks and remaining manual acceptance. The [engagement pass](ios-engagement-2026-10-25.md) adds completion review/high-point invite policy. Other image-card surfaces, analytics/reading feedback, chart caching, other Apple integrations and full manual/store/release acceptance remain. The broad acceptance boxes stay open until those checks are completed.
