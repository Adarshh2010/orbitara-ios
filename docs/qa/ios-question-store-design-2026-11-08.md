# Question-pack presentation — 8 November 2026

The Questions sheet now uses Orbitara's serif headings, hairlines and a quiet gold selection
rule. Pack selection and buying remain separate actions. A bottom purchase area keeps the
selected quantity and the exact localized store total visible while the reader compares packs.
The native navigation bar, Done action, scroll behavior, sheets and accessibility settings remain.

## Android reference and iOS decisions

Inspected the current Android `BuyCreditsScreen.kt` at `48f7220`, following the visual update
in `0cbf893`. Its relevant direction is a plain balance, hairline rows, a per-question figure,
quiet Pro discovery and a pinned purchase action. The iOS presentation adapts those patterns
to its native sheet and existing owned checkout flow.

- The bought/earned wallet, combined available count and confirmed Pro daily allowance stay
  separate. Missing server counts say **Not confirmed**; they do not become zero. The existing
  ten-question Pro rules, reset/no-rollover explanation and bought-question expiry copy remain.
- Available packs are **4, 12, 20 and 40 questions** from the existing catalogue. Selecting a
  row changes the selection only. The Buy button always includes that pack's quantity and
  `StoreProduct.localizedPriceString`. Loading, signed-out, unavailable, pending and unreadable
  checkout states cannot open that button as an alternate purchase path.
- Pack rows use `heroHeadline`, `todayBody`, `todayCaption`, `Hairline`, ink/secondary ink/gold
  colors and `orbitaraPress`. The footer reuses the existing `ContinueButton` visual treatment.
  Selection is a thin leading gold rule, not an extra card or a radio control. Width is capped
  at 640 points for readable sheets on larger displays.
- The Pro link stays one quiet line, appears for non-Pro accounts and introduces no trial or
  claim about hypothetical subscription savings. There is no unsupported popularity claim.
- `QuestionPackPricing` divides the actual store `Decimal` amount by the pack quantity. A
  **copy** of the product's own currency formatter supplies locale/currency precision. The
  price is labelled **About … each** because it may be rounded. Unknown/mismatched formatters,
  invalid amounts and unit prices that round to zero produce no per-question label.
- **Lowest per question** is computed only after price loading settles and every available
  pack has a valid quote in one currency. It compares the unformatted decimal unit amounts,
  requires at least two distinct packs and suppresses a tied winner. The largest pack does
  not automatically win; no calculation parses a localized display string or uses binary
  floating-point currency arithmetic.

## Component states and accessibility

| State | Presentation and behavior |
| --- | --- |
| Available | Quantity, exact total and optional approximate unit price; row selects only. |
| Selected | Leading gold rule plus the native selected accessibility trait. |
| Large text | Row switches to a vertical arrangement at `xxLarge`; labels and footer text wrap. |
| Working | Existing local/global checkout locks disable selection and extra checkout actions. |
| Pending / unreadable | Recovery/support content replaces buying; durable checkout policy stays authoritative. |
| Loading / unavailable | Native progress or a clear retry action; no placeholder/fabricated price. |
| Delivered / error | Status is scrolled into view and receives accessibility focus. Success is shown only for the existing delivered outcome. |

Each row exposes one button label containing quantity, full store total, one-time nature and
optional unit-price/comparison detail. A hint explains that Buy is a separate action. The gold
rule is decorative; color is not the only selected signal. Primary controls retain at least
44-point targets. Pack/response scrolling and press/selection animation respect Reduce Motion.
System scrolling is retained rather than copying Android's global overscroll suppression.
When already-cached packs are visible during a reload, selection and buying are disabled,
the pinned action reads **Loading prices…**, and the comparison label is hidden. The Buy
handler also checks the loading state before entering the existing checkout operation.

## Verification

- `scripts/check-question-pack-pricing.sh` passed using actual Foundation decimal arithmetic
  and currency formatters for USD/en_US, EUR/de_DE, INR/hi_IN, JPY/ja_JP and KWD/ar_KW.
  It checks locale-preserving output, zero/negative/NaN rejection, unknown currency/formatter
  behavior, zero-rounded prices, shared formatter isolation, mixed currencies, duplicate
  packs, tied prices, a genuinely cheaper smaller pack and a decimal difference that would
  disappear through floating-point conversion. Log: `/tmp/orbitara-question-pack-pricing-checks.log`.
- The existing durable checkout tests passed with fake store/balance/history and temporary
  files: before-store persistence, restarts, duplicate protection, reconciliation, account
  epochs, overlapping work, cancellation/cleanup failure, unreadable records and migration.
  Log: `/tmp/orbitara-question-store-redesign-checkout-checks.log`. No real purchase occurred.
- `scripts/check-store-catalog.py` passed against the current Android and backend sources:
  all four product IDs/quantities and the separate one-time-product catalogue still match.
- Swift parser and whitespace checks passed. The initial Release SDK build passed before the
  final price-refresh guard. The **final Release SDK build passed** with the guard included,
  zero errors and no warnings attributed to the question-store/pricing files. Both changed
  production files are in the app's compilation. Log:
  `/tmp/orbitara-question-store-design-final-sdk-build.log`. This is a generic simulator-target
  compile, not an emulator launch or a signed device/store test.

## Remaining acceptance

Check the actual sheet on a small iPhone, landscape and large screens, day/night, maximum text
size, VoiceOver and Reduce Motion. Verify reading to the last line above the pinned footer,
status scrolling/focus, all loading/recovery states and accessibility selection. Complete the
owner's StoreKit sandbox checks for actual regional store prices, native payment cancellation,
pending delivery, purchases/restore and account changes. Host arithmetic and model checks do
not prove those UI/store outcomes. No broad checklist box is closed, and no emulator, production
store, account data or provider configuration was touched.
