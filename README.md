# DiscYou

**Your community. Your vibe.**

DiscYou is a Flutter community and messaging app backed by Supabase. The project is under active development.

## Current application code

The Flutter client currently contains:

- Neon-purple interface and app navigation.
- Email/password and phone/password authentication flows.
- Username and display-name profile editing.
- Profile customization, including avatar and profile details.
- Community creation, membership, channels and realtime channel messaging.
- Friend search by username, friend requests and friend list.
- Direct conversations with realtime text messaging.
- Online/offline presence indicators.
- Direct-chat media and voice-message interface.
- Voice/video call integration points using LiveKit.
- A HOST panel with separate navigation screens for verification, team roles, communities, announcements and statistics.

**Important:** a screen or client-side flow being present in the code does not mean its complete backend workflow has been verified. In particular, global HOST/ADMIN/MOD permissions, verification badge management, and some media/call workflows still require server-side implementation and end-to-end testing. The HOST panel currently displays section information; it does not yet grant roles or badges.

## Technology

- Flutter / Dart
- Supabase Auth, PostgreSQL and Realtime
- LiveKit integration for calls
- Firebase Messaging dependencies for push-notification integration

## Supabase and local development

The project uses Supabase credentials supplied at build/run time:

```bash
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_OR_PUBLISHABLE_KEY
```

Use only the public anon/publishable key in the Flutter client. Never put a database password or service-role key in the app or commit it to Git.

Database SQL files are stored in the `supabase/` directory. Apply the project's migrations in their intended order using the Supabase dashboard or the project's migration workflow. Do not run individual SQL files out of order.

Phone authentication requires Phone Auth and a supported SMS provider to be configured in Supabase Auth. Email confirmation may also need to be completed before the first sign-in, depending on the project's Auth settings.

## Testing and release

GitHub Actions is configured for Flutter dependency installation, static analysis and automated tests. These checks do not replace end-to-end testing with real Supabase accounts.

The Android APK is intentionally deferred until the main application work and testing are complete.
