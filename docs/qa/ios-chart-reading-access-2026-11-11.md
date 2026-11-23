# Birth-chart reading access — 11 November 2026

## Behavior

The active Android reference is `ui/natal/NatalChartWheel.kt`, specifically
`ChartAccess`, `NatalChartExplorer` and `LockedPlacementSheet`. Its rule now lives
in shared `data/chartAccess/ChartReadingAccess.kt`; Android delegates to that
source and includes the source directory directly, as it does for dasha and
daily-reading fallback content.

All chart positions remain visible. Sun, Moon, Mercury, Venus, the Ascendant and
houses 1–4 have free readings. Either Pro or the independent natal-chart unlock
opens the remaining planet and house readings. The free introduction, chart
story and general library articles retain their existing access. A free house's
reading includes the planets in that house, matching Android's house reader.

iOS checks this rule in `ChartReaderSheet` for both initial and pushed planet/
house routes. It reads current account presentation values, including the
existing authorized admin previews. The chart cache never grants access. An
open reader re-evaluates the rule when entitlements change. Account/session or
profile changes hide the old content and dismiss its purchase presentation;
Ask handoffs and new purchase actions also check the original profile session.

The native preview preserves the placement's actual sign, degree, house and
motion, or a house's occupants. It explains the written reading and offers the
existing Pro and one-time natal purchase flows. Checkout is presented at the
reader host so that unlocking can replace the preview without removing the
checkout's presenter. Existing purchase services still verify delivery.

The main chart marks paid readings on the wheel and in its placement/house
lists. List accessibility values explain the required access. Preview content
scrolls, scales with Dynamic Type and supplies heading traits; both purchase
actions have at least 44-point targets.

Pro's shared iOS benefit copy now includes all planet/house readings and full
numerology, both of which have actual Pro gates. Profile and the purchase
confirmation use the same question/reading summary. Downloadable natal,
compatibility and 2027 reports remain explicitly separate from the subscription.
The marketing question allowance remains ten, matching Android and backend
pricing; the live wallet continues to use the server's allowance.

## Verification

- Shared JVM `ChartReadingAccessTest`: two tests pass, covering the complete free
  planet list, case/whitespace normalization, houses, all Pro/natal entitlement
  combinations and repeated expiry/restore transitions.
- Shared JVM `NatalExplorerTest`: all six tests pass, including complete and
  incomplete birth data, chart facts and the JSON boundary.
- Shared JVM `ChartStudioPolicyTest`: all five tests pass, including every
  account/Pro/natal combination for export. Pro alone still cannot export the
  paid natal report.
- `scripts/check-chart.sh`, `scripts/check-account-access.sh` and
  `scripts/check-profile-ownership.sh` pass. These cover chart lifecycle and
  account/profile boundaries; they do not exercise SwiftUI presentation.
- The shared Release XCFramework builds for device and ARM64 Simulator; source
  revision and binary hashes pass the existing framework checks.
- Android `:app:compileDebugKotlin` passes with the shared access source included.
- The generic ARM64 Simulator Release app build passes with the actual shared
  framework and store SDKs. This compiles the new reader/purchase routes without
  launching a simulator or claiming purchase/presentation acceptance.

## Manual acceptance

Verify the chart from both Profile and Explore with a free account, a Pro
account and a one-time natal owner. Check Sun/Moon/Mercury/Venus and houses 1/4
against Mars/Saturn and houses 5/12. Compare the visible positions with the
preview and full reader. Follow a planet-to-house link and a house-to-planet
link so pushed routes are checked as well as wheel/list taps.

In the store test environment, purchase or restore each access option and
return to the originally selected reading. Cancel each checkout and confirm the
preview remains usable. Check Pro expiry and natal revocation while a paid
reader is open, and confirm the independent other entitlement still grants
access. Change accounts or birth details with a preview/checkout open. General
articles, the free story and chart facts should remain available to free users;
Pro alone must continue to leave paid report/PDF export locked.

Check day/night appearance, narrow and landscape layouts, all Dynamic Type
sizes, VoiceOver reading order, lock announcements, back navigation and closing
nested purchase sheets. No emulator was used and no live purchase or account
operation was sent. The broad acceptance checklist remains open for these
manual checks.

## Wheel and large text continuation

The interactive natal wheel now supplies native accessibility buttons for each
drawn planet and, when an Ascendant is available, all twelve houses. Buttons
use the same callbacks as a visual tap, so they enter the existing reader and
access check. Planet labels include the display name, sign, degree, known house
and applicable retrograde status. Selected planets and paid readings carry
explicit accessibility traits/values. Unknown houses are omitted.

The implementation uses SwiftUI's
[accessibility representation](https://developer.apple.com/documentation/swiftui/view/accessibilityrepresentation(representation:))
for custom controls. Actual VoiceOver, Voice Control and Switch Control
behavior still needs manual acceptance. Profile and Welcome use the static
wheel summary and have no wheel tap handler; Profile's surrounding navigation
link retains its own action. The welcome summary continues to identify the
current sky rather than a birth chart.

The reveal stops immediately if Reduce Motion is enabled while the wheel is
visible, and stops when the wheel disappears. A delayed completion from an old
reveal cannot clear a newer reveal's start. Native placement rows switch to
name-above-facts at XXL and larger text sizes, expand vertically and keep
44-point minimum targets. Decorative symbols and chevrons are hidden from
accessibility; the retrograde abbreviation is named in full.

Spoken facts and wheel geometry share the existing valid-body filter. Invalid
Ascendant values are treated as unavailable before geometry converts a sign to
an integer. This prevents a malformed value from crashing or producing house
actions for a chart with no known Ascendant. A real zero-degree Ascendant
remains valid; the existing zero-longitude placeholder rule for planets is
unchanged.

`scripts/check-wheel-accessibility.sh` passes with actual native geometry and
spoken-fact code: normalized signs/degrees, singular degrees, missing/invalid
houses, node motion wording, non-finite values, placeholder/angle filtering,
matching planet hit targets and all twelve house targets at four Ascendants.
The existing chart studio checks also pass for all six paper/size combinations,
vector output, chart/report reference facts and export lifecycle/access rules.
The final generic ARM64 Simulator Release app build passes with these changes.

The first incremental app build reached linking with undefined references to
the wheel's former callback initializers and local generic specializations.
Only the app target's compiled ARM64 objects and Swift module were cleared for
a complete app recompilation; package checkouts, source, settings and emulator
data were retained. The complete recompilation and final link then passed.

Manual acceptance additionally covers exploring/activating the wheel with
assistive technology, returning to the selected row, free and paid targets,
missing birth time (no house buttons), the Profile chart link, the Welcome
summary, narrow/landscape layouts at all text sizes, and enabling Reduce Motion
during the reveal. No device, simulator, purchase or production service was
used by these checks.
