# Shared wheel aspects — 12 November 2026

## Change

The iPhone wheel previously classified planet pairs with its own angle/orb
table in `WheelLayout`. Android's active `utils/NatalWheelRenderer.kt` uses
`AspectEngine`. The wheel now takes drawing facts from that same engine in the
shared core, which also supplies the written chart's angles.

`WheelAspects` exports the planet names, aspect kind, actual orb and the engine's
orb limit. Conjunctions and the Rahu/Ketu opposition stay out of the wheel web,
matching Android. Conjunctions can still appear in the written reader. The
natal snapshot includes every drawable aspect before the reader selects its
six leading angles; drawing is not limited to those six.

The native wheel, Profile wheel, natal-card raster preview and chart poster/PDF
all consume this metadata. Welcome calculates its web once alongside its
current ephemeris positions through the same shared facade. Resizing, selection
and reveal frames only lay out or draw the supplied lines. Swift retains line
styles and geometry, with no second classification loop or orb-limit table.

`WheelAspectFacts` validates the drawing metadata before use. Unknown line
kinds, malformed names and invalid orb/limit values are ignored. Legacy chart
JSON without the new field still decodes, without inventing missing lines.
The existing core-revision cache key changes with this release so cached
profile charts refresh. Studio preparation calculates a current shared chart
before rendering a new artifact.

## Verification

- All 16 selected shared JVM tests pass: `WheelAspectsTest` (2),
  `NatalExplorerTest` (6), `ChartStudioPolicyTest` (5) and
  `NatalCachePolicyTest` (3).
- The new parity test runs the active Android aspect source independently
  against 750 charts. Only drawable IDs and the separate enum's prose-catalog
  boundary are adapted for the JVM reference; the calculation is unchanged.
  Tests also cover exact/beyond-orb boundaries, the 360-degree wrap,
  conjunction/node exclusions, invalid inputs and the current-sky JSON path.
- `scripts/check-wheel-aspects.sh` passes using the real shared chart JSON.
  It checks every line's metadata, the native chart projection, malformed and
  legacy payloads, and that geometry does not classify aspects without facts.
- `scripts/check-wheel-accessibility.sh` passes with the new geometry contract.
- Chart reader, chart cache and chart studio/export regressions pass. The
  studio checks cover six paper/size combinations, vector-only wheel output,
  reference disclosures and the existing per-export ownership/lifecycle rules.
- The shared Release framework builds for device and ARM64 Simulator; the
  source revision and binary hashes pass the framework guard.
- The generic ARM64 Simulator Release app build passes for the shared-wheel
  continuation. This includes the actual shared framework and SDK bridge. It
  completed before the subsequent answer-reporting UI integration.

The first test-reference compile exposed the independent enum's boundary with
the shared prose catalog. After adapting that boundary, the generation task
also needed its filter configuration declared as an input; otherwise Gradle
reused the old generated file. Both diagnostics and the passing rerun are
retained locally. No Android production calculation was changed.

## Saved locally

All source edits are written in the iOS worktree and its sibling Android
worktree. Build and test logs are retained under
`.local-verification/2026-11-12-wheel-aspects` inside the iOS project. Previous
chart-access and accessibility build logs are retained in the adjacent
`2026-11-11-chart` folder. The local log folder is excluded from Git listing;
it remains on disk. This continuation did not commit, push or deploy.

## Manual acceptance

Compare a complete birth chart on both platforms, including the Sun/Moon sign
boundary cases, and compare the iPhone wheel with its poster/PDF and natal card.
Check charts with many aspects, close orb limits, selected-planet highlighting
and incomplete birth data. Confirm that reader conjunctions have no wheel
line, the node pair has no opposition line, and a reference chart omits
unconfirmed placements. Check Welcome's current sky in both appearances.

Screen rendering and real device behavior remain manual. No emulator, live
purchase or production request was used, and compilation does not close an
acceptance checkbox.
