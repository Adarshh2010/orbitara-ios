# Full-page navigation — 8 November 2026

The selected tab's deeper pages now hide Orbitara's custom bottom tab bar. Explore readers,
tools and charts, Profile's pushed pages, and Journal's reader/composer get the full page.
Root tabs retain the bar. Returning to the root restores it; the remaining home-indicator
space belongs to the system.

## Android reference and native implementation

The current sibling checkout is at `48f7220`. Its preceding UI commit `0cbf893` adds
`TabBarVisibility` and `HideTabBarWhile` to Explore, Journal and Profile. That addresses the
same navigation-space problem. The iOS app retains its native `NavigationStack`, system Back
and interactive pop, native sheets, keyboard behavior and scroll physics.

Apple describes [value destinations and observable navigation paths](https://developer.apple.com/documentation/swiftui/understanding-the-navigation-stack):
direct view-destination links do not expose pushed state through a path binding. Profile's
former view-destination links therefore could not reliably determine when a deep page was open.
They now use lightweight typed routes and one exhaustive destination builder. The existing
native destination views, content, access controls, purchase presentation and sheet flows are
reused. Settings are still reached from Profile, with standard Back navigation.

- Explore reports its existing typed path and full-screen wellness presentation.
- Journal reports its existing reader/composer bindings; native dismissal updates those bindings.
- Profile now reports its bound route path. Its invite deep link uses the same path as the row,
  rather than a separate presentation Boolean. A new invite targets one invite page, instead of
  repeatedly stacking copies. Debug page shortcuts use the same routes and respect cancellation.
- `FullPageNavigationKey` carries a value through the view tree. Each retained page has its own
  receiver in `MainTabView`; only the **selected** tab's value controls the dock. A reader left
  open in a background tab does not hide Home/Ask's bar when a link switches tabs.
- There is no process-global visibility singleton or appear/disappear counter to get stuck
  during navigation, modal presentation or retained-tab changes. Profile clears its path on
  account changes; Journal keeps its existing owner-change cleanup.
- Keyboard hiding and full-page hiding compose in one `showsDock` condition. Showing the
  keyboard in a full page and then dismissing it does not independently reopen the dock.
- `NavigationInset` retains the existing geometry-to-UIKit handoff. Removing the bar removes
  its measured additional inset; the system home-indicator inset stays. The new Profile
  destination builder also applies the handoff to pages opened before the root first appears.
- Dock selection color animation now respects Reduce Motion, matching the existing ribbon,
  press and visibility transitions.

## Evidence

- Swift parser checks passed for the changed screen and navigation files, with and without
  `DEBUG` (including Profile's revised debug shortcut).
- `scripts/check-app-links.sh` passed against the real native link/parser/router sources with
  injected dependencies. Coverage includes activity routes, latest-destination wins, invite
  capture and draft-only URL handling. Log: `/tmp/orbitara-full-page-links-checks.log`.
- The generic iOS Simulator **Release SDK build passed**, with zero errors and no warnings
  attributed to the changed screen/helper files. The new visibility helper is included in
  the app's compilation. Existing unrelated asset, FCM and onboarding warnings remain.
  Log: `/tmp/orbitara-full-page-navigation-sdk-build.log`. No emulator was started or controlled.

## Manual acceptance still open

1. From each root, open a pushed page, use Back and swipe Back. Also start then cancel a swipe.
   The dock should restore only when the root is visible; the pushed page keeps its own Back.
2. Open deep Explore, Journal and Profile pages using app links before their first tab visit.
   Check the bottom line, reader toolbar, chart studio actions and large-text layouts.
3. While a deep page is open, use a link/Ask action to switch tabs, then return through an app
   link. Verify the root bar, preserved stack and scroll position. Background tab state must not
   hide the foreground bar.
4. Open a journal composer, save and dismiss it into its saved reader, then go back. Check
   keyboard show/hide, abandoned drafts, account changes and reading links into Ask.
5. Open and dismiss a sheet above a root or deep page, including questions, Pro, portraits and
   the chart reader. Sheets should retain their normal iOS presentation and underlying stack.
6. Check VoiceOver focus when entering/leaving a page, maximum text size, portrait/landscape,
   Reduce Motion while open and split-screen resizing where supported. Build and host link
   checks do not establish these visual/gesture outcomes.

No broad checklist item is marked accepted from this pass. The remaining Android parity audit
also needs the new `48f7220` contextual DailyLoop: the current iOS reminder implementation still
uses two fixed slots, and does not yet implement Android's personal two-or-three-note planning.
The following [question-store design pass](ios-question-store-design-2026-11-08.md) adapts the
newer pack presentation to iOS's existing owned checkout/selection flow; its manual UI/store
acceptance remains separate. The contextual DailyLoop difference remains open.
