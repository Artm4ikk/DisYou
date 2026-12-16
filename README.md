# DiscYou

**Your community. Your vibe.**

DiscYou is a cross-platform community and messaging app in active development, built with Flutter and Supabase.

## Implemented in the current code

- Neon-purple Flutter interface and app navigation.
- Email/password sign-up and sign-in through Supabase Auth.
- Phone/password sign-up and sign-in with SMS verification code (requires enabling Phone Auth and configuring an SMS provider in Supabase).
- Username captured during registration and editable from the profile screen.
- Client-side validation for usernames and channel-message length (up to 4,000 characters).
- Profile records created by a database trigger.
- Community creation and membership.
- Default `#general` channel on new communities.
- Channel list and realtime text-message screen (requires the community SQL migration to be applied).

These features are a development foundation. Flutter static analysis and automated widget/unit tests run in GitHub Actions; the full registration, profile, community and realtime chat flows still need end-to-end testing against real user accounts.

## Technology

- Flutter / Dart
- Supabase Auth, Postgres, Row Level Security and Realtime
- WebRTC provider to be selected for voice/video in a later stage

## Supabase setup

In the Supabase Dashboard -> SQL Editor, run these scripts in order:

1. `supabase/schema.sql`
2. `supabase/community_schema.sql`

The second script creates communities, memberships, channels, messages and their access policies.

For local development:

```bash
flutter create --platforms=android,ios,web .
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_PUBLISHABLE_KEY
```

Use only the public anon/publishable key in the client. Never embed a database password or `service_role` key in the app or commit them to Git.

Email confirmation may be enabled in Supabase Auth. If enabled, a new user must confirm their email before signing in. Phone registration requires Phone Auth to be enabled and an SMS provider (such as Twilio, Vonage, or MessageBird) configured in Supabase Auth. Phone numbers must be entered in international format, for example `+4915112345678`.

## Current limitations

This is not yet a complete messenger. Direct messages, friend discovery, invite links, full role/permission management, media uploads, push notifications, voice/video calls, screen sharing, bots, marketplace, premium features and production security hardening remain future implementation work.

The GitHub Actions workflow currently performs dependency installation, static analysis and widget tests only. APK generation is intentionally deferred until the application is ready for its final build.
