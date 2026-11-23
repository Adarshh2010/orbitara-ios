# Your person: account ownership and recovery — 6 November 2026

## Reproduction and change

While comparing the current Android Ask flow, an isolated reproduction of the old native
store printed `Previous person's details visible after A to B: true`. The local person and
change counters were published before `refresh()` checked the old stored owner. That exposed
another account's cached person to headers, suggestions and Ask context during that window.

The store now commits one schema-versioned record containing owner, person, pending status and
server change counters. Public getters immediately hide a mismatched owner. Requests capture
the profile session lease, store revision and clear generation; late A/B/A callbacks, cleared
requests and older concurrent writes cannot publish or recreate data. Requests pass their
expected UID into the existing authenticated backend adapter.

Owned legacy records migrate without losing person/counters. An unowned legacy record may be
claimed by a guest; a signed account cannot display or automatically upload it. Malformed or
future-schema data is preserved and cannot be replaced by an ordinary save. A valid current-
account server refresh can recover it. The native editor exposes retry and rejects/dismisses
an editor captured before the session changed.

Automatic pending upload first confirms that this same account's server person is absent.
An existing server person wins over an offline first draft. Malformed success replies do not
erase good data. The server still decides changes, credits and limits; offline replacement of
an established person remains refused. A refused change retains the server's actual person
and counters, including when no person had been cached locally. Guest-to-guest identity creation retains a pending
first draft. Only verified signup/link completion may claim that guest draft for a new real
account; a private account cannot be a donor. Logout targets its actual owner and preserves
another owner's cache.

## Evidence

- `bash scripts/check-your-person.sh` passes against the production store with injected fake
  identities/transport and temporary preferences. Cases cover migration/reopen, immediate
  getter isolation, preserved old-owner data on failed refresh, A/B/A epochs, stale editors,
  late responses, concurrent saves, clear during a request, offline first-save confirmation,
  server precedence, missing/malformed replies, backend-shaped change-limit fixtures, targeted cleanup,
  verified guest handoff, unclaimed legacy privacy and corrupt/future data preservation/recovery.
- Reproduction: `/tmp/orbitara-person-owner-reproduction.swift` and its local binary used only
  a temporary preference suite and fake services. It made no network request.
- Passing final host log: `/tmp/orbitara-your-person-verified-checks.log`.
- Generic app/widget SDK build passed (`BUILD SUCCEEDED`, exit 0) in
  `/tmp/orbitara-your-person-verified-sdk-build.log`. Existing Separator asset-name and Firebase
  token deprecation warnings remain. The bundled/source shared revision still matched:
  `63530b233013fe0fc862f9e781ecc181c9648ba5e4e2cfb92aebcb17dec24942`.

## Manual acceptance and follow-on Ask work

Use dedicated accounts to verify person/credits never flash across A/B/A switching or restart;
editor dismissal and retry; first offline save, later server recovery, and an account that already
has a different server person; server change limits and real purchase delivery; guest signup
versus login to an existing account; and logout/deletion. Check both themes, large text,
VoiceOver and date-wheel behavior. This local record remains in app preferences; this pass
does not claim a new encrypted-file format or proof of actual Firebase/provider behavior.

The current Android Ask flow requests person details only for specific-person/compatibility
questions and resumes the held question after saving. The subsequent
[native Ask continuation](ios-ask-person-flow-2026-11-06.md) connects that flow through the
native submission gate. Manual sheet/provider acceptance remains open.

No emulator, live API/account, production preference/journal, cloud write, analytics, purchase,
notification, domain, deployment or recurring automation was used by verification tools.
Manual acceptance remains open; compilation does not tick an acceptance checkbox.
