# Inline chart reading actions — 7 November 2026

## Change and Android reference

Reviewed the active Android Profile chart section and `ChartReadingActions.kt`, including
commit `2c5277b`. Android now places its free reading/full-chart actions directly below the
Profile wheel. iOS previously exposed the free story only after opening the chart explorer,
whose two actions occupied a persistent bottom area unless manually hidden.

The shared native `ChartReadingActions` component now appears beneath the wheel in Profile
and in the Birth chart list. The free action includes the real story's reading time and opens
the existing authored story reader. The full-chart action opens the existing poster/report
studio, using the current account's natal entitlement for its label. The studio's actual
purchase/export authorization remains authoritative; this component grants no access.

The actions scroll with their section. There is no fixed action area, close control or new
hide preference. The old `orbitara.chart.barClosed` value is no longer read; no production
preferences were removed. Returning from a reading, purchase sheet or PDF returns to the
same native page without recreating an action overlay. The existing chart introduction,
planet/house readers, Western/Vedic picker and Library report destinations remain reachable.

Profile reuses its current chart snapshot instead of recalculating the story for an action.
The new reader is dismissed when the profile, account or selected tab changes. Existing
`ChartPageModel.current(for:)` checks suppress an older profile/account snapshot. The native
reader and studio reuse their current navigation, entitlement and delivery flows.

## Component pattern

| Element | Behavior | Accessibility |
| --- | --- | --- |
| Read more about you | Opens the free story; subtitle shows its actual minutes | Combined title/time button, explicit reading hint, at least 52 pt high |
| Open / Unlock your full chart | Opens the existing gated studio | Existing primary button, wrapping Dynamic Type text and at least 48 pt high |

Heading text uses the upright editorial token. The two actions stack vertically; text can
grow vertically without a fixed row height. They remain independent controls inside a List.

## Verification

- `bash scripts/check-chart.sh` passed real shared chart/story JSON and production model
  behavior for profile edits, account changes, canceled/late calculations, retries and
  introduction persistence. Log: `/tmp/orbitara-inline-chart-checks.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0):
  `/tmp/orbitara-inline-chart-sdk-build.log`. The shared action component and both host
  screens compiled. Native sheet/List behavior still requires the manual checks below.
- Source review confirms both hosts use the same component, the old fixed bottom area and
  hide control are removed, and full-chart navigation still enters `ChartStudioView`.
  No new unit tests mirror the reversible layout change.

## Remaining manual acceptance

Open the free story directly from Profile; use chapters and return. Open the studio from both
Profile and Birth chart as an owner and non-owner, close its nested purchase/PDF sheets and
return. The actions should stay under the wheel and should never cover its controls or the
tab bar. Check the free and full actions independently inside the List, at maximum text size
and with VoiceOver. Switch tabs/accounts or edit the profile while a reader is open.

No emulator was launched or controlled. No real account, purchase, export, preference or cloud
operation was used by verification. Compilation and model fixtures do not establish native
sheet/list interaction acceptance, and no acceptance checkbox is ticked by this pass.
