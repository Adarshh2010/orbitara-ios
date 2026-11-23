# Ask reading memory — 14 November 2026

Android's latest Ask change keeps the verdict stable when a reader asks the same question again. iOS needs no separate model or local answer cache: `AskModel` already sends a signed `POST /ask` request with the question, the current chart context in `systemOverride`, recent conversation history and the selected answer language. The shared backend derives the Firebase user ID and looks up a matching completed reading from the last 21 days using a normalized question key and birth-chart fingerprint, then asks the model to hold its earlier verdict unless the reader provides a new fact.

This shared server path covers both clients. It does not apply to app-initiated free system readings or when Ask logging is disabled. No live request, account access or purchase was made. Source review only; actual repeated-question behavior still needs the owner's manual signed-device check after the backend change is deployed.
