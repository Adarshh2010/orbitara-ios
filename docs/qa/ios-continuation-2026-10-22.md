# iOS continuation — 22 October 2026

## Implemented in this pass

- Ask answers can be saved once into Journal and shared through the system share sheet. Saved entries retain their question and use Android's `ask:` identifier convention.
- Ask language preference (English, Hinglish, Hindi, Spanish, French, German, Portuguese); subsequent requests include the selected language. Suggestions and chart context include Your person.
- Home: Sun/Rising reading selector when a verified rising sign is available, reading sharing, a retry state, navigation to Your person and Journal, widget setup instructions, and a working profile avatar button.
- Profile: name editing and filling missing birth time/place, with confirmation before newly supplied birth details become locked.
- Onboarding: replaced the offer placeholder with the existing Pro paywall and an explicit skip action.
- Completed the draft streak restoration flow against `/streak/restore`, with payment confirmed by the server before local progress changes. Added account guards for delayed streak and partner responses, and calendar weekday alignment/accessibility.
- Journal: preserve unreadable files, roll back deletion markers when writes fail, and write an empty cloud journal when the final entry is deleted.
- Cloud restore: discard results after the Firebase account changes.

## Verification

- Ask parser checks passed: metadata, legacy replies, malformed responses, deduplication, and limits.
- Production streak-store checks passed: same-day idempotence, clock rollback, freeze spending and earning, insufficient freezes, recovery expiry, vacation coverage, and clearing on sign-out.
- Final iPhone 18 Pro simulator build succeeded (`xcodebuild`, 22 October 2026). Build log: `/tmp/orbitara-final-build.log`. Source whitespace checks passed.
- Simulator verification is blocked: the first attempt remained at the Apple startup logo; the second reported booted but app installation stalled for more than eight minutes. Native UI automation also returned `Sky Computer Use service startup request failed`. The stalled install and simulator were stopped without erasing device data. New screen interaction, VoiceOver, large-text and screenshot checks remain unverified.
- No production purchases, paid Ask requests, or account deletions were performed.

## Completion basis

The inherited PORTING.md checklist contains 46 completed and 32 open groups (46/78 = 59%). These are unequal feature groups, so this is a rough checklist percentage, not an effort estimate or release-readiness score. New screens remain pending visual validation rather than being prematurely checked off.

Still open: full reports and report purchases, credit packs, partner-change paywall, Palm, Orba/Sound, remaining Home/Ask enhancements, complete accessibility/motion parity, Live Activities, push, analytics/configuration, and release testing. Apple/Firebase provider, App Store/RevenueCat products, signing, and APNs account setup remain owner-dependent. Domain and reset-email sender configuration were intentionally left for the owner as requested.
