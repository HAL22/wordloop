# Lex (iOS)

Premium SwiftUI client for **Wordloop** — a calm memory companion for words you encounter while reading.

Open **`Lex.xcodeproj`** in Xcode to build, run on device/simulator, and archive for App Store Connect.

## Project identifiers (from repo `.env`)

| Setting | Value |
|--------|--------|
| App display name | Lex |
| Bundle ID | `com.falteinstudio.wordloop` |
| Apple Team ID | `3UTQM4DSDC` |
| Firebase / GCP project | `wordloop-497012` |
| GCP project number | `617514678877` |

These are mirrored in `Lex/Config/AppConfig.swift`.

## Quick start

1. Open `frontend/Lex.xcodeproj` in Xcode.
2. Select your team (**Faltein Studio** / `3UTQM4DSDC`) under **Signing & Capabilities** if not already set.
3. Choose a simulator or a connected iPhone and press **Run** (⌘R).

### Regenerate the Xcode project

If you add Swift files or change folder structure, regenerate from `project.yml`:

```bash
cd frontend
xcodegen generate
```

## Local backend (MVP)

The app talks to the Cloud Run API at `https://wordloop-api-bklgorayla-uc.a.run.app/api/v1`.

1. `cd frontend && xcodegen generate`
2. Open `Lex.xcodeproj` and run on the **iOS Simulator**.

To use a local API instead, set scheme env `LEX_API_BASE_URL` to `http://127.0.0.1:8000/api/v1`.

## Firebase & production

Sign-in is Google, Apple, and email/password. After a successful sign-in the app sends the Firebase ID token, and the API stores that Firebase uid as `users/{uid}`.

1. Keep `GoogleService-Info.plist` in the **Lex** target. It includes the Google `CLIENT_ID` and reversed URL scheme.
2. In Firebase Authentication, leave Google, Apple, and Email/Password enabled.
3. Sign the app with team `3UTQM4DSDC` so the Sign in with Apple entitlement is applied.
4. Configure **APNs** in Firebase for push reminders.
5. The app already uses the Cloud Run URL; override with `LEX_API_BASE_URL` only if you need another host.

`LEX_DEV_TOKEN` still overrides the bearer token for local API checks. The app no longer sends `dev:local-user` on its own.

## App Store Connect

1. **Product → Archive** (Release configuration, Any iOS Device).
2. **Distribute App** → App Store Connect.
3. Ensure the App Store record uses bundle ID `com.falteinstudio.wordloop` (must match Xcode).
4. Add a 1024×1024 app icon in `Lex/Assets.xcassets/AppIcon` before submission.

## Structure

```
Lex/               # App
  Config/          # Bundle, team, Firebase project IDs, local API URL
  Network/         # API client
  Store/           # AppStore (words, reviews, insights)
  Design/          # Colors, typography, gradients, glass theme
  Components/      # Reusable cards and controls
  Models/          # Domain types + preview data
  Screens/         # Today, Library, Insights, Capture, Word Detail, Reminder, Quiz
  Sheets/          # Reminder frequency picker
  Navigation/      # Tab bar (Today · Library · Insights)
LexShare/          # Share extension (text → open Lex)
Shared/            # App Group handoff used by the app and the extension
```

## Share a passage

Lex appears in the system share sheet for text and links. Sharing opens Lex and drops the passage into **Keep a word**.

The app and the `LexShare` extension both use the App Group `group.com.falteinstudio.wordloop`. On the first build, Xcode’s automatic signing may ask to add that group to the App ID. Enable it for `com.falteinstudio.wordloop` and `com.falteinstudio.wordloop.share` if signing fails.

To try it: run Lex on a simulator or device, select text in Safari, tap Share, then Lex.

## Screens

- **Today** — greeting, one featured word, due reminders and tests
- **Capture** — paste a sentence, tap the word, choose reminder rhythm
- **Library** — search-first shelf of kept words
- **Insights** — sparse retention and memory mix
- **Word detail** — original quote, definition, optional test
- **Reminder** — immersive notification-style experience
- **Quiz** — one question, full screen, no timer
