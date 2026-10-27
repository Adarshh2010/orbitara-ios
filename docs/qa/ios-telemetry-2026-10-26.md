# iOS reporting continuation — 26 October 2026

This pass adds the reporting infrastructure and core event wiring. It does not close the broad analytics/Crashlytics acceptance item or claim complete Android event coverage. Emulator work remains cancelled; no production events, SDK crash reports, purchases, account deletions or symbol uploads were executed.

## Implemented

| Path | Native behavior |
| --- | --- |
| Startup and foreground | Initialize after Firebase configuration; report supported screen views and foreground sessions; avoid inventing a new-install event for an installation with existing Orbitara state |
| Authentication | Confirmed email/Google/Apple signup/login only; reporting identity follows the current UID |
| Onboarding profile | Emit the birth-profile milestone after the profile save; no profile values are attached |
| Ask | One started intent per accepted question, one completion for a valid answer; retry retains the existing paid request and does not duplicate the started/completed event. Only authored category labels, bounded character count and timing are recorded |
| Today | First insight and daily-card use are deduplicated per account and local date, independently of view refreshes |
| Chart, compatibility, Tarot | Typed feature/screen events on the implemented entry paths; no positions, partner identity, card question or interpretation is attached |
| Journal | Successful create/update events after saving; no entry text, mood or date is attached. Failed saves can report a fixed technical code |
| Paywalls | Impressions and dismissals use surface/trigger fields. Converted visits and account changes cannot become false abandonment events; elapsed time is bounded |
| Checkout | Log initiation immediately before the SDK checkout; separate cancelled/error callbacks, store completion and server-confirmed access. Keep real price/currency together, or omit both. Callback events use a custom name instead of manually double-booking Firebase's automatic store revenue |
| Restore | Subscription restore reports its confirmed known access and bounded active entitlement count; no receipt or transaction ID is attached |
| Backend | Fixed route names, response status and bounded duration; stale account responses cannot emit measurements. The event-upload endpoint cannot recursively measure itself. Network/server failures use categorical nonfatal codes |

The implementation uses Firebase products from the existing resolved package version. `FirebaseAnalyticsCore` provides the API without the advertising-ID component; IDFV collection and ad-personalization signals are disabled. App-delegate URL proxying and automatic screen reports are disabled. The existing explicit Google sign-in/app-link handlers remain in place; complete question-bearing URLs are not forwarded to Analytics. These choices follow [Firebase collection controls](https://firebase.google.com/docs/analytics/ios/configure-data-collection) and its [manual lifecycle/URL integration reference](https://firebase.google.com/docs/reference/swift/firebaseanalytics/api/reference/Categories/FIRAnalytics%28AppDelegate%29).

## Controls and account lifecycle

- Profile → Usage and diagnostics exposes independent usage and crash switches. Choices persist on this installation. Fresh Debug installations default off; Release installations use the Android-style enabled default unless the owner/user has changed that preference. SDK collection is disabled in `Info.plist` until these saved choices are applied.
- Only typed event factories reach Firebase. There is no arbitrary raw error/message/breadcrumb API. The SDK identity is a deterministic hash of the Firebase UID, and is cleared/reset on logout/deletion; this is still account-linked reporting, not a claim of anonymous data.
- Backend operations use the existing authenticated `POST /events` contract and `platform: ios`. Queues are account-specific, capped at 200, persisted with complete iOS file protection and excluded from backups. They send at most 50 events per request and no more than once per 60 seconds; a batch is dropped after three failures. First-session local events may bind once to that session's initial UID; post-logout local events cannot be adopted by the next account.
- Every upload captures its UID and generation. Late completions after switching accounts, clearing data or disabling usage cannot acknowledge, retry or recreate another queue. Events appended during an upload survive acknowledgement of the older batch.
- Turning usage off deletes queued usage on this phone. Turning diagnostics off stops new custom nonfatal reports and requests removal of unsent Crashlytics reports. Firebase documents that disabling automatic crash collection becomes fully effective on the next launch; the UI says so. See [Crashlytics collection controls](https://firebase.google.com/docs/crashlytics/ios/customize-crash-reports).
- The context includes app version/build, locale, optional two-letter phone region and time-zone offset. Install source is honestly `unknown`; there is no invented campaign or SIM/device-name collection. Firebase's own SDKs also collect operational/automatic data when enabled; these custom field restrictions are not a promise that SDK reports contain only the custom fields listed here.

## Release symbols

The app target has a final, archive-only Crashlytics phase with Firebase's required dSYM, executable and bundled-config inputs. `scripts/upload-crash-symbols.sh` additionally requires all three: `ORBITARA_UPLOAD_CRASH_SYMBOLS=YES`, Release configuration, and `iphoneos`. The default is `NO`; normal builds and simulator-target builds do not upload symbols. The owner can opt in through a release build setting or the local secrets override after enabling Crashlytics. No upload was run in this pass. See [Firebase's symbol setup](https://firebase.google.com/docs/crashlytics/ios/get-started).

## Verification

- `bash scripts/check-telemetry.sh`: native queue/SDK-adapter fakes cover disabled defaults, persistent switches, screen/day/session deduplication, bounded FIFO/retries, signed-out behavior, concurrent flushes, acknowledgement during writes, account/cleanup/opt-out races, hashed SDK identities, restored/oversized/foreign queues, private-field rejection, product/price validation and paywall outcomes.
- The actual existing backend `parseBody` accepts **all 55 native event fixtures across two batches**, including the reading-kind schema. No endpoint or database was contacted.
- Symbol-upload guards pass five fake-SDK cases, including default-off, Debug and simulator exclusions. The positive case executes only a temporary fake script.
- Ask model regression checks pass with explicit measurements proving one intent/answer across retries. Backend identity/deletion regression checks pass with HTTP intercepted locally; event uploads produce no recursive metrics and pre-send account failures produce no metrics.
- Existing question-pack and one-time-product catalogue parity checks pass against Android and backend source.
- Generic iOS simulator-target build succeeds with the real Analytics/Crashlytics modules linked. The reporting initializer warning discovered during the first compile is corrected. No emulator was booted, installed, launched or controlled.

Logs: `/tmp/orbitara-telemetry-native.log`, `/tmp/orbitara-telemetry-ask-regression.log`, `/tmp/orbitara-telemetry-identity-regression.log`, `/tmp/orbitara-telemetry-catalog-regression.log`, `/tmp/orbitara-telemetry-verified-ios-build.log`.

## Remaining reporting and manual acceptance

1. Complete the active Android event audit for onboarding steps/completion, plan selection and CTA availability, streak outcomes, reading feedback, sharing, notification opens and other feature entry paths. Those Android call sites are present; they are not all instrumented by this pass. One-time-product restore instrumentation also needs coverage beyond the existing subscription restore event.
2. In an isolated test installation, enable collection deliberately and verify Firebase DebugView/Crashlytics and the Control Center's `ios` dimension. Test normal startup, background/foreground, logout/switching, relaunch/offline retry and both settings. Development default-off behavior was tested with fakes, not by running Firebase.
3. Test all checkout outcomes using App Store sandbox configuration: store cancellation/error, receipt accepted before delivery, successful delivery, restore and account changes. Confirm automatic Firebase store revenue appears once and matches the App Store's currency; the custom callback event is separate.
4. Verify a Release archive's actual dSYM phase, Firebase console activation and a deliberate crash on a test device, with correct readable symbols after relaunch. No forced-crash control was added to shipping UI.
5. Complete the aggregate SDK privacy-manifest/App Store privacy-label audit using the actual release configuration. Account-linked usage, purchase activity, identifiers and diagnostics must be described accurately; no store declaration was changed here. Future APNs/phone-auth work must provide its explicit lifecycle callbacks because app-delegate proxying is off.
6. Check Profile controls, text size, VoiceOver, navigation and localized copy manually. Live Activities, admin tools, the remaining Apple integrations and broader device/store/release acceptance remain unfinished. Domain/sender work remains with the owner.
