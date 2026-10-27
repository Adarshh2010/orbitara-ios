# iOS continuation — image-sharing studios

Emulator work remains cancelled. This pass adds code, generic-target builds and host-rendered fictional-profile proofs. No real share, Photos addition, production file export, question, purchase, journal edit, deployment or domain change was executed.

## Added

- **Days in tune:** the real streak card, with the current run, optional name, personal best when larger, ember mark and Orion print. The entry opens the actual artwork studio rather than a generic invitation.
- **Ask:** an answer opens a reading card. It starts with Android's highlight choice and supports All of it or edited words, the actual supplied evidence receipt and the reader's constellation. The question itself is not automatically included.
- **Today:** a day card containing the sign, date, headline, Lean into and Let go of, plus a separate editable reading card. Existing full-text sharing remains available.
- **Compatibility:** a card with both signs' original prints, overlapping rings, the real score, angle/degrees/verdict and four facets. All values come from the same shared engine and couple inputs as the screen. Names are off by default (“Me & You”); the optional caption starts anonymously as well.
- **Daily Tarot:** the actual drawn card, numeral/arcana, original native face geometry, meaning and the shared authored reading. A three-card spread does not pretend to share one representative card. All 78 daily cards are supported.
- **Journal:** Share an excerpt opens a separate editable 280-code-point selection. Date is off by default. The original journal entry, its prompt, name and hidden text do not enter the bitmap. Rendering must fit every selected journal character; it fails rather than silently dropping chosen words. Whitespace is normalized as on Android.

Every studio has Story (1080 × 1920), Post (1080 × 1350), day/night, optional names where applicable, an editable caption, explicit Share, Files and add-only Photos actions, retry and failure messages. Post preserves the story safe band with a crop at y=240. The preview, staged PNG file and Photos data use the same selected image bytes. Share hands that PNG file and the chosen caption/public homepage link to the native composer. Recipient apps can subsequently process the file themselves.

## Implementation and boundaries

- Android's actual pure markdown/plain-text, first-sentence and Unicode journal-excerpt functions are compiled as test references. The common Kotlin policy owns content selection, name/date inclusion, existing card/compatibility facts and JSON. The deliberate extra guard avoids splitting a supplementary Unicode character at a headline cut.
- Native CoreGraphics/CoreText renders with the original fonts, approved logo, original day/night engravings and bundled real-star/constellation catalog. Cards use ShareCardKit's stock/accent colors and safe band. No generated replacement asset or random starfield was added.
- Text shrinks to its allowed floor and may end in an ellipsis on bounded reading, evidence, name and Tarot areas. The studio explains that long readings can be shortened; its image is the export. Journal selected words have the stronger all-characters-fit requirement.
- Rendering runs on a background worker after a short edit debounce. The model invalidates old images on option changes/cancellation, coalesces duplicate refreshes and rejects results from another UID or an old render. Export actions require the current owner, tab, foreground scene and selected image. A sheet closes if its underlying content or account changes.
- Files and sharing stage protected PNGs in the existing per-account export folder and dispose them on dismissal or invalidation. Photos permission is explicit and the selected owner/image is checked again afterward. Actual composer appearance records invite fatigue; no action claims a message was delivered. Files success waits for the picker callback.
- Generic image cards do not alter chart purchases. The paid natal-card/PDF gates remain in their separate studio and were rechecked after moving the shared color helper.
- iOS uses its native share composer rather than Android package-specific WhatsApp/Instagram intents or Meta configuration. The existing public homepage is appended to the chosen caption; dedicated invite cards retain their existing registered referral-code flow. No new domain association or server redirect was configured.

## Verification

| Check | Result |
| --- | --- |
| Shared JVM suite | **81 tests, zero failures/errors/skips**. Includes actual Android text/excerpt references, privacy of hidden fields, invalid data, all 78 daily Tarot cards and all 144 sign pairs with the screen's existing compatibility engine |
| `scripts/check-share-cards.sh` | **36 real PNG renders**: nine normal/long/Unicode/named cases × day/night × Story/Post; dimensions, approved assets, safe/nonoverlapping text, bounded size, journal character preservation and name/date defaults pass |
| Crop comparison | Story crop and Post decoded to the same RGBA format and sampled for pixel equivalence (one-level raster tolerance); original raw ImageIO provider layout was unsuitable for direct comparison |
| Native model | Option edits, stale accounts, cancellation, duplicate refreshes and failed-render/retry state pass with suspended injected renderers |
| Chart studio regression | All six print combinations, complete reading/PDF text, vector-only logo-free covers, reference disclosures, paid artifact/ownership and lifecycle checks still pass |
| Shared XCFramework | Device and arm64-simulator frameworks built successfully; no emulator launched |
| Generic iOS build | Passes with the new studio, renderer, entries, shared content, PNG-file handoff and final accessibility hint (`/tmp/orbitara-share-cards-accessible-ios-build.log`) |
| Visual proof review | Streak, long named streak, short/long reading, day, English journal, Hindi/emoji journal, compatibility and Tarot images inspected. Ellipses are explicit; no clipped/overlapping selected journal words or missing glyphs observed |

Selected fictional-profile proofs are in [previews/share-cards-2026-10-26](previews/share-cards-2026-10-26/). These are actual renderer outputs, not simulator screenshots. Fonts may differ slightly between the host's registered default variable-font axis and the app's configured axis; device/UI verification remains manual.

## Owner's manual checks

1. Open every entry above. Confirm current facts, first highlight, captions and evidence. Switch day/night and Story/Post; compare preview with Files/Photos/share output. Test narrow screens, large Dynamic Type and VoiceOver. Controls remain native and scalable; export typography is intentionally fixed.
2. Turn names on/off for long and non-Latin names. Birth dates, times, coordinates and hidden journal prompts must not appear. Journal date starts off. Edit the excerpt and verify the original entry remains unchanged; test 280-code-point Hindi/emoji/CJK content. Blank words must not export.
3. Test All of it, a long reading, evidence, long labels and explicit ellipses. Only the visible image text is on the card; the private full reading must not be appended to the outgoing caption. Edit or erase the caption independently.
4. Check compatibility for several known pairs and Tarot major/minor cards. Scores/facets/card identity must match the current screen. Three-card spreads should have no misleading single-card share action.
5. Change controls quickly, dismiss during rendering, switch accounts/tabs, change Your person or edit/delete the originating entry while open. Old render/image/file actions must not reappear for the new source or account. Test restoring from background and Photos permission denial/Settings authorization.
6. On an isolated test device, cancel and complete the Files picker and share composer, try destination apps and verify an actual Photos addition. Confirmation messages must match the actual result. These native delivery paths were not executed here.

## Remaining

Personalized daily practice was added in the [next Home pass](ios-daily-practice-2026-10-26.md). Final active-screen sharing parity, Tarot history, chart caching, admin tools, analytics/Crashlytics, additional Apple integrations and full device/store/release acceptance remain. The acceptance boxes stay open for manual verification. Domain/sender, provider/product/signing and release setup remain with the owner.
