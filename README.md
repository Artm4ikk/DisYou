# DiscYou

**Your community. Your vibe.**

DiscYou is a cross-platform community app being built with Flutter and Supabase.

## Current alpha foundation

- Flutter application scaffold
- Neon-purple visual theme
- Email/password registration and login integration
- Unique `@username` captured during registration
- Profile table protected by Supabase Row Level Security
- Basic home, discovery, chats and profile navigation

## Technology

- Flutter
- Supabase Auth and Postgres
- WebRTC planned for voice/video features

## Supabase setup

1. Create a Supabase project.
2. Open **SQL Editor** in the Supabase dashboard.
3. Run the SQL in `supabase/schema.sql`.
4. Copy the Project URL and the anon/publishable key from the project's API settings.
5. Run the app with:

```bash
flutter pub get
flutter run --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

Use only the anon/publishable key in the mobile client. Never embed the database password or service_role key in the app or commit them to Git.

Email confirmation may be enabled in Supabase Auth. If enabled, a new user must confirm their email before the first login.

## Important status

This is an early alpha foundation, not a finished messenger. Real-time messages, servers, channels, invites, moderation, push notifications, voice/video and production security hardening are still to be implemented and tested.
