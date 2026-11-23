# Serif typography and Explore alignment — 7 November 2026

## Android reference and native changes

Reviewed Android commit `2c5277b` (4 November) and the active `ExploreScreen.kt`,
`ExploreOrbit.kt`, `Type.kt` and `ReadingTypography.kt`. The iOS app previously requested
italic Cormorant by applying a 0.25 skew to its upright font. Android now bundles the family's
drawn italic; iOS now includes that exact same variable font and registers it in `UIAppFonts`.
SHA-256 matches both repositories:
`0f48ea6abb2084537854f7174c470991a463b13036309e3b50a81511611c530d`.

`SerifTypeface` supplies the production Core Text attributes used by UIKit. Upright names and
headings retain Cormorant regular; serif italic uses `CormorantGaramond-LightItalic` with its
actual weight axis, without a synthetic matrix. The `ritual` accent token now uses Medium
(500), matching Android's reading emphasis. Existing Dynamic Type scaling, line spacing,
per-weight overrides and font caching remain. Other faces' existing emphasis is unchanged.
The [font's OFL notice](https://raw.githubusercontent.com/google/fonts/main/ofl/cormorantgaramond/OFL.txt)
is included at `Orbitara/Resources/Fonts/CormorantGaramond-OFL.txt`.

### Typography pattern

| Variant | Use | Default |
| --- | --- | --- |
| `editorialTitle` | Names, section headings and values | Upright, regular 400 |
| `ritual` | Short reading accents, openers, closing lines and quotes | Drawn italic, medium 500; 20 pt / 29 pt line height |
| `todayReading` | Sustained reading body | Existing upright Newsreader |

Use the accent sparingly; the body and navigation retain their existing upright faces. The
same text remains available to VoiceOver. This font change alone does not prove whole-screen
contrast, maximum-text layout or reading comfort.

Explore's Your chart group now includes Numerology. Readings contains Palm reading, Tarot
and a direct Library entry. Library uses the existing native searchable/saved/read shelf
navigation; it does not open a separate copy of the catalogue. Updated Year ahead, Palm,
Orba and Library to Android's distinct Phoenix, Hercules, Dolphin and Argo figures. All
eleven tools now have distinct engravings. Existing feature/entitlement filtering and native
navigation stay in place. The grid remains three columns at ordinary sizes, two at XX Large
and XXX Large, and one with horizontal rows at accessibility sizes; filtered short rows keep
their normal column width.

## Verification

- `bash scripts/check-serif-typeface.sh` passed production font attributes against both
  bundled files: registration, source-file identity, upright/italic symbolic traits, weight
  range and all five actual weights, no skew matrix, different outlines from the old slanted
  upright, and ordinary accented Latin text without font fallback.
  Log: `/tmp/orbitara-typeface-checks.log`.
- The first weight assertion assumed `CTFontCopyVariation` included the default axis. Core
  Text returns no deviation for the default Light weight; the check now reads the font's
  declared default before comparing effective weights. All five weights pass.
- Rendered and visually inspected `/tmp/orbitara-typeface-proofs/serif-light-dark.png` using
  the production attributes. It shows upright headings and real italic accents at 20, 24,
  26 and 36 pt on light and dark grounds. This is an asset/type proof, not an app screenshot.
- `Config/Info.plist` passes `plutil -lint`. Source/asset inspection confirms eleven unique
  Explore figures, with both day/night files present, and one Numerology/Library entry each.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0):
  `/tmp/orbitara-typeface-explore-sdk-build.log`. The new typeface helper and UIKit typography
  compiled in the arm64 app target. Read-only inspection of the built app confirms its
  `UIAppFonts` registration and byte-identical packaged italic font/license notice. The app
  was not launched. Existing dependency, asset-symbol and Firebase deprecation warnings remain.

## Remaining manual acceptance

Check the actual UIKit/SwiftUI font selection and line wraps in Ask openers, Today accents,
Library quotes, Journal starters and closing lines, in both appearances and at all text
sizes. Check Explore routes, filtered groups and VoiceOver order on a narrow iPhone and iPad.
No app was launched, no emulator was controlled and no account/store/cloud settings changed.
No acceptance checklist box is ticked from a rendering proof or compilation alone.
