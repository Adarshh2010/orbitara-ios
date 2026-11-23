# Contextual notification content — 8 November 2026

`DailyLoopContent` adds the authored-content stage of the DailyLoop port. It remains separate
from delivery: the current iOS reminder implementation does not call the new content/planning
layers yet. No notification, account data, preference or recurring automation was changed.

## Content and destinations

The full-preview authoring layer ports all sixteen Android `LoopCopy` beats: morning reading,
Tarot, sky events, a person, an open/recent question, streak, journal, week ahead, win-back,
question hooks, compatibility, lucky picks, practice, Big Three and the daily library read.
It preserves the authored text, ordering, optional-fact rules, milestone wording, hook shuffle,
prefill precedence and the external-copy length/voice/emoji guards.

The rendering boundary returns typed destinations for Today, Tarot, Journal, compatibility,
sky/event details, a specific Big Three/sign story, a library article or an **Ask draft**.
There is no send or purchase action in this layer. These types still need routing integration;
this pass does not claim that every new notification destination is reachable from the app yet.

`selfPick` uses Moon/Rising/Sun order and the same day/moment cycle as Android. It accepts
resolved, confirmed sign stories. Library records are also explicit inputs; the native facts
adapter still needs to resolve the correct actual shared article for the day/sign. The pure
content tests use clearly labelled fake article/sign/event records at those boundaries.

The weekday ruler and English weekday text follow the actual Android `LuckyWhy.lordOf` source,
including its "The Sun"/"The Moon" wording. Context adapters must supply facts for the actual
planned day and display moment. In particular, a Moon ingress headline requires the **incoming
sign**, not merely the current sign plus a boolean saying a change occurs. A future date must
not borrow today's cached headline/practice and present it as tomorrow's reading.

## Privacy and display boundary

`Facts.privacy` defaults to discreet. The delivery adapter must consume `candidates()`, which
applies privacy and display limits, rather than using the raw authoring/test helpers directly.

- **Full:** authored personal wording; candidate titles/bodies are clipped to 48/120 UTF-16
  units. Ask targets remain drafts. The source's current sensitive-keyword heuristic suppresses
  quoted question text for the cases it recognizes. It is not a language-independent guarantee
  that arbitrary user writing contains no sensitive detail.
- **Discreet:** short category wording plus "Something new for you today". Displayed copy
  contains no supplied name, person, question, journal text, horoscope headline or practice text.
  Ask candidates carry no question draft. This is intentionally stricter than relying on
  Android's public/private lock-screen notification versions.
- **Minimal:** title "Orbitara" and the same generic body, with no Ask draft. A private open
  thread can still produce a generic opportunity without copying its words into the payload.

Other typed targets contain public catalogue identifiers/sign values; their source validation,
owned account context and tap-time checks belong to the following adapter/routing stage.
These candidate types are not a serialized notification envelope or a security boundary for
untrusted remote data. Private Ask restoration, if supported, must resolve an owned local
reference after the tap rather than put hidden question text into notification metadata.

Clipping normalizes whitespace and uses Android's UTF-16 budget/word-boundary rule while
preserving complete Swift characters. At a combining-mark/emoji boundary, iOS can therefore
keep fewer characters than Android instead of splitting a visible character. No raw writing
is sent to telemetry by this layer, and no file, preference, network or notification API is used.

## Verification

- `daily-loop-content-fixtures.py` compiles the complete current Android `LoopCopy.kt`, actual
  sensitive filter, weekday-ruler function and `DailyLoop.linkFor` with a temporary JVM harness.
  Shared article/sign/event records are fake; no Android app/SDK runtime or emulator is used.
- **4,096** beat/context cases compare exact authored arrays and prefills: **12,799** lines,
  all seven weekdays, Sunday library selection, optional facts, invalid/oversized values,
  milestone boundaries, long question clipping, privacy modes and seeded hook shuffling.
  The full-preview typed destinations are checked against the actual Android link function.
  The external-copy guard is compared for every returned source line.
- Additional native checks verify discreet/minimal preview redaction, absence of private Ask
  drafts, candidate display limits and safe Unicode clipping. Log:
  `/tmp/orbitara-daily-loop-content-final-checks.log`. Tests use Swift 6 optimized compilation.
- Reused compiler-harness setup is in `kotlin_fixture_tools.py`. After extraction, the existing
  policy test still passes all **1,600** source-derived planning cases. Log:
  `/tmp/orbitara-daily-loop-helper-regression.log`.
- The production content/policy files compile with Swift 6 and the app's default MainActor
  isolation. The generic **Release SDK build passes**, including the new content file, with
  no emulator launched. Log: `/tmp/orbitara-daily-loop-content-sdk-build.log`.

## Full port still open

Next connect confirmed per-account facts/shared content, bounded protected signal/history
storage, privacy/frequency/category/time controls and opt-out-preserving migration. Then add
owned routing and notification-client integration with stale-work cleanup, local-calendar/DST
handling, expiry, quiet hours and local/remote budget coordination. The system's background
delivery limitations must be handled explicitly. Review those adapters with fake clients before
the owner's manual permission, lock-screen, route, background and store/device acceptance.

The broad DailyLoop acceptance entry remains open. This pass establishes the content layer;
it does not complete the contextual notification feature or change the verified checklist count.

Follow-up: the [owned facts pass](ios-daily-loop-facts-2026-11-08.md) now implements the dated,
leased provider and live shared/native source bridge. Signals, preferences, routing and delivery
remain separate unfinished work.
