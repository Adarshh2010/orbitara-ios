# iOS data collection declarations — 8 November 2026

The app manifest now describes the first-party data paths below, in addition to its
required-reason APIs. The widget has an explicit empty collection list: its snapshot is
read from the same App Group, and its sky calculations are local. This is a source audit
and a bundled-resource check, not a submitted App Store privacy label or a live traffic audit.

## Classification basis

Apple defines collection in terms of off-device access that outlasts servicing a real-time
request. Optional features still count when used. Apple's own framework/service collection
does not become the app developer's collection merely because the app uses that service.
See [App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/).
The manifest uses Apple's [data types](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype)
and [collection purposes](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatypepurposes).

All fourteen first-party declarations are linked to the user: these paths can be associated
with a Firebase account, authenticated request, installation or purchase identity. Hashing a
UID for reporting does not establish that its events are anonymous. Collection entries describe
the union of supported flows; not every account uses every feature.

The app declares no tracking or tracking domains based on the inspected client paths: advertising
consent is denied, advertising personalization is disabled, and there is no app IDFA collection
or ad-network integration. This does not certify uninspected provider/dashboard integrations.

## Data inventory

The type suffixes below follow `NSPrivacyCollectedDataType`. Purposes are app functionality
(`F`), product personalization (`P`) and analytics (`A`).

| Type | Purposes | Concrete source and use |
| --- | --- | --- |
| Name | F, P | `AuthService.onAuthenticated`, `CloudBackup.sync`, `AskContext.build`, report facts and `PalmSession.body`; account/profile restoration and personalized readings, including the saved person's name. |
| EmailAddress | F | Firebase email/federated authentication and the identity mirror in `users/{uid}`. No email is attached by the custom telemetry adapters. |
| CoarseLocation | F, P, A | User-entered birth city is saved in the cloud and sent in Ask context. Reporting sends a locale-region country code; Firebase Analytics also has SDK geographic handling. This is not permission to track the device's current location. |
| PhotosorVideos | F, P | `PalmSession.body` sends the selected compressed JPEG to `/palmistry`, which forwards it to OpenRouter's vision provider. No ephemeral-only exemption is assumed without a verified provider retention policy. |
| Hands | F, P | Palm responses contain approximate crease traces and descriptive metrics. The backend can persist the normalized response in the UID-owned question ledger for replay. This is symbolic photo interpretation, not identity recognition. |
| OtherUserContent | F, P | Questions, limited conversation history and reading context go to `/ask`; journal writing is backed up and revision-synced to Firestore. Saved person details and generated/purchased report content also belong to these account features. |
| UserID | F, A | Firebase UID is the account key for Firestore, authenticated backend calls and RevenueCat login. Analytics/Crashlytics receive a deterministic coded UID. Backend operations use the original authenticated account. |
| DeviceID | F, A | Permission-gated APNs/FCM registration token is stored under the signed-in user's document. Reporting SDKs also use installation/app-instance identifiers. Disabling IDFV is not a declaration that no installation identifier exists. |
| PurchaseHistory | F, A | RevenueCat receipt validation, entitlements, restore and dashboard reporting; backend purchase reconciliation and question-pack delivery. No card or bank details are collected by the app. |
| ProductInteraction | F, A | Feature/screen visits, reading and notification interactions, categorical checkout outcomes, streak/check-in state and bounded reporting queues. |
| CrashData | F | Crashlytics when diagnostic collection is enabled, with a coded account identity. |
| PerformanceData | F, A | Bounded request/answer durations in `ProductEvent.backend`/`answer`; backend per-call latency/token/cost bookkeeping. No Firebase Performance SDK is claimed. |
| OtherDiagnosticData | F, A | Fixed nonfatal operation/failure codes, bounded HTTP status, SDK device/OS context and server request outcome metadata. |
| OtherDataTypes | F, P, A | Birth date/time, gender, profession, focus, optional life score and calculated chart facts; locale/time-zone/app-version context in reporting. No raw birth-profile fields are added by the custom reporting adapters. |

The manifest is an aggregate description, not a replacement for individual SDK manifests.
[Firebase's disclosure guide](https://firebase.google.com/docs/ios/app-store-data-collection)
explains that SDK manifests describe default/always-collected data and that developer-added
Firestore fields need their own assessment. In particular, generic Auth SDK phone-number
declarations do not mean this app offers phone sign-in. RevenueCat's
[Apple privacy guide](https://www.revenuecat.com/docs/platform-resources/apple-platform-resources/apple-app-privacy)
requires purchase history for both functionality and analytics; using Firebase UID as its
customer identity makes that history linkable to an account.

## Observed transmission and retention boundaries

- **Ask:** `AskModel` sends prompt, categorical topic, language, reviewed history and
  `AskContext`'s name/birth/profile/calculated-chart details. In the sibling backend,
  `services/askLogService.js` writes UID, question, answer, category and technical outcome
  metadata to `ask_logs`, with an `expireAt` value thirty days after creation. This is a
  requested TTL, not proof the deployed Firestore TTL policy exists or deletes on time.
  Separately, `questionService.saveLedgerResponse` keeps paid response replays.
- **Journal:** `CloudBackup.sync` can include up to 700 KB of journal JSON. The actual
  `FirestoreJournalClient.upload` sends entry text in versioned chunks, plus mood, excerpt,
  revision and timestamp metadata. These features are independent of reporting switches.
- **Reports:** the phone sends computed facts to `report-writing`. Its backend stores
  generated report content under `users/{uid}/reportWriting`. The inspected JSON builders
  serialize signs, houses, dates and names; latitude/longitude inputs are used in local
  calculation rather than included as raw coordinates in those fact payloads.
- **Palm:** the request includes JPEG, first name and optional reader gender/goal. The
  inspected backend vision request contains no explicit per-request `provider.zdr` or
  `provider.data_collection` restriction. Account-level settings may still apply; they
  were not read or changed. OpenRouter documents
  [provider-specific retention](https://openrouter.ai/docs/guides/privacy/provider-logging)
  and [ZDR controls](https://openrouter.ai/docs/guides/features/zdr). Do not claim photos
  are never retained, never used for training, or deleted on a particular schedule without
  checking the actual route/provider/account policy. Normalized traces/readings, not the
  original JPEG, are included in the inspected backend replay write.
- **Voice:** `AppleVoiceInput` supplies microphone buffers to Apple's Speech framework.
  It requests on-device recognition where supported and may use Apple's service otherwise.
  The app does not save audio or upload it to Orbitara's backend. Reviewed transcription
  becomes ordinary Ask text only on submission. No app audio-collection entry is inferred
  solely from Apple's processing. Keep both microphone/Speech permission descriptions.
- **Reporting:** Info.plist starts SDK collection disabled, but `Telemetry.shared` explicitly
  enables usage and diagnostics by default in Release; Debug defaults off. Saved choices
  override those defaults. The custom event factories accept categorical fields and bounded
  counts, not private writing, photos, receipts, tokens, emails or raw URLs. Settings now
  explains the difference between optional reporting and functional account/reading data.
- **Widgets/Live Activities:** the extension reads a name/sign/reading/birth-coordinate
  snapshot from the App Group and renders/calculates locally. Sharing data between the
  containing app and its extension is not itself off-device collection. No extension
  network client or reporting SDK was found in its Swift sources.

## Verification

- `scripts/check-telemetry.sh` passed against fake identities, isolated preferences/files and
  an injected reporting adapter. It covered opt-out queue/in-flight behavior, account changes,
  bounded values, private-field rejection and notification attribution. The actual local
  backend parser accepted all **72 event fixtures**. Symbol guard checks used a fake SDK;
  no event, crash or symbol was uploaded. Log: `/tmp/orbitara-privacy-telemetry-checks.log`.
- The resource checker now rejects unknown/duplicate collection types, repeated purposes
  and per-type tracking without the root tracking declaration, in addition to its existing
  source/bundle equality and required-reason structure checks.
- The generic iOS Simulator **Release build passed**, with zero errors; no simulator was
  booted, installed or launched. Log: `/tmp/orbitara-collection-privacy-sdk-build.log`.
  Known warnings remain for the generated `Separator` asset name, the deliberately retained
  FCM token API and existing onboarding actor-isolation calls. This is not a signed device archive.
- Both built manifests match their sources: app **14** collected-data categories, widget
  **0**, with tracking false in each. All **38** bundled manifests passed the tightened local
  structure checker. Log: `/tmp/orbitara-collection-privacy-resources.log`. This proves
  resource packaging and allowed-value structure, not complete disclosure or Apple approval.

## Still required before distribution

1. Review the exact deployed backend, provider retention/routing, optional logging and
   Firebase/RevenueCat integrations. Local sibling source does not prove production state.
   Verify retention/deletion for Ask logs, replay ledgers, journal revisions, reports,
   diagnostic history and SDK records; do not promise a single blanket deletion schedule.
2. Review free-form Ask/journal usage and current authored prompts for additional sensitive,
   health or financial data categories. `OtherUserContent` describes the text channel; it
   does not certify that every possible private detail has no more specific classification.
   This pass does not claim the fourteen types are exhaustive for every deployed service.
3. Generate/review the signed archive's aggregate privacy report and complete App Store
   Connect's actual privacy questionnaire and hosted policy. No public declaration or
   policy was changed by this pass. Inspect real traffic only in an authorized test setup.
4. Manually check the settings page at large text sizes and with VoiceOver, actual SDK
   reporting settings across relaunch and the permission-gated voice/photo flows. Emulator
   work remains cancelled. No checklist acceptance box is closed from these code/build checks.
