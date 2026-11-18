# App Review kit (iPhone)

What to paste into App Store Connect so review sees an astronomy-grounded app, not a template
horoscope app. User-facing text never says "AI".

## Listing

- **Name (30):** Orbitara: Astrology That Works
- **Subtitle (30):** Birth chart from the real sky
- Keep "that works" as a tagline only. Never claim results, accuracy percentages or guaranteed
  predictions in the description or screenshots (2.3.1 misleading claims).
- **Keywords (100):** `astrology,horoscope,natal,kundali,vedic,zodiac,moon,transit,compatibility,planets,stars,synastry`
- **Category:** Lifestyle (secondary: Reference). Not Entertainment.
- **Age rating:** 12+ ("Infrequent/Mild Mature or Suggestive Themes" only if the intimacy questions stay).
- **First three screenshots:** the engraved sky, the natal wheel / kundali, a Today reading that
  shows the real placement behind it. Tarot, palm, numerology and sound come after, never in the
  name, subtitle or first three shots.
- **Promotional text / description opening:**
  > Your birth chart, drawn from the real sky. Orbitara places the planets with NASA JPL orbital
  > elements and maps the stars of the Yale Bright Star Catalogue onto Johannes Hevelius's 1690
  > engravings. Read your chart the Western or Vedic way, and see every reading with the
  > placement it comes from.
- **Description must not mention:** Android, Google Play, "web", other apps, prices that differ
  from the App Store's own, or any way to pay outside the app.
- **Terms of Use (EULA):** https://myorbitara.app/terms.html (put it in the description's last line
  as "Terms of Use: …" and in App Information > License Agreement, or keep Apple's standard EULA).
- **Privacy Policy URL:** https://myorbitara.app/privacy.html
- **Support URL:** https://myorbitara.app

## Notes for Review (paste)

> Orbitara is a native SwiftUI app built from scratch (no template). Charts are computed on the
> device from NASA JPL orbital elements; the star map uses the Yale Bright Star Catalogue drawn
> on public-domain 1690 Hevelius engravings. Every reading names the placement it comes from.
>
> Demo account (Pro and questions already unlocked): email ________ / password ________.
> Or tap "Continue with Apple" to make a new account.
>
> Where to look: Today (daily reading), Sky (live sky), Chart (natal wheel and kundali),
> Ask (questions about your chart), Explore (tarot, palm, numerology, sound).
> Apple features: Home Screen, Lock Screen and StandBy widgets (Today, Moon tonight, and a Planet
> widget the reader configures), Control Center buttons (iOS 18), a Live Activity for the Moon,
> Siri and Spotlight shortcuts, Sign in with Apple, VoiceOver and Dynamic Type.
>
> Purchases: Orbitara Pro (weekly, monthly, yearly with a 3-day trial) and question packs, all
> through In-App Purchase. Restore is on the paywall (bottom row, beside Terms and Privacy). Account deletion:
> Profile > Delete account.
>
> Why an account: readings are written on our server against the person's saved chart, their
> question allowance and Pro status are kept on the account, and the chart, journal and readings
> sync across devices. Sign in with Apple is offered on the same screen.
>
> Privacy: written readings come from a third-party reading service. People agree to this with a
> tick box at sign-up that links the Terms and Privacy Policy, and the palm-reading send dialog
> says it again. Readings are for reflection and entertainment; the Terms say so.

## Before you press Submit

- [ ] Make the demo account on production, give it Pro and questions, and fill it in above.
- [ ] Attach every in-app purchase and subscription to this version (status "Ready to Submit"),
      each with a review screenshot. Missing IAPs is the most common 2.1 rejection.
- [ ] App Privacy label: add **User Content (questions, photos)**, **Sensitive Info?** no;
      birth date/place under **Other User Content**; all "App Functionality", linked to the user,
      not used for tracking. Add **Third-party reading service** under data shared.
- [ ] `aps-environment` = production in the release entitlements.
- [ ] Open the app once on the reviewer's path with no network: no blank screens or spinners
      forever (2.1 crashes and "app didn't load" are the next most common).
- [ ] Remote config: no "Android" announcements switched on for iOS.
