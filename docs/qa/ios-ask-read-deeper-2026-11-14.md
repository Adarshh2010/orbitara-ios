# Ask: Read this deeper — 14 November 2026

Ported Android's latest-answer action from `AskScreen.kt`. A brief completed answer shows a quiet **Read this deeper** action only when it is the newest message, belongs to the current Ask session, and has not already requested a Deep Reading. Its question is taken from the user message immediately before that answer. Older replies, notices, user messages and deep replies do not offer this action.

Pro readers submit that same question through iOS's existing metered Deep Reading path. Other readers see the existing Deep Reading Pro paywall. The deep flag travels with the request and answer metadata, so a successful deeper answer does not offer itself again. The action records the allowlisted categorical `ask_read_deeper` feature event; no question or answer text is added to analytics.

The ARM64 generic iOS Simulator Release SDK build passes. No Ask request, purchase or account operation was made. Read the deeper action still needs manual UI/accessibility, Pro-gate and server-backed acceptance on a signed device.
