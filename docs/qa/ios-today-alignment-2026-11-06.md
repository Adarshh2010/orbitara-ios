# Today and offer alignment — 6 November 2026

## Current Android reference and native behavior

Compared the active Android `TodayHomeScreen`, `HoroscopeCard`, `DailyReadingSelection`,
`RecommendedQuestions` and `OfferRotation` sources. Today retains native SwiftUI navigation,
controls and scrolling sheets.

- More for today shows one action: the reading's nonblank suggestion, otherwise the shared
  daily practice. A refreshed reading can switch between these without requiring the section
  to close and reopen. Completion still uses the existing successful journal-write receipt.
- The selected Sun/Moon/Rising label has an accessible info button. Its native sheet renders
  the actual authored Android basis explanation through shared JSON, with a pushed full
  Sun/Moon/Rising library guide and working related articles. A missing placement gets no
  invented explanation; changing the selected/available placement dismisses the old sheet.
- Question recommendations use the shared exact age-on-date function, including birthday and
  leap-day validation, and the current Pro presentation status. They no longer subtract birth
  year alone or default every Home reader to the free pool. Date arithmetic uses Gregorian
  civil dates. Reduced Motion removes shuffle/featured-question motion.
- Today keeps a 680-point reading column on wider windows while retaining full canvas art.

## Offer frequency and migration

The initial current-source JVM run found one failed parity test: Android's offer cadence had
changed while the shared policy still used the older weighted pool. The shared policy and
native counter bridge now follow the active Android rules: no more than one shown sheet per
local day; notifications take priority while off; other offers pause for three days and three
to five opens; no immediate repetition; invites begin at visit eight and stop after inviting.
Native remote-feature/unknown-entitlement exclusions and the existing invite fatigue gate
remain in force. These rules run on app visits; they do not add a scheduled job or timer.

Counter decoding preserves old visits, next visit, last offer and invitation timestamp. A
previous invitation timestamp suppresses another invite. New shown-day/rest timestamps persist
across reopening. The old format did not record a shown civil day, so migration cannot infer
whether a sheet was shown earlier that same day.

## Verification

- Shared JVM suite passed: **123 tests**, zero failures/errors/skips, including exact birthday
  boundaries and current recommendation/content parity. The updated invitation tests compile
  Android's actual `OfferRotation` with temporary preferences and compare selection and shown
  state across eligibility, visit, last-offer and random-seed combinations. Additional checks
  cover same-day suppression, three-day boundaries, clock rollback, notifications, blocked
  features, visit-eight invites and previous invitations.
- Shared basis-guide tests compile Android's actual `basisNote`, compare all 36 sign/basis
  explanations, verify the linked article exists and reject unsupported/missing placements.
- `bash scripts/check-daily-reading-choice.sh` passed against actual shared JSON, including
  36 guide decodes and temporary preference persistence.
- `bash scripts/check-invitations.sh` passed referral/fatigue checks plus old-counter migration,
  new shared JSON decoding and new counter persistence.
- `bash scripts/check-daily-practice.sh` passed shared fixtures, account/day boundaries and
  independent successful journal completion receipts.
- Shared device/simulator framework rebuild passed and the source-revision guard matched the
  installed artifact: `63530b233013fe0fc862f9e781ecc181c9648ba5e4e2cfb92aebcb17dec24942`.
  This includes the newer Android shared recommendations/content as well as this pass's
  native-boundary guide and offer policy.
- Initial generic SDK build caught the default argument calling an actor-isolated local-day
  helper. The pure date helper is now explicitly nonisolated. The invitation host checks passed
  again, and the follow-up generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0) in
  `/tmp/orbitara-today-alignment-fixed-sdk-build.log`. Source/bundled revisions still matched
  afterward. Existing Separator asset-name and Firebase token deprecation warnings remain.
  The ChartReveal method-reference actor warning was also resolved without changing its math.

Logs: `/tmp/orbitara-today-alignment-shared-tests.log` (initial failing parity evidence),
`/tmp/orbitara-today-alignment-shared-verified.log`,
`/tmp/orbitara-today-alignment-choice-checks.log`,
`/tmp/orbitara-today-alignment-invitation-checks.log`,
`/tmp/orbitara-today-alignment-practice-checks.log`,
`/tmp/orbitara-today-alignment-core-build.log`, `/tmp/orbitara-today-alignment-sdk-build.log`,
`/tmp/orbitara-today-alignment-fixed-sdk-build.log`,
`/tmp/orbitara-today-alignment-invitation-final.log`.

## Manual acceptance

Verify one-action fallback and journal completion, refreshed reading replacement, Sun/Moon/
Rising info and missing-time fallback, guide/related-article navigation and Ask dismissal,
Pro/free suggestions, both themes, large text, VoiceOver, Reduced Motion and iPad widths.
Use controlled local dates/test identities to verify daily offer limits, three-day rest,
permission changes, real store ownership, dismissed/reopened sheets and invitation history.

No emulator was used. Tests used temporary preferences, fake transports/accounts and local
fixtures; no production account, journal, cloud data, notifications, purchase, analytics, domain,
deployment or recurring automation was changed. Manual acceptance remains open.
