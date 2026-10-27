# iOS continuation — Home and Ask

Emulator work remains cancelled at the owner's request. This pass uses code builds and offline automated checks. No microphone was opened and no paid question was sent during verification.

## Added

- Home's compact **Today** bar fades in over the first 56–92 points of scrolling, matching Android's `TodayCompactBar`. Its background covers the status area, it follows the existing theme/type tokens, and its duplicate heading is hidden from VoiceOver until visible.
- Ask's composer now has question ideas on the left and microphone/Send on the right. Ideas use the existing searchable library and insert an editable draft. The existing **Every question** action keeps its direct-Ask behavior.
- Native voice input uses Apple's microphone and speech-recognition permissions. It shows live words, Done, a review step and **Use question**. Denied permissions offer Settings; restricted/unavailable capture leaves typing available. Backgrounding, closing the sheet, switching tabs/accounts or receiving a new Ask prefill cancels capture. Old callbacks cannot overwrite a later recording or draft.
- Capture stops after 55 seconds. Done stops microphone capture immediately and waits at most 1.2 seconds for final recognition, then offers the last partial words for review. An interruption with no words offers retry; already heard words remain available for review. Nothing automatically submits a question.
- The recognizer prefers on-device processing when the selected phone language supports it. Apple's recognizer may otherwise require a connection. Permission and sheet copy explain Apple processing. Audio is streamed in memory to the recognizer; Orbitara doesn't save recordings or send audio to its backend.
- Love's empty state now offers **Someone specific? / Add someone / Or, just you**, using Android's wording and the existing person editor. The topic rail identifies the current person and opens the editor. Existing person-change restrictions/purchases still apply.
- Ask's loading mark matches Android's planet-on-an-orbit geometry and 2.4-second cycle. Reduce Motion holds it still at 38°. Its animation clock pauses while Ask is hidden or the app is inactive. Topic and Home deep-link scrolling honor Reduce Motion.
- Pending Ask requests now carry their original Firebase account through the backend client's token lookup and 401 retry checks. A changed account prevents submission and ignores old answers/allowance updates. Retry retains the exact original payload, language, facts and request ID.

## Deliberate native differences

- Android's voice sheet automatically submits after a short countdown. On iOS, **Use question** places the transcript in the composer for editing; the reader taps Send to spend a question. There is no countdown or automatic purchase/Ask action.
- Speech recognition uses the phone's current language/locale. The **Ask language** setting continues to select the answer language; it doesn't change the phone's dictation language.

## Automated verification

- `bash scripts/check-voice.sh`: production voice state machine against a fake speech driver, compiled in Swift 6. Covers permissions/restrictions, partial/final results, explicit one-time draft handoff, duplicate Done, stale callbacks, cancellation during permission, retry races, interruptions, no-speech timeout and transcript length bounds.
- `bash scripts/check-ask-model.sh`: production Ask model with offline boundaries. Covers frozen retry bodies, duplicate sends, account changes before task execution/during token lookup/after response/before retry, sign-in and Pro gates, input limits, status notices, topic histories and the four-turn history bound.
- Existing Ask parser, app-link, palm lifecycle/photo/session and backend identity checks pass. All HTTP and microphone boundaries in these tests are fake; no billable service is called.
- Generic iOS Simulator **build only** passes, including the app and widget extension. No emulator boot, installation or launch. Final log: `/tmp/orbitara-voice-home-final-build.log`.
- Plist validation and whitespace checks pass. The existing generated `Separator` color-name warning remains.

Apple API references: [live recognition](https://developer.apple.com/documentation/speech/recognizing-speech-in-live-audio), [speech permission](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition), [audio buffer request](https://developer.apple.com/documentation/speech/sfspeechaudiobufferrecognitionrequest).

## Owner's manual checks

1. On Home, scroll down, return to the top and pull to refresh. Check the Today bar, status-area coverage, light/dark appearance, large text and the Moon widget/deep-link scroll target.
2. On Ask, use the compass button to pick an idea. It should fill the field and wait for Send. Type and erase words: the trailing control should switch between Send and microphone. Check the keyboard and floating dock spacing on smaller phones and large text.
3. Tap the microphone; allow both permissions, speak, tap Done, then Use question. Confirm the transcript is editable and the question balance is unchanged until Send. Try a full sentence in the phone's selected language. Test on a physical iPhone; a build alone cannot establish microphone/recognition availability.
4. Deny microphone or speech access, test Settings recovery, then try offline. Check unavailable/restricted service behavior and type a question instead. Voice recognition availability differs by device, language and connection.
5. Cancel mid-recording and during a permission prompt. Try repeated recordings, a phone/audio interruption, headset route changes and backgrounding. Recording should stop, and an old session must not repopulate the composer. After returning from Settings, reopen voice input.
6. Open Love without a person, add someone and inspect the topic rail. Change the person using an eligible account and verify the existing server limit/purchase flow. Solo Love questions must remain accessible without adding anyone.
7. While an Ask response is loading, switch accounts. The previous answer and balance must not appear in the new account. Use an authorized test account if sending a real question; automated checks did not consume allowance.
8. Enable VoiceOver and Reduce Motion. Confirm readable sheet status/errors, labels for ideas/microphone/Send, large buttons, a stationary orbit, and instant topic/deep-link scroll transitions.

## Remaining work

Home banners/announcements and offer rotation, full Ask visual parity, referrals/invites, avatar/membership/print screens, remote flags, analytics/crash reporting, history/cache gaps and the remaining Apple integrations still need work. Broader device/accessibility and store sandbox acceptance remains manual. App Store/RevenueCat setup, provider activation, signing and push credentials require the owner's accounts. Domain/password-reset sender work remains with the owner.

The broad acceptance boxes in `PORTING.md` remain unchanged: their definition requires runtime and visual comparison, which has been deferred. Their percentage is not a measure of implemented code.
